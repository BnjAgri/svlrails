# Passation de SVL Rails — 23 décembre 2026

## Reprise commerciale du 23 décembre

Le ticket livraison est intégré à `master` localement. Il couvre le barème, le panier, le checkout, la boutique, la FAQ illustrée et les CGV v7. La FAQ utilise le WebP optimisé. [Ticket livraison](ROADMAP.md#1-livraison-et-argumentaire-commercial)

**Dernière recette locale.** PostgreSQL isolé, 750 tests Rails et 17 112 assertions, puis 35 tests Chrome et 1 151 assertions. Les contrôles portent sur les montants du panier au paiement, le seuil après remise et le lot fidélité. Après les finitions, les tests ciblés de la boutique, de la FAQ et du panier passent. Les captures ont été relues à 390 et 1 440 px. Les fournisseurs ont été simulés pour ce ticket. La réorganisation des documents n’a exécuté aucun test applicatif.

**Prochaine action.** Attendre l’autorisation de publication et de déploiement du ticket livraison. Le checkout reste ouvert selon le dernier état consigné. La feuille de route donne l’ordre des travaux suivants. [Priorités](ROADMAP.md#prochains-tickets-commerciaux)

## Production

Le checkout est ouvert depuis le 12 décembre selon le dernier état consigné. Le dernier déploiement vérifié date du 22 décembre sur le SHA `53cca34de4b2fcccb7dfebf6d6db31f04a79f740`. La CI est verte, la référence Heroku concorde et `HEAD /up` et `HEAD /nous-contacter` répondent 200. Le numéro de release reste à relever lors d’une recette autorisée. [CI](https://github.com/BnjAgri/svlrails/actions/runs/51083806643) · [Cible et procédure de déploiement](ARCHITECTURE.md#hébergement-et-configuration)

### Filtre antispam du contact

Le filtre a été déployé le 22 décembre. La soumission et l’envoi de l’e-mail ont été vérifiés en local. Le contrôle public a porté sur la disponibilité de la page.

### Suivi Sendcloud depuis la fiche admin — 22 décembre

Le correctif de la PR 36 est déployé et testé en local. Il reste à vérifier le rendu en session admin, les mises à jour Sendcloud et les notifications lors d’une recette autorisée. [Recette locale](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#suivi-sendcloud-depuis-la-fiche-admin--22-décembre)

## Points ouverts

- **Première commande réelle.** Le propriétaire a confirmé la commande et l’impression de l’étiquette. Rapprocher le paiement Stripe, le webhook signé, la remise des e-mails, la reprise du point dans Sendcloud, le premier scan et le suivi côté client et admin. [Recette de bout en bout](ROADMAP.md#3-recetter-la-commande-de-bout-en-bout)
- **Incident Locker du 12 décembre.** Le devis a échoué sur Chrome Android en 5G après sélection du Locker vers 20 h 04. Les scénarios locaux simulés passent. La cause reste inconnue. Lors d’un rejeu autorisé, s’arrêter au devis et relever uniquement l’heure, le statut, l’identifiant de requête et le motif technique disponible à la source. [Diagnostic](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#devis-locker-signalé-le-12-décembre-vers-20-h-04)
- **Identifiants exposés.** Les rotations de production sont consignées. La révocation des identifiants locaux exposés reste à confirmer par un relevé de noms et de statuts. [Suivi de l’incident](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#incident-dexposition-des-variables-de-production-du-12-décembre)

Aucune vérification distante ni opération en production n’a été effectuée pendant ces finitions et cette réorganisation documentaire. Les relevés antérieurs détaillés sont consultables au SHA du 22 décembre. [Passation dans Git](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md)
