# Passation de SVL Rails — 4 décembre 2026

Pour reprendre le projet, lire les [consignes](../AGENTS.md), puis l’action ci-dessous. Le [README](../README.md) couvre le lancement local. L’[architecture](ARCHITECTURE.md) et les [décisions](DECISIONS.md) donnent les points d’entrée et les arbitrages.

## Prochaine action

Après accord du propriétaire, comparer en lecture seule l’application Heroku `svl-rails` à la branche locale `preproduction`. Relever la release active et le SHA applicatif déployé, puis identifier les écarts qui conditionnent l’ouverture de la boutique. [Périmètre et résultat attendu](ROADMAP.md#1-comparer-le-dépôt-à-heroku-en-lecture-seule)

## Dépôt et dernier jalon

- Branche `preproduction`. Point de départ documentaire `c74f1b3d2b1dcbfa62751aad2a71bf461953e13b`, avec un arbre de travail propre et 38 commits d’avance sur la référence Git **locale** `origin/preproduction` (`05aac08`).
- **Spirathlon® 110 g est finalisée et commitée localement** dans `c74f1b3`, le 3 décembre, juste après `bd33714` qui servait de base à la revue. Le diff contient la mise en page compacte, le titre au poids insécable, les conseils propres au mélange, le catalogue, les tests et la migration `20261203213000`, qui cible la description et les ingrédients du SKU Spirathlon®. Le schéma versionné porte cette migration. Son application effective reste à constater sur chaque base concernée. [Fiche](../app/views/products/show.html.erb) · [Migration](../db/migrate/20261203213000_update_spirathlon_copy.rb) · [Test produit](../test/integration/products_test.rb)
- **Dernier jalon rapporté** — recette locale de la quatrième fiche réussie sur mobile et ordinateur, **10 tests ciblés et 232 assertions**, selon le compte rendu de finalisation résumé dans le ticket documentaire. Ces vérifications ont été reprises comme résultat rapporté. La présente session a vérifié le commit, le diff et les fichiers de test.
- Les jalons précédents sont la refonte de l’accueil fusionnée en `1e9b0c1`, la mise en place du lot fidélité en `5042c15`, puis les fiches du sachet de paillettes (`c2dd657`, `9a44f93`), du pot de paillettes (`1cb77d5`) et des comprimés (`8834b56`). La note du 3 décembre rapporte leur validation locale, quatre SKU actifs en développement et l’application des trois premières migrations éditoriales. [Passation d’origine](passation/SVL-rails_PASSATION.md)

## Écarts et vérifications à reprendre

| Sujet | État du dépôt et suite |
| --- | --- |
| Spirathlon® | La note du 3 décembre laisse la fiche et sa composition à arbitrer. Le commit suivant retient 100 g de spiruline et 10 g d’acérola pour le sachet de 110 g, avec conseils et mise en page finalisés. Confirmer l’application de la migration et l’affichage sur la cible lors de la comparaison Heroku. |
| Catalogue en base | Le YAML d’import prépare les produits inactifs. La visibilité locale rapportée et la visibilité distante dépendent de leurs enregistrements en base. Vérifier les quatre SKU, leur disponibilité et leurs textes sur la cible. |
| CGV et emails | Le dépôt sélectionne les CGV version `b10-e2-2026-11-18-v5` (`c0480d1`). Les commits `7af05fc` et `9785a0a` ont livré localement le suivi après retour Stripe et la séquence après paiement vérifié avec CGV jointes au mail client. Comparer la version effectivement servie et la séquence déployée. Confirmer avec le propriétaire les coordonnées et mentions requises, la médiation, le traitement fiscal et la cohérence du port du lot fidélité avec le texte des CGV. |
| Expédition | L’import Orders v3, la correction du poids et la consultation du suivi sont implémentés. La reprise du Point Relais dans l’interface de préparation d’étiquette reste à confirmer dans la recette de bout en bout. Vérifier la configuration et la disponibilité du domicile, du Point Relais et du Locker sur la cible. |
| Points de vente et domaine | La note rapporte huit repères sur la carte et situe encore le domaine commercial chez WordPress/Ionos dans son contexte connu. Le code rend la carte selon les revendeurs visibles et le jeton public disponible. Vérifier le DNS, le site réellement servi, le sitemap et les redirections depuis la cible. |

[CGV courantes](../config/sales_terms/b10-e2-2026-11-18-v5.txt) · [Règles et décisions](DECISIONS.md) · [Chantiers d’ouverture](ROADMAP.md)

## Constats distants historiques

- **Heroku, état rapporté dans la note du 3 décembre, contrôle cité en release v53** — vitrine accessible pour revue, Basic désactivé, `/commande` en 403, administration protégée, noindex sur l’hôte de revue et liens canoniques vers le domaine commercial. La date exacte du contrôle v53 et son SHA ne figurent pas dans la note. Le relevé antérieur du 4 novembre, en v31, indiquait un catalogue inactif, des paramètres Sendcloud manquants et des sauvegardes quotidiennes constatées. Ces deux relevés servent à cibler la nouvelle lecture. [Note du 3 décembre](passation/SVL-rails_PASSATION.md) · [Relevé Heroku B10 du 4 novembre](TICKET_22E2_B10_PREPARATION_OUVERTURE.md)
- **Stripe, 3 et 4 novembre** — réception et signature de la destination test vérifiées le 3 novembre sur un événement sans commande correspondante. Le 4 novembre, le rapport B9 consigne le raccordement live avec un seul secret webhook et la désactivation de la destination test, checkout fermé. La preuve d’une commande live payée de bout en bout reste à obtenir. [Recette test du 3 novembre](TICKET_22E2_B8_STRIPE_WEBHOOK.md) · [Raccordement live du 4 novembre](TICKET_22E2_B9_STRIPE_LIVE_PREVOL.md#20-lot-3--désactivation-b8-et-raccordement-live-achevés)
- **Gmail et Solid Queue, 29 octobre** — deux mails techniques confirmés reçus selon B6, dont un traité par le worker dans Puma. La séquence client et vendeur issue du code de décembre reste à vérifier dans la recette. [Recette Gmail B6](TICKET_22E2_B6_RECETTE_GMAIL.md)
- **Sendcloud, 23 et 28 octobre** — la recette du 23 octobre a importé via le bouton admin une commande fictive payée localement. Le détail API a confirmé le Point Relais et le suivi est resté « Importée », sans colis rattaché. Le 28 octobre, la consultation des options Mondial Relay a qualifié le domicile pour les cas testés sur le continent et en Corse. Ces preuves portent sur les appels décrits dans les rapports. [Import du 23 octobre](TICKET_21P_E4_BIS.md) · [Options du 28 octobre](TICKET_22E1_BIS_RECETTE_MONDIAL_RELAY.md)

## Vérifications de cette session et sources à compléter

Versions Ruby, Bundler et Rails, état des dépendances, aide des commandes de démarrage et de test et chargement des routes contrôlés localement. `bin/rails zeitwerk:check` a réussi. Les commandes de préparation et de test ont été recoupées avec les scripts et la CI. PostgreSQL n’a pas répondu sur le socket local par défaut. Les migrations, les tests Rails, la recette navigateur et les contrôles distants n’ont pas été exécutés dans ce ticket documentaire.

Le [brouillon de consignes](passation/AGENTS.md), la [note d’origine](passation/SVL-rails_PASSATION.md) et les tickets historiques restent consultables. L’export de l’ancienne conversation est attendu comme source complémentaire pour retrouver les décisions dont l’origine ou la justification manque, ainsi que les preuves de recette disponibles. La reprise ci-dessus s’appuie sur le dépôt et les éléments déjà transmis.
