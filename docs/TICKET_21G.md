# Ticket 21G — Boutique publique, fiches et indisponibilité temporaire

## Audit et périmètre

Branche `boutique`, état initial propre. Lecture des rapports 21C, 21D, 21E, 21F,
21F-bis, du correctif et du compte rendu d'import ; audit technique et README
consultés pour les conventions antérieures 21A/21B. Inspection des modèles,
routes, administration Devise, panier en session, checkout idempotent, layouts,
composants Bootstrap/ERB, CSS, métadonnées et tests existants.

La base development contient les quatre produits importés, tous inactifs.
Aucun produit n'est activé par ce ticket, aucune donnée commerciale n'est inventée
et aucun import n'est relancé. Aucun déploiement ni ouverture du checkout en
production. Pas de bibliothèque, Cloudinary ou gestion de stock ajoutée.

Le complément demande de distinguer visibilité et disponibilité. L'utilisateur a
explicitement autorisé le contrôle minimal de disponibilité dans CheckoutOrder
pour bloquer un produit devenu indisponible entre ajout et validation. Les calculs
de prix, l'idempotence 21D et Stripe doivent rester inchangés.

## Fichiers créés et modifiés

Créés :

- `app/controllers/products_controller.rb` : boutique et fiche publique par slug.
- `app/helpers/products_helper.rb` : format monétaire TTC en français,
  description SEO et URL canonical.
- `app/views/products/{index,show}.html.erb` et les partials
  `_card`, `_image`, `_purchase`, `_availability`, `_duo`.
- `db/migrate/20261015160000_add_temporary_unavailability_to_products.rb`.
- `test/integration/products_test.rb`, `test/system/shop_test.rb` et ce rapport.

Modifiés :

- Product : scopes de visibilité/achat, prédicat d'achat et validation du booléen.
- SessionCart : disponibilité et borne entière des quantités.
- CheckoutOrder : prédicat de disponibilité et message client uniquement.
- Contrôleurs application, accueil et administration produits : layout public,
  catalogue actif et prévisualisation sécurisée.
- Routes ; formulaires et liste admin produits ; navigation, pied de page,
  lien de retour du panier, catalogue de l'accueil et styles `site.css`.
- Schéma généré et tests Product, administration produits, panier, checkout,
  composition et layout public.

## Routes et présentation

| Route | Accès et comportement |
| --- | --- |
| `GET /boutique/` | Public, produits actifs uniquement, message si aucun actif |
| `GET /boutique/:slug/` | Public, produit actif par slug ; inconnu ou inactif : 404 |
| `GET /admin/products/:id/preview` | Administrateur uniquement, tous les statuts, aucun achat |

La navigation principale et le pied de page pointent vers `/boutique/`, ainsi que
le lien de retour du panier. L'ancre historique `/#boutique` et les liens des pages
éditoriales sont conservés ; l'accueil propose aussi un lien vers toute la boutique
et des liens vers les nouvelles fiches. La navigation « Boutique » est active sur
les fiches aussi bien que sur la liste.

Mise en page avec Bootstrap/ERB, palette vert profond et vert clair existante,
Merriweather/Poppins/Caveat, deux colonnes de cartes sur grand écran et une sur
mobile. Une fiche présente photo/emplacement neutre, nom, prix TTC, poids net et
conditionnement renseignés, descriptions et détails disponibles. Une seule H1,
labels de quantité, parcours clavier, focus visibles et absence de débordement
contrôlée sur mobile et ordinateur. Les montants viennent exclusivement de
Product.price_cents, via conversion décimale de centimes entiers, sans flottants.
Tous les prix affichés dans la boutique sont TTC et hors frais de livraison.

## Duo de la Ferme

Section dédiée seulement si le produit actif SKU `SVL-PAIL-P250` existe. Aucun
couplage aux identifiants locaux. Composition : deux pots de 250 g, soit 500 g.
Prix affiché = `product.price_cents * 2`, sans prix codé en dur ni produit pack.
Le bouton utilise le POST panier existant, avec ce product_id et quantity: 2.
Un pot déjà présent devient trois pots ; les quantités s'additionnent sur une
seule ligne. Les paramètres de prix éventuellement soumis par le client sont
ignorés. Aucun SKU supplémentaire, remise, tarif de livraison ou promotion créé.

