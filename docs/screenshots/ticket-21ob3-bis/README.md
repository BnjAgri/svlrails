# Checkout invité — comparaison 21O-B3 / 21O-B3-bis

Ouvrir ce fichier dans l’aperçu Markdown de VS Code (`Ctrl+Shift+V`), puis les PNG.
Les captures montrent la page complète après confirmation du même devis fictif.

| Format | Avant | Après |
| --- | --- | --- |
| Ordinateur, 1440 px | [1440 × 3176](../ticket-21ob3-revue-visuelle/ordinateur-1440/06-page-complete-confirmee.png) | [checkout-1440.png](checkout-1440.png) |
| Mobile, 390 px | [390 × 4515](../ticket-21ob3-revue-visuelle/mobile-390/06-page-complete-confirmee.png) | [checkout-390.png](checkout-390.png) |

Les vues après proviennent du test navigateur existant, enrichi pour ce ticket.
Capture native Chrome de la page entière, sans redimensionnement de la page ni
retouche de l’image. Le contour visible sur la confirmation est le focus clavier
natif après soumission, pas une décoration ajoutée pour la capture.

Données exclusivement synthétiques : Alice Exemple, `invite@example.test`,
produit « Pot fictif 250 g », deux unités à 30 €, relais fictif. Le code SYSTEMUI
retire un centime : 59,99 € après remise + 3,90 € de port = **63,89 € TTC**, comme
avant. Aucun prix réel, règle commerciale ou service de transport modifié.

Différences à observer : résultat explicite du code, champ et bouton de même
hauteur, total mis en évidence, livraison séparée, destinataire et relais nommés,
espaces légèrement resserrés sur mobile, confirmation sans vocabulaire technique.
Le paiement reste désactivé.

Le [rapport du ticket](../../TICKET_21O_B3_BIS.md) détaille aussi la navigation
native vers les résultats et erreurs, vérifiée avec et sans JavaScript.
