# Ticket 21F — Administration des produits

Catalogue actualisé selon le correctif commercial avant import : quatre références,
avec le pot PEHD alimentaire comme unique conditionnement de paillettes de 250 g.
Voir `docs/CORRECTIF_CATALOGUE_21F.md` et l'aperçu à quatre références associé.

## Audit et périmètre

Branche `boutique`, état initial propre. Product possédait déjà name, slug,
description, image_url, price_cents et active : ces champs sont réutilisés.
PricingRule reste inchangé. Order conserve ses totaux ; OrderItem conserve son
prix unitaire indépendant du produit. Les clés étrangères protégeaient déjà les
produits commandés contre une suppression SQL.

L'administration suit Admin::BaseController : authentification Devise puis
contrôle de current_user.admin? à chaque requête, sans Pundit. Les formulaires
Simple Form, ERB et Bootstrap reprennent la convention des articles. Les routes
administratives restent séparées des routes publiques. Aucun nouveau framework.

Checkout, panier, Stripe, webhooks, annulations, idempotence, mailers, règles de
remise et calcul de livraison ne sont pas modifiés. Aucun nouveau compte, aucune
page boutique publique, aucun téléversement ou ajout de Cloudinary.

## Fichiers

Créés :

- `app/controllers/admin/products_controller.rb` : liste, création, modification.
- `app/views/admin/products/{index,new,edit,_form}.html.erb` : interface.
- `db/migrate/20261015120000_add_commercial_details_to_products.rb`.
- `db/catalogue_21f.yml` : quatre références préparées, sans import automatique.
- `test/integration/admin_products_test.rb` : accès, création/modification, erreurs, historique.
- `test/system/admin_products_test.rb` : parcours navigateur.
- `docs/TICKET_21F.md` : audit, choix, catalogue, limites et vérifications.

Modifiés : Product, routes, tableau de bord administrateur, schéma et tests Product.

## Migration et validations

Migration additive appliquée localement. Huit champs, tous nullable pour préserver
les anciennes lignes : sku, short_description, net_weight_grams,
shipping_weight_grams, packaging_type, ingredients, storage_instructions, image_alt.
La description complète utilise le champ description existant. Le SKU reçoit un
index unique PostgreSQL ; les anciennes lignes conservent NULL, sans backfill.
Aucune commande, aucun montant, aucun produit existant n'est réécrit.

Les nouveaux produits sans SKU explicite reçoivent le slug en majuscules comme
SKU stable à la création. Un changement de slug ne change pas le SKU. Les anciens
produits sans SKU restent modifiables par le modèle ; le formulaire invite à leur
en attribuer un. Un SKU explicitement vidé lors d'une modification est refusé.
Les identifiants du fichier catalogue sont des propositions internes à rapprocher
avec les identifiants déjà utilisés avant saisie.

Prix : entier positif ou nul, TTC en centimes d'euro. Poids : entiers strictement
positifs si renseignés, poids d'expédition au moins égal au poids net. Les poids
inconnus restent vides. Slug unique, minuscules/chiffres/tirets ; SKU unique.
URL d'image optionnelle mais HTTPS, avec hôte et sans identifiants ; les URLs
Cloudinary sont acceptées. Active doit être un booléen. Validations côté serveur,
avec retour au formulaire et statut 422 en cas d'erreur.

## Utilisation et accès

Depuis `/admin`, lien « Produits » vers `/admin/products`. La liste inclut les
références actives et inactives avec prix TTC. Chaque référence propose Modifier
et Activer/Désactiver ; le formulaire expose tous les champs commerciaux.
Les nouveaux produits commencent inactifs dans le formulaire.

Toutes les actions héritent du contrôle administrateur existant. Visiteur :
redirection Devise ; client connecté : 403, y compris sur POST/PATCH directs.
Les paramètres autorisés sont exclusivement commerciaux ; aucun rôle, compte,
commande ou pricing_rule ne peut être modifié par ce contrôleur. La protection
CSRF Rails et les protections Devise sont conservées. Les contenus utilisent
l'échappement ERB / Simple Form, sans HTML arbitraire rendu.

Aucune route, aucun bouton de suppression. Product interdit aussi destroy quand
une ligne de commande le référence (association restrict_with_error placée avant
la destruction des règles de prix). La clé étrangère PostgreSQL demeure la
protection contre une suppression directe. Privilégier la désactivation.

## Catalogue préparé, restant à saisir

`db/catalogue_21f.yml` est une référence de saisie, pas un seed exécuté au démarrage.
Il n'a pas été chargé dans PostgreSQL : aucune modification silencieuse des prix,
aucun doublon ajouté aux références existantes. Rapprocher d'abord les références
par nom/conditionnement avec les produits présents, puis les modifier ou les créer
via l'administration. Les quatre références préparées sont inactives.

