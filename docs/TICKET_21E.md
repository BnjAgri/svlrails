# Ticket 21E — Référence commerciale et recommandations d'architecture

Catalogue actualisé selon le correctif commercial avant import : quatre références,
avec le pot PEHD alimentaire comme unique conditionnement de paillettes de 250 g.
Voir `docs/CORRECTIF_CATALOGUE_21F.md` et l'aperçu à quatre références associé.

Informations confirmées par le propriétaire le 14 octobre 2026. Ce document
complète l'audit du catalogue 21A. Il définit la référence commerciale à intégrer
lors d'un futur ticket d'implémentation ; il ne décrit pas un catalogue déjà chargé
en production ou en développement.

## Catalogue confirmé

Tous les prix ci-dessous sont TTC, hors frais de port. La TVA applicable aux
quatre références est de 5,5 %.

| Référence | Conditionnement | Prix TTC | Valeur cible de `price_cents` | TVA |
| --- | --- | ---: | ---: | ---: |
| Spiruline en paillettes | 100 g | 17,50 € | 1750 | 5,5 % |
| Spiruline en paillettes, pot rigide PEHD alimentaire | 250 g | 39,50 € | 3950 | 5,5 % |
| Spiruline en comprimés | 100 g | 22,50 € | 2250 | 5,5 % |
| Spirathlon® | 110 g | 25,00 € | 2500 | 5,5 % |

Ces valeurs lèvent l'ambiguïté commerciale HT/TTC relevée dans l'audit 21A :
`Product.price_cents` doit représenter un prix TTC en centimes d'euro. Elles
n'autorisent pas une mise à jour immédiate des enregistrements existants.

## Composition confirmée du Spirathlon®

- 100 g de spiruline.
- 10 g d'acérola titré à 18 % de vitamine C.
- Poids total : 110 g.

Le titrage de 18 % décrit l'acérola fourni, pas une teneur de 18 % en vitamine C du
produit final. Ne pas en déduire de nouvelle allégation nutritionnelle ou de santé.

La homepage contient encore la formulation « associée à 10 % d'acérola ». La
recette confirmée est de 10 g pour 110 g de produit fini : cette formulation ne
doit donc pas être interprétée comme 10 % de la masse finale. Faire clarifier sa
base de calcul ou sa rédaction avant une future correction éditoriale. Aucun
texte public n'est modifié dans ce ticket documentaire.

## Architecture recommandée pour l'implémentation

1. Conserver une référence achetable distincte pour chaque conditionnement, avec
   son propre prix TTC. Quatre Product simples suffisent ; pas de moteur de
   variantes nécessaire à ce stade. Valider les correspondances avec les produits
   existants avant de créer ou modifier des références, sans supprimer leur
   historique de commande. Les slugs/SKU restent à fixer explicitement.
2. Garder `price_cents` et `OrderItem.unit_price_cents` en TTC. Le prix unitaire de
   commande demeure un snapshot figé. Ne pas convertir les prix stockés en HT ni
   ajouter une seconde fois 5,5 % lors du paiement.
3. Documenter et représenter le taux de TVA sans flottants, par exemple 550 points
   de base pour 5,5 %. Prévoir un snapshot du taux et des montants fiscaux sur les
   lignes de commande lorsque la ventilation est implémentée, pour ne pas
   recalculer l'historique depuis un produit modifié.
4. Définir avant codage la règle d'arrondi et de ventilation HT/TVA depuis les prix
   TTC : calcul par ligne ou autre méthode validée, remise éventuelle et contrôle
   des centimes. Ce document ne fixe ni montants HT arrondis ni nouvelle règle de
   calcul. Le taux de 5,5 % confirmé concerne les quatre produits ; le traitement
   fiscal des frais de livraison reste à préciser séparément.
5. Présenter un prix explicite, par exemple « 17,50 € TTC », avec conditionnement
   lisible et mention « hors frais de livraison » dans la future boutique. Afficher
   séparément sous-total produits TTC, frais de livraison et total à payer avant
   la redirection vers Stripe, sans promesse de livraison gratuite.
6. Conserver `shipping_cents` comme montant de livraison séparé du prix produit.
   Les tarifs, seuils et modes de livraison ne sont pas encore confirmés ici.
   Prévoir leur calcul côté serveur et leur snapshot avant paiement, sans les
   intégrer artificiellement dans `Product.price_cents`.
7. Adapter ensemble, lors du futur ticket livraison, les totaux, les paramètres
   Stripe et la vérification du montant des webhooks. Aujourd'hui le checkout
   applique zéro frais et Stripe refuse les frais non nuls : cette confirmation
   commerciale ne constitue pas une intégration de la livraison payante.
8. Préserver l'idempotence 21D : une répétition de tentative retrouve les prix et
   montants déjà enregistrés, même après une mise à jour du catalogue. Les
   protections d'annulation et la traçabilité 21C restent inchangées.

## Ordre proposé et points restant à confirmer

- Rapprocher les quatre références avec les données existantes et fixer leurs
  identifiants, descriptions, photos, poids d'expédition et disponibilité.
- Définir la ventilation fiscale, ses arrondis et le traitement de la livraison.
- Implémenter ensuite l'administration et le chargement contrôlé des quatre
  références approuvées, avec tests des prix TTC et de l'historisation.
- Afficher les prix TTC et conditionnements dans la boutique ; intégrer ensuite
  la livraison séparée et les montants Stripe cohérents avant son activation.

## Périmètre de cette mise à jour

Documentation uniquement. Aucun changement des prix, de PostgreSQL, des seeds,
des modèles, des vues publiques ou du calcul du checkout. Aucun paiement réel.
Les suites Rails ne sont pas exécutées pour cette modification documentaire ;
`git diff --check` est le contrôle approprié.
