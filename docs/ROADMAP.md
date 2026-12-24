# Feuille de route de SVL Rails

Les ventes en ligne sont très faibles depuis la migration WordPress vers Rails. Après le changement de tarifs de livraison, la priorité commerciale est de mesurer où les visiteurs quittent le parcours d’achat. [État de reprise](HANDOVER.md)

## Prochains tickets commerciaux

### 1. Livraison et argumentaire commercial

**Push Heroku confirmé par le propriétaire. Recette en production à faire.** Le ticket couvre le barème, les estimations du panier, la mise en avant du retrait, la FAQ illustrée et les CGV v7. [Passation](HANDOVER.md#production)

Sur mobile et ordinateur, rapprocher les tarifs annoncés en boutique, les estimations du panier et les devis du checkout pour les trois modes. Vérifier le domicile à 5,90 €, le Point Relais et le Locker à 3,50 € et leur gratuité dès 60 € après remise. Contrôler les paniers sous le seuil et au seuil, le lot fidélité seul avec port offert et le panier mixte au barème habituel. Utiliser Stripe test pour tout rejeu de paiement. [Règles de livraison](DECISIONS.md#livraison-et-calcul-commercial)

### 2. Mesure d’audience et analyse de la conversion

**Arbitrage à rendre avant intégration.** Matomo Cloud en mode CNIL (dès 22 € HT/mois) couvre l’audience et la navigation dans le périmètre de l’exemption, sous réserve de valider la configuration. Umami Cloud Hobby (0 $, un site, 100 000 événements par mois, six mois d’historique) couvre les campagnes UTM et les entonnoirs si cette mesure est soumise au consentement. [Cadre CNIL](https://www.cnil.fr/fr/cookies-solutions-pour-les-outils-de-mesure-daudience) · [Mode CNIL de Matomo](https://matomo.org/faq/how-to/how-do-i-configure-matomo-without-tracking-consent-for-french-visitors-cnil-exemption/) · [Tarifs Matomo](https://fr.matomo.org/pricing/) · [Tarifs Umami](https://umami.is/pricing)

Garder les paiements vérifiés dans Rails comme référence. Distinguer les volumes d’événements, les abandons observés dans l’entonnoir et l’attribution des ventes. Après deux semaines puis un mois de collecte, présenter les résultats et les limites dues au faible trafic, aux provenances inconnues et, le cas échéant, au consentement.

### 3. Recetter la commande de bout en bout

Lors d’une recette autorisée, rapprocher sur la première commande réelle le paiement Stripe, le webhook signé, le retour client et la remise des e-mails au client et au vendeur. Vérifier que Sendcloud reprend le point choisi, puis contrôler le premier scan et le suivi côté client et admin, y compris les mises à jour Sendcloud et leurs notifications. [Premier état consigné](HANDOVER.md#reprise)

### 4. Vérifications et décisions restantes

- **Contenu et points de vente.** Rapprocher la teneur en vitamine C de Spirathlon® de l’étiquetage. Confirmer les revendeurs actifs, les adresses et les repères Mapbox sur mobile et ordinateur. Vérifier que la liste et les itinéraires restent accessibles si la carte échoue, ainsi que les redirections des anciennes entrées.
- **Continuité WordPress.** Vérifier l’article historique « Protéines », ses deux redirections et sa présence dans le sitemap. Suivre l’indexation et arbitrer la destination des anciens chemins `/category/alimentation/` et `/spiruline-proteine/`. [Inventaire et contrôles](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#bascule-du-domaine-et-ouverture-du-checkout)
- **Compte, newsletter et PWA.** Vérifier la reprise d’un ancien point de livraison auprès de Sendcloud, la remise des messages Devise et du reçu, l’hôte de leurs liens et de ceux de l’export newsletter, puis le lancement de la PWA depuis le domaine final sur iPhone et Android.
- **Back-office et suivi technique.** Rejouer les parcours admin restés en recette locale et les vérifications de sécurité encore ouvertes sur la cible lors d’une recette autorisée. Recetter la libération des réservations abandonnées avant d’activer des codes promotionnels à quota ou à usage unique. [Recette admin et audit](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#back-office--recette-locale-du-11-décembre)
- **Fournisseurs.** Suivre les libellés du widget Sendcloud et de la carte Mapbox signalés lors de la recette. [Relevé des écarts](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#suivi-fournisseur-en-parallèle)

## 5. Travaux ultérieurs

- Améliorer le back-office selon les besoins observés pendant les premières commandes.
- Préparer un export des commandes et de la TVA pour le bilan annuel, avec une trace des remboursements manuels Stripe.
- Remplacer les visuels provisoires des lots quand les photos sont disponibles et revoir la présentation du mail de confirmation.

## Historique

Bascule WordPress vers Rails et ouverture du checkout le 12 décembre. Filtre antispam du contact et suivi Sendcloud dans la fiche admin déployés le 22 décembre. Push Heroku du ticket livraison confirmé par le propriétaire. [Ancienne feuille de route et recettes](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md)
