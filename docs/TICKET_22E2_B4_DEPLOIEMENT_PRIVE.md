# Ticket 22E2-B4 — Premier déploiement privé Heroku

29 octobre 2026 — branche `preproduction`.

**Application privée opérationnelle, checkout fermé.**
Adresse : <https://svl-rails-5d3ac84e41ee.herokuapp.com/>.
Identifiants Basic fournis directement par le propriétaire dans Heroku ; aucune
valeur secrète dans ce rapport, les commandes affichées ou les fichiers Git.

Références projet lues : [B3](TICKET_22E2_B3_HEROKU.md),
[22D1](TICKET_22D1_HEROKU.md), [22D2](TICKET_22D2_EMAILS.md),
[22E2-A](TICKET_22E2_A_STRIPE_LIVE.md), [B2](TICKET_22E2_B2_ACCES_PRIVE.md).

## 1. Autorisation, cible et ressources

Le propriétaire a explicitement autorisé dans Codex la création, le budget et
le premier déploiement fermé, puis choisi le nom durable **`svl-rails`**.
Compte, infrastructure et SHA ont été présentés avant création. La lecture
initiale du nom retournait `not_found` ; sa disponibilité effective a été
confirmée par la création acceptée par Heroku. Aucune application préexistante
n’a été réutilisée ou modifiée.

| Élément | État réellement constaté |
| --- | --- |
| Compte confirmé par `heroku whoami` et propriétaire de l’app | `benjamin.masson@gmail.com` |
| Application / région / stack / buildpack | `svl-rails` / `eu` / `heroku-24` / `heroku/ruby` |
| Formation | Un seul `web.1` **Basic**, état `up` ; aucun dyno worker séparé |
| PostgreSQL dédié | `postgresql-slippery-30349`, **Essential-0**, PostgreSQL **16.14**, disponible |
| Propriétaire et unique attachement de la base | `svl-rails`, `svl-rails::DATABASE` |
| Coût nominal mensuel | Basic **7 USD** + Essential-0 **5 USD** = **12 USD** |
| Release déployée | **v10**, build, release et vérification de déploiement réussis |

