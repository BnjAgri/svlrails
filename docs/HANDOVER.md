# Passation de SVL Rails — 25 décembre 2026

## Dernière recette locale

Le fond gris chaud `#f4f8e8` de l’accueil remplace le vert anis sur « Comment la consommer », « Ma ferme », « Questions » et « Composition ». Les fonds et les raccords avec les bandeaux ont été vérifiés dans Chrome à 390 et 1 440 px avec le CSS servi par Rails. Les tests du gabarit public passent avec 163 assertions sur 3 tests. Le changement est local.

## Production

Le propriétaire confirme le push Heroku du ticket livraison. Le commit correspondant dans le dépôt local est `88877766b96228229a9a38588ef0e65ffb43a465`. Le propriétaire confirme les tarifs de livraison en production. [Ticket livraison](ROADMAP.md#1-livraison-et-argumentaire-commercial)

Le checkout est ouvert depuis la bascule WordPress vers Rails du 12 décembre, selon le dernier état consigné. Le filtre antispam du contact et le lien de suivi Sendcloud dans la fiche admin ont été déployés le 22 décembre. [Historique dans Git](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/HANDOVER.md)

## Reprise

**Webhook Sendcloud.** Le propriétaire confirme l’activation et le succès du test de connexion. La recette du premier scan transporteur réel reste à effectuer. [Procédure](SENDCLOUD_WEBHOOK.md)

**Back-office Clients.** Ticket validé avec les dernières retouches. Recette locale de 26 tests et 307 assertions. Fiche client et référence de commande Rails contrôlées dans Chrome à 390 et 1 440 px avec des données fictives. Reprendre directement le ticket « Bilan annuel et export comptable ». [Priorités](ROADMAP.md)

Le propriétaire confirme la recette réelle de la chaîne de commande, les tarifs de livraison et l’activation d’Umami Cloud avec réception de pages vues et d’ajouts au panier. Le précédent contrôle technique a vérifié que la release Heroku `v82` réutilise le slug de `v81`, déployé depuis `10853c8`. La recette emails n’a relu ni les commandes réelles ni les données Umami.

**Emails transactionnels.** Sur `emails`, maquette validée par le propriétaire. Layout commun appliqué aux emails Devise de confirmation et de réinitialisation, ainsi qu’aux confirmations et accusés clients concernés. Recette locale de 38 tests et 633 assertions, 14 captures Chrome, aucun envoi réel. Diff et présentation validés par le propriétaire. Signature finale « Benjamin, artisan spirulinier », vérifiée en HTML et en texte lors du rejeu de 19 tests mailers et 388 assertions. Le propriétaire a validé le commit `aa86580` et autorisé sa publication et son déploiement. La recette de production se limite aux vérifications sans envoi. Prochain chantier : webhook Sendcloud et confirmation d’expédition automatique. L’expédition reste réservée au ticket Sendcloud avec l’intitulé « Votre spiruline est en route ! ». [Inventaire et présentation](EMAILS_TRANSACTIONNELS.md)

- Le devis Locker signalé le 12 décembre sur Chrome Android en 5G reste à diagnostiquer. Lors d’un rejeu autorisé, s’arrêter au devis et relever l’heure, le statut, l’identifiant de requête et le motif technique disponible. [Relevé de l’incident](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#devis-locker-signalé-le-12-décembre-vers-20-h-04)
- Les rotations des identifiants de production sont consignées. La révocation des identifiants locaux exposés reste à confirmer par un relevé de noms et de statuts. [Suivi de l’incident](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#incident-dexposition-des-variables-de-production-du-12-décembre)
