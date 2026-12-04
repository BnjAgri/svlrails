# Passation de SVL Rails — 4 décembre 2026

La branche de travail de SVL Rails est `preproduction`. Pour reprendre le projet, lire les [consignes](../AGENTS.md), puis l’action ci-dessous. Le [README](../README.md) couvre le lancement local. L’[architecture](ARCHITECTURE.md) et les [décisions](DECISIONS.md) donnent les points d’entrée et les arbitrages.

## Prochaine action

Valider visuellement le sélecteur Point Relais / Locker dans la [recette locale du checkout](REVIEW_CHECKOUT.md#ouvrir-la-recette-dans-un-navigateur), puis **finaliser les CGV et vérifier la rétractation**, en conservant la clause de non-retrait validée. Avant l’ouverture, recetter le paiement hébergé par Stripe en mode test et vérifier les positions, la disponibilité et la reprise du point choisi avec Sendcloud réel. Le parcours local remanié reste à déployer après validation. Dernier état Heroku confirmé dans ce dépôt, release `v54` et checkout commercial fermé. [Feuille de route](ROADMAP.md#2-régler-les-points-douverture-confirmés)

## Checkout sur une page

Le panier mène à `/commande`. La livraison, les totaux, les CGV et « Commander et payer » figurent sur cette page. Le domicile est vérifié automatiquement. Le Point Relais ou Locker reste choisi explicitement. Les changements de total exigent une nouvelle acceptation des CGV avant l’enregistrement de la commande. Le retour après interruption propose la reprise du paiement sur la même commande quand la session est encore ouverte.

La [revue du 4 décembre](REVIEW_CHECKOUT.md) conserve les mesures et captures de `20ff23e`. Le parcours sur une page livré par `cfc11a1` avait passé six trajets sous Chrome 143 et 136 tests ciblés avec 2 092 assertions.

Le sélecteur ajoute sur `/commande` une carte de proximité sans fond de rues. L’adresse de départ et les lieux se repèrent sur la carte, et les distances à vol d’oiseau figurent dans la liste. Carte et liste partagent le même choix signé et revérifié côté serveur. Le récapitulatif reprend aussitôt le nom, l’adresse, le port, le total TTC et l’action de paiement. La recette simulée utilise un Point Relais et un Locker fictifs, avec des adresses de test pour reproduire une recherche vide et un échec technique. [Mode d’emploi](REVIEW_CHECKOUT.md#ouvrir-la-recette-dans-un-navigateur)

Le choix sur la carte, le choix dans la liste et les retours du paiement simulé ont été vérifiés à 390 × 844 et 1440 × 1000 px. La suite ciblée a réussi avec 148 tests et 2 401 assertions.

## Panier

Le panier présente les articles et leurs vignettes dans des cartes, avec le récapitulatif à droite sur ordinateur et sous les articles sur mobile. Le sous-total des produits TTC est affiché avant le devis avec livraison. Le panier reste la destination après un ajout, et le bouton « Ajouter d’autres produits » renvoie vers la boutique depuis le bloc « Commander ». Le lien Panier affiche le total des unités, même quand le menu mobile est fermé, et la pastille disparaît à zéro. Les restaurations Turbo redemandent la page publique pour afficher le panier courant.

La recette locale a couvert le panier vide, le Duo à 79 €, le lot fidélité seul à 66 € et le panier mixte à 105,50 € avant livraison. Le barème habituel s’applique au panier mixte. Les contrôles navigateur portent aussi sur la navigation Turbo, le retour boutique, les modifications de quantité, la suppression et le vidage. Les 62 tests d’intégration et de services et les 9 scénarios navigateur ciblés ont réussi. [Capture mobile de la refonte](screenshots/panier/panier-390x844.png) · [Capture ordinateur de la refonte](screenshots/panier/panier-1440x1000.png)

La finition du panier dans `7dd4b42` centre « Modifier » et l’aligne avec le champ quantité. Les cartes omettent les détails de conditionnement sous le titre et conservent le tarif fidélité. En ouverture simulée, « Commander » reprend le bouton vert des fiches et précède le bouton secondaire « Ajouter d’autres produits ». Le rendu ouvert et fermé et la modification de quantité ont été vérifiés à 390 et 1440 px.

## Aperçu livraison local

- La recette Selenium avait échoué au contrôle de visibilité pendant le remplacement du document après un POST de l’aperçu. Le rejeu a reproduit cette erreur sur le scénario mobile. Rails renvoyait la page attendue. Le test attend désormais le nouveau document avant d’inspecter les résultats. Les règles de livraison et de tarification restent celles de l’application.
- En simulation navigateur, le Point Relais apparaît et sa sélection peut être confirmée puis invalidée après un changement d’adresse ou de mode. Une recherche vide peut être relancée. Le domicile peut être choisi au clavier, confirmé puis repris pour une nouvelle adresse. Le Locker est distingué dans les résultats, sa sélection apparaît dans le récapitulatif et un nouveau casier peut être choisi après modification de l’adresse.
- L’aperçu affiche le barème TTC de 3,90 € pour Point Relais ou Locker sous 60 € après remise, offert dès ce seuil, et de 8,90 € à domicile. Le calcul du montant se fait au checkout. La recette commerciale devra confirmer la disponibilité effective des trois services, l’identité et les coordonnées des points, la reprise du point choisi dans Sendcloud et les montants du panier réel, y compris les offres validées.
- Les quatre scénarios Selenium ont réussi deux fois sous Chrome 143, avec 35 assertions à chaque exécution. Les tests d’intégration de l’aperçu et les tests de livraison et d’offres du checkout ont réussi sur PostgreSQL local isolé, avec 24 tests et 228 assertions.

## Déploiement Heroku et recette de la vitrine du 4 décembre

- **Déploiement réussi sur `svl-rails`.** Un push normal vers Heroku Git a livré `6bf7f817e2659091c06e03df6c70097fc4093f2e`, fusion qui conserve les deux historiques et exactement l’arbre de `ce8ef699e164ea2888cb3633aab95f4f21d243ec`, publié sur GitHub `preproduction`. Heroku confirme le succès du build et de la phase de release. La release active est `v54`, créée à 17 h 57 min 21 s (Europe/Paris), avec ce SHA pour le slug et le dyno web démarré sur `v54`.
- **Précontrôle et données.** La release précédente était `v53` et la sauvegarde `a037` de la base cible a été vérifiée. Les huit champs correspondaient aux anciens textes attendus. Après déploiement, PostgreSQL confirme l’application de `20261203180000`, `20261203193000`, `20261203200000` et `20261203213000`, ainsi que les huit champs conformes au catalogue validé. Les quatre SKU restent actifs et disponibles, à 17,50 €, 39,50 €, 22,50 € et 25,00 € respectivement pour le sachet de paillettes, le pot de paillettes, les comprimés et Spirathlon®.
- **Vitrine vérifiée en lecture seule.** L’accueil remanié, la boutique, le lot fidélité à 66 € livré selon les conditions affichées et les quatre fiches sont visibles. La fiche Spirathlon® présente ses nouveaux textes, sa composition et ses conseils. Les CGV v5 téléchargées correspondent au texte versionné, les trois anciennes URL produits WordPress redirigent en 301, et l’hôte de recette sert `noindex, nofollow`. L’administration redirige les visiteurs anonymes vers la connexion. La garde d’ouverture est désactivée et `/commande` répond toujours en **403**. [Vitrine de recette](https://svl-rails-5d3ac84e41ee.herokuapp.com/)
- **Rattachement à `preproduction`.** La fusion `a7ad281` ajoute le SHA déployé à l’historique de la branche et préserve le commit `45d0aa0`. L’écart de contenu avec `v54` se limite à la documentation. La revue du panier et du checkout précède la recette commerciale. [Feuille de route](ROADMAP.md#2-régler-les-points-douverture-confirmés)

## Décisions après la revue Heroku

Le lien permanent vers les points de vente dans le pied de page est validé. Le commit `023309a` rétablit le lien direct de rétractation en HTML et en texte dans le mail de confirmation client, avec les CGV acceptées en pièce jointe. Le lien utilise l’hôte configuré pour Action Mailer ou, en l’absence d’hôte, le domaine canonique du site. L’avis vendeur et le déclenchement de la confirmation après paiement vérifié restent en place. La suite ciblée mailers, checkout et demandes clients a réussi sur PostgreSQL local isolé avec **47 tests et 958 assertions**, en transport simulé. [Mailer](../app/mailers/order_mailer.rb) · [Test mailer](../test/mailers/order_mailer_test.rb) · [Test checkout](../test/integration/commercial_checkout_connection_test.rb)

## Publication GitHub et revue des cinq commits Heroku

Le 4 décembre, le push normal de `66cd211c25aed4eb88fa54cdd3de5d86ff9ae293` vers `refs/heads/preproduction` sur GitHub a réussi. Le SHA a été relu sur le remote. Le dépôt GitHub avait zéro webhook actif sur les pushes et son workflow versionné est celui de CI. Les lectures du lien GitHub et du couplage pipeline de `svl-rails` ont renvoyé 404. Après publication, la release Heroku active restait `v53` et aucun build du candidat ne figurait parmi les dix derniers. Le slug actif et `refs/heads/main` sur Heroku Git portaient tous deux le SHA `75692f6fc423d113365f2d4b58201cb6ab0c64d8`. `/commande` a répondu en 403 au précontrôle.

| Commit Heroku | Objet | Preuve dans le candidat |
| --- | --- | --- |
| `306ba60` | Import WordPress et mise en avant de la revue de presse | Service et tâches d’import, snapshot, images, migration des métadonnées et fichiers du blog identiques entre `v53` et le candidat. La procédure d’import figure dans l’architecture. |
| `be5eed6` | Finition de l’accueil et de la FAQ | FAQ identique avec liens directs vers la boutique et réponse sur le pot 250 g. Ordre des SKU et sélection du Duo conservés dans le contrôleur. `9d15589` et ses suites refondent l’accueil et remplacent le lien conditionnel vers les points de vente par un lien dans le pied de page. |
| `707ef5c` | Livraison de la version privée consolidée | Arbre Git identique à `e568b94`, ancêtre du candidat. |
| `134cde0` | Livraison privée de la séquence de mails de commande | Arbre Git identique à `9785a0a`, ancêtre commun. La confirmation après paiement, l’avis vendeur et la pièce jointe CGV restent. `5d6192a` retire le lien direct de rétractation du mail HTML et texte. Les CGV jointes et la route publique sont conservées. |
| `75692f6` | Désindexation de l’hôte de revue | Initialiseur, middleware et test identiques à leur équivalent local `7ff8ba2`. |

La comparaison des arbres finaux entre `v53` et `66cd211` confirme l’identité du `Procfile`, des dépendances, de la configuration versionnée, des routes, de la garde du checkout et du code webhook. Le schéma diffère uniquement par sa version. `66cd211` ajoute exactement les quatre migrations éditoriales et actualise l’accueil, les offres, le catalogue et les fiches. Les décisions issues de cette comparaison sont consignées ci-dessus.

La divergence entre Heroku Git et GitHub a été résolue pour le déploiement par la fusion locale `6bf7f81`. Heroku Git a accepté l’avance directe de sa branche `main` vers ce commit. Les cinq commits propres à Heroku restent dans son historique.

## Précontrôle de publication du 4 décembre

- **GitHub.** La référence distante `origin/preproduction` était à `05aac08541e4bb8be7da2c9dcd0e24d5be2ccf4f`. La simulation du push du candidat a réussi. Le push a été suspendu avec le déploiement lors du précontrôle Heroku.
- **Heroku.** `svl-rails` servait toujours la release active `v53`, avec le slug `75692f6fc423d113365f2d4b58201cb6ab0c64d8`. Le même SHA était à la tête de `refs/heads/main` sur Heroku Git. La lecture du lien GitHub Heroku et celle du couplage pipeline ont renvoyé 404. Le canal observé était Heroku Git.
- **Motif d’arrêt.** La simulation du push Heroku a été rejetée (`fetch first`). La récupération de `refs/heads/main` dans un dépôt temporaire a confirmé que les deux historiques divergent depuis `9785a0aa97428fb4c534a550655aba9511a6730e`, avec cinq commits propres à Heroku et quinze au candidat. Le diff entre les arbres porte sur 44 fichiers. Le `Procfile`, les dépendances, les routes et les services de checkout, webhook et livraison vérifiés concordent. Les quatre migrations éditoriales sont présentes du seul côté du candidat.
- **Données et garde.** Sur `v53`, `/commande` répondait en 403 et la garde d’ouverture valait `false`. Les quatre SKU étaient actifs, disponibles et aux prix attendus. Les huit champs correspondaient aux anciens textes attendus, et exactement les quatre migrations éditoriales étaient en attente. `a037` restait la dernière sauvegarde réussie.

## Références et périmètre

- Le relevé du 4 décembre confirme que `svl-rails` exécute la release `v53`, créée le 2 décembre à 13 h 55 min 24 s (Europe/Paris), avec le slug `75692f6fc423d113365f2d4b58201cb6ab0c64d8`. Le commit était absent du dépôt de travail. La référence réelle a été récupérée depuis Heroku Git dans un dépôt temporaire, ce qui a permis la comparaison des arbres.
- Le candidat initial `66cd211` était le `HEAD` de `preproduction` au début de la préparation. Les premiers contrôles locaux et distants portent sur ce commit précis. Le correctif du mail et cette mise à jour documentaire font partie de la nouvelle version à soumettre.
- Le slug de `v53` et la réponse publique confirment les CGV v5. Les services de création et de règlement sont identiques à ceux de `66cd211` sur les fichiers comparés, avec les deux jobs d’email déclenchés après paiement vérifié. Le chargement de Sendcloud, les réglages Gmail et Puma concordent avec les fichiers comparés. La vitrine distante a des versions antérieures de l’accueil et des fiches, et les repères vérifiés du lot fidélité à 66 € sont absents.
- Le diff entre `9785a0a` et le candidat couvre notamment l’accueil, les vues et assets des produits, le lot fidélité et son port dans le panier et le devis, le pied de l’email, le noindex de recette et les quatre migrations. La comparaison directe avec `v53` figure dans la revue des cinq commits ci-dessus.

## Migrations éditoriales

| Version | SKU | Champs | Condition d’écriture |
| --- | --- | --- | --- |
| `20261203180000` | `SVL-PAIL-S100` | `description`, `ingredients` | Le SKU et les deux anciens textes doivent correspondre exactement. Le `down` exige les deux nouveaux textes. |
| `20261203193000` | `SVL-PAIL-P250` | `description`, `ingredients` | Même contrôle des deux textes, dans les deux sens. |
| `20261203200000` | `SVL-COMP-100` | `description`, `ingredients` | Le SKU suffit. Les deux valeurs sont remplacées, avec un `up` seul. |
| `20261203213000` | `SVL-SPIRATHLON-110` | `description`, `ingredients` | Le SKU suffit. Les deux valeurs sont remplacées, avec un `up` seul. |

Le [Procfile](../Procfile) lance `bin/rails db:migrate` en phase de release, avant le démarrage du nouveau code web sous Puma. Rails traite ces migrations dans l’ordre des versions et chacune a sa transaction PostgreSQL. Un SKU absent donne zéro ligne modifiée pour les quatre migrations. Une divergence d’un seul champ produit le même résultat pour les deux paillettes. Rails peut enregistrer la version même dans ces cas. Vérifier les lignes et leurs valeurs en plus de `schema_migrations`. [Migrations versionnées](../db/migrate) · [Phase de release Heroku](https://devcenter.heroku.com/articles/release-phase)

## Futur déploiement et critères d’arrêt

1. **Avant l’envoi** — Reconfirmer l’application `svl-rails`, la release et le slug actifs, la disponibilité du repli, le SHA candidat et `/commande` en 403. Vérifier la cible du remote et l’état de sa référence `refs/heads/main` si Heroku Git est utilisé. Comparer les versions de migration de la base à tout le répertoire versionné. Relire les quatre SKU, leur état et les deux champs actuels de chacun. Conserver ces huit valeurs éditoriales dans le relevé de repli, hors dépôt. Stopper pour arbitrage si la cible ou la référence diffère, si une autre migration s’annonce, si un SKU manque, si les gardes des paillettes échouent ou si l’écrasement d’un texte divergent demande validation.
2. **Sauvegarde** — La dernière connue est `a037`, planifiée et terminée avec succès le 4 décembre à 03 h 04 min 22 s (Europe/Paris). Relire la dernière sauvegarde réussie de la base cible avant l’intervention. Si elle est antérieure aux changements à préserver ou que sa fraîcheur est insuffisante pour l’intervention, établir un point plus récent sous autorisation et confirmer son succès avant l’envoi.
3. **Envoi et phase de release** — Après accord sur le SHA, vérifier qu’un push normal avance la référence Heroku Git. Un rejet de la mise à jour ou un changement de la référence impose un arrêt. Relever la nouvelle release, le SHA de son slug, le résultat de la phase de release et l’état du dyno web à partir des métadonnées filtrées. En cas d’échec de la phase, vérifier quelle release sert le trafic, les versions déjà enregistrées et les quatre lignes. Attendre le diagnostic avant toute nouvelle release ou relance. Les migrations précédentes peuvent déjà être enregistrées dans PostgreSQL. [Déploiement Git Heroku](https://devcenter.heroku.com/articles/git#deploy-your-code)
4. **Données et vitrine** — Confirmer les quatre versions appliquées et les textes des quatre SKU, avec les références actives et disponibles et les prix de 17,50 €, 39,50 €, 22,50 € et 25,00 €. Vérifier l’accueil, la boutique, le lot fidélité à 66 € et les quatre fiches, dont la composition et les conseils de Spirathlon®. Contrôler que `/commande` reste en 403, que l’admin anonyme redirige vers l’identification, que les CGV v5 et le noindex sont présents et que les trois redirections WordPress testées restent valides. Une différence de prix, de texte, de garde ou d’état de release suspend la suite et déclenche l’examen du repli. La recette commerciale vient après ces contrôles.

## Repli du code et des données

- Si le nouveau code est actif et que le repli est décidé, revenir au slug de `v53` si elle est toujours la référence validée et disponible. Heroku crée alors une nouvelle release à partir du slug et des variables de la release choisie. Reconfirmer la cible PostgreSQL, le dyno, la fermeture du checkout et la vitrine. Si `v53` sert encore le trafic après l’échec d’une release, diagnostiquer d’abord les données et le statut avant d’envisager un rollback de release. [Repli de release Heroku](https://devcenter.heroku.com/articles/releases#rollback)
- Les modifications PostgreSQL et les entrées de `schema_migrations` survivent au repli du slug. Un ancien écran peut donc afficher une description ou des ingrédients modifiés. Si une correction est nécessaire, utiliser les valeurs relevées avant l’intervention. Sous autorisation, relire chaque SKU et rétablir les deux champs en transaction uniquement si les valeurs en place correspondent encore à celles écrites par l’intervention. Vérifier qu’une seule ligne est touchée par SKU avant validation. Stopper si une édition concurrente a changé les valeurs. Prix, visibilité et données de commande restent hors de cette correction.
- Garder la trace des versions appliquées. Une retouche manuelle des champs ne les remet pas en attente et un redéploiement du même SHA ne les rejouera pas. Préparer explicitement la remise en place des nouveaux textes lors d’une reprise, via une correction ciblée relue ou une migration corrective. Décider séparément d’une restauration globale en tenant compte des données créées depuis la sauvegarde. [Sauvegardes Heroku du projet](TICKET_22E2_B7_SAUVEGARDES.md)

## Dépôt et dernier jalon

- La documentation de référence a été enregistrée dans `66cd211`, après la finalisation éditoriale de `c74f1b3`.
- **Spirathlon® 110 g est finalisée et commitée localement** dans `c74f1b3`, le 3 décembre, juste après `bd33714` qui servait de base à la revue. Le diff contient la mise en page compacte, le titre au poids insécable, les conseils propres au mélange, le catalogue, les tests et la migration `20261203213000`, qui cible la description et les ingrédients du SKU Spirathlon®. Cette migration figure au schéma versionné et était absente de la base Heroku lors du relevé. [Fiche](../app/views/products/show.html.erb) · [Migration](../db/migrate/20261203213000_update_spirathlon_copy.rb) · [Test produit](../test/integration/products_test.rb)
- Le compte rendu de finalisation repris dans le ticket documentaire indique une recette locale réussie sur mobile et ordinateur pour la quatrième fiche, avec **10 tests ciblés et 232 assertions**.
- Les jalons précédents sont la refonte de l’accueil fusionnée en `1e9b0c1`, la mise en place du lot fidélité en `5042c15`, puis les fiches du sachet de paillettes (`c2dd657`, `9a44f93`), du pot de paillettes (`1cb77d5`) et des comprimés (`8834b56`). La note du 3 décembre rapporte leur validation locale, quatre SKU actifs en développement et l’application des trois premières migrations éditoriales. [Passation d’origine](passation/SVL-rails_PASSATION.md)

## Écarts et vérifications à reprendre

| Sujet | État du dépôt et suite |
| --- | --- |
| Spirathlon® | La fiche finalisée retient 100 g de spiruline et 10 g d’acérola pour le sachet de 110 g. La migration, le texte affiché et les conseils ont été vérifiés sur `v54`. |
| Catalogue en base | Les quatre SKU Heroku sont actifs et disponibles sur `v54`. Les quatre migrations et les textes résultants ont été vérifiés. |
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

Le 4 décembre, `bundle check`, `bin/rails zeitwerk:check` et la précompilation de production dans une copie du candidat ont réussi. Les CSS, les modules JavaScript et les deux visuels des lots figurent dans le manifeste Propshaft. Le cluster PostgreSQL système était arrêté. Le candidat a été testé sur une base PostgreSQL 16 dédiée, confirmée par Active Record sur socket Unix privé. Le catalogue, les fiches, les offres, le checkout, le webhook, les emails, Sendcloud simulé et la continuité SEO ont totalisé **173 tests, 9 953 assertions, aucun échec**.

La suite navigateur complète a donné 42 tests, 1 008 assertions, 4 échecs et 4 erreurs. Trois écarts sur Consommation et la FAQ se reproduisent sur la référence locale `9785a0a`. Le test système CGV attend une ancienne formulation du délai, alors que le texte v5 a été conservé. Le rejeu navigateur ciblé a donné 28 tests et 814 assertions, avec deux écarts d’attentes liés à la refonte du pied de page, sur le libellé de connexion et la présence d’une image. Les cinq tests de contrôle d’accès administrateur ont réussi. La page Ferme a passé son rejeu isolé.

Lors de la préparation du déploiement, deux scénarios de l’aperçu avaient rencontré une erreur Selenium sous Chrome 143. Le [rejeu local ciblé](#aperçu-livraison-local) a permis de corriger la synchronisation du test et de vérifier les trois modes simulés.

Le [brouillon de consignes](passation/AGENTS.md), la [note d’origine](passation/SVL-rails_PASSATION.md) et les tickets historiques restent consultables. L’export de l’ancienne conversation est attendu comme source complémentaire pour retrouver les décisions dont l’origine ou la justification manque, ainsi que les preuves de recette disponibles. La reprise ci-dessus s’appuie sur le dépôt et les éléments déjà transmis.