Tarifs [Heroku](https://www.heroku.com/pricing/) vérifiés le 29/10/2026, hors
taxes et frais annexes ; release et dynos ponctuels de recette facturables au
prorata. La base est facturée même si le web est arrêté. Aucune autre ressource,
pipeline, intégration GitHub, service ou infrastructure ajouté.

## 2. Source et configuration avant premier démarrage

SHA exact déployé : **`1c49ab29dfbb6b822491cc1f03c0b1bb19321340`**.
Le remote nommé **`svl-heroku`**, créé avec `--app svl-rails`, a été vérifié :
`https://git.heroku.com/svl-rails.git`. L’envoi
`git push svl-heroku preproduction:main` a réussi ; `git ls-remote` confirme
ce même SHA sur `refs/heads/main`. Aucune fusion vers `boutique`.

Le build a installé Ruby **3.3.13**, Bundler **2.7.2**, Rails **8.1.3.1**,
Puma **8.0.2** et Solid Queue **1.2.4**, puis compilé les assets. Le Procfile
existant a exécuté `release: bin/rails db:migrate` avant le web Puma.
Aucun code applicatif ni version de dépendance modifié pour ce déploiement.

Configuration non secrète fixée **avant** l’envoi du code :

- `RAILS_ENV` et `RACK_ENV` en production ; `APP_HOST` égal au hostname Heroku.
- `RECIPE_ACCESS_ENABLED=true` ; `COMMERCIAL_CHECKOUT_ENABLED=false`.
- `WEB_CONCURRENCY=0`, `RAILS_MAX_THREADS=3`, `DB_POOL=4`,
  `SOLID_QUEUE_IN_PUMA=true`, logs au niveau info.
- `SMTP_DOMAIN` égal au hostname Heroku ; autres paramètres Gmail contrôlés
  par les défauts de 22D2. Aucun test SMTP ni email envoyé.

Le propriétaire a saisi `RECIPE_ACCESS_USERNAME`, `RECIPE_ACCESS_PASSWORD`,
`SECRET_KEY_BASE` et `SMTP_PASSWORD` directement dans
[Settings → Config Vars de svl-rails](https://dashboard.heroku.com/apps/svl-rails/settings).
Le prévol a contrôlé présence et format en mémoire, avec sorties booléennes
seulement. `DATABASE_URL` est gérée par l’addon et n’a pas été affichée.
`RAILS_MASTER_KEY`, `SECRET_KEY_BASE_DUMMY`, les activations sandbox et les clés
Stripe/Sendcloud sont absentes des config vars. Aucun credential local déchiffré
ou recopié. Le secret Rails explicite permet ce démarrage sans clé master.

Les options officielles `http-router-no-log-query` et `log-runtime-metrics`
sont activées sur cette seule app : query strings masquées et métriques mémoire
intégrées gratuites, sans addon de supervision.

## 3. Recette sur la cible déployée

Sondes exécutées depuis des dynos ponctuels Basic de **svl-rails**. Les requêtes
HTTPS utilisent le hostname public et vérifient le certificat TLS. Les lectures
SQL utilisent des transactions en lecture seule. Aucun secret d’authentification
n’est imprimé ou conservé dans les preuves locales.

| Vérification | Résultat |
| --- | --- |
| Schéma | **21 migrations appliquées**, ensemble identique aux fichiers du commit ; aucune migration en attente |
| PostgreSQL | Connexion TLS confirmée ; pool effectif **4** ; **6 à 8 connexions** observées avec la sonde, sous la limite de **20** |
| Puma | Mode single observé dans les logs ; web Basic actif |
| Solid Queue | Supervisor, Dispatcher et Worker démarrés ; heartbeats récents, **9 s** lors de la dernière sonde ; même pool primaire que les commandes |
| Mémoire web | 11 échantillons disponibles lors du contrôle ; maximum **343,25 Mo**, dernier RSS **317,57 Mo**, swap **0 Mo** ; aucun R14, R15 ou H10 dans la fenêtre de logs consultée |
| HTTP vers HTTPS | **301**, sans challenge Basic avant la redirection |
| Pages anonymes | `/`, `/boutique/`, `/up`, `/commande`, `/admin` : **401 Basic** |
| Assets | CSS compilée réelle : **401** anonyme, **200** avec Basic |
| Accès Basic valide | `/`, `/boutique/`, `/up` : **200** |
| Fermeture commerciale | `/commande` authentifié : **403** ; `CommercialCheckoutAccess.open?` faux |
| Cache | `private, no-store` sur toutes les réponses HTTP contrôlées |
| Webhook, autres chemins/verbes | GET `/webhooks/stripe` et GET avec slash final : **401** |
| POST exact public `/webhooks/stripe` | Sans Basic, signature invalide synthétique : **503**, sans challenge, faute de secret Stripe configuré ; aucun traitement financier |
| Vérification de signature du code déployé | Dans le seul processus de sonde, secret synthétique temporaire en mémoire : **400** pour signature invalide, sans Basic ; configuration du web inchangée |
| Données avant/après contrôles | **Zéro** utilisateur, produit, commande, tentative checkout/Stripe, incident, expédition Sendcloud, réservation promotionnelle et job Solid Queue |

La sonde finale valide ses **22 contrôles**, code de sortie **0**. Les premières
sondes ont nécessité deux ajustements de l’outil temporaire : remplacer la session
d’intégration qui chargeait le framework de tests, puis fournir explicitement
`HTTP_HOST` à Rack pour respecter Host Authorization. Aucun assouplissement de
sécurité ni changement applicatif. Les suites Rails locales n’ont pas été relancées.
Les scripts et résultats expurgés sont sous `/tmp/svl-ticket22e2b4/`, dont
`runtime-result.json` et `metrics-result.json` ; aucun dump de config ou secret.

## 4. Limites et étapes manuelles restantes

- **Webhook public non raccordé à Stripe :** le 503 observé est le refus prévu
  sans secret ; il ne prouve pas une vérification cryptographique par le web
  public. Le 400 est prouvé dans le code déployé avec un secret synthétique
  limité au dyno ponctuel. Qualifier ultérieurement la destination et son secret,
  puis la réception HTTPS réelle, sous autorisation distincte. Aucune clé live,
  destination Stripe ou session de paiement créée dans B4.
- Base et catalogue volontairement vides, sans seeds, import ou administrateur
  créé. Préparer ensuite les données et accès approuvés. La présence du worker
  et ses heartbeats sont vérifiés ; aucun job email n’a été exécuté pour tester
  sa consommation. Gmail et sa délivrabilité restent à qualifier séparément.
- Les mesures de mémoire/connexions concernent cette courte recette sans charge
  commerciale. Surveiller la marge lors des prochaines releases et des vrais jobs.
  Heroku signale une stack plus récente ; `heroku-24` approuvée est conservée.
- Mettre en place et éprouver les sauvegardes/restaurations selon 22D1 avant
  données commerciales ; aucune politique distante de sauvegarde modifiée ici.

Le propriétaire peut consulter la recette avec les identifiants conservés dans
ses paramètres sécurisés Heroku. Le WordPress, l’hébergement et les DNS Ionos
restent inchangés. Aucun appel fournisseur Stripe/Sendcloud/Gmail, email réel,
commande métier, paiement, achat d’étiquette ou ouverture publique du checkout.
`loc-vallis-demo` et les autres applications n’ont pas été modifiées.

Références officielles suivies :
[création](https://devcenter.heroku.com/articles/creating-apps),
[noms et hostnames](https://devcenter.heroku.com/articles/app-names-and-subdomains),
[Ruby/Bundler](https://devcenter.heroku.com/articles/ruby-support-reference),
[PostgreSQL](https://devcenter.heroku.com/articles/provisioning-heroku-postgres),
[config vars](https://devcenter.heroku.com/articles/config-vars),
[Heroku Git](https://devcenter.heroku.com/articles/git),
[release phase](https://devcenter.heroku.com/articles/release-phase),
[masquage des query strings](https://devcenter.heroku.com/articles/http-routing#query-string-redaction),
[métriques mémoire](https://devcenter.heroku.com/articles/log-runtime-metrics).

`git diff --check` et contrôle d’espacement du nouveau rapport effectués.
**Arrêt après la recette technique et ce rapport B4.**
