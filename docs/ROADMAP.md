# Feuille de route de SVL Rails

Les ventes en ligne sont très faibles depuis la migration WordPress vers Rails. Après le changement de tarifs de livraison, la priorité commerciale est de mesurer où les visiteurs quittent le parcours d’achat. [État de reprise](HANDOVER.md)

## Prochains tickets commerciaux

### 1. Livraison et argumentaire commercial

**Vérifié par le propriétaire.** Tarifs de livraison confirmés sur le site. [Passation](HANDOVER.md#reprise)

### 2. Mesure d’audience et analyse de la conversion

**Activé et vérifié par le propriétaire.** Umami Cloud reçoit les pages vues et les ajouts au panier. Suivre les rapports, l’export avant six mois et les écarts entre entonnoir et paiements vérifiés dans Rails. [Rapports](ARCHITECTURE.md#mesure-daudience-umami)

### 3. Recetter la commande de bout en bout

**Recette réelle confirmée par le propriétaire.** [Passation](HANDOVER.md#reprise)

### 4. Vérifications et décisions restantes

- **Contenu et points de vente.** Rapprocher la teneur en vitamine C de Spirathlon® de l’étiquetage. Confirmer les revendeurs actifs, les adresses et les repères Mapbox sur mobile et ordinateur. Vérifier que la liste et les itinéraires restent accessibles si la carte échoue, ainsi que les redirections des anciennes entrées.
- **Continuité WordPress.** Vérifier l’article historique « Protéines », ses deux redirections et sa présence dans le sitemap. Suivre l’indexation et arbitrer la destination des anciens chemins `/category/alimentation/` et `/spiruline-proteine/`. [Inventaire et contrôles](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#bascule-du-domaine-et-ouverture-du-checkout)
- **Compte, newsletter et PWA.** Vérifier la reprise d’un ancien point de livraison auprès de Sendcloud, la remise des messages Devise et du reçu, l’hôte de leurs liens et de ceux de l’export newsletter, puis le lancement de la PWA depuis le domaine final sur iPhone et Android.
- **Back-office et suivi technique.** Rejouer les parcours admin restés en recette locale et les vérifications de sécurité encore ouvertes sur la cible lors d’une recette autorisée. Recetter la libération des réservations abandonnées avant d’activer des codes promotionnels à quota ou à usage unique. [Recette admin et audit](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#back-office--recette-locale-du-11-décembre)
- **Fournisseurs.** Suivre les libellés du widget Sendcloud et de la carte Mapbox signalés lors de la recette. [Relevé des écarts](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#suivi-fournisseur-en-parallèle)

## Emails et expédition

- **Harmoniser les emails clients.** Maquette validée, intégration et recette locale terminées. Diff et présentation validés. Fusion et publication en attente d’autorisation. [Inventaire et proposition](EMAILS_TRANSACTIONNELS.md)
- **Automatiser la confirmation d’expédition.** Lors du prochain ticket Sendcloud, définir l’événement de prise en charge, le rapprochement avec la commande, la transition et la prévention des doublons. Intitulé client retenu « Votre spiruline est en route ! » et signature « Benjamin, artisan spirulinier ». [Parcours historique](EMAILS_TRANSACTIONNELS.md#futur-webhook-sendcloud)

## 5. Travaux ultérieurs

- Améliorer le back-office selon les besoins observés pendant les premières commandes.
- Préparer un export des commandes et de la TVA pour le bilan annuel, avec une trace des remboursements manuels Stripe.
- Remplacer les visuels provisoires des lots quand les photos sont disponibles.

## Historique

Bascule WordPress vers Rails et ouverture du checkout le 12 décembre. Filtre antispam du contact et suivi Sendcloud dans la fiche admin déployés le 22 décembre. Push Heroku du ticket livraison confirmé par le propriétaire. [Ancienne feuille de route et recettes](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md)
