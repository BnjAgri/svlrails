# Ticket 22D1 — Préparation technique Heroku

27 octobre 2026 — branche `preproduction`, base `d8e4c3b`, dépôt propre avant
intervention. Préparation locale uniquement ; aucune application distante choisie
ou interrogée, aucun déploiement, abonnement, DNS, email réel ou appel fournisseur.

## 1. État technique initial

Les rapports 22A, 22B, 22C et `DECISIONS_PROPRIETAIRE_22E1.md` ont été lus.
Les décisions propriétaire prévalent : Home obligatoire à l’ouverture, Corse dans
le parcours standard aux mêmes TTC, fiscalité adaptée, enveloppes E/5 et G/7
acceptées. Leur raccordement reste hors 22D1 ; aucun réglage commercial changé.

- Rails **8.1.3.1**, Puma **8.0.2**, Solid Queue **1.2.4**, PostgreSQL/pg déjà
  présents. Ruby **3.3.5** dans `.ruby-version` et Dockerfile, sans déclaration
  dans Gemfile ni section Ruby dans le lockfile.
- Aucun Procfile, `heroku.yml`, `app.json`, configuration Kamal ou mécanisme de
  release existant trouvé. Dockerfile multiétage fonctionnel à conserver ; son
  `bin/docker-entrypoint` prépare la base uniquement pour `./bin/rails server`.
  Heroku par buildpack/Procfile n’utilise pas cet entrypoint.
- `bin/jobs` démarre déjà Solid Queue. `config/queue.yml` définit un dispatcher,
  un worker de deux threads, toutes les queues, sans tâches récurrentes.
  Aucun Redis, Active Storage ou Action Cable activé.
- `OrderMailDeliveryJob` conserve `enqueue_after_transaction_commit = false` :
  commande et jobs sont insérés dans la même transaction de la base primaire.
  Aucun second stockage de queue n’est nécessaire.
- Production : SSL supposé au proxy et forcé, logger stdout et filtrage des
  coordonnées/secrets/snapshots déjà présents ; SMTP pouvait retomber sur localhost.
  Pas de restriction d’hôte active. `/up` utilise `Rails::HealthController`.
- Scripts `bin/rails`, `rake`, `jobs`, `dev`, `setup`, `docker-entrypoint`, `ci`,
  `rubocop`, `brakeman`, `bundler-audit`, `importmap` examinés. `bin/setup` est un
  outil de développement, avec option de reset ; il ne doit pas servir de release.
  CI existante sur PR et push master ; push preproduction ajouté.

## 2. Fichiers modifiés et raisons

| Fichier | Résultat |
| --- | --- |
| `.ruby-version`, Gemfile, Gemfile.lock, Dockerfile | Même version corrective explicite ; aucune mise à jour de gem demandée |
| Procfile | Web Puma explicite et release `bin/rails db:migrate` |
| `config/puma.rb` | Plugin Solid Queue existant activé par défaut en production, désactivé par défaut en développement/test |
| `config/database.yml` | URL PostgreSQL obligatoire en production ; pool distinct des seuls threads web |
| `config/environments/production.rb` | Hôte autorisé et URL HTTPS des mailers via APP_HOST ; arguments de jobs retirés des logs |
| `config/initializers/order_email.rb`, `lib/production_configuration.rb` | Contrôle des paramètres indispensables au runtime, sans afficher leurs valeurs |
| `test/lib/production_configuration_test.rb` | Absences, valeurs invalides et non-divulgation dans les erreurs |
| `.github/workflows/ci.yml` | Vérifications existantes aussi sur les pushes preproduction |
| Ce rapport | Architecture, procédures et limites de validation |

`config/queue.yml`, schéma, migrations et scripts bin conservés. Aucune table
historique, notamment `sendcloud_shipments` D4, supprimée ou vidée.

## 3. Ruby retenu et disponibilité

