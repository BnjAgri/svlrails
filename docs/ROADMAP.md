# Feuille de route de SVL Rails

[État de reprise](HANDOVER.md)

## Campagne d’optimisation commerciale

Augmenter les commandes payées, le panier moyen TTC et le chiffre d’affaires TTC par visiteur. Suivre aussi le taux de conversion pour évaluer l’effet des ventes additionnelles. Faciliter le premier achat et le réachat en préservant la marge et la simplicité d’exploitation. Priorité au mobile et au ton du producteur, avec Mondial Relay, la stack Rails et les URL publiques existantes. Les prix, remises, frais de port et contenus réglementés restent soumis à validation. [Référence CRO-00](ARCHITECTURE.md#cro-00--audit-initial-et-référence)

| Ticket | Résultat attendu |
| --- | --- |
| CRO-00 Audit initial et référence | Consigner le parcours, les règles appliquées, les mesures et la référence visuelle locale. |
| CRO-01 Instrumentation Umami | Déployé sur Heroku v90. Le propriétaire a observé `view_shop` dans Umami Cloud. [Événements et rapports](ARCHITECTURE.md#événements-cro-01) |
| CRO-02 Restructuration boutique | Validé et déployé sur Heroku v91. Boutique, FAQ et livraison offerte du lot de quatre sachets dans un panier mixte vérifiées en production. [Boutique et captures](ARCHITECTURE.md#cro-02--boutique) |
| CRO-03 Optimisation accueil | Validé et déployé sur Heroku v93 le 30 décembre 2026 avec l’accord du propriétaire. La comparaison mémoire INFRA-01 est prévue le 3 janvier 2027 avec des fenêtres distinctes par release. [Accueil et captures](ARCHITECTURE.md#cro-03--accueil) |
| CRO-04 Fiches produits | Clarifier les formats, prix, disponibilités et actions d’achat avec les contenus validés. Rappeler la durée et les conditions de conservation ainsi que la provenance de la dernière saison de production. |
| CRO-05 Panier et ventes additionnelles | Rendre le total et le seuil de port lisibles. Évaluer les ajouts utiles avec le panier moyen et la conversion. |
| CRO-06 Checkout | Réduire les abandons identifiés et préserver l’achat invité, le devis et le règlement vérifié. |
| CRO-07 Politique commerciale et livraison | Vérifier les effets des offres et du port sur les achats et la marge avant tout arbitrage tarifaire. |
| CRO-08 SEO et données structurées | Aligner les données publiées avec les pages, les prix et les disponibilités. Préserver les URL historiques. |
| CRO-09 Avis clients | Définir comment recueillir, vérifier et afficher des avis authentiques. |
| CRO-10 Fidélisation | Simplifier le réachat et vérifier ce qui est disponible pour les anciens clients WordPress. |
| CRO-11 Merchant Center et bilan | Évaluer l’usage de Merchant Center et comparer les résultats aux indicateurs de référence. |

## Prochains tickets

### 1. Webhook Sendcloud et confirmation d’expédition

À la prise en charge effective du colis par le transporteur, passer la commande au statut « Expédiée » et envoyer « Votre spiruline est en route ! ». Vérifier l’authenticité du webhook et prévenir les doubles transitions et les doubles envois. Réutiliser le layout email commun et la signature « Benjamin, artisan spirulinier ». Activation et test de connexion confirmés par le propriétaire. Recette du premier scan réel en attente. [Périmètre et activation](SENDCLOUD_WEBHOOK.md)

### 2. Back-office — Gestion des clients

**Ticket validé.** Les comptes administratifs sans achat sont exclus et les indicateurs figurent sur la fiche.

- Ajouter une rubrique « Clients » avec la liste des comptes, leur statut de confirmation, leur date d’inscription et la date de leur dernière commande payée. Permettre la recherche par nom ou email.
- Afficher le nombre de commandes payées, le CA cumulé TTC et le panier moyen TTC. Prévoir le tri des colonnes, l’accès à l’historique des commandes et l’export CSV.
- Distinguer les acheteurs invités. Utiliser les modèles `User` et `Order` existants et compter une seule fois les commandes invitées rattachées à un compte.

### 3. Bilan annuel et export comptable

**Ticket validé et déployé.** Le bilan annuel et l’export CSV sont disponibles dans le back-office. [Recette de production](HANDOVER.md#déploiement-et-recette-du-bilan-annuel)

## Vérifications et décisions restantes

- **Stripe.** Recetter le rapprochement des premiers remboursements et litiges réels dans le bilan annuel.
- **Sendcloud.** Recetter le premier scan transporteur réel et la confirmation d’expédition associée. [Procédure](SENDCLOUD_WEBHOOK.md)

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