Pot inactif : section Duo absente. Pot actif mais temporairement indisponible :
section visible, badge et bouton désactivé ; POST direct refusé côté serveur.
La livraison offerte envisagée à 60 € n'est pas annoncée dans cette interface,
car elle n'est pas implémentée dans le checkout.

## Visibilité, disponibilité et migration

Migration additive appliquée localement :
`products.temporarily_unavailable`, booléen NOT NULL, défaut false. Elle ne change
ni active, ni les prix, identifiants, associations, commandes ou snapshots.
Le booléen est modifiable depuis le formulaire admin ; l'activation reste une
action distincte et explicite.

| active | temporarily_unavailable | Boutique / fiche publique | Achat |
| --- | --- | --- | --- |
| false | false ou true | Masqué / 404 | Refusé |
| true | false | Visible / 200 | Autorisé |
| true | true | Visible / 200, badge « Temporairement indisponible » | Refusé |

Le badge utilise texte et petite icône d'horloge, teintes sobres et contrastées,
sur cartes, fiches, Duo et aperçu de l'accueil. Aucun formulaire d'ajout pour les
produits indisponibles ; le bouton désactivé rappelle leur état.

`Product.publicly_visible` porte la visibilité et `Product.purchasable` les
sélections autorisées pour le panier. `purchasable?` exige actif ET non indisponible.
Le panier refuse les POST directs et les modifications de quantité d'une référence
indisponible ; sa relecture retire les produits devenus indisponibles, comme elle
retirait les produits inactifs. Aucun changement des prix ou de l'identité de panier.
Les quantités doivent rester entières, positives à l'ajout, et ne pas dépasser la
borne 32 bits du stockage ; la quantité cumulée est aussi contrôlée. La suppression
par quantité zéro conserve son fonctionnement.

### Disponibilité à la validation de commande

Dans CheckoutOrder, la relecture verrouillée vérifie maintenant `purchasable?`
à la place de `active?`. En cas de refus, le formulaire existant affiche :
« Un produit est indisponible. Veuillez modifier votre panier avant de valider la
commande. » Le lien existant « Review cart » permet de revoir le panier.
Aucune commande, ligne ou notification n'est créée ; le panier et la tentative
restent disponibles pour correction ou nouvelle validation après rétablissement.

Les calculs de sous-total, remise, livraison, total et prix unitaire ne changent
pas. Le chemin qui retrouve une commande déjà créée précède toujours le contrôle
de disponibilité : une répétition retrouve la même commande pending ou paid et
ses snapshots, même après désactivation/changement de prix du produit. Aucune
commande existante n'est modifiée. Stripe, webhooks, annulation 21C, mailers et
calculs de livraison ne sont pas modifiés.

## Prévisualisation administrateur

Liens depuis la liste et le formulaire d'administration. La route hérite de
l'authentification Devise et du contrôle admin à chaque requête : visiteur redirigé
vers connexion, client connecté refusé en 403. Elle réutilise la fiche et le layout
public avec bandeau de prévisualisation, lien de modification, bouton désactivé et
aucun formulaire d'achat. Même un produit actif n'est pas achetable depuis cet aperçu.

Réponse `Cache-Control: private, no-store`, en-tête et balise robots
`noindex, nofollow`. Aucun paramètre de la route publique ne contourne son filtre
actif ; un administrateur utilise aussi la route dédiée pour les produits inactifs.
La prévisualisation ne publie rien et ne modifie aucune donnée.

## Images, contenu manquant et SEO

Image exclusivement depuis image_url existant, chargement différé, dimensions
réservées et object-fit contain pour les sachets/pots. Texte alternatif enregistré,
ou nom du produit si absent. Sans URL, emplacement neutre « Photographie à venir »
avec pictogramme d'interface ; aucune fausse photographie ou image générée.
Aucune intégration Cloudinary, aucun téléversement. Propshaft sert toujours les
illustrations et les styles existants.

