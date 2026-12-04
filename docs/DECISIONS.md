# Décisions de SVL Rails

Les choix ci-dessous s’appuient sur le code et sur les arbitrages identifiables. La [passation](HANDOVER.md) indique les éléments datés à confirmer. Les références aux tickets conservent le contexte de la décision.

## Catalogue et offres

Quatre références unitaires en euros TTC. Les offres réutilisent leurs lignes et leurs quantités, ce qui conserve une seule référence de catalogue par conditionnement. [Catalogue](../db/catalogue_21f.yml) · [Duo et lots](../app/views/products) · [Référence commerciale 21E](TICKET_21E.md)

| Offre | Décision |
| --- | --- |
| Paillettes, sachet 100 g | 17,50 €. Achat à l’unité en premier sur sa fiche, suivi des deux lots après les conseils. |
| Paillettes, pot 250 g | 39,50 €. « La grande cure », annoncée pour 2 à 3 mois. |
| Comprimés 100 g | 22,50 €. « La pratique ». |
| Spirathlon® 110 g | 25,00 €. « La sportive ». |
| Duo de la Ferme | Deux pots de 250 g à 79 €, au prix unitaire habituel. Port Point Relais ou Locker offert par le seuil courant, calculé après remises. |
| Lot fidélité de quatre sachets de paillettes 100 g | 66 €. Le port Mondial Relay est compris, à domicile comme en Point Relais ou Locker, si la commande contient exactement ces quatre sachets. Avec une autre référence, la ligne garde son prix de lot et le port suit le barème habituel. |
| Lot de dix sachets de paillettes 100 g | 150 € les dix, soit 150 €/kg. Le tarif s’applique à chaque groupe complet de dix. Port en Point Relais ou Locker offert par le seuil courant. Port à domicile au tarif habituel. |

Le lot de quatre correspond à l’offre des clients habitués. Le lot de dix donne le prix au kilo le plus bas du sachet. Les commits `5042c15` et `0b5ccee` fixent l’offre fidélité et son affichage. [Règle par quantité](../app/models/product.rb) · [Port offert](../app/services/calculate_commercial_checkout.rb) · [Lot de dix](TICKET_B10B_LOT_DIX_SACHETS.md) · [Tests des lots](../test/services/paillettes_lot_checkout_test.rb) · [Note du 3 décembre](passation/SVL-rails_PASSATION.md)

## Livraison et calcul commercial

- **Destination et prix.** Mondial Relay assure le domicile, les Points Relais et les Lockers. Le même barème TTC s’applique au continent et à la Corse. Point Relais ou Locker coûte 3,90 €, offert dès 60 € de produits après remise. Le domicile coûte 8,90 €, avec l’exception du lot fidélité. Le seuil sur le total remisé fait porter la décision de gratuité sur le montant effectivement payé pour les produits. [Arbitrages du propriétaire des 26 et 27 octobre](DECISIONS_PROPRIETAIRE_22E1.md) · [Barème versionné](../config/commercial_policy.yml)
- **Prix, TVA et promotions.** Les montants sont calculés côté serveur en centimes. Le tarif de lot précède le code promo facultatif, limité à un code par commande et appliqué aux produits. Le moteur extrait HT et TVA des TTC et conserve les montants dans les données historiques de commande. La configuration prévoit 5,5 % sur le continent et 2,10 % en Corse pour les produits configurés et le port traité comme accessoire. Elle porte encore des marqueurs de validation en attente. La reprise avant ouverture doit retrouver la validation du régime vendeur et des règles effectivement applicables. [Calculateur](../app/services/calculate_commercial_checkout.rb) · [Politique fiscale](../config/commercial_policy.yml) · [Fiche de validation](VALIDATION_FISCALE_21J.md) · [Réservations de promotions](TICKET_21M.md)
- **Préparation et étiquettes.** Proposer un poids et laisser l’opérateur le corriger quand le colis le justifie. Une pesée systématique était disproportionnée pour cette exploitation. L’opérateur transmet explicitement une commande payée sans incident bloquant, puis achète et imprime l’étiquette dans Sendcloud. Ce parcours réutilise le travail courant du propriétaire et limite la maintenance Rails à l’import et à la lecture du suivi. [Arbitrage sur le poids](TICKET_21P_B_BIS.md) · [Import Orders v3](TICKET_21P_E1.md) · [Nettoyage de l’ancien parcours](TICKET_21P_E3.md)

