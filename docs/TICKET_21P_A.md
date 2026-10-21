# Ticket 21P-A — Profils d’emballage et affectation automatique

Branche `boutique`, 21 octobre 2026. Sélecteur préparatoire indépendant du
prestataire, sans activation commerciale, achat d’étiquette ni expédition.

## Audit préalable

Rapports lus : [21F](TICKET_21F.md), [21K](TICKET_21K.md),
[21L](TICKET_21L.md), [21L-bis](TICKET_21L_BIS.md),
[21O-A](TICKET_21O_A.md) et [21O-B4](TICKET_21O_B4.md).
Inspection de Product, du catalogue préparé 21F, de SessionCart, de
CommercialCheckout et de sa garde, de Delivery::Preparation, de
CartParcelProfiles, du diagnostic Duo et des tests/supports commerciaux.

Product distingue déjà poids net et poids d’expédition, facultatifs, et refuse
un poids d’expédition inférieur au net. Aucune preuve de pesée supplémentaire
n’existe dans son schéma. Les quatre SKU du catalogue préparé servent de
référentiel explicite ; un autre SKU doit être rapproché et ajouté au référentiel
serveur après vérification. Aucun rapprochement par nom ou poids seul.

Le registre opérationnel CartParcelProfiles exige une correspondance exacte de
panier, un profil validé et une configuration Sendcloud complète. Il demeure vide
par défaut. Le checkout 21O-B4 ne transmet pas les poids produit dans ses lignes ;
il n’appelle donc pas automatiquement la nouvelle API préparatoire.

## Règles et résultats

| Contenu du panier | Emballage théorique |
| --- | --- |
| 1 à 3 unités souples | `E/5` |
| 4 à 6 unités souples | `G/7` |
| Au moins 7 unités souples | `CARTON_23_13_12` |
| 1 ou 2 pots seuls | `E/5` |
| Au moins 3 pots | `CARTON_23_13_12` |
| Pots et sachets | `CARTON_23_13_12`, règle provisoire à valider |
| Aucun produit | Refus `empty_cart` |

Produits souples : `SVL-PAIL-S100`, `SVL-COMP-100`, `SVL-SPIRATHLON-110`.
Pot : `SVL-PAIL-P250`. Aucun sachet de paillettes 250 g. Les quantités s’additionnent
entre références souples. Le Duo est une ligne du SKU pot avec quantité 2.
SKU inconnu, ligne invalide ou répétition d’un SKU : refus du panier entier.
Les lignes doivent être préalablement agrégées par SKU côté serveur ; aucune
quantité malformée n’est convertie implicitement.

`Delivery::PackagingSelector#call(lines:)` renvoie un Hash figé, déterministe,
sans SQL, horloge, écriture ou réseau. `packaging_id` est exclusivement le choix
théorique, y compris quand le résultat physique est refusé. Les codes explicites
comprennent `empty_cart`, `invalid_lines`, `unknown_product`,
`invalid_product_weight`, `missing_profile`, `provisional_profile`,
`unmeasured_profile`, `capacity_unvalidated`, `capacity_exceeded`,
`physically_ready`.

La séparation des quatre contrôles est explicite :

1. Le panier détermine le type théorique.
2. Les mesures et l’essai de capacité exact déterminent
   `physical_capacity_validated`. Toute absence ou incohérence laisse
   `manual_preparation_required: true`.
3. `carrier_eligibility: unchecked` reste à vérifier par l’adaptateur de livraison,
   notamment l’admission des enveloppes pour ces marchandises et le service retenu.
4. `relay_availability: unchecked` reste à revérifier auprès du fournisseur.

Même `physically_ready` conserve `shipping_authorized: false` et
`commercial_checkout_enabled: false`. Aucun résultat du sélecteur ne constitue
une autorisation d’expédier, de payer ou d’ouvrir le checkout.

## Configuration et capacité physique

[config/packaging_profiles.yml](../config/packaging_profiles.yml) contient les
trois identifiants stables, avec état `provisional`, référence de validation vide,
dimensions extérieures et tare vides, et aucune capacité attestée. Les dimensions
déclarées du carton, 23 × 13 × 12 cm, sont conservées séparément des mesures.
Les profils ne chargent jamais `delivery_diagnostic_profiles.yml`.

Pour obtenir un résultat physique prêt, la configuration serveur doit contenir :

- `validation_state: validated` et `validation_reference` non vide ;
- `exterior_dimensions_mm` : trois mesures extérieures en millimètres entiers ;
- `packaging_weight_grams` : tare entière strictement positive, comprenant les
  éléments d’expédition nécessaires (calage, fermeture, etc.) ;
- un unique élément correspondant dans `capacity_checks`, avec `contents`
  (SKU → quantité), `unit_shipping_weights_grams` (SKU → poids unitaire),
  `validation_state: validated`, `validation_reference` non vide et `fits`
  strictement booléen.

`fits: false` produit `capacity_exceeded` et exige une préparation manuelle.
Un panier sans essai exact produit `capacity_unvalidated`, même s’il contient
moins d’articles qu’un autre panier essayé. Aucun maximum d’articles, calcul de
volume, limite de poids transporteur ou simple mesure du carton n’est utilisé
comme preuve de contenance. Un panier dépassant les essais validés est ainsi
refusé ; aucune extrapolation ni bascule vers un autre emballage n’est faite.
Un changement de poids produit invalide la correspondance de l’essai. Une
modification du matériel, de ses dimensions, de sa tare ou de sa protection exige
une nouvelle validation humaine des essais attachés au profil.