Descriptions manquantes : message sobre, sans inventer une composition ou une
conservation. Les sections composition/conservation n'apparaissent que si renseignées.
Contenus commerciaux échappés et paragraphes de texte simple, sans HTML éditorial
exécuté. Les coûts internes et poids d'expédition ne sont pas affichés sur les fiches.

Titre et description SEO propres à la boutique et à chaque produit ; description
issue du contenu enregistré si disponible. Canonical HTTPS sur le domaine déjà
utilisé par l'accueil, chemin stable `/boutique/` ou slug. Pas de sitemap, données
structurées, redirections d'anciens slugs ou nouveau framework SEO dans ce ticket.
Le texte Spirathlon de l'accueil a été corrigé pour respecter 100 g de spiruline
et 10 g d'acérola pour 110 g de produit, sans annoncer exactement 10 % d'acérola.
Aucune nouvelle promesse médicale ou nutritionnelle ajoutée.

## Vérifications

- `bin/rails test` : **256 tests, 2756 assertions**, aucun échec, erreur ou skip.
- `bin/rails test:system` : **17 tests, 629 assertions**, aucun échec, erreur ou skip.
  Chrome local fixé avec `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39` ;
  log `/tmp/svl-ticket21g-system.log`.
- RuboCop sur les 18 fichiers Ruby écrits à la main créés/modifiés : conforme.
  Le schéma conserve le format standard généré par Rails.
- `git diff --check` : réussi.
- Tests métier : catalogue vide, actifs/inactifs/indisponibles, détails par slug,
  photos absentes/alt, contenus échappés, SEO, preview admin et refus client,
  ajout d'une unité et du Duo, addition à une ligne existante, prix serveur,
  quantités invalides/surdimensionnées, refus serveur des indisponibles.
- Tests checkout : produit devenu indisponible après ajout et ouverture du
  formulaire, message explicite et lien panier, absence de commande/notification,
  possibilité de reprendre la tentative, commandes pending et paid inchangées sur
  répétition après indisponibilité. La suite existante de concurrence 21D passe.
- Contrôles navigateur sans débordement à 320, 390, 768 et 1440 px, ajout au
  clavier, badge sur carte/fiche, Duo et aperçu admin. Captures mobile/ordinateur
  inspectées : `/tmp/svl21g-shop-{390,1440}.png` et
  `/tmp/svl21g-product-{390,1440}.png`, avec données de test uniquement.
  Les captures historiques régénérées par les suites existantes ont été remises à
  leur contenu initial et ne font pas partie du ticket.
- Contrôle development en lecture seule après migration : quatre produits,
  zéro actif, zéro temporairement indisponible, IDs 1/2/3/4 et données commerciales
  identiques au reçu d'import 21F. Les attributs Order, OrderItem, PricingRule,
  CheckoutAttempt et StripePaymentIncident correspondent à l'empreinte conservée
  après import ; deux commandes et une ligne de commande préservées.
- Aucun import, activation, envoi SMTP ou appel de paiement réel effectué.

## Points manuels et travaux avant ouverture commerciale

- Compléter les photographies HTTPS et textes alternatifs, descriptions,
  conditionnement des comprimés, conservation et poids d'expédition confirmés.
- Relire les quatre fiches en prévisualisation ; vérifier les futures photos réelles
  et le contraste des contenus ajoutés. Leur absence est actuellement gérée.
- Confirmer disponibilité et publication explicitement, produit par produit ;
  les quatre références development restent inactives et la boutique affiche son
  message de préparation tant qu'elles ne sont pas publiées.
- Préparer séparément livraison, TVA/arrondis et obligations commerciales avant
  ouverture ; ce ticket ne promet ni n'applique la livraison gratuite envisagée.
- Vérifier le domaine canonical pour le déploiement, puis valider l'exploitation
  du paiement et des courriels dans un ticket distinct. Aucun paiement réel ici.
- Les commandes déjà créées gardent le circuit de paiement existant ; ce mécanisme
  de disponibilité ne constitue pas une gestion des stocks ou réservation.

Arrêt après le ticket 21G, sans activation du catalogue ni déploiement.
