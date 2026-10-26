# Ticket 22C — Règles fiscales et commerciales

26 octobre 2026 — branche `preproduction`, base Git `b9b5441` avec le travail
22B déjà présent et conservé. **Audit et proposition uniquement.**

## 1. Conclusion et portée

**Retenir les quatre prix TTC et la TVA à 5,5 % pour les ventes continentales
décrites est cohérent avec la pratique déclarée et les sources examinées.**
L’acérola ne justifie pas, à elle seule, de changer le taux de Spirathlon.
Le marqueur `pending_validation` ne démontre pas une anomalie fiscale et
l’intervention d’un expert-comptable n’est pas un préalable imposé.

Pour l’ouverture : Point Relais / Locker, 3,90 € sous 60 € de produits après
remise, gratuit dès 60 € ; domicile indisponible. **La Corse est desservie par
Mondial Relay, mais n’entre pas aujourd’hui dans le fonctionnement Rails standard.**
Pour environ deux commandes annuelles, proposer une prise en charge manuelle
au même prix client, avec le traitement fiscal territorial approprié (§4).

Classements employés : **Validé techniquement** = comportement vérifié ;
**Conforme à la pratique déclarée** = déclaration de l’exploitant et cohérence
avec les sources ; **À confirmer juridiquement ou opérationnellement** = pièce
ou choix précis restant ; **Correction nécessaire** = écart identifié.

Sources publiques consultées le 26 octobre 2026. Aucun compte fournisseur,
paiement, envoi, email, migration ou donnée historique n’a été modifié.

## 2. Produits et TVA

