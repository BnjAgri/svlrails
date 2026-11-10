# B10-B — Lot de dix sachets de paillettes

10 novembre 2026. Implémentation locale uniquement, sans déploiement.

## Décisions du propriétaire

- Dix sachets `SVL-PAIL-S100` de 100 g : 1 kg à **150 € TTC**,
  soit 150 €/kg et 25 € de moins que dix unités à 17,50 €.
- Tarif appliqué à chaque lot complet du même SKU : 11 sachets = 167,50 €,
  20 = 300 €, 21 = 317,50 €, avant code et livraison.
- Les autres SKU ne comptent pas pour atteindre dix. Un panier mixte contenant
  dix sachets admissibles bénéficie du tarif sur ces seuls sachets. Un assortiment
  de cinq paillettes et cinq comprimés ne forme pas un lot.
- Code promotionnel autorisé **après** le tarif des lots, sur l'ensemble des
  produits ainsi tarifés. Son minimum s'évalue avant la remise du code, après
  le tarif des lots. Un code de 10 % ramène le lot à 135 € TTC.
- Duo inchangé : deux pots à 39,50 €, total 79 € TTC. Quatre sachets de paillettes
  restent à 70 € TTC sans remise spécifique.

## Solution minimale et cohérence des montants

Aucun nouveau modèle, service, SKU, produit, migration ou enregistrement
`PricingRule`. Le modèle `PricingRule` est conservé ; ajouter une ligne à cette
table ne suffirait pas, puisqu'aucun moteur ne la consomme actuellement.

`Product.quantity_discount_cents` porte l'arithmétique bornée au seul SKU
admissible, réutilisée par `SessionCart`, `CalculateCommercialCheckout` et
l'aperçu existant de validation des codes. Le tarif d'un lot est plafonné au
prix des unités si leur prix venait à devenir inférieur à 150 € ; ce garde-fou
n'est pas une modification de prix du catalogue.

Le calculateur est versionné `B10B-v1`. Il calcule d'abord la remise des lots,
puis répartit celle du code proportionnellement aux montants déjà réduits,
avec la conservation des centimes existante. La TVA est extraite du TTC net
de chaque ligne. Le seuil de gratuité relais reste évalué après toutes remises.

Exemple sans code, dix sachets, relais :

| Donnée persistée | Valeur |
|---|---:|
| Quantité / prix unitaire catalogue | 10 / 1 750 centimes |
| Sous-total brut TTC | 17 500 centimes |
| Remise de la ligne et de la commande | 2 500 centimes |
| Livraison / total TTC | 0 / 15 000 centimes |
| HT / TVA continent, taux existant de 5,5 % | 14 218 / 782 centimes |
| HT / TVA Corse, taux existant de 2,1 % | 14 691 / 309 centimes |

Avec code de 10 %, la remise totale vaut 4 000 centimes, dont 2 500 pour
le lot et 1 500 pour le code. La réservation et le registre des utilisations
du code retiennent seulement ses 1 500 centimes. La base de calcul est figée
dans le snapshot existant de la promotion (`quantity_discount_cents`), sans
nouvelle lecture des prix lors de la confirmation du paiement. Les anciens
snapshots sans ce champ gardent leur comportement.

La commande et ses lignes conservent les TTC, remises et ventilations dans
leurs champs existants. L'empreinte du devis couvre également le calcul des lots ;
un changement de quantité ou de prix impose une nouvelle confirmation. Le
constructeur Stripe existant lit exclusivement les données persistées : dix
unités techniques à 1 500 centimes sans code, ou à 1 350 centimes avec code de
10 %. Il continue de vérifier l'égalité lignes + port = total Rails, sans
coupon Stripe ni seconde taxation. Aucun changement de l'intégration Stripe.

Un encart distinct dans la boutique et la fiche des paillettes propose l'ajout
des dix unités au panier. Le serveur ignore tout prix ou remise soumis par
le navigateur. L'encart reste masqué si le produit est inactif et son achat
désactivé si temporairement indisponible ou en aperçu administrateur. Le panier,
le devis, les vues de commande et les emails présentent les montants nets ou
les remises nécessaires, sans refonte graphique.

## Expédition physique

Le propriétaire confirme dans cette conversation que dix sachets tiennent
dans le **carton M fermé**, dimensions extérieures existantes 28 × 13 × 15 cm.
Un essai exact est ajouté à `config/packaging_profiles.yml`, limité à
`SVL-PAIL-S100: 10`, avec les poids unitaires confirmés de 110 g. Il ne valide
ni onze ou vingt sachets, ni les assortiments, ni un service transporteur.
Le contrôle manuel existant reste signalé pour ces autres compositions.

Le propriétaire indique **environ 1 200 g**, sans pesée réelle. Les références
existantes donnent 10 × 110 + 145 g de tare = **1 245 g**. La proposition
prudente reste donc **1 250 g**, arrondi supérieur existant de 50 g. Aucune
pesée observée inventée, aucun poids produit ou tare modifié. Ce profil
réutilise la préparation et la sélection de livraison existantes.

## Validation et périmètre

Les tests couvrent les frontières 4/9/10/11/19/20/21, l'exclusion des autres SKU
et des assortiments, le cumul des codes fixes et proportionnels, leurs minima,
les arrondis, la TVA continent/Corse, la livraison, la persistance et le payload
Stripe, ainsi que les devis périmés et les prix falsifiés côté navigateur.
Le scénario de confirmation utilise exclusivement le client Stripe simulé et
un webhook local fictif ; aucun paiement réel ni appel Stripe/Sendcloud.

Résultats locaux : `bin/rails test` — **674 tests, 15 077 assertions**, sans
échec, erreur ou skip. Tests navigateur checkout/historique et nouveau lot —
**10 tests, 245 assertions**, sans échec, erreur ou skip. Le nouveau scénario
vérifie à 390 px le bouton du lot, le panier à 150 €, le devis à 150 € puis
135 € après code de 10 %, sans débordement horizontal ni paiement. RuboCop
sur les 13 fichiers Ruby modifiés et `git diff --check` conformes.

La fermeture du checkout, Basic, les prix unitaires, stocks et disponibilités
des quatre références restent inchangés. Aucun accès ou changement Heroku,
déploiement, activation commerciale, email réel, commit ou push.
