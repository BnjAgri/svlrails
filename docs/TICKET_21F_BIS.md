# Ticket 21F-bis — Historisation des produits et préparation du catalogue

Catalogue actualisé selon le correctif commercial avant import : quatre références,
avec le pot PEHD alimentaire comme unique conditionnement de paillettes de 250 g.
Voir `docs/CORRECTIF_CATALOGUE_21F.md` et l'aperçu à quatre références associé.

## État et audit

Travail sur `boutique`, après lecture de `docs/TICKET_21F.md` et inspection des
modèles, du checkout, des vues, des courriels et des tests. État initial propre.

OrderItem appartient à Order et Product. Son prix unitaire était déjà historisé,
mais les deux vues de commande et le modèle de notification commun relisaient
Product.name. CheckoutOrder verrouille les produits et crée les lignes dans la
transaction existante ; aucun changement de ce service n'a été nécessaire.

## Modifications effectives

- Migration `20261015140000_add_product_name_to_order_items.rb` : une colonne
  nullable `order_items.product_name`, sans défaut ni backfill. Migration appliquée
  localement ; schéma actualisé. Aucune ligne ancienne ni aucun montant réécrit.
- `app/models/order_item.rb` : capture du nom du produit par callback de validation
  à la création, présence exigée pour les nouvelles lignes, champ en lecture seule
  après création via Active Record. Un nom fourni par l'appelant est remplacé par
  celui du produit. Le prix unitaire historisé existant reste inchangé.
- `display_product_name` renvoie le snapshot, ou, s'il est absent, le nom actuel
  accompagné de « nom actuel du catalogue ; désignation historique non enregistrée ».
  Cette lecture ne renseigne jamais automatiquement les anciennes lignes.
- Vues `app/views/orders/show.html.erb`, `app/views/admin/orders/show.html.erb` et
  `app/views/order_mailer/notification.text.erb` : utilisation de ce même affichage.
  Toutes les notifications client habituelles et les notifications administrateur
  qui listent les produits utilisent ce modèle commun, y compris en envoi différé.
- `app/services/catalogue_import.rb` et `lib/tasks/catalogue.rake` : aperçu et
  application explicite d'un plan d'import, décrits ci-dessous.
- `db/catalogue_21f.yml` : uniquement clarification des commentaires de préparation
  et du poids du pot. Aucun changement de prix ou de données commerciales.
- Tests modifiés : OrderItem, checkout (intégration), commandes administrateur,
  OrderMailer. Tests créés : CatalogueImport et OrderProductHistory (système).

Un changement de nom, prix ou statut actif du produit ne change plus la désignation
sur les commandes avec snapshot ni dans leurs notifications. Les vues continuent
d'utiliser les prix de ligne et totaux de commande stockés, sans recalcul depuis
le catalogue. Les anciennes lignes restent lisibles, avec une incertitude explicite
sur le nom d'origine, et leur snapshot reste NULL même après lecture/mise à jour.
La protection en lecture seule vise les écritures applicatives normales ; elle ne
prétend pas empêcher un opérateur SQL de modifier directement la base.

## Périmètre conservé

Aucune modification du panier, des contrôleurs/services de checkout, de Stripe,
des webhooks, des livraisons ou des règles promotionnelles. Aucun recalcul fiscal.
Aucun nouveau compte administrateur ni nouvelle route d'administration/import.
L'import est une commande locale réservée à un opérateur ayant accès à Rails et
à la base, pas une interface publique.

Limite imposée par ce périmètre : `CreateStripeCheckoutSession` utilise encore
`item.product.name` pour le libellé transmis à Stripe. L'historisation décrite ici
couvre les vues de commande et les communications émises par l'application ; le
libellé de la page ou des communications Stripe peut encore suivre le nom courant.
Toute harmonisation de ce libellé doit faire l'objet d'une autorisation distincte
pour modifier Stripe. Les prix Stripe et les vérifications de paiement sont inchangés.

## Catalogue vérifié

| Référence | Poids net | Prix TTC en centimes | SKU | Slug |
| --- | ---: | ---: | --- | --- |
| Paillettes, sachet souple | 100 g | 1750 | SVL-PAIL-S100 | spiruline-paillettes-sachet-100g |
| Comprimés | 100 g | 2250 | SVL-COMP-100 | spiruline-comprimes-100g |
| Spirathlon®, sachet | 110 g | 2500 | SVL-SPIRATHLON-110 | spirathlon-sachet-110g |
| Paillettes, pot rigide PEHD alimentaire | 250 g | 3950 | SVL-PAIL-P250 | spiruline-paillettes-pot-250g |

Quatre SKU et quatre slugs distincts, quatre références inactives dans le fichier.
Tous les prix sont TTC, hors frais de livraison.

Pot : 250 g de contenu et 39 g de pot vide, soit 289 g avant emballage de colis.
Le poids d'expédition reste inconnu et absent du fichier ; 39 g et 289 g ne sont
pas utilisés comme poids du colis. Aucun poids de pot supplémentaire stocké.

Spirathlon® conserve la composition déjà confirmée : 100 g de spiruline et 10 g
d'acérola titré à 18 % de vitamine C, soit 110 g et 9,09 % d'acérola en masse.
Aucune photo, composition supplémentaire ou allégation nutritionnelle inventée.
Les champs inconnus ou absents du fichier ne sont pas effacés lors d'une mise à jour.

Le Duo reste deux unités du pot de 250 g : 2 × 3950 = 7900 centimes TTC, soit
500 g. Aucun produit supplémentaire ni mécanisme de remise ou de livraison ajouté.

