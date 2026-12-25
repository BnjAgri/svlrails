# Feuille de route de SVL Rails

[État de reprise](HANDOVER.md)

## Prochains tickets

### 1. Webhook Sendcloud et confirmation d’expédition

À la prise en charge effective du colis par le transporteur, passer la commande au statut « Expédiée » et envoyer « Votre spiruline est en route ! ». Vérifier l’authenticité du webhook et prévenir les doubles transitions et les doubles envois. Réutiliser le layout email commun et la signature « Benjamin, artisan spirulinier ». Activation et test de connexion confirmés par le propriétaire. Recette du premier scan réel en attente. [Périmètre et activation](SENDCLOUD_WEBHOOK.md)

### 2. Back-office — Gestion des clients

**Ticket validé.** Les comptes administratifs sans achat sont exclus et les indicateurs figurent sur la fiche.

- Ajouter une rubrique « Clients » avec la liste des comptes, leur statut de confirmation, leur date d’inscription et la date de leur dernière commande payée. Permettre la recherche par nom ou email.
- Afficher le nombre de commandes payées, le CA cumulé TTC et le panier moyen TTC. Prévoir le tri des colonnes, l’accès à l’historique des commandes et l’export CSV.
- Distinguer les acheteurs invités. Utiliser les modèles `User` et `Order` existants et compter une seule fois les commandes invitées rattachées à un compte.

### 3. Bilan annuel et export comptable

**En cours sur `annual-report`.** Implémentation locale et recette terminées, soumises à validation avant commit. Clé Stripe dédiée à configurer après validation. [État de reprise](HANDOVER.md#bilan-annuel--étude-locale-du-25-décembre-2026)

Synthétiser les commandes payées, le CA HT et TTC, la TVA collectée et les frais de livraison. Retracer les remboursements Stripe manuels et produire un export CSV. Réutiliser les calculs existants lorsqu’ils conviennent au bilan.

## Vérifications et décisions restantes

- **Mesure d’audience.** Suivre les rapports, l’export avant six mois et les écarts entre entonnoir et paiements vérifiés dans Rails. [Rapports](ARCHITECTURE.md#mesure-daudience-umami)
- **Contenu et points de vente.** Rapprocher la teneur en vitamine C de Spirathlon® de l’étiquetage. Confirmer les revendeurs actifs, les adresses et les repères Mapbox sur mobile et ordinateur. Vérifier que la liste et les itinéraires restent accessibles si la carte échoue, ainsi que les redirections des anciennes entrées.
- **Continuité WordPress.** Vérifier l’article historique « Protéines », ses deux redirections et sa présence dans le sitemap. Suivre l’indexation et arbitrer la destination des anciens chemins `/category/alimentation/` et `/spiruline-proteine/`. [Inventaire et contrôles](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#bascule-du-domaine-et-ouverture-du-checkout)
- **Compte, newsletter et PWA.** Vérifier la reprise d’un ancien point de livraison auprès de Sendcloud, la remise des messages Devise et du reçu, l’hôte de leurs liens et de ceux de l’export newsletter, puis le lancement de la PWA depuis le domaine final sur iPhone et Android.
- **Back-office et suivi technique.** Rejouer les parcours admin restés en recette locale et les vérifications de sécurité encore ouvertes sur la cible lors d’une recette autorisée. Recetter la libération des réservations abandonnées avant d’activer des codes promotionnels à quota ou à usage unique. [Recette admin et audit](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#back-office--recette-locale-du-11-décembre)
- **Fournisseurs.** Suivre les libellés du widget Sendcloud et de la carte Mapbox signalés lors de la recette. [Relevé des écarts](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md#suivi-fournisseur-en-parallèle)

## Travaux ultérieurs

- Améliorer le back-office selon les besoins observés pendant les premières commandes.
- Remplacer les visuels provisoires des lots quand les photos sont disponibles.

## Historique

Le 25 décembre, le fond des quatre pages éditoriales a été harmonisé avec le gris chaud de l’accueil et vérifié en local. [Recette](HANDOVER.md#dernière-recette-locale)

Bascule WordPress vers Rails et ouverture du checkout le 12 décembre. Filtre antispam du contact et suivi Sendcloud dans la fiche admin déployés le 22 décembre. Push Heroku du ticket livraison confirmé par le propriétaire. [Ancienne feuille de route et recettes](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/ROADMAP.md)
