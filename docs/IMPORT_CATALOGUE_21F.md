# Import du catalogue 21F — Compte rendu d'exécution

## Périmètre

Import approuvé et exécuté uniquement dans l'environnement `development`, base
`svlrails_development`, sur la branche `boutique`. Aucun import en production ou
en test pendant cette opération. Les rapports précédents décrivent la préparation
avant cette autorisation ; ce document consigne l'application effective.

Le plan `docs/catalogue/21f-preview.json` a été comparé à un nouvel aperçu de la
base locale : correspondance exacte avant toute écriture. La même vérification a
été renouvelée sous verrouillage des produits avant application. Le plan original
est conservé comme trace de l'état approuvé avant import.

## Résultat du premier passage

| ID local | Produit | SKU | Prix TTC en centimes | Statut |
| --- | --- | --- | ---: | --- |
| 1 | Paillettes, sachet souple 100 g | SVL-PAIL-S100 | 1750 | Inactif |
| 2 | Comprimés 100 g | SVL-COMP-100 | 2250 | Inactif |
| 3 | Spirathlon®, sachet 110 g | SVL-SPIRATHLON-110 | 2500 | Inactif |
| 4 | Paillettes, pot rigide PEHD alimentaire 250 g | SVL-PAIL-P250 | 3950 | Inactif |

Le produit ID 1 est conservé avec ses associations. Son nom commercial devient
« Spiruline en paillettes — sachet souple 100 g », son slug devient
`spiruline-paillettes-sachet-100g`, son SKU est renseigné avec `SVL-PAIL-S100`,
son poids net avec 100 g et son conditionnement avec « Sachet souple ».
Il est désactivé conformément au plan ; son prix reste 1750 centimes.
Les autres attributs non prévus par le plan sont préservés, hors horodatage de
mise à jour normal. Les produits ID 2, 3 et 4 sont créés. Aucun produit supprimé.

Exactement quatre produits sont présents après l'import. Ils restent tous
inactifs tant que leurs fiches commerciales ne sont pas finalisées.
Le Duo reste deux pots de 250 g pour 79 € TTC, sans référence indépendante.

## Second passage et contrôles

Le même plan a été appliqué une deuxième fois via l'importeur existant :

- Aucune création, mise à jour ou suppression supplémentaire.
- Tous les attributs des quatre produits, horodatages compris, identiques au
  résultat du premier passage.
- Les deux commandes existantes et leur unique ligne de commande sont
  strictement inchangées, montants et snapshots compris.
- La ligne de commande ID 1 reste associée au produit ID 1 ; aucune règle de prix
  n'était associée à ce produit avant l'opération et aucune n'a été ajoutée.
- Toutes les données Order, OrderItem, PricingRule, CheckoutAttempt et
  StripePaymentIncident ont été comparées avant/après et sont identiques.

Les deux passages et leurs contrôles ont été englobés dans une transaction : une
anomalie aurait provoqué le rollback de l'ensemble. Après commit PostgreSQL,
une relecture a confirmé les produits obtenus et l'absence de changement des
données protégées. Le résultat local d'exécution est conservé dans
`/tmp/svl-catalogue21f-import-result.json` à titre de trace temporaire.

Aucun changement de code, de Stripe, du panier, du checkout, des webhooks, des
livraisons ou des promotions. Aucun test applicatif supplémentaire nécessaire
pour cette opération de données et ce compte rendu ; les vérifications décrites
ci-dessus ont été effectuées sur la base development. `git diff --check` réussi
pour le document.

Ce commit versionne le compte rendu ; les données PostgreSQL locales ne sont pas
stockées dans Git. Aucun import supplémentaire n'est déclenché par ce document.