**Ruby 3.3.13**, patchlevel **207**, évolution corrective de 3.3.5. La version a été publiée le
23 octobre 2026 ; Heroku la répertorie sur ses stacks 22/24/26. La série 3.3 est
en maintenance de sécurité : prévoir sa prochaine évolution avant fin de support,
sans migration majeure dans ce ticket.
[Publication Ruby](https://www.ruby-lang.org/en/news/2026/10/23/ruby-3-3-13-released/),
[support Heroku](https://devcenter.heroku.com/articles/ruby-support-reference).

Le tag officiel `ruby:3.3.13-slim` existe dans le catalogue Docker, avec amd64
et arm64 notamment. Cela vérifie sa publication, pas un build de notre Dockerfile.
[Catalogue officiel Docker Ruby](https://raw.githubusercontent.com/docker-library/official-images/master/library/ruby).

Seule 3.3.5 était installée via rbenv. Les sources officielles 3.3.13 ont été
téléchargées, leur SHA-256 comparé à la publication, puis compilées sous
`/tmp/svl-ticket22d1/ruby`, sans modifier l’installation rbenv. Les vérifications
utilisent ce runtime et Bundler 2.7.2, déjà demandé par le lockfile.

## 4. Architecture recommandée et coûts

**A : un dyno web Basic Cedar toujours actif, avec Solid Queue sous Puma,
et une base PostgreSQL Essential-0.** Pour 200 commandes/an, le worker séparé
n’est pas techniquement indispensable. Le web, le superviseur Solid Queue,
le dispatcher et le worker sont des processus distincts dans le même dyno.

Le plugin livré par Solid Queue gère l’arrêt avec Puma et surveille la disparition
du superviseur ; ce dernier remplace ses workers terminés. Les jobs restent en
PostgreSQL. Cette conclusion repose sur le code **1.2.4** installé, y compris
sa prise en charge de l’API Puma >= 7.
[Plugin versionné](https://raw.githubusercontent.com/rails/solid_queue/v1.2.4/lib/puma/plugin/solid_queue.rb).

| Architecture applicable | Avantages / limites | Coût indicatif mensuel USD |
| --- | --- | ---: |
| A — un Basic + PostgreSQL Essential-0 | Simple ; jobs actifs sans trafic HTTP ; RAM et arrêts partagés entre web et jobs | **7 + 5 = 12** |
| B — deux Basic + même base | Isole la mémoire et le cycle de vie du worker ; pas nécessaire sur les constats actuels | **7 + 7 + 5 = 19** |

Tarifs publics consultés le 27/10/2026, hors taxes, change, domaine et contrats
SMTP/transport existants. Essential-0 annonce 1 Go et 20 connexions ; Basic 512 Mo.
La capacité mémoire réelle reste à recetter sur Heroku. Aucune offre souscrite.
[Tarifs Heroku](https://www.heroku.com/pricing/).

Ne pas choisir Eco pour cette architecture : sa veille peut suspendre les jobs
après un paiement/webhook. Pour A, régler `WEB_CONCURRENCY` à zéro, conserver
trois threads web, un worker à deux threads et le plugin actif. Pas de dyno
worker à provisionner. Si une mesure réelle impose B, désactiver le plugin avec
`SOLID_QUEUE_IN_PUMA=false`, ajouter `worker: bin/jobs` au Procfile puis faire
valider ce changement de budget ; ne pas remplacer le moteur de jobs.

## 5. PostgreSQL et connexions

Production utilise exclusivement `DATABASE_URL`, fournie ultérieurement par la
base attachée à la cible choisie. L’ancien fallback vers `svlrails_production`
et `SVLRAILS_DATABASE_PASSWORD` est retiré. Utiliser une connexion PostgreSQL
directe, avec chiffrement selon la configuration du fournisseur ; aucun PgBouncer
en transaction pooling : `StripeOrderLock` tient un verrou consultatif **de
session** pendant les appels réseau et le libère dans `ensure`.

Les transactions, `with_lock`, index uniques/partiels, clés étrangères, CHECK,
JSONB, `hashtextextended` et `FOR UPDATE SKIP LOCKED` sont PostgreSQL natifs.
Pas de SQLite ni de connexion queue séparée. La migration existante
`20261007120000_create_solid_queue_tables.rb` initialise les onze tables Solid
Queue dans la base primaire ; ni générateur d’installation ni `db:queue:prepare`
à lancer. Les 21 migrations existantes restent la source d’initialisation.

Avec la recommandation A, `DB_POOL` vaut **4** par défaut : au moins deux threads
de jobs + polling + heartbeat, et au moins `RAILS_MAX_THREADS`. Quatre processus
peuvent ouvrir chacun ce pool, soit **16 connexions maximum configurées**, sous
les 20 d’Essential-0. Un seul processus de migration/console de pool 4 peut tenir
dans le solde ; éviter les consoles parallèles et ne pas activer preboot ni
plusieurs workers web sans recalculer ce budget. Les connexions sont ouvertes à
la demande ; surveiller aussi la marge réelle au moment d’une release.

Les URL PostgreSQL peuvent elles-mêmes contenir des paramètres qui supplantent
le YAML : ne pas y ajouter de taille de pool contradictoire. La recette doit
vérifier le pool effectif et l’identité de base sans imprimer l’URL.

## 6. Variables d’environnement et absence de configuration

Inventaire des **noms**, sans valeur secrète. Les credentials chiffrés existants
restent une alternative là où le code la prévoit ; aucune nouvelle clé créée.
Ne jamais copier le `.env` local vers Heroku : dotenv est réservé à dev/test.

| Noms | Nécessité et comportement |
| --- | --- |
| `RAILS_ENV`, `RACK_ENV` | Environnement de production fourni/configuré par le runtime |
| `SECRET_KEY_BASE` | Secret stable, fourni par environnement ou `secret_key_base` des credentials ; absence refusée par Rails au démarrage |
| `RAILS_MASTER_KEY` | Nécessaire si les credentials utilisés sont chiffrés ; clé correspondante conservée hors Git ; une clé incorrecte empêche leur lecture |
| `DATABASE_URL` | Indispensable ; absence ou schéma non PostgreSQL refusés avant démarrage ; URL invalide/inaccessible échoue ensuite à la connexion |
| `APP_HOST` | Indispensable ; hostname seul, sans schéma/port/chemin ; contrôle des Host et URLs mailers HTTPS |
| `MAILER_FROM`, `ADMIN_EMAIL` | Indispensables, ou credentials `email.from` / `email.admin` ; absence refusée au démarrage |
| `SMTP_ADDRESS`, `SMTP_DOMAIN`, `SMTP_USERNAME`, `SMTP_PASSWORD` | Indispensables pour le SMTP authentifié retenu ; absence refusée au lieu d’un fallback localhost |
| `SMTP_PORT`, `SMTP_AUTHENTICATION` | Options du SMTP existant ; port invalide refusé ; authentification/identifiants incorrects feront échouer le job, à diagnostiquer |
| `STRIPE_SECRET_KEY`, `STRIPE_PUBLISHABLE_KEY`, `STRIPE_WEBHOOK_SECRET` | Ou credentials `stripe.*` correspondants. Pas requis pour afficher le site fermé. Sans secret webhook : HTTP 503 ; sans capacité/configuration de paiement : refus. Ne pas raccorder de clés live dans 22D1 |
| `SENDCLOUD_PUBLIC_KEY`, `SENDCLOUD_SECRET_KEY` | Ou credentials `sendcloud.*`. Leur absence provoque un refus de connexion/préparation, pas un achat ni un fallback simulé |
| `SENDCLOUD_SHIPPING_OPTION_CODE`, `SENDCLOUD_CONTRACT_MODE`, `SENDCLOUD_CONTRACT_ID` | Sélection existante du service/contrat ; contract ID requis en mode direct, vide en mode Sendcloud selon les contrôles existants |
| `SENDCLOUD_WEIGHT_GRAMS`, `SENDCLOUD_LENGTH_CM`, `SENDCLOUD_WIDTH_CM`, `SENDCLOUD_HEIGHT_CM` | Profil colis de diagnostic existant, pas une grille par panier à inventer |
| `SENDCLOUD_SENDER_STREET`, `SENDCLOUD_SENDER_POSTCODE`, `SENDCLOUD_SENDER_CITY`, `SENDCLOUD_PARCEL_VALIDATION_REFERENCE` | Paramètres existants de préparation/vérification ; configuration incomplète refusée ; raccordement panier/Home futur inchangé |
| `PORT` | Port d’écoute Puma, fourni par Heroku |
| `WEB_CONCURRENCY`, `RAILS_MAX_THREADS`, `DB_POOL` | Dimensionnement ; conserver les limites du §5 ; threads invalides ou pool trop petit refusés |
| `SOLID_QUEUE_IN_PUMA` | Option du plugin ; actif par défaut en production ; désactivation seulement avec `bin/jobs` effectivement exploité ailleurs |
| `RAILS_LOG_LEVEL`, `PIDFILE` | Options existantes ; niveau info recommandé, pidfile local éphémère seulement |

Options fournies par Solid Queue, inutiles dans la recommandation :
`SOLID_QUEUE_CONFIG`, `SOLID_QUEUE_RECURRING_SCHEDULE`, `SOLID_QUEUE_SKIP_RECURRING`.
Conserver leurs valeurs par défaut et le fichier de queue existant.

Options de build/gems : `BUNDLE_WITHOUT`, `BUNDLE_DEPLOYMENT`, `BUNDLE_PATH`
selon le buildpack ; `SECRET_KEY_BASE_DUMMY` uniquement pendant la compilation
des assets sans secrets, jamais dans les config vars d’un dyno. Ce flag désactive
le contrôle runtime pour permettre le build Docker existant. L’absence de SMTP
ne doit donc pas empêcher un build, mais doit empêcher le lancement du runtime.

Les variables `SVL_STRIPE_SANDBOX`, `SVL_STRIPE_SANDBOX_ACCOUNT`,
`SENDCLOUD_READ_ONLY_CHECK`, `SENDCLOUD_DIAGNOSTIC_*`, `CATALOGUE_MAPPING`,
`CATALOGUE_PLAN`, `CI`, `SE_OFFLINE`, `SE_BROWSER_VERSION` sont des outils locaux
de recette/import/test ; elles ne constituent pas une configuration de vente.
Aucune variable d’ouverture commerciale n’est créée. Le code public reste fermé,
Stripe live non raccordé et aucun client d’achat d’étiquette Rails ajouté.

Images : URLs stockées dans Product/Article, sans variable d’upload ni clé
Cloudinary requise. Vérifier pérennité et HTTPS des URLs ; Product impose HTTPS,
Article accepte encore HTTP et doit donc être recetté contre le contenu mixte.
Pas de stockage métier sur le disque temporaire du dyno.

## 7. Santé, reprise, logs et domaine

`GET /up` prouve que Rails répond, pas que PostgreSQL, SMTP ou les fournisseurs
sont disponibles. L’exclusion Host de `/up` permet le contrôle interne. SSL reste
forcé et `assume_ssl` reste actif derrière le proxy Heroku. Les logs Rails et
Solid Queue vont sur stdout ; les arguments Active Job sont masqués en production
en plus du filtrage existant des coordonnées, secrets et snapshots. Les erreurs
SMTP peuvent encore contenir des informations du fournisseur : accès aux logs
restreint, pas de niveau debug ni de journal HTTP complet.

Le plugin accompagne les arrêts/restarts Puma. Solid Queue attend normalement
cinq secondes avant arrêt forcé de ses enfants ; la plateforme envoie SIGTERM
puis impose sa propre limite. Les jobs prêts/différés survivent en PostgreSQL.
Un crash pendant un job peut le placer en échec après détection du processus mort,
pas le rejouer automatiquement. Le heartbeat est de 60 secondes, le seuil de
processus mort de cinq minutes dans 1.2.4.
[Solid Queue 1.2.4](https://raw.githubusercontent.com/rails/solid_queue/v1.2.4/README.md),
[arrêt des dynos](https://devcenter.heroku.com/articles/dyno-shutdown-behavior).

Exploitation simple : vérifier quotidiennement les volumes des jobs prêts,
différés et échoués ainsi que la présence du worker ; regarder les erreurs autour
de l’identifiant du job, sans exporter ses arguments. Le job email existant n’a
pas de retry automatique métier. Après diagnostic, reprendre **un job précis**
via `SolidQueue::FailedExecution.find(id).retry`, jamais tous les échecs à
l’aveugle. Un SMTP peut accepter le mail avant une coupure : vérifier ce cas
avant reprise pour éviter un doublon. Ni Solid Queue ni SMTP ne garantissent
une émission exactement une fois. Pas de monitoring payant ajouté.

Les tâches terminées sont conservées par défaut et aucune purge récurrente n’est
installée ; à ce volume, contrôler périodiquement le stockage et appliquer au
besoin la méthode existante `SolidQueue::Job.clear_finished_in_batches`, après
vérification de la politique de conservation. Ne pas purger commandes/incidents.

Le domaine canonique des pages/catalogue est déjà
`https://www.spiruline-ventoux-luberon.fr`. Pour la cible fermée, APP_HOST sera
son hostname de recette ; pour le lancement, l’aligner sur le domaine canonique.
Les canonical existants ne sont pas réécrits ; redirection apex/www, canonical
du blog, non-indexation de préproduction et continuité WordPress restent à
préparer dans leur périmètre. Aucun DNS, certificat ou domaine distant modifié.

## 8. Migrations lors du futur déploiement

Procédure préparée, **non exécutée sur Heroku** :

1. Identifier explicitement application, région/stack, base attachée et plan.
   Contrôler une identité de base sans afficher de secret ; distinguer les bases
   de ventes, de recettes et de restauration. Conserver le checkout fermé.
2. Avant une migration sur une base contenant des commandes : sauvegarde récente
   vérifiée, lecture des migrations et de leur compatibilité avec le code actif.
3. Le Procfile par buildpack déclenchera `release: bin/rails db:migrate` sur la
   base attachée. Les migrations existantes créent aussi Solid Queue sur une base
   vide. Pas de `db:reset`, `db:seed`, `db:setup` ni de chargement du schéma par-dessus
   une base de commandes. Échec release : diagnostiquer avant une nouvelle tentative.
4. Contrôler `db:abort_if_pending_migrations`, contraintes et présence des tables
   de queue ; vérifier `/up`, le processus worker et les logs. Une release Rails
   n’annule pas automatiquement une migration déjà validée si le code échoue ensuite.
5. Après déploiement fermé autorisé ultérieurement, recetter un redémarrage et un
   job sans SMTP réel, puis les emails seulement dans une recette séparément autorisée.

Le Dockerfile est conservé comme autre mode de build, non retenu pour cette
procédure. Un futur déploiement par conteneur demanderait de prévoir sa phase
de release : le Procfile seul n’y constitue pas une garantie de migration.

## 9. Sauvegarde et restauration

Procédure documentaire seulement. Une sauvegarde logique comprend aussi les
commandes, lignes, snapshots, réservations, incidents, références Sendcloud et
jobs. Elle ne contient pas les images hébergées ailleurs ni les secrets du compte.

Sur la cible explicitement retenue, les commandes futures suivantes utilisent
un nom d’application renseigné séparément, jamais une cible implicite :

```sh
heroku pg:backups:capture DATABASE_URL --app "$HEROKU_TARGET_APP"
heroku pg:backups:info --app "$HEROKU_TARGET_APP"
heroku pg:backups:schedule DATABASE_URL --at '03:00 Europe/Paris' --app "$HEROKU_TARGET_APP"
heroku pg:backups:schedules --app "$HEROKU_TARGET_APP"
```

PGBackups annonce pour Essential cinq sauvegardes manuelles, sept quotidiennes,
une hebdomadaire et aucune mensuelle ; **vérifier le plan et la rétention réelle**.
Contrôler les réussites : un planning n’est pas une preuve de sauvegarde et les
échecs planifiés ne déclenchent pas de notification. Recontrôler le planning
après changement d’attachement/base. Conserver un export chiffré hors du dyno
avant opération importante, dans le stockage maîtrisé existant ; vérifier aussi
la région des exports et la durée de conservation.
[PGBackups](https://devcenter.heroku.com/articles/heroku-postgres-backups).

Alternative logique depuis un poste administrateur sécurisé, sans URL en argument
du processus, sans affichage de secrets et avec permissions restrictives :

```sh
umask 077
PGDATABASE="$DATABASE_URL" pg_dump --format=custom --no-owner --no-acl --file=backup.dump
pg_restore --list backup.dump
```

Pour éprouver la restauration, télécharger le dump avec les outils PGBackups,
puis utiliser **une base locale vide dédiée**, jamais l’attachement de production.
Vérifier au préalable que PGHOST/PGPORT/PGUSER visent le cluster local et qu’aucune
variable de connexion héritée ne pointe sur un serveur distant. Employer des
clients PostgreSQL compatibles avec la version source :

```sh
createdb svl_restore_isolee
pg_restore --exit-on-error --single-transaction --no-owner --no-acl --dbname=svl_restore_isolee backup.dump
```

Ne pas lancer web, worker, scheduler ou mailer sur cette copie : elle contient
potentiellement de vrais destinataires et des jobs prêts. Faire les contrôles en
lecture seule : version du schéma, nombre de commandes/lignes par statut, sommes
TTC/HT/TVA, liens et contraintes, snapshots, réservations, incidents et références
de paiement/import, jobs et dernière commande par rapport à l’instant du dump.
Consigner date, empreinte du dump et résultats agrégés sans coordonnées client.
Un fichier lisible par `pg_restore --list` seul ne prouve pas une restauration.

Ne jamais restaurer un ancien dump par-dessus de nouvelles commandes. En incident,
fermer les ventes, préserver la base courante et rapprocher paiements/webhooks
survenus depuis le dump ; restaurer d’abord en base isolée puis décider d’une
reprise explicite. Ne pas effacer les jobs/incidents comme raccourci. Les commandes
distantes de capture, planification et restauration n’ont pas été lancées ici.

## 10. Vérifications et limites

Exécutions sous **Ruby 3.3.13**, Bundler **2.7.2**, PostgreSQL local **16.15**.
Les gems verrouillées existantes, dont les extensions natives de même ABI 3.3,
sont réutilisées depuis l’installation locale ; ce n’est pas une installation
neuve des dépendances ni un build du slug Heroku. La compilation Ruby et
l’installation de Bundler sont confinées à `/tmp`, sans remplacement de rbenv.

| Vérification | Résultat |
| --- | --- |
| Version et lockfile | `bundle update --ruby --local` réussi ; comparaison confirme que seule la section `RUBY VERSION` change, aucune version de gem ; `bundle check` conforme |
| Syntaxe | Ruby conforme pour Puma, production, initializer et contrôle runtime ; ERB/YAML database, queue et CI lus sans erreur ; pool production 4 / threads jobs 2 cohérents |
| Tests ciblés | **20 tests, 264 assertions**, aucun échec, erreur ou skip : configuration, transactions email/commande, concurrence Stripe et fermeture du checkout |
| Suite Rails finale | **615 tests, 13 672 assertions**, aucun échec, erreur ou skip |
| Suite système complète | **32 tests, 958 assertions**, aucun échec, erreur ou skip ; Chrome local 155.0.8059.39, Selenium en mode offline |
| RuboCop final | **221 fichiers**, aucune infraction |
| Assets de production | `RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails assets:precompile` réussi sans paramètres SMTP/base/hôte de runtime |
| Démarrage incomplet | Neuf absences éprouvées en sous-processus de production, credentials neutralisés en mémoire : DATABASE_URL, APP_HOST, six paramètres SMTP/identités email et SECRET_KEY_BASE ; refus explicite sans valeur secrète dans les erreurs |
| Base locale isolée | Les **21 migrations** existantes s’appliquent sur une base vide ; onze tables de queue, pool effectif 4, même pool Order/SolidQueue et configuration de queue valide |
| Web en production locale | Puma **single mode**, `/up` 200, `/commande` 403, Host étranger 403, `/up` interne 200, arguments de jobs désactivés et filtre de données personnelles vérifié |
| Reprise de jobs | Queue mailers consommée ; échec conservé puis reprise manuelle réussie ; worker tué remplacé ; SIGTERM propre ; job différé exécuté après redémarrage ; disparition du superviseur provoque l’arrêt de Puma ; aucun processus de queue résiduel |
| Diff | `git diff --check` conforme ; branche toujours preproduction ; captures système originales rétablies |

Les neuf contrôles d’absence couvrent six noms SMTP/email : SMTP_ADDRESS,
SMTP_DOMAIN, SMTP_USERNAME, SMTP_PASSWORD, MAILER_FROM et ADMIN_EMAIL. Les
alternatives credentials restent possibles ; l’absence du seul ENV SECRET_KEY_BASE
ne constitue donc pas une panne si le secret existe déjà dans les credentials.

L’essai de production a identifié un chargement trop précoce du nouveau module
dans l’initializer, corrigé par un `require_relative` explicite, puis revérifié.
Les premiers accès aux sockets locaux étaient refusés par le sandbox ; les tests
Rails/système et le contrôle Puma ont été relancés avec l’autorisation locale
nécessaire. Les sondes ont aussi été adaptées aux exécutables des gems et à la
reprise manuelle de Solid Queue avant leur réussite finale ; ces essais ne
constituent pas des incidents de l’application distante.

La base locale `svlrails_22d1_smoke` est conservée pour inspection : uniquement
schéma et jobs de sonde sans effet, **zéro commande**. Aucune base distante ou de
développement modifiée, aucun mailer exécuté par les sondes. Les tests métier
utilisent leur base de test et des fournisseurs simulés. Les captures produites
sont dans `/tmp/svl-ticket22d1/screenshots-after`, les originales dans
`screenshots-before` et rétablies dans le dépôt.

Preuves principales sous `/tmp/svl-ticket22d1/` : `targeted.log`,
`rails-final.log`, `system.log`, `rubocop-final.log`, `assets.log`,
`boot-checks-final.log`, `smoke-final.log`, `puma.log`, scripts `run`,
`boot_checks.rb`, `smoke.rb`, `probe.ru` et `probe_job.rb`.
Ce répertoire est temporaire et ne remplace pas le rapport.

**Limites :** pas de build Docker/Heroku, pas de mesure de RAM sur dyno, pas de
recette du routage/certificat distant, pas de SMTP réel ni de test de délivrabilité,
pas de sauvegarde/restauration distante ou de validation d’un plan souscrit.
Le redémarrage local éprouve les mécanismes Puma/Solid Queue, pas une panne
matérielle ni toute la politique de redémarrage Heroku. Ces réserves doivent être
levées lors d’une recette fermée autorisée avant le premier déploiement commercial.

## 11. Risques ouverts et actions manuelles avant premier déploiement

- Choisir explicitement cible Heroku, génération Cedar compatible avec le budget,
  région, stack/buildpack et plan PostgreSQL ; aucune infrastructure distante n’est
  certifiée par ce ticket. Vérifier aussi le support et la fin de vie de Ruby 3.3.
- Préparer les paramètres du §6 hors Git, un SECRET_KEY_BASE stable et la clé de
  credentials correspondante si utilisée. Ne pas activer SECRET_KEY_BASE_DUMMY au
  runtime. Ne pas brancher de secrets Stripe live pour une simple recette fermée.
- Confirmer le dimensionnement : un web sans cluster Puma, plugin actif, pool 4,
  pas d’Eco ; mesurer mémoire totale, marge de connexions et reprise des jobs.
  Basic ne fournit pas de haute disponibilité et Essential ne constitue pas un SLA
  de continuité bancaire ; accepter ces limites au regard du volume réel.
- Qualifier SMTP, domaine expéditeur et réception client/admin dans le ticket
  email prévu, sans lancer ce ticket ici. Les notifications actuelles et leur
  contenu ne sont pas une validation contractuelle de la vente future.
- Établir sauvegardes, contrôles de réussite et preuve de restauration isolée ;
  protéger l’accès aux dumps, logs et secrets. Vérifier les médias externes.
- Aligner APP_HOST, hostname de recette puis domaine www au lancement ; prévoir
  les redirections/certificats et la non-indexation sans modifier les DNS ici.
- Conserver les exigences propriétaire Home/Corse/E5/G7 sans nouvelle demande
  d’acceptation des enveloppes. Raccordements livraison/CSRF et Stripe live,
  contenus, contrats, archives WordPress et recette commerciale restent ouverts.
  Les limites identifiées ne sont pas corrigées en ouvrant le checkout.

**Arrêt après 22D1. Aucun déploiement, ressource distante, achat/import Sendcloud,
transaction Stripe, email réel, ouverture de vente ou lancement 22D2/22E1/22E2.**
