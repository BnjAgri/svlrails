# Décisions définitives du propriétaire — Référence pour 22E1

26 octobre 2026 — Spiruline Ventoux Luberon.
Source : décisions explicites du propriétaire dans la conversation, après 22C.

**Ce document prévaut sur les propositions contraires des rapports 22A et 22C.**
Ces rapports restent conservés comme historique, sans réécriture. La dernière
décision du propriétaire sur la Corse remplace également sa première consigne
de gestion manuelle : **la Corse appartient au parcours standard de commande**.

## 1. Décisions acquises

| Sujet | Décision définitive |
| --- | --- |
| Enveloppes E/5 et G/7 | Acceptées pour l’exploitation par le propriétaire. Ne plus demander de validation écrite au transporteur et ne plus maintenir de blocage de lancement à ce titre. Les incidents éventuels seront traités à leur survenue. |
| Point Relais / Locker Mondial Relay | 3,90 € TTC sous 60 € de produits après remise ; gratuit dès 60 €, seuil inclus. |
| Livraison à domicile | Obligatoire dès l’ouverture commerciale, 8,90 € TTC, sans seuil de gratuité. Raccorder une prestation réelle disponible dans l’intégration Sendcloud existante. |
| Corse | Même parcours client, mêmes modes de livraison, mêmes prix TTC et tarifs de port que le continent ; aucun supplément, aucune commande manuelle. |
| Fiscalité Corse | Appliquer 2,10 % aux denrées alimentaires éligibles livrées en Corse, en conservant les prix TTC. Adapter au minimum l’alimentation du calcul fiscal existant. |
| Paiement et logistique | Même checkout Stripe et même intégration Sendcloud pour continent et Corse, avec disponibilité effective du service sélectionné. |
| Transporteur — précision du 27 octobre 2026 | Mondial Relay exclusivement pour Point Relais, Locker et domicile. Aucun autre transporteur sans accord explicite ; si aucune offre Home compatible n’est accessible, arrêter ce raccordement et documenter le blocage. |
| Architecture | Aucun sous-système Corse, grille commerciale spécifique, workflow supplémentaire ou réécriture du moteur logistique. |

L’acceptation d’exploitation des enveloppes est une décision acquise ; elle ne
doit pas redevenir une demande d’autorisation dans les tickets suivants.

## 2. Périmètre du futur ticket 22E1

Réutiliser les services existants de destination, sélection, devis, calcul
commercial, snapshots, préparation Stripe et transmission Sendcloud.

- Vérifier puis raccorder une prestation réelle de livraison à domicile,
  compatible avec le compte Sendcloud, le colis et la destination. La présence
  d’un tarif commercial ou d’un drapeau de configuration ne prouve pas cette
  disponibilité. Ne pas remplacer `UnverifiedHome` par une autorisation fictive.
- Proposer domicile et Point Relais / Locker dans le même parcours standard,
  en France continentale comme en Corse. Conserver les contrôles ordinaires
  d’adresse, de service sélectionné et de disponibilité transporteur.
- Retirer les refus artificiels de la Corse dans les politiques et les
  vérifications d’adresse/relais, ainsi que les libellés « Corse non desservie »
  ou les invitations à commander manuellement.
- Les codes `2A`/`2B` désignent les départements : ne pas exclure les adresses
  corses dont les codes postaux commencent par `20`. Utiliser la destination
  résolue côté serveur déjà disponible pour déterminer la fiscalité, sans
  accepter un taux ou un département fourni librement par le navigateur.
- Fournir le taux territorial approprié au calculateur existant, sans dupliquer
  le calcul des prix, des remises ou du transport. Vérifier également le
  traitement fiscal du port accessoire et les arrondis après remise.
- Figer destination, mode/service, prix, remise, port, taux et ventilations dans
  les snapshots des nouvelles commandes. Préserver les commandes historiques
  et les garanties existantes de concurrence et d’idempotence.

Une indisponibilité effective du service sélectionné reste un motif de refus
ordinaire, pour toute destination. Elle ne doit pas devenir une exclusion
générale de la Corse ni être masquée par une configuration déclarative. Si
aucune prestation Home compatible n’est disponible, documenter le résultat
concret ; l’exigence Home pour l’ouverture reste à satisfaire.

## 3. Recette attendue

Tester le parcours client complet pour les deux modes, sur le continent et en
Corse : **choix du mode → adresse → sélection/vérification du service → devis →
port et TVA → commande → cohérence de la requête Stripe → transmission Sendcloud**.

| Destination | Mode | Port si produits après remise < 60 € | Port dès 60 € | TVA des denrées éligibles |
| --- | --- | ---: | ---: | ---: |
| France continentale | Point Relais / Locker | 3,90 € TTC | 0 € | 5,5 % |
| France continentale | Domicile | 8,90 € TTC | 8,90 € TTC | 5,5 % |
| Corse-du-Sud, département 2A | Point Relais / Locker | 3,90 € TTC | 0 € | 2,10 % |
| Corse-du-Sud, département 2A | Domicile | 8,90 € TTC | 8,90 € TTC | 2,10 % |
| Haute-Corse, département 2B | Point Relais / Locker | 3,90 € TTC | 0 € | 2,10 % |
| Haute-Corse, département 2B | Domicile | 8,90 € TTC | 8,90 € TTC | 2,10 % |

La recette doit couvrir notamment :

- Les bornes 59,99 / 60 / 60,01 € après remise, une promotion faisant repasser
  le panier sous le seuil, le Duo et un panier à plusieurs références.
- Les adresses corses des deux départements, un Point Relais et un Locker,
  ainsi qu’une livraison à domicile ; mêmes prix TTC à panier/mode identiques.
- Les enveloppes E/5 et G/7 dans leur utilisation prévue, avec les mesures et
  règles d’emballage existantes.
- Un service réellement indisponible, une adresse invalide et un changement de
  mode/adresse invalidant le devis ou la sélection précédente.
- `HT + TVA = TTC`, somme des lignes après remise + port = total de commande,
  et montant Stripe égal au total historisé, sans ajout de taxe ou remise Stripe.
- Les snapshots fiscaux correspondant à la destination de livraison, leur
  stabilité après modification du catalogue et la conservation des centimes.
- Le destinataire et le mode transmis à Sendcloud : adresse de domicile pour
  Home, point réellement choisi pour relais/Locker, sans conversion silencieuse.
- Les vrais formulaires avec CSRF actif, la propriété de la commande, les
  reprises et l’absence de doublons de commande/paiement/transmission.

## 4. État de prise en compte

Les décisions et critères ci-dessus sont consignés pour le futur raccordement
22E1. Ils remplacent les préconisations d’exclusion ou de gestion manuelle de la
Corse, de lancement sans Home et de validation écrite des enveloppes comme
préalable au lancement.

Cette consignation ne réalise pas le raccordement : aucun service fournisseur
n’a été appelé, aucun code métier, taux configuré ou snapshot historique n’a été
modifié. Le checkout public reste fermé ; aucune vente, émission Stripe live,
transmission Sendcloud, notification réelle ou déploiement n’est déclenché ici.
