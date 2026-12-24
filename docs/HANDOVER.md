# Passation de SVL Rails — 24 décembre 2026

## Production

Le propriétaire confirme le push Heroku du ticket livraison. Le commit correspondant dans le dépôt local est `88877766b96228229a9a38588ef0e65ffb43a465`. La release active et le rendu sur le site restent à vérifier. [Ticket livraison](ROADMAP.md#1-livraison-et-argumentaire-commercial)

Le checkout est ouvert depuis la bascule WordPress vers Rails du 12 décembre, selon le dernier état consigné. Le filtre antispam du contact et le lien de suivi Sendcloud dans la fiche admin ont été déployés le 22 décembre. [Historique dans Git](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/HANDOVER.md)

## Reprise

**Mesure d’audience.** Diff validé par le propriétaire. Recette initiale de 103 tests incluant la suite système boutique. Recette de revue de 101 tests avec les contrôles supplémentaires d’activation et de référent, sans rejouer cette suite boutique. `public_suffix` 7.0.5 est maintenant déclaré dans le bundle de production et le tableau de bord admin propose « Statistiques ». Pour activer, le propriétaire crée le compte et le site Umami Hobby en région UE, valide la conformité puis autorise la configuration de `UMAMI_WEBSITE_ID` et la vérification des rapports. [Configuration](ARCHITECTURE.md#mesure-daudience-umami)

- Lors d’une recette autorisée, relever la release Heroku et le SHA actif, puis vérifier les tarifs et les estimations de livraison sur mobile et ordinateur. Les tests Rails et Chrome du ticket sont passés en local avec les fournisseurs simulés. [Critères de recette](ROADMAP.md#1-livraison-et-argumentaire-commercial)
- Le propriétaire a confirmé la première commande réelle et l’impression de l’étiquette. Rapprocher le paiement, les e-mails et le suivi jusqu’au premier scan. [Recette de bout en bout](ROADMAP.md#3-recetter-la-commande-de-bout-en-bout)
- Le devis Locker signalé le 12 décembre sur Chrome Android en 5G reste à diagnostiquer. Lors d’un rejeu autorisé, s’arrêter au devis et relever l’heure, le statut, l’identifiant de requête et le motif technique disponible. [Relevé de l’incident](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#devis-locker-signalé-le-12-décembre-vers-20-h-04)
- Les rotations des identifiants de production sont consignées. La révocation des identifiants locaux exposés reste à confirmer par un relevé de noms et de statuts. [Suivi de l’incident](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#incident-dexposition-des-variables-de-production-du-12-décembre)