## Import : préparation uniquement, pas d'application locale

L'aperçu `bin/rails catalogue:plan` a effectivement été exécuté sur la base de
développement. Il s'arrête avec `CatalogueImport::Conflict` sur `SVL-PAIL-S100`.
La base contient le produit suivant :

- ID 1, « Spiruline 100 g », slug `spiruline-100g`, SKU NULL, 1750 centimes, actif.

Le correctif commercial avant import demande explicitement de rapprocher le sachet
100 g de ce produit, en conservant l'ID 1 et ses commandes. Le fichier
`docs/catalogue/21f-mapping.json` prépare cette correspondance et trois créations.
Un nouvel aperçu à exactement quatre références est disponible dans
`docs/catalogue/21f-preview.json`. Aucun conflit d'identifiants n'a été détecté ;
l'ancien arrêt sans mapping reste le comportement voulu pour une correspondance
non explicitée. Cet aperçu est propre à la base locale, pas à une autre base.

**Aucun catalogue n'a été importé dans la base de développement ou de production.**
Les imports exécutés par les tests concernent seulement les bases de test isolées.
Les seeds et le démarrage de l'application ne déclenchent pas cet import.

### Procédure générale pour un opérateur (application non autorisée dans le correctif)

1. Préparer un fichier JSON de correspondance SKU → ID entier confirmé ou `"new"`.
   Toutes les références inconnues doivent être décidées explicitement dès lors
   qu'un produit existe déjà. Une base vide permet un aperçu de quatre créations.
2. Générer le plan en lecture seule :

   ```sh
   CATALOGUE_MAPPING=/tmp/catalogue-mapping.json bin/rails catalogue:plan > /tmp/catalogue-plan.json
   ```

3. Vérifier le succès de la commande et relire le JSON : environnement, base,
   product_id, champs `before` et `after`. Confirmer particulièrement les prix,
   changements de nom/slug/SKU et le passage à inactif prévu par le fichier.
4. Appliquer uniquement ce plan relu, avec une commande explicite :

   ```sh
   CATALOGUE_PLAN=/tmp/catalogue-plan.json bin/rails catalogue:apply
   ```

Le rapprochement local de l'ID 1 suit maintenant l'instruction explicite du
correctif. Aucune commande d'application n'a été exécutée sur les données locales
réelles ; ne pas appliquer l'aperçu dans le cadre de ce correctif.

### Garanties et conflits

- Lecture YAML sûre, fichier fixe du dépôt, quatre références, identifiants distincts
  et liste fermée de champs autorisés. Validations Product exécutées dès l'aperçu.
- Rapprochement automatique uniquement lorsque slug ET SKU correspondent au même
  produit. Sinon, décision explicite ; conflit si les deux identifiants désignent
  deux lignes, ou si deux références sont associées au même produit.
- Plan rattaché à l'environnement et au nom de base, comparé au catalogue courant.
  Un plan altéré sur les données cibles ou devenu incompatible est refusé.
- Application transactionnelle avec verrouillage des produits dans l'ordre des ID.
  Si un champ concerné a changé depuis l'aperçu, arrêt et rollback de l'ensemble.
  Les contraintes uniques de la base restent actives.
- Mise à jour limitée aux champs présents dans chaque référence du fichier.
  Aucun effacement des autres champs, aucune suppression, aucun accès en écriture
  à Order/OrderItem ou PricingRule.
- Réapplication du même plan : aucun doublon, aucune réécriture ni changement des
  timestamps si la cible est déjà atteinte. Une création déjà appliquée n'est
  reconnue que si les deux identifiants et toutes les données importées concordent.
  Une modification ultérieure incompatible impose un nouvel aperçu/relecture.

## Vérifications

Résultats du ticket 21F-bis avant le correctif commercial ; voir
`docs/CORRECTIF_CATALOGUE_21F.md` pour les vérifications du catalogue à quatre références.

- `bin/rails test` : **237 tests, 2515 assertions**, aucun échec, erreur ou skip.
  La suite couvre aussi les régressions checkout, paiement, annulation et idempotence.
- `bin/rails test:system` : **13 tests, 570 assertions**, aucun échec, erreur ou skip.
  Chrome local fixé par `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39` ; log
  `/tmp/svl-ticket21f-bis-system.log`.
- RuboCop sur les dix fichiers Ruby écrits à la main créés/modifiés : conforme.
  Le schéma conserve le format généré par Rails.
- `git diff --check` : réussi.
- Tests d'import : aperçu sans écriture, quatre créations, réapplication sans
  doublon ni modification des timestamps, mise à jour explicite avec préservation
  des commandes, refus de rapprochement ambigu et de conflit d'identifiants,
  refus de plan altéré/périmé et rollback transactionnel d'un import partiel.
- Tests d'historique : snapshot lors du vrai checkout, renommage/désactivation,
  immutabilité applicative, affichages client/admin, toutes les notifications
  habituelles, lecture signalée des anciennes lignes et préservation des montants.
- Captures historiques régénérées par les tests système remises à leur contenu
  initial ; elles ne font pas partie du ticket.

## Restant à valider

- Une autorisation distincte avant toute application du plan ; vérifier à nouveau
  les correspondances dans chaque environnement. Le rapprochement local ID 1 est
  explicite dans le correctif ; les trois autres références sont proposées en création.
- Les informations commerciales encore inconnues : photographies et textes
  alternatifs, descriptions, conservation, poids d'expédition et disponibilité.
- Une éventuelle harmonisation future des libellés Stripe, hors périmètre ici.

Arrêt après ce ticket ; aucune boutique publique créée et aucun import réel appliqué.