| Référence | Poids net | Prix TTC | price_cents |
| --- | ---: | ---: | ---: |
| Paillettes, sachet souple | 100 g | 17,50 € | 1750 |
| Comprimés | 100 g | 22,50 € | 2250 |
| Spirathlon®, sachet | 110 g | 25,00 € | 2500 |
| Paillettes, pot rigide PEHD alimentaire | 250 g | 39,50 € | 3950 |

Spirathlon® : 100 g de spiruline et 10 g d'acérola titré à 18 % de vitamine C,
soit 110 g et 9,09 % d'acérola en masse. Ne pas annoncer exactement 10 %.
La formulation statique de la homepage signalée dans 21E reste à corriger dans un
travail éditorial public ; ce ticket ne modifie pas cette page.

Le pot vide pèse 39 g ; produit + pot = 289 g, avant éventuel emballage
supplémentaire. Ce n'est pas un poids d'expédition final confirmé : il reste vide.
Coût d'achat du pot : 2 €, uniquement dans cette documentation interne, aucun
champ ou affichage client. Aucune dimension inventée.

Restent à renseigner/valider : descriptions, conservation, ingrédients non
confirmés, photos HTTPS et textes alternatifs, poids d'expédition, conditionnement
des comprimés et disponibilité. Le taux annoncé de 5,5 % est documenté, sans
calcul, colonne TVA ni ventilation HT/TVA. Les prix excluent la livraison.

## Le Duo de la Ferme

Offre éditoriale : deux unités du produit Pot 250 g, soit 500 g pour 7900 centimes
TTC. Aucun Product supplémentaire, aucun stock logique dupliqué, aucun prix pack.
Le futur ticket Boutique pourra soumettre le product_id du pot avec quantity: 2
en une action à l'ajout au panier existant ; le serveur devra continuer de valider
la référence active et d'utiliser son prix courant. Le total découle des deux
unités, sans remise spéciale. Vérifier le comportement d'ajout à une quantité
déjà présente dans le panier lors de cette implémentation.

Livraison envisagée : offerte en point relais à partir de 60 € TTC. Le Duo à
79 € atteindrait ce seuil. Politique à confirmer et implémenter dans le ticket
livraison ; aucune promesse publique ni calcul automatique ajouté ici.

## Historique et snapshot différé

Les prix unitaires OrderItem et les montants Order restent intacts après une
modification de produit. Les tests couvrent renommage, changement de prix,
désactivation et refus de suppression d'un produit commandé, sans toucher aux
règles de prix ni aux attributs de la commande.

Limite actuelle : les noms sont encore relus depuis Product dans les deux vues
de commande, les notifications du mailer et la création de session Stripe. Un
renommage se répercute donc encore sur ces libellés historiques. Ajouter un champ
sans adapter ses consommateurs ne résoudrait pas cette limite ; une adaptation
cohérente dépasserait les frontières Stripe/mailers imposées à ce ticket.

Solution minimale proposée pour un ticket dédié validé : colonnes nullable
product_name et product_sku sur OrderItem, capture uniquement à la création des
nouvelles lignes, lecture snapshot avec repli vers Product pour les anciennes
lignes dans tous les consommateurs. Si l'identification le nécessite, inclure
poids net/conditionnement dans ce snapshot. Aucun backfill, aucune réécriture des
anciennes lignes, aucun recalcul des montants payés. Adapter et tester ensemble
les vues, Stripe et courriels avant de considérer l'historisation des noms acquise.
Cette migration et cette intégration sont explicitement différées.

## Vérifications

- `bin/rails test` : 223 tests, 2404 assertions, aucun échec/erreur/skip.
- `bin/rails test:system` : 12 tests, 564 assertions, aucun échec/erreur/skip.
  Exécution finale avec `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39`
  pour utiliser Chrome local (log : `/tmp/svl-ticket21f-system.log`).
  L'essai initial sans version fixée a été interrompu pendant la résolution
  Selenium ; la suite complète a ensuite réussi avec la version locale fixée.
- RuboCop sur les sept fichiers Ruby écrits à la main créés/modifiés : aucune
  infraction. Le contrôle explicite additionnel de `db/schema.rb` relève 92
  infractions `Layout/SpaceInsideArrayLiteralBrackets` sur les déclarations
  d'index : le schéma reste au format standard généré par Rails, sans reformatage
  global de ce fichier. Ces signalements ne concernent pas le code applicatif.
- `git diff --check` : réussi.
- Les captures PNG régénérées par les suites existantes sont remises à leur
  contenu initial ; aucune capture historique n'est incluse dans les changements.
- Les tests de paiement, checkout, annulation, idempotence et mailers font partie
  de la suite Rails réussie ; aucun de leurs fichiers d'implémentation n'a changé.

## Suite recommandée

1. Rapprocher et compléter le catalogue via l'administration, puis activer les
   références effectivement disponibles.
2. Valider le ticket dédié au snapshot commercial décrit ci-dessus.
3. Réaliser le ticket Boutique (photos, prix TTC et ajout du Duo en une action).
4. Valider puis implémenter séparément livraison, TVA et règles d'arrondi.

Arrêt après 21F ; aucun de ces tickets suivants n'est implémenté ici.