L’exploitant déclare appliquer 5,5 % depuis quinze ans et gérer lui-même sa
fiscalité. Le BOFiP vise les denrées et compléments ayant une fonction
nutritionnelle, y compris les présentations en comprimés/poudre. Les médicaments
et certaines catégories expressément exclues suivent d’autres règles.
[BOI-TVA-LIQ-30-10-10, §10–20 et 270–280, version 19/11/2025](https://bofip.impots.gouv.fr/bofip/2033-PGP.html/identifiant=BOI-TVA-LIQ-30-10-10-20251119).
Le critère nutritionnel est également explicité par la
[CJUE, C-331/19, arrêt du 01/10/2020](https://eur-lex.europa.eu/legal-content/FR/ALL/?uri=CELEX:62019CJ0331).

| Produit / SKU | TTC | TVA continent proposée | Qualification et classement |
| --- | ---: | ---: | --- |
| Paillettes 100 g — `SVL-PAIL-S100` | 17,50 € | 5,5 % | Spiruline alimentaire ; conforme à la pratique déclarée |
| Pot paillettes 250 g — `SVL-PAIL-P250` | 39,50 € | 5,5 % | Même denrée, conditionnement différent ; conforme à la pratique déclarée |
| Comprimés 100 g — `SVL-COMP-100` | 22,50 € | 5,5 % | Présentation nutritionnelle en comprimés ; conforme à la pratique déclarée |
| Spirathlon 110 g — `SVL-SPIRATHLON-110` | 25,00 € | 5,5 % | Mélange alimentaire spiruline/acérola ; conforme à la pratique déclarée |

**Déduction appliquée aux produits décrits**, sans certification de leurs
étiquettes : aucun élément examiné ne les classe comme médicament, confiserie
ou produit sans fonction nutritionnelle. Le catalogue décrit Spirathlon comme
100 g de spiruline + 10 g d’acérola titré à 18 % de vitamine C. Cette composition
ne crée pas de motif identifié de TVA à 20 %. Faire simplement confirmer par
l’exploitant que la composition/présentation effectivement vendue correspond.

Le Duo est **deux unités de `SVL-PAIL-P250`, 79 € TTC**, sans SKU ni réduction
automatique supplémentaire. Les quatre montants concordent entre
`db/catalogue_21f.yml`, les références fiscales configurées et les scénarios
de tests du catalogue/calculateur/Stripe. Le modèle `Product` stocke le TTC en
centimes ; il ne contient pas de seconde grille de prix de lancement.

**Transport accessoire :** pour cette vente de denrées livrées par le vendeur,
retenir 5,5 % sur le port continental facturé, après confirmation que l’exploitant
ne vend pas une prestation autonome de transport. Une ligne de port séparée ou
la TVA figurant sur la facture du transporteur ne change pas ce raisonnement.
Les remises directement consenties réduisent la base imposable.
[CGI, article 267, I-2° et II-1°](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000042910064/),
[BOI-TVA-BASE-10-20-10, §140–150](https://bofip.impots.gouv.fr/export/pdf/10477).
Les accessoires suivent le traitement de l’opération principale :
[BOI-TVA-LIQ-10, §25](https://bofip.impots.gouv.fr/bofip/1380-PGP.html/identifiant=BOI-TVA-LIQ-10-20250514).
Le cadre européen inclut également transport accessoire et réductions de prix :
[directive 2006/112/CE, articles 78–79](https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=celex:02006L0112-20220406).

La fiche 21J conserve son ancien libellé « faire valider par le comptable » comme
historique. La recommandation 22C le remplace par une décision documentée de
l’exploitant, avec les sources et les caractéristiques réelles des produits.
Une question ciblée au SIE reste possible si ces caractéristiques diffèrent ;
aucun changement de régime fiscal n’est proposé.

## 3. Calculs, remises, snapshots et Stripe

**Validé techniquement.** `CommercialMoney` utilise les centimes entiers et un
arrondi au plus proche, demi supérieur. `CalculateCommercialCheckout` répartit
la remise entre les lignes selon leurs TTC bruts, conserve les centimes par la
méthode des plus forts restes, puis extrait le HT sur chaque ligne complète
après remise : `HT = arrondi(TTC_net × 10000 / (10000 + taux_bps))` ;
`TVA = TTC_net − HT`. Le port est traité séparément, puis les composantes sont
additionnées par taux. Plusieurs références à 5,5 % ne créent pas de difficulté
de taux mixtes ; les futurs produits d’un autre taux seraient à examiner alors.

Exécutions pures du code existant, sans Rails/ActiveRecord ni HTTP ; HT/TVA du
tableau incluent le port et suivent les arrondis par ligne :

| Panier / remise | Produits après remise | Port | Total TTC | HT | TVA |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 paillettes 100 g | 17,50 € | 3,90 € | 21,40 € | 20,29 € | 1,11 € |
| 1 comprimés 100 g | 22,50 € | 3,90 € | 26,40 € | 25,03 € | 1,37 € |
| 1 Spirathlon | 25,00 € | 3,90 € | 28,90 € | 27,40 € | 1,50 € |
| 1 pot 250 g | 39,50 € | 3,90 € | 43,40 € | 41,14 € | 2,26 € |
| Duo, aucune remise | 79,00 € | 0 € | 79,00 € | 74,88 € | 4,12 € |
| 2 paillettes + 1 Spirathlon | 60,00 € | 0 € | 60,00 € | 56,88 € | 3,12 € |
| Même panier, remise 0,01 € | 59,99 € | 3,90 € | 63,89 € | 60,57 € | 3,32 € |
| Une unité des quatre références | 104,50 € | 0 € | 104,50 € | 99,06 € | 5,44 € |
| Duo, remise 25 % | 59,25 € | 3,90 € | 63,15 € | 59,86 € | 3,29 € |
| Paillettes, remise 100 % | 0 € | 3,90 € | 3,90 € | 3,70 € | 0,20 € |

Le passage de 60 € à 59,99 € rétablit le port : conséquence de la règle
commerciale annoncée, pas erreur arithmétique. Une remise de 100 % concerne
seulement les produits. La remise fixe est plafonnée à leur montant ; les
pourcentages sont limités à 100 %. Un code par commande, pourcentage **ou**
montant fixe, sans cumul ; minimum d’éligibilité avant remise, gratuité après
remise ; quotas tenant compte des réservations bloquantes et confirmations.

L’arrondi global de 104,50 / 1,055 donnerait 99,05 € HT, contre 99,06 € par
addition des quatre lignes. Cet écart de convention d’un centime n’est pas une
perte de total : conserver la même méthode sur les justificatifs, sans
recalculer la TVA au total ou arrondir chaque unité une deuxième fois.

`CommercialQuote` fige les données et leur empreinte ; `Order`/`OrderItem`
conservent noms, SKU, quantités, prix, remises, taux et ventilations avec leurs
protections d’immutabilité. Les anciennes commandes peuvent avoir des snapshots
fiscaux nuls : ne pas leur fabriquer une TVA a posteriori. Aucun justificatif
fiscal réel de l’exploitant n’a été fourni ; leur conformité documentaire
historique n’est donc pas certifiée par cette revue des formats et tests.

`StripeCheckoutRequest` relit les snapshots, répartit au besoin les centimes de
remise entre prix unitaires techniques et vérifie `lignes + port = total Rails`.
`automatic_tax.enabled: false`, `tax_behavior: inclusive`, pas de `tax_rates`,
de coupons Stripe ni de seconde remise : **aucune double taxation dans la
requête actuelle**. Le reçu Stripe ne remplace pas les justificatifs fiscaux
de l’exploitant. [Paramètres Checkout Stripe](https://docs.stripe.com/api/checkout/sessions/create).

## 4. Livraison et décision Corse proportionnée

| Mode / territoire | Proposition d’ouverture | Classement |
| --- | --- | --- |
| Point Relais / Locker, continent | 3,90 € TTC sous 60 € après remise ; gratuit dès 60 € | Calcul et affichage validés techniquement ; raccordement opérationnel restant |
| Domicile | Indisponible ; conserver 8,90 € sans gratuité comme tarif préparé | Conforme à l’état actuel, aucune activation |
| Corse | Même grille client ; traitement manuel proposé à ce stade | Transport public confirmé, intégration/taxe à distinguer |
| DROM-COM / étranger | Hors périmètre | Aucun élargissement proposé |

**Transport : oui, une desserte standard existe.** La FAQ Mondial Relay confirme
que la Corse est comprise dans le tarif France sans surcoût. La procédure
publique utilise le pays FR et la sélection habituelle de Point Relais/Locker ;
le délai indicatif Corse annoncé est de 3 à 6 jours ouvrés après prise en charge.
[Tarif France, Corse incluse](https://www.mondialrelay.fr/faq/tarifs/la-corse-est-elle-incluse-avec-le-tarif-france/),
[procédure et délais Corse](https://www.mondialrelay.fr/faq/envoyer-un-colis/envoyer-son-colis-pour-la-corse/).

Sendcloud documente les méthodes nationales FR → FR et les relais/Lockers.
Cela ne certifie pas le service, le point ni le coût du compte de l’exploitant
pour une adresse corse ; la documentation générale ne détaille pas ce cas.
Aucun appel Sendcloud n’a été effectué pour le vérifier. La FAQ commerciale
Mondial Relay n’est pas une lecture du contrat Sendcloud.
[Conditions Mondial Relay via Sendcloud](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France).

**Fiscalité : même TTC ne signifie pas même taux.** Le BOFiP prévoit 2,10 %
pour les denrées éligibles livrées en Corse, y compris expédiées depuis le
continent (§10, 50–60). Appliquer systématiquement 5,5 % à ces expéditions
serait une contradiction concrète avec cette règle, indépendante du transport.
[BOI-TVA-GEO-10-10, version 20/11/2024](https://bofip.impots.gouv.fr/export/pdf/359933).
Les références recodifiées reprennent la minoration alimentaire en Corse ;
tenir compte de leur date d’effet à l’ouverture, sans y voir une nouvelle taxe :
[CIBS, dispositions alimentaires](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000053105959),
[rédaction prévue au 01/01/2027](https://www.legifrance.gouv.fr/codes/section_lc/LEGITEXT000044595989/LEGISCTA000054516678/2027-01-01/).

**État Rails :** les politiques 21J/21L refusent 2A/2B ; `Preparation` applique
ce refus à l’adresse et au relais. Le calculateur sait recevoir un taux explicite,
mais le checkout n’a pas de fourniture opérationnelle du traitement Corse.
Le registre `CartParcelProfiles` reste vide par défaut pour tous les territoires.
L’import Orders validé en E4-bis ne prouve pas une sélection/paiement Corse.
La Corse ne peut donc pas être déclarée opérationnelle en changeant un libellé.

**Solution proposée pour deux commandes par an :** contact par email, accord
écrit sur produits, relais, total et délai ; appliquer la grille commune
3,90 €/gratuit dès 60 € et établir le justificatif avec le taux Corse approprié
(produits et port accessoire). Utiliser le moyen de règlement habituel déjà
maîtrisé par l’exploitant et préparer l’envoi manuellement dans Sendcloud si
l’option est disponible, sinon dans l’offre publique Mondial Relay ; conserver
preuve de règlement et suivi dans sa gestion habituelle. Pas de faux `paid`
Rails, de réouverture du checkout historique ou de retouche de snapshots.

Proposer sur le site : « Livraison en ligne en France continentale. Pour la
Corse, contactez-nous : mêmes tarifs de livraison, commande traitée directement. »
Si le raccordement standard ultérieur couvre déjà transport **et** fiscalité
sans développement dédié, privilégier alors l’inclusion standard. **Aucun
sous-système géographique, supplément client ni grille Corse à développer.**

## 5. Emballages et portée de l’opérationnel

**À confirmer opérationnellement, point précis :** les essais propriétaire E/5
(deux pots, 620 g, 24 × 28 × 5 cm) et G/7 (jusqu’à six sachets essayés) prouvent
l’encombrement, pas l’admission contractuelle. Les consignes Sendcloud demandent
notamment un extérieur en carton double cannelure BC : les enveloppes à bulles
décrites ne répondent pas à cette description. Demander une confirmation écrite
ciblée pour ces deux emballages/contenus, ou retenir un emballage admis parmi
ceux déjà examinés, avec ses mesures effectives. Cela concerne l’utilisation
des enveloppes, pas la validité de toute la boutique.
[Consignes d’emballage Sendcloud](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France),
[conseils Mondial Relay](https://www.mondialrelay.fr/faq/envoyer-un-colis/comment-emballer-mon-colis/).

Aucune preuve examinée n’interdit globalement la spiruline sèche alimentaire.
Mondial Relay exclut les denrées exigeant une température contrôlée : confirmer
simplement conservation ambiante et emballage fermé des références réellement
vendues. [Restriction des denrées périssables](https://www.mondialrelay.fr/faq/envoyer-un-colis/prenez-vous-en-charge-les-denrees-perissables/).
Aucun profil ou règle d’emballage n’est créé par 22C.

## 6. Écarts techniques réellement établis

| Constat | Classement / correction minimale ultérieure |
| --- | --- |
| Aucun défaut de montant, remise ou double TVA trouvé dans les vérifications | Validé techniquement ; conserver les services et arrondis |
| Les paramètres fiscaux du YAML sont des hypothèses séparées de l’entrée `fiscal:` du calculateur | À raccorder explicitement à la décision retenue ; changer un marqueur YAML seul ne fournit pas une configuration live |
| `CommercialPolicy` n’accepte que draft/checkout fermé et exige relay + home | Ne pas supprimer une clé home pour « désactiver » le mode ; conserver son indisponibilité effective |
| `CommercialCheckoutsController` reste fermé ; `CartParcelProfiles` vide ; Home non vérifié | Raccordement ciblé ultérieur du parcours existant, sans nouvel orchestrateur |
| Formulaire multi-actions avec jeton par action, C02 de 22A | Correction nécessaire avant recette live ; ne pas désactiver CSRF |
| « Enregistrer ma commande », pas de CGV ni confirmation contractuelle complète dans les emails | Correction nécessaire avant ouverture, détaillée ci-dessous |

## 7. Informations contractuelles et ancien WordPress

Le futur parcours doit fournir identité/coordonnées du vendeur, caractéristiques,
prix TTC, restrictions/modes/frais et date ou délai de livraison, CGV, garanties,
réclamations/médiateur et conditions de retour/remboursement.
[Règles e-commerce, Service Public](https://entreprendre.service-public.gouv.fr/vosdroits/F23455).

| Élément | État constaté / minimum à compléter |
| --- | --- |
| Vendeur et contact | Nom commercial/email présents ; identité juridique, SIRET, adresse professionnelle/retours, téléphone et identifiant TVA à confirmer par le propriétaire |
| Produits | SKU/prix/poids préparés ; descriptions, ingrédients effectifs, conservation, étiquetage et photos à compléter/vérifier |
| Livraison | Prix/relais récapitulés ; délai de préparation à décider et délai total annoncé à écrire, sans promettre une moyenne transport comme engagement garanti |
| CGV, garanties, SAV | Pas de pages/routes dédiées complètes dans Rails ; fournir les textes adaptés et le médiateur retenu |
| Obligation de paiement | Remplacer le libellé final préparatoire par « Commander avec obligation de paiement » ou équivalent explicite ; conserver un récapitulatif avant validation |
| Rétractation | Fournir modalités et formulaire type ; ne pas exclure tous les aliments par principe |
| Confirmation/email | Modèle actuel en anglais, lignes brutes/total : ajouter remise, port, relais, délai, identité/contact et conditions sur support durable ; réutiliser les mailers existants |

Le libellé de paiement doit respecter
[l’article L221-14](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000032226854/).
Pour les produits conservables avec DDM, prévoir le délai de rétractation de
14 jours ; une exception liée au descellement suppose les conditions réelles
d’hygiène/protection de la santé. Aucune exception générale « spiruline = aliment »
n’est justifiée. [Droit de rétractation, Service Public](https://www.service-public.gouv.fr/particuliers/vosdroits/F10485).

**Obligation actuelle à intégrer :** les contrats conclus en ligne doivent
permettre l’exercice électronique de la rétractation depuis le 19 juin 2026.
Prévoir un accès visible, une déclaration identifiant commande/client, sa
confirmation et un accusé durable daté ; un simple lien email ne remplit pas
à lui seul ce parcours. Un petit formulaire avec traitement humain suffit en
principe, sans moteur de retours ni remboursement automatique.
[L221-21](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000053310520/2026-09-15),
[D221-5](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000053303365/2026-09-08).
Les remboursements restent des opérations contrôlées par l’exploitant ; les
délais légaux et frais de retour doivent être précisés dans les textes.

**WordPress consulté en GET public uniquement :** la
[boutique existante](https://www.spiruline-ventoux-luberon.fr/boutique/) fournit
des descriptions/compositions, un contact et des éléments d’identité réutilisables
après vérification. Elle affiche encore 3,50 € de port, des seuils en nombre de
sachets, des remises dégressives et La Poste : **ne pas copier ces règles** dans
la nouvelle grille 3,90 €/60 €. La mention « Mentions légales » visible n’a pas
fourni de texte CGV complet dans les pages consultées ; ne pas conclure que tous
les documents WordPress sont absents. Reprendre les textes du propriétaire s’ils
existent, les actualiser ; l’adresse de marché n’est pas automatiquement l’adresse
juridique ou celle des retours. Aucun panier WordPress n’a été soumis.

## 8. Décisions courtes à faire confirmer par l’exploitant

1. Confirmer identité/régime TVA actuel et composition réelle des quatre produits ;
   retenir 5,5 % sur continent et port accessoire, avec la convention d’arrondi décrite.
2. Confirmer la grille relais 3,90 €/60 € après remise et le retrait des anciennes
   annonces dégressives ; garder domicile fermé, Corse manuelle au même tarif.
3. Confirmer E/5/G/7 auprès du transporteur ou choisir l’emballage admis existant,
   puis arrêter le délai de préparation réellement tenable.
4. Fournir/actualiser identité légale, adresse de retour, téléphone, médiateur,
   CGV et règles de rétractation/SAV ; vérifier les anciens textes avant reprise.

Ces décisions peuvent être consignées par le propriétaire lui-même. Pas de
prestataire fiscal, logiciel comptable, facturation ou stock automatisé imposé.

## 9. Configuration commerciale finale proposée, non appliquée

Contrat fonctionnel à transcrire dans la configuration **existante**, sans nouveau
format ni architecture ; approbation propriétaire à dater avant versionnement :

| Paramètre | Proposition |
| --- | --- |
| Devise / prix | EUR, TTC inclus ; quatre SKU/prix du §2 ; Duo = quantité 2 du pot |
| Fiscalité continent | `rate_bps: 550` par référence et port accessoire ; référence de décision exploitant + sources ; `validation_state: validated` seulement après confirmation correspondante |
| Arrondis | `half_up_per_net_commercial_line`, TVA par différence ; conserver sur justificatifs |
| Promotions | Maximum 1, fixe ou pourcentage, plafond produits, port exclu, minimum avant remise, seuil relais après remise ; réservations existantes conservées |
| Relais / Locker | `customer_price_cents: 390`, `free_from_products_after_discount_cents: 6000` |
| Home | Tarif préparé `890`, seuil `null`, service non proposé à la vente |
| Territoire en ligne initial | France continentale ; Corse par contact manuel, grille client identique ; DROM-COM/étranger exclus |
| Publication / activation | Conserver draft et `commercial_checkout_enabled: false` pendant le raccordement ; nouvelle version approuvée pour les nouveaux devis seulement |

Le traitement manuel Corse suit la règle fiscale applicable, sans ajouter de
paramètre géographique au moteur ni modifier les anciennes commandes.

## 10. Conséquences live et vérifications

Le raccordement devra fournir la décision fiscale retenue aux services existants,
figer ses références dans les nouvelles commandes, conserver TTC/remises/port
dans la requête Stripe et la vérification du webhook. Changer les clés Stripe ou
les états `pending_validation` ne suffit pas : factories live, livraison validée,
CSRF, informations contractuelles et emails restent à terminer et recetter.
Ne pas activer Stripe Tax en parallèle du calcul existant, ni recalculer les
historiques avec la nouvelle décision. Les achats d’étiquettes et remboursements
restent manuels et contrôlés.

Vérifications 22C : revue des fichiers cités, modèles/snapshots, requête Stripe,
vues, mailers, tests existants, rapports 21J/21L/21P et 22A/22B ; **12 scénarios
de calcul purs exécutés avec succès**, bornes 59,99/60/60,01 €, refus Corse/DROM
et contrôles HT + TVA = TTC/remises conservées. Script et résultats :
`/tmp/svl-ticket22c/verify_calculations.rb`, `/tmp/svl-ticket22c/calculations.json`.
Cela valide les calculs, pas une disponibilité transporteur ni un encaissement.

Les suites complètes ne sont pas relancées : aucun code applicatif n’est modifié.
Les résultats 22B restent la dernière exécution complète (607 Rails, 32 système,
RuboCop conforme). Empreintes des fichiers préexistants contrôlées ;
`git diff --check` et contrôle du nouveau rapport conformes.

**Seul ce rapport est ajouté pour 22C. Aucun taux/prix/configuration appliqué,
aucune opération Stripe/Sendcloud, aucun email réel, migration, déploiement,
ouverture commerciale ou lancement du ticket suivant.**