Les références et états sont des attestations fournies par la configuration
serveur, dont l’exactitude matérielle reste une responsabilité humaine. Ce fichier
n’est ni une interface HTTP ni un mécanisme d’auto-certification client.

## Poids et interface réutilisable

Les lignes attendues ont des clés chaînes `sku`, `quantity`, `net_weight_grams`,
`shipping_weight_grams`. Elles doivent provenir de produits fiables relus côté
serveur. Le service ne peut pas attester la provenance d’un Hash : ne jamais lui
transmettre directement des poids, SKU ou validations provenant du navigateur.

Poids du contenu = somme des poids unitaires d’expédition × quantités. Le poids
unitaire comprend le conditionnement de vente et exclut l’enveloppe/carton ajouté.
Poids du colis = contenu + tare configurée. Aucun repli sur le poids net.
Les nets attendus sont 100/100/110/250 g selon le SKU ; poids absents, non entiers
ou inférieurs au net sont refusés. Pour le pot, le minimum cohérent documenté est
289 g (250 g + pot vide de 39 g), sans attribuer automatiquement cette valeur
aux produits. Aucun poids produit en base n’est modifié ni complété.

Exemple d’adaptation serveur après vérification des pesées produit :

```ruby
lines = cart.items.map do |item|
  product = item.product # Produit relu ; refuser un produit absent au préalable.
  { "sku" => product.sku, "quantity" => item.quantity,
    "net_weight_grams" => product.net_weight_grams,
    "shipping_weight_grams" => product.shipping_weight_grams }
end
result = Delivery::CartParcelProfiles.new.packaging_for_lines(lines)
```

`packaging_for_lines` délègue au sélecteur et ne modifie pas le registre
opérationnel. `for_lines!` conserve son contrat exact et ses refus existants.
Le passage éventuel du résultat physique à une configuration fournisseur et à un
profil opérationnel reste un raccordement ultérieur distinct, avec contrôles
transporteur, contrat, expéditeur, fraîcheur et disponibilité existants.

## Valeurs matérielles restant à obtenir

- Mesures extérieures réelles des deux enveloppes fermées avec les contenus
  prévus ; aucune dimension E/5 ou G/7 n’est inventée.
- Vérification des 23 × 13 × 12 cm comme dimensions extérieures du carton.
- Tare complète de chaque emballage et poids unitaires fiables de chaque produit
  conditionné, puis contrôle par pesée des colis représentatifs.
- Essais de contenance/protection référencés pour les paniers exacts, notamment
  Duo en E/5, limites souples, trois pots et paniers mixtes ; aucune capacité
  maximale du carton n’a été fournie ou supposée.
- Validation de la règle provisoire des mélanges et retour d’expérience des
  pots PEHD dans E/5 ; admission par le transporteur à vérifier séparément.

Les 700 g du diagnostic Duo, ses dimensions estimées et son résultat API ne sont
jamais utilisés comme mesures validées. Les tests utilisent des mesures/tare et
références explicitement synthétiques, uniquement en mémoire.

## Fichiers et vérifications

Créés : `app/services/delivery/packaging_selector.rb`,
`config/packaging_profiles.yml`, `test/services/packaging_selector_test.rb` et ce
rapport. Modifié : `app/services/delivery/cart_parcel_profiles.rb`, uniquement
pour l’API préparatoire distincte. Aucun changement du calculateur 21K, des
réservations 21M, des générations Stripe 21N, du checkout 21O-B4 ou de sa garde.
Aucune migration, dépendance, donnée development ou politique commerciale modifiée.

Les 12 tests nouveaux couvrent les limites 1/3/4/6/7 et un grand panier, 1/2/3
pots, Duo du même SKU, agrégation des trois références souples, mélanges, ordre
des lignes, panier vide/inconnu/invalide, poids absent/incohérent, profils
provisoires/incomplets, mesures sans capacité, essai négatif, absence
d’extrapolation, ambiguïté des preuves, calcul de poids, immutabilité et garde
fermée sous test/development/production. Aucun client Stripe, Sendcloud ou IGN
n’est construit par ce service ou ses nouveaux tests.

- Tests isolés du sélecteur : **12 tests, 265 assertions**, aucun échec/erreur/skip.
- Suite Rails complète : **571 tests, 12 940 assertions**, aucun échec/erreur/skip.
- Suite système complète, Chrome local offline : **30 tests, 934 assertions**,
  aucun échec/erreur/skip. Les quinze captures régénérées ont été restaurées et
  comparées à leurs octets initiaux ; aucune modification de capture conservée.
- RuboCop sur les trois fichiers Ruby concernés, cache désactivé : conforme.
- `git diff --check` et contrôle des espaces/newline final des nouveaux fichiers :
  conformes.

Les premiers essais ont rencontré des erreurs intermittentes de contraintes de
dates dans les tests commerciaux existants (réservations promotionnelles et
générations Stripe). La relance complète est passée sans modifier ces composants
ni leurs tests. L’accès au socket PostgreSQL et à Chrome local a nécessité une
exécution autorisée hors sandbox. Journaux : `/tmp/svl-ticket21pa/`.

Arrêt après 21P-A. Aucun appel réel à Stripe, Sendcloud ou IGN, achat d’étiquette,
expédition, activation commerciale ou levée de la garde.
