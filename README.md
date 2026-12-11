# SVL Rails — Spiruline Ventoux Luberon

Application Rails de vente directe pour Spiruline Ventoux Luberon, issue de la migration du site WordPress/Divi/WooCommerce. Elle regroupe la vitrine, le blog, les points de vente, la boutique avec commande invitée et le back-office. Voir la [passation](docs/HANDOVER.md) pour la branche de travail et l’état de préparation à l’ouverture.

## Démarrer en local

- Ruby **3.3.14**, Bundler **2.7.2** et Rails **8.1.4.1** selon le [verrou de dépendances](Gemfile.lock).
- PostgreSQL démarré localement, avec un rôle autorisé à créer les bases si nécessaire. Par défaut, Rails utilise le socket local et le rôle du système. Les bases `svlrails_development` et `svlrails_test` sont distinctes. Les paramètres PostgreSQL usuels (`PGHOST`, `PGPORT`, `PGUSER`) permettent d’adapter la connexion locale. Les en-têtes `libpq` sont utiles si la gem `pg` doit être compilée. [Configuration des bases](config/database.yml)
- Les assets Bootstrap et Popper sont fournis dans le dépôt et servis via Propshaft et Importmap. [Feuilles de style](app/assets/stylesheets) · [Dépendances JavaScript](config/importmap.rb)

Depuis la racine, avec PostgreSQL local comme cible, préparer la base de développement puis démarrer Rails.

```sh
bundle install
bin/rails db:prepare
bin/dev --binding=127.0.0.1 --port=3000
```

Ouvrir <http://127.0.0.1:3000/>. `bin/dev` lance `bin/rails server`. `bin/setup` installe les dépendances, prépare la base, nettoie les logs et fichiers temporaires et démarre le serveur. Son option `--skip-server` s’arrête après la préparation. Les commandes de préparation peuvent écrire dans la base locale. [Script de développement](bin/dev) · [Script de préparation](bin/setup)

Une base neuve peut présenter une boutique vide. Le catalogue et les contenus WordPress disposent de procédures dédiées. Le checkout public est fermé en développement. Les emails de développement sont écrits dans `tmp/mails` quand les jobs sont traités. Pour traiter la file locale avec le réglage de développement par défaut, lancer `bin/jobs` dans un second terminal. [Catalogue et imports](docs/ARCHITECTURE.md) · [Garde du checkout](app/services/commercial_checkout_access.rb) · [Emails en développement](config/environments/development.rb) · [Configuration Puma](config/puma.rb)

## Lancer les tests

Sur la base de test locale dédiée, préparer les tables puis lancer le périmètre utile. Rails peut mettre à jour le schéma de test pendant sa préparation. Les tests système utilisent Selenium et Chrome headless, avec Chrome et ChromeDriver disponibles ou récupérés par Selenium Manager.

```sh
RAILS_ENV=test bin/rails db:test:prepare
bin/rails test
bin/rails test test/integration/products_test.rb test/services/catalogue_import_test.rb
bin/rails test:system
```

La suite `test` couvre les tests hors navigateur. La CI prépare PostgreSQL et lance `test` et `test:system` séparément. `bin/rails zeitwerk:check` et `bin/rubocop` complètent la vérification selon le ticket. [Commandes CI](.github/workflows/ci.yml) · [Configuration des tests système](test/application_system_test_case.rb)

Si un ancien CSS reste visible après une précompilation locale, vérifier le manifeste Propshaft. Sur le poste de développement, `bin/rails assets:clobber` retire les assets générés pour permettre à Rails de servir les sources à nouveau. [Retour de recette](docs/passation/SVL-rails_PASSATION.md)

## Documentation de référence

- [AGENTS.md](AGENTS.md) — consignes de travail et autorisations.
- [Architecture](docs/ARCHITECTURE.md) — parcours, fichiers de code et intégrations.
- [Décisions](docs/DECISIONS.md) — arbitrages et références d’origine.
- [Feuille de route](docs/ROADMAP.md) — chantiers d’ouverture puis évolutions.
- [Passation](docs/HANDOVER.md) — état du dépôt, dernier jalon et prochaine action.
