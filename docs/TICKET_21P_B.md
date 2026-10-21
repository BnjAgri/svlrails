# Ticket 21P-B — Profils physiques et préparation Sendcloud

Mise à jour : la politique de poids applicable est désormais celle de
[21P-B-bis](TICKET_21P_B_BIS.md) : poids proposé par défaut, correction facultative,
sans pesée systématique. Les mentions d’une pesée obligatoire ci-dessous décrivent
l’état historique de 21P-B.

Branche `boutique`, 21 octobre 2026. Mesures confirmées par le propriétaire et
affichage informatif dans la fiche commande administrateur. Checkout public
fermé, aucune étiquette achetée, aucune expédition créée, aucun paiement réel.

## 1. Audit et périmètre

Lecture des rapports [21L](TICKET_21L.md), [21L-bis](TICKET_21L_BIS.md),
[21O-B4](TICKET_21O_B4.md), [21P-A](TICKET_21P_A.md). Inspection de
PackagingSelector, CartParcelProfiles, Preparation, SendcloudConfiguration,
SendcloudRelay, Product, OrderItem, de la fiche commande et de ses tests, des
données produit development et du diagnostic Sendcloud archivé.

Les travaux 21P-A étaient présents sans commit au début de ce ticket et sont
conservés. Le sélecteur existant reste la seule autorité de choix d’emballage.
Pas de nouveau calcul financier, moteur de réservation ou flux de livraison.
21K, 21M, 21N, 21O-B4, Preparation et les adaptateurs HTTP restent inchangés.

## 2. Mesures intégrées

| Identifiant | Libellé | Dimensions extérieures mesurées | Tare | Essai de référence |
| --- | --- | --- | ---: | --- |
| `E/5` | Enveloppe à bulles E/5 | 240 × 280 × 50 mm | 10 g | 2 pots, brut constaté 620 g |
| `G/7` | Enveloppe à bulles G/7 | 350 × 260 × 100 mm | 20 g | 6 sachets souples, brut constaté 700 g |
| `CARTON_M` | Carton M | 280 × 130 × 150 mm | 145 g | 3 pots, brut constaté 1 350 g |

Les profils serveur de [packaging_profiles.yml](../config/packaging_profiles.yml)
sont `validated` pour leurs mesures physiques, avec références `OWNER-21PB-*`.
Ces références renvoient aux informations du propriétaire dans ce ticket ; elles
ne prétendent pas être des certificats transporteur.

Le carton M reçoit un nouvel identifiant : les anciennes dimensions déclarées
23 × 13 × 12 cm ne décrivent pas ce carton mesuré. Aucun alias opérationnel ne
réinterprète silencieusement `CARTON_23_13_12`. Aucun diagnostic historique modifié.

La composition précise des six sachets pesés en G/7 n’a pas été fournie. Les
700 g restent donc le poids de l’essai décrit par le propriétaire, sans être
attribués comme poids constaté à chaque combinaison de six sachets.

## 3. Poids produit et données locales

| SKU | Net commercial conservé | Poids unitaire conditionné |
| --- | ---: | ---: |
| `SVL-PAIL-S100` | 100 g | 110 g |
| `SVL-COMP-100` | 100 g | 110 g |
| `SVL-SPIRATHLON-110` | 110 g | 120 g |
| `SVL-PAIL-P250` | 250 g | 300 g |

Le poids conditionné inclut le conditionnement de vente, avant ajout de la tare
d’expédition. Il ne remplace jamais le poids net commercial.

Audit PostgreSQL local : les quatre références existaient, IDs 1 à 4, avec les
nets attendus et `shipping_weight_grams: NULL`. Le script explicite
[update_product_shipping_weights_21p_b.rb](../script/update_product_shipping_weights_21p_b.rb)
a renseigné **uniquement `shipping_weight_grams` sur ces quatre produits** dans
development. Toutes les autres colonnes produit, y compris `updated_at`, ont été
comparées avant/après et sont identiques. Aucun changement de SKU, prix, description,
activation, disponibilité, commande ou stock. Aucune base distante consultée.

Les valeurs sont conservées dans
[product_shipping_weights.yml](../config/product_shipping_weights.yml), séparées
du catalogue d’import historique 21F. Ce dernier et CatalogueImport demeurent
inchangés. Aucun chargement automatique au démarrage, migration ou backfill.

