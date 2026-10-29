# Ticket 22E2-B3 — Inventaire et préparation Heroku

29 octobre 2026 — branche `preproduction`, commit examiné `1c49ab29dfbb`.
Audit documentaire et lectures Heroku uniquement ; dépôt propre au départ.
Documents lus : [22D1](TICKET_22D1_HEROKU.md),
[22E2-A](TICKET_22E2_A_STRIPE_LIVE.md),
[B1](TICKET_22E2_B1_PREVOL.md), [B2](TICKET_22E2_B2_ACCES_PRIVE.md).

**Compte accessible, aucune cible SVL confirmée.** Recommandation : application
SVL dédiée dans ce compte existant, sous autorisation ultérieure. Aucune ressource
créée, aucun déploiement effectué ; coût engagé par ce ticket : zéro.

## 1. Compte et inventaire utile

CLI installée : **Heroku 10.16.0**, Node **20.19.6**, WSL x64. Aucun changement
de CLI ou d’identifiants effectué. Résultats des lectures :

| Lecture | Résultat |
| --- | --- |
| Présence de `HEROKU_API_KEY` | Absente ; aucune valeur de token consultée |
| `heroku whoami` | `benjamin.masson@gmail.com` |
| `heroku apps` | Une seule entrée : `loc-vallis-demo` |
| `heroku apps --all` | Même entrée, y compris les équipes accessibles |