## Achat, paiement et exploitation

- **Achat invité.** Le compte client reste facultatif. La session possède la tentative et le suivi de la commande invitée. Le devis accepté est revérifié et la création est idempotente pour limiter les doubles commandes lors des reprises. [Raccordement invité](TICKET_21O_B4.md) · [Création idempotente](TICKET_21D.md)
- **Stripe.** Le paiement s’effectue sur Stripe Checkout. Seul le traitement d’un paiement vérifié côté serveur déclenche la confirmation. La requête figée, la génération et la clé d’idempotence permettent la reprise sans recalcul des tarifs. La bascule test/live retenue utilise un seul secret webhook actif. L’ouverture des ventes a sa propre garde. [Requêtes et reprises](TICKET_21N.md) · [Bascule Stripe B9](TICKET_22E2_B9_STRIPE_LIVE_PREVOL.md) · [Garde du checkout](../app/services/commercial_checkout_access.rb)
- **CGV et emails.** La version acceptée accompagne la confirmation client après paiement, en fichier texte. Le vendeur est prévenu au même stade, quand il peut préparer la commande. Cette séquence écarte les notifications prématurées et conserve une copie du contrat daté. Les commits `7af05fc` et `9785a0a` font foi pour l’évolution de décembre. Action Mailer utilise des jobs Solid Queue dans la même transaction que le paiement pour éviter une confirmation partielle. [Mailer](../app/mailers/order_mailer.rb) · [Job transactionnel](../app/jobs/order_mail_delivery_job.rb) · [Tests du checkout commercial](../test/integration/commercial_checkout_connection_test.rb)
- **Remboursement.** Le propriétaire traite les rares remboursements manuellement dans le Dashboard Stripe, y compris lorsqu’une rétractation acceptée l’exige. Un processus Rails dédié serait disproportionné au volume prévu. La trace nécessaire au bilan est inscrite dans les [travaux ultérieurs](ROADMAP.md#5-travaux-ultérieurs). [Note de passation du 3 décembre](passation/SVL-rails_PASSATION.md) · [Traitement des rétractations](TICKET_B10E2_INTEGRATION_LOCALE.md)

## Édition et continuité du site

- Conserver la voix du producteur, le récit de production artisanale et les repères éprouvés au marché. L’accueil présente la vente directe et les contenus pédagogiques avant la boutique. Les fiches mettent l’achat et les informations utiles à portée sur mobile. Les conseils restent visibles et les compositions et recommandations validées sont reprises dans les fiches. [Refonte et fiches](passation/SVL-rails_PASSATION.md) · [Accueil](../app/views/home/index.html.erb) · [Fiches](../app/views/products/show.html.erb)
- Spirathlon® présente une composition de 100 g de spiruline et 10 g d’acérola pour 110 g, et les conseils propres au mélange. C’est le texte retenu dans `c74f1b3`, dans le catalogue et dans la migration. Les simulations de teneur évoquées pendant la revue restent des hypothèses et n’entrent pas dans la fiche. [Catalogue](../db/catalogue_21f.yml) · [Migration](../db/migrate/20261203213000_update_spirathlon_copy.rb) · [Revue avant finalisation](passation/SVL-rails_PASSATION.md)
- Préserver les liens entrants WordPress avec les URL publiques conservées et les redirections permanentes prévues. Réserver l’indexation au domaine commercial en utilisant un noindex ciblé pour l’hôte de revue, selon la configuration. Les commits `c40953f` et `7ff8ba2` portent ces choix. [Routes](../config/routes.rb) · [Middleware](../lib/recipe_noindex.rb) · [Tests SEO](../test/integration/seo_continuity_test.rb)