Commande de vérification sans écriture, exécutée à nouveau avec succès après
l’application :

```sh
bin/rails runner script/update_product_shipping_weights_21p_b.rb
```

L’application explicite utilise `--apply` ; le script est réservé à development,
exige les quatre références et vérifie les nets avant modification. Pour un autre
environnement, prévoir une maintenance séparément autorisée et vérifiée ; aucun
déploiement n’est réalisé ici. L’affichage ne remplit jamais un poids manquant.

## 4. Règles de sélection et capacité prudente

Les seuils 21P-A sont conservés : 1–3 souples E/5, 4–6 souples G/7, au-delà
carton M ; 1–2 pots E/5, au-delà carton M ; mélange pots/sachets carton M
provisoirement. Le Duo reste deux unités de `SVL-PAIL-P250`.

La capacité par famille est limitée aux essais fournis :

- E/5 : un ou deux pots, appuyés sur l’essai de deux pots ;
- G/7 : quatre à six unités souples, les trois références de cette famille,
  appuyées sur l’essai de six sachets ;
- carton M : trois pots dans les paniers effectivement sélectionnés pour ce
  carton, appuyés sur l’essai de trois pots.

La justification prudente est une réduction du nombre d’unités de la même famille
conditionnée, sans dépasser le nombre essayé. Ce n’est pas une capacité absolue
du carton ni un essai de transport. Les poids unitaires doivent correspondre aux
valeurs confirmées ; une modification invalide cette correspondance.

Restent à vérifier manuellement : les sachets en E/5, plus de six souples dans
le carton, plus de trois pots, tous les paniers mixtes, ainsi que toute référence
inconnue ou tout poids absent/incohérent. Aucun essai ne permet d’extrapoler la
capacité du carton aux sachets ou aux mélanges. Les résultats de refus conservent
le conseil théorique, sans valider la capacité.

Les essais exacts `capacity_checks` de 21P-A restent supportés et prioritaires :
un échec physique explicite ne peut pas être contourné par la règle de famille.
Un résultat positif de capacité ne valide jamais l’admissibilité Mondial Relay.

## 5. Poids calculés, constatés et prudence

`parcel_weight_grams` reste le calcul produits conditionnés × quantités + tare.
`observed_reference_weight_grams` n’est présent que si les SKU, quantités et poids
unitaires correspondent exactement à un essai pesé. Le profil conserve aussi la
description et le poids de son essai de référence.

| Composition | Calcul | Constat de référence | Poids prudent préparé |
| --- | ---: | ---: | ---: |
| 1 pot en E/5 | 310 g | Pas de pesée de cette composition | 350 g estimés |
| Duo en E/5 | 610 g | 620 g | 620 g |
| 6 paillettes en G/7 | 680 g | Essai 6 souples à 700 g, SKU non précisés | 700 g estimés |
| 6 Spirathlon en G/7 | 740 g | Même essai générique, pas une pesée exacte de ce panier | 750 g estimés |
| 3 pots en carton M | 1 045 g | 1 350 g | 1 350 g |
| 4 pots en carton M | 1 345 g | Composition non validée | Pas de colis préparé automatiquement |

Règle explicite du préparateur local : maximum du calcul et du constat lorsque
l’essai est exactement applicable ; sinon arrondi supérieur de l’estimation au
multiple de **50 g**. Ces 50 g sont une prudence opérationnelle, pas une tranche
transporteur ni une garantie d’erreur maximale. Aucun ajout généralisé des 305 g
de différence du carton ; aucun ajustement artificiel de tare ou de poids produit.
Les 700 g de l’ancien diagnostic Duo ne sont jamais utilisés.

La pesée du colis fermé avant achat d’étiquette est exigée pour **tous** les
brouillons, y compris ceux fondés sur une composition de référence. Une mesure
d’essai ne prouve pas le poids de la commande préparée aujourd’hui. Le brouillon
ne peut donc pas sous-déclarer automatiquement un poids lors d’un achat : aucun
flux d’achat ou d’envoi n’est raccordé.

## 6. Tranches : résultats effectivement vérifiés et limites

Documentation officielle consultée en lecture publique le 21 octobre 2026,
sans authentification ni appel métier Sendcloud :