Le premier `whoami` dans le sandbox a échoué avec `EAI_AGAIN` et un refus
d’écriture du journal CLI ; la relance autorisée hors sandbox réussit.
**Aucun HTTP 401 observé dans B3** : le blocage d’accès de B1 n’est plus constaté.
Selon la [documentation d’authentification](https://devcenter.heroku.com/articles/authentication),
`HEROKU_API_KEY` prime sur les identifiants enregistrés ; elle n’intervient pas ici.
Aucun token affiché, exporté, renouvelé ou lu dans un fichier d’authentification.

`loc-vallis-demo` est exclue de la préparation SVL : aucune lecture de ses
config vars, base, logs ou releases, aucune modification. Aucune application
Silicon Vallis ou autre cible SVL n’apparaît dans les deux listes obtenues.
Cela décrit les accès de ce compte à cet instant ; les autres applications
annoncées par le propriétaire restent à localiser, sans conclure à leur absence.
GitHub **`BnjAgri`** est une identité distincte, constatée dans le remote
`git@github.com:BnjAgri/svlrails.git` ; aucun remote Heroku local.

## 2. Cible et infrastructure proposées

Aucun nom ou hostname SVL n’est inventé. Faire approuver une application dédiée
dans le compte ci-dessus, **Cedar / Common Runtime, stack `heroku-24`, région
EU proposée**, buildpack classique officiel **`heroku/ruby`**. Heroku-24 est
la stack Cedar par défaut et reste supportée jusqu’en avril 2029.
[Stack officielle](https://devcenter.heroku.com/articles/heroku-24-stack).

| Ressource proposée | Coût nominal mensuel USD |
| --- | ---: |
| Un seul dyno web Basic, 512 Mo ; Puma et Solid Queue ensemble | 7 |
| Une base PostgreSQL Essential-0 exclusivement attachée à SVL, 1 Go / 20 connexions | 5 |
| Total | **12** |

[Tarifs officiels vérifiés le 29/10/2026](https://www.heroku.com/pricing/),
hors taxes, change, éventuels dynos one-off/release et frais annexes.
La [facturation](https://devcenter.heroku.com/articles/usage-and-billing)
est proratisée ; la base reste facturée lorsque le web est arrêté.
Pas de worker séparé, Redis, pipeline ou service supplémentaire prévu.
Le hostname HTTPS exact sera celui fourni par Heroku, avec son
[certificat `herokuapp.com`](https://devcenter.heroku.com/articles/ssl).

Si le propriétaire identifie ultérieurement une app existante exclusivement
SVL, relever d’abord nom/ID, propriétaire, région, stack/buildpack, source/SHA,
formation, domaines et attachements non sensibles. Une réutilisation exige
ensuite son accord explicite et la preuve de séparation des données.

## 3. Méthode retenue et compatibilité

**Heroku Git manuel** : dépôt Rails à la racine, Git et CLI déjà disponibles,
authentification Heroku fonctionnelle ; aucune connexion GitHub–Heroku qualifiée.
Après accord seulement, associer un remote distinct à l’app nommément confirmée
avec `heroku git:remote --app NOM_CONFIRME --remote svl-heroku`, contrôler son URL,
puis envoyer `preproduction:main` à ce remote. Ce refspec déploie la branche
locale sans la fusionner dans `boutique`.
[Procédure Git officielle](https://devcenter.heroku.com/articles/git).

Le [déploiement GitHub manuel](https://devcenter.heroku.com/articles/github-integration)
de `BnjAgri/svlrails`, branche `preproduction`, reste possible si le propriétaire
confirme la connexion et l’accès au dépôt ; aucun auto-deploy à activer.
Cette intégration n’a été ni consultée sur Loc Vallis ni configurée.

| Contrôle statique du dépôt | Constat / limite |
| --- | --- |
| Ruby et Bundler | Ruby **3.3.13p207** cohérent entre Gemfile, lockfile et `.ruby-version` ; Bundler **2.7.2** verrouillé ; plateformes Linux x86_64 présentes. Heroku répertorie Ruby 3.3.13 sur heroku-24 ; série en maintenance de sécurité |
| Gems réelles | Rails **8.1.3.1**, Puma **8.0.2**, Solid Queue **1.2.4**, pg **1.6.3**, Rack **3.2.7**. Aucun changement de version nécessaire identifié par cet audit |
| Procfile | `web: bundle exec puma -C config/puma.rb` ; `release: bin/rails db:migrate`, conforme à la phase de release standard |
| PostgreSQL | Production exige `DATABASE_URL` PostgreSQL ; 21 migrations, dont les onze tables Solid Queue dans la base primaire. Pas de base queue séparée, seeds ou reset requis |
| Web et jobs | Puma écoute `PORT` ; plugin Solid Queue actif par défaut en production. Prévoir `WEB_CONCURRENCY=0`, trois threads web, deux threads jobs et pool 4 ; budget théorique 16 connexions, marge à vérifier lors des releases |
| Runtime obligatoire | Hôte, secret Rails et Gmail vérifiés au démarrage. Gmail bénéficie des valeurs par défaut de 22D2 ; son mot de passe reste obligatoire. Dotenv est limité à development/test |
| HTTPS et accès privé | `assume_ssl` et `force_ssl` actifs ; `APP_HOST` contrôle Host et URLs mailers. B2 protège pages, assets et `/up`, cache privé ; seule exception : POST exact `/webhooks/stripe`, soumis à signature |
| Checkout fermé | Le code exige la valeur littérale `true` pour ouvrir le commerce. Conserver le switch absent ou faux, indépendamment de Basic ; aucune configuration live nécessaire au simple affichage fermé |
| Données isolées | Aucun attachement distant SVL vérifié, faute de cible. Exiger une base neuve dédiée et vide, sans restauration d’un autre projet, de development ou d’une recette, sans jobs hérités |

Références : [support Ruby/Bundler](https://devcenter.heroku.com/articles/ruby-support-reference),
[release et migrations](https://devcenter.heroku.com/articles/release-phase).
Les validations locales de 22D1/B2 restent des preuves historiques : aucun build,
boot, certificat, pool, mémoire ou version PostgreSQL distante certifié par B3.
Un échec de release empêche le nouveau code de démarrer ; il n’annule pas les
migrations déjà validées. Surveiller la RAM partagée entre Puma et les jobs.

## 4. Configuration à préparer — noms uniquement

| Usage | Noms |
| --- | --- |
| Runtime / plateforme | `RAILS_ENV`, `RACK_ENV`, `PORT`, `DATABASE_URL` |
| Secret Rails ; clé de déchiffrement si credentials utilisés | `SECRET_KEY_BASE`, `RAILS_MASTER_KEY` |
| Hôte et protection privée obligatoire pour cette recette | `APP_HOST`, `RECIPE_ACCESS_ENABLED`, `RECIPE_ACCESS_USERNAME`, `RECIPE_ACCESS_PASSWORD` |
| Fermeture commerciale | `COMMERCIAL_CHECKOUT_ENABLED` |
| Dimensionnement explicite | `WEB_CONCURRENCY`, `RAILS_MAX_THREADS`, `DB_POOL`, `SOLID_QUEUE_IN_PUMA` |
| Gmail : secret et paramètres existants, certains ayant des défauts contrôlés | `SMTP_PASSWORD`, `SMTP_DOMAIN`, `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_AUTHENTICATION`, `SMTP_USERNAME`, `MAILER_FROM`, `ADMIN_EMAIL` |

Les noms Stripe, Sendcloud et `COMMERCIAL_CHECKOUT_DATABASE` décrits dans A/B1
relèvent de la recette commerciale suivante ; ils ne sont pas requis pour ce
premier affichage fermé. Aucune valeur fournisseur ou PostgreSQL lue dans B3.
Ne pas recopier le `.env` ni tous les credentials du poste. Garder
`SECRET_KEY_BASE_DUMMY` hors des config vars runtime, et les activations
`SVL_STRIPE_SANDBOX` / `SVL_STRIPE_SANDBOX_ACCOUNT` absentes.

## 5. Ordre minimal futur et autorisations

**Procédure préparée, aucune des opérations suivantes exécutée :**

1. Obtenir l’accord du propriétaire sur compte, nom/ID de cible, création
   éventuelle app/base, région, plans, coût/durée et SHA de `preproduction`.
   Un accord de lecture n’autorise aucune création ou modification.
2. Après cet accord, préparer uniquement cette cible : stack/buildpack,
   Essential-0 neuve dédiée, identité et absence de données vérifiées sans URL
   de connexion affichée. Ne partager aucun attachement d’une autre app.
3. Avant le premier build, fournir la configuration complète hors Git via les
   réglages sécurisés de la cible : accès privé activé et identifiants robustes,
   commerce fermé, hôte Heroku exact, secrets Rails/Gmail et dimensionnement.
   La protection doit être prête même si Heroku démarre automatiquement le web
   après la première release. Autoriser sur cette seule cible la
   [suppression des query strings des logs routeur](https://devcenter.heroku.com/articles/http-routing#query-string-redaction).
4. Après autorisation explicite du déploiement fermé du SHA relu, utiliser
   Heroku Git ; laisser le buildpack construire et la release appliquer les
   migrations. Vérifier le succès, puis la formation d’un seul web Basic,
   sans worker distinct. Aucun `db:seed`, `db:reset` ou import historique.
5. Sur cette app explicitement nommée, vérifier migrations à jour, base dédiée,
   queue initialement vide, Puma/Solid Queue, connexions et RAM. Contrôler HTTPS,
   redirection avant Basic, refus anonyme pages/assets et `/up`, accès authentifié
   positif et checkout toujours refusé. L’exception webhook ne doit pas contourner
   la signature. Aucun achat, email ou appel fournisseur réel pour ces contrôles.
6. Appliquer la préparation sauvegarde/restauration de 22D1 avant toute donnée
   commerciale. Catalogue et accès administrateur éventuels, emails réels,
   configuration Stripe/webhook et premier achat demandent leurs accords séparés.

Toute future commande Heroku portant sur une app devra préciser `--app` avec
le nom confirmé ; tout envoi Git devra viser le remote dont l’URL a été vérifiée.
Le WordPress/PHP et le domaine commercial restent en production chez Ionos,
sans modification DNS ni bascule. Aucune fusion vers `boutique`.

**Livrable unique : ce rapport.** Aucun code ou secret modifié, aucune application
Heroku existante modifiée, aucun achat, déploiement ou transaction fournisseur.
Suites Rails non relancées, car aucun code modifié ; `git diff --check` exécuté.
**Arrêt après B3.**