- [Conditions Mondial Relay France](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France) : distingue Point Relais, Locker et conditions contractuelles ; l’accès et les tarifs propres au compte doivent être confirmés séparément. L’admission des enveloppes demeure à vérifier.
- [Bornes de poids Sendcloud](https://support.sendcloud.com/hc/en-us/articles/5163547066004-How-to-upload-your-own-prices-from-your-direct-carrier-contract) : minimum inclus, maximum exclu.
- [API Shipping Options v3](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options) et [schéma OpenAPI public](https://sendcloud.dev/.openapi/v3/shipping-options/openapi.yaml) : poids et dimensions explicites avec unités ; aucun devis demandé par ce ticket.

Le diagnostic archivé du 16 octobre 2026, relu sans le relancer, contient les
intervalles d’acceptation suivants pour ses options retournées :

| Options archivées | Minimum inclus | Maximum exclu |
| --- | ---: | ---: |
| Point Relais / QR | 15 g | 30 001 g |
| Locker / sans étiquette et Home | 11 g | 25 001 g |

Ces valeurs **ne sont pas des tranches tarifaires**, ni une preuve actuelle de
disponibilité. Aucune grille contractuelle à 500 g, 1 kg, etc. n’a été vérifiée
pour le compte : l’interdiction d’appels distants exclut cette vérification ici.
Aucun prix transporteur, ID de contrat ou code opérationnel nouveau n’est inventé.
Home reste non vérifié et bloqué comme auparavant.

Le préparateur accepte facultativement des intervalles en grammes fournis par
le serveur et une référence explicite de leur source. Sans eux, `weight_band`
est vide. Une limite à moins de 50 g ou exactement à 50 g du poids prudent
déclenche `near_weight_boundary`; la pesée demeure exigée. Les tests autour de
500/1 000 g sont **synthétiques**, tandis que les bornes 11/15/25 001/30 001 g
proviennent de l’archive et sont testées comme limites d’acceptation. Aucun de ces
tests ne valide les tarifs du compte.

## 7. Préparation Sendcloud et protections conservées

[SendcloudParcelPreparation](../app/services/delivery/sendcloud_parcel_preparation.rb)
produit uniquement un brouillon local depuis le résultat serveur du sélecteur :
poids en grammes, valeur chaîne, et dimensions en centimètres, valeurs chaînes.
Conversion mm → cm avec arrondi supérieur à l’entier pour respecter le contrat
actuel de SendcloudConfiguration, sans sous-estimer une dimension.

Les dimensions préparées sont E/5 24 × 28 × 5 cm, G/7 35 × 26 × 10 cm, carton M
28 × 13 × 15 cm. Les unités `g` et `cm` sont présentes dans le schéma public
v3 téléchargé. Les tests vérifient aussi que ces données retrouvent exactement
`SendcloudConfiguration#parcel`, avec des paramètres de service/expéditeur
strictement synthétiques.

Sans capacité physique validée, le brouillon ne contient aucun `parcel` utilisable
automatiquement. Il ne construit jamais de client HTTP ou de configuration réelle,
n’inscrit aucun profil dans CartParcelProfiles et n’utilise aucun secret.
Le registre opérationnel demeure vide par défaut ; `for_lines!` garde son contrat.

`shipping_authorized` et `commercial_checkout_enabled` restent faux, dans le
sélecteur comme dans le brouillon. Service compatible, contrat éligible, adresse
validée, Point Relais disponible et acceptation de l’emballage restent les
contrôles séparés du dispositif existant. Aucun changement de compte, de transport
HTTP, de politique commerciale ou de garde d’accès.

## 8. Section administrateur « Préparation du colis »

La fiche détaillée `/admin/orders/:id` réutilise ses lignes chargées côté serveur
et `Delivery::PackagingSelector` via un helper. Aucun produit, poids ou emballage
n’est lu depuis les paramètres de la requête. Aucun sélecteur concurrent dans
la vue ; les seuils et la validation physique restent centralisés.

Le bloc Bootstrap reprend `border p-3 mb-3`, `dl` et les alertes existants. Il
affiche le libellé conseillé, les dimensions mesurées, le poids calculé explicitement
estimé, le poids et la description de l’essai explicitement constatés, et une
alerte de vérification manuelle lorsque la composition n’est pas validée.
Le Duo affiche exactement **« Enveloppe à bulles E/5 »**.

L’estimation s’appuie sur les poids actuels du catalogue, comme indiqué à l’écran.
Les anciens OrderItems ne capturent pas les poids. Le SKU historique est utilisé
s’il existe ; s’il diffère du SKU du produit actuel, ses poids ne sont pas
empruntés et le bloc exige une vérification manuelle. Les désignations, prix et
snapshots historiques ne sont ni recalculés ni modifiés.

Le bloc ne contient aucun formulaire, bouton d’étiquette ou changement de statut.
Il ne crée ni expédition, ni réservation, ni génération Stripe, ni job. Le contrôle
admin existant est conservé ; visiteurs et clients n’accèdent pas aux données.
Le rendu est également disponible lors du réaffichage d’une transition refusée,
sans dépendre d’une nouvelle variable du contrôleur.

## 9. Fichiers et vérifications

Ajouts 21P-B :

- `config/product_shipping_weights.yml` et script de maintenance locale ciblée ;
- `app/services/delivery/sendcloud_parcel_preparation.rb` ;
- `app/helpers/admin/orders_helper.rb` et partiel `_packaging.html.erb` ;
- `test/services/physical_packaging_profiles_test.rb` ;
- `test/integration/admin_order_packaging_test.rb` ;
- le présent rapport.

Adaptations : `packaging_profiles.yml`, `packaging_selector.rb`, les tests 21P-A
et la fiche `app/views/admin/orders/show.html.erb`. L’API préparatoire
CartParcelProfiles ajoutée en 21P-A est conservée. Le rapport 21P-A reste l’état
historique de ce ticket précédent.

Les tests couvrent mesures/tare des trois profils, poids nets/conditionnés,
références pesées, seuils de choix, familles et mélanges, limites de capacité,
poids absents ou modifiés, priorité d’un essai négatif, conversion d’unités,
prudence et limites de poids, absence d’autorisation transporteur et garde
commerciale fermée. Les tests HTTP admin couvrent Duo E/5, G/7, carton, mixte,
compositions non validées, poids manquant, divergence historique, panier vide,
produit inconnu, paramètres falsifiés et accès visiteur/client.

Les constructeurs de transport Delivery et de client Stripe sont interdits dans
les nouveaux tests HTTP. Les attributs de commande, lignes et produits et les
compteurs de commande/génération/jobs sont comparés avant/après affichage.

| Vérification | Résultat |
| --- | --- |
| Ciblés initiaux profils + fiche admin | 43 tests, 653 assertions, aucun échec/erreur/skip |
| `bin/rails test` final | **592 tests, 13 210 assertions**, aucun échec/erreur/skip |
| Suite système Chrome local offline | **30 tests, 934 assertions**, aucun échec/erreur/skip |
| RuboCop ciblé, huit fichiers Ruby, cache désactivé | Aucune infraction |
| `git diff --check`, espaces et newline final des nouveaux fichiers | Conformes |

Le premier passage complet a détecté l’incompatibilité de nouveaux champs de poids
avec le contrat strict du catalogue d’import historique. Les poids ont été isolés
dans leur configuration dédiée ; le catalogue/import restent identiques et la
suite complète suivante passe. Journaux : `/tmp/svl-ticket21pb/`.
Les accès au socket PostgreSQL, à Chrome local et au schéma public ont nécessité
des exécutions autorisées hors sandbox. Aucun endpoint métier Stripe, Sendcloud
ou IGN n’a été appelé ; seules des pages et un schéma publics ont été consultés.
Les quinze captures régénérées par la suite système ont été restaurées et
comparées à leurs octets d’origine ; aucune capture historique modifiée.

## 10. Étapes avant des expéditions opérationnelles

Confirmer l’admissibilité E/5/G/7 auprès du transporteur pour ces marchandises ;
valider les compositions encore manquantes et la protection/calage réels ; obtenir
la composition détaillée de l’essai G/7 si l’on veut utiliser ses 700 g comme poids
exact d’un panier de référence ; confirmer les tranches et conditions réellement
applicables au compte ; recetter séparément adresses, contrats, services et relais.

Un futur flux administratif sécurisé pourra permettre de changer l’emballage et
de corriger le poids après pesée du colis fermé, avant achat explicite d’étiquette.
Il devra réutiliser les contrôles fournisseur existants et conserver la nature et
la source du poids déclaré. Cette interface et l’automatisation des exceptions
ne sont pas développées ici.

Arrêt après 21P-B. Aucune activation commerciale, aucun déploiement, aucun achat
d’étiquette, aucune création d’expédition ou de paiement réel.
