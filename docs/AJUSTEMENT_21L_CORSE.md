# Ajustement 21L — Une seule zone tarifaire métropolitaine

Décision commerciale : **France métropolitaine, Corse comprise**, même grille
client et même parcours. Cette décision prépare une révision ; elle ne vaut ni
validation fiscale ni confirmation de couverture transporteur.

| Mode | Tarif client TTC, continent et Corse |
| --- | --- |
| Point relais | 3,90 € sous 60 € de produits après promotion ; gratuit dès 60 €, seuil inclusif |
| Domicile | 8,90 €, sans gratuité |

Aucun supplément automatique Corse, SKU, grille supplémentaire ou parcours
d'achat réservé aux résidents corses. Un coût ou supplément éventuel facturé au
vendeur par le transporteur ne crée pas de supplément client. Le prix TTC reste
celui de la grille commune, même si le traitement fiscal applicable diffère.

## Révision préparée, non sélectionnée

[config/commercial_policy_21l_draft.yml](../config/commercial_policy_21l_draft.yml)
contient **`21L-v1-draft`**, successeur proposé de `21J-v1`, avec une seule zone
client `metropolitan_france` et une seule définition des prix `relay`/`home`.
Corse et continent appartiennent à cette même zone tarifaire ; la distinction
administrative reste disponible pour destination, service et fiscalité.

Le chargement par défaut reste `CommercialPolicy.load` →
[config/commercial_policy.yml](../config/commercial_policy.yml), **`21J-v1` inchangé**.
Le brouillon n'est chargé par aucun initializer, contrôleur ou checkout. Pour une
simulation explicite uniquement, les tests le chargent avec YAML puis construisent
un CommercialPolicy. La présence du fichier ne change aucun devis existant.

Publication `draft`, `commercial_checkout_enabled: false`, Corse
`enabled_for_preview: false`. Fiscalité, conditions Corse et contrat restent
`pending_validation`. Le brouillon décrit les deux validations préalables à une
future activation Corse ; ces métadonnées ne sont pas un nouvel interrupteur
d'activation. `assert_checkout_enabled!` continue de refuser toute activation.

La configuration 21J, le calculateur 21K, ses formules, ses versions et les snapshots
déjà calculés ne changent pas. Après validation, sélectionner explicitement une
révision approuvée pour les **nouveaux** devis ; conserver leurs versions et
empreintes distinctes, sans recalculer les anciens résultats.

## Informations techniques et disponibilité du service

Conserver uniquement le pays, le département résolu côté serveur et la zone
technique Corse/continent pour vérifier la destination et choisir le traitement
fiscal réglementaire. En relais : pays + référence opaque du point choisi et
adresse de destination vérifiée ; à domicile : adresse vérifiée et service choisi.
Pas de déduction à partir du seul format du code postal. DROM-COM et pays étrangers
restent hors périmètre.

Le futur contrôle de sélection doit être **le même pour les deux territoires** :

1. Résoudre et vérifier la destination côté serveur.
2. Vérifier que le relais/Locker sélectionné ou le service domicile est disponible
   pour cette destination, selon les conditions du contrat validé.
3. Si indisponible, fermé, incompatible ou impossible à vérifier, demander une
   autre sélection ; aucun remplacement silencieux ni supplément automatique.
4. Vérifier les validations fiscales et contractuelles requises avant activation
   commerciale, puis figer la destination/service et les conditions de prix/taxe.

Le brouillon déclare cette exigence dans `service_availability`. **Le contrôle
réel de disponibilité n'est pas implémenté dans cet ajustement préparatoire** :
aucune adresse, sélection de relais, preuve opérateur ou contrat validé n'est fourni
ici. Aucune disponibilité ni validation fiscale n'est inventée. Ces contrôles
restent à réaliser lors de l'intégration de la sélection de livraison 21L.

## Vérification et portée

Les tests vérifient le défaut 21J conservé, la grille unique et la distinction
technique, les états en attente, le refus de la Corse et de publication, les
exigences de disponibilité déclarées. Une copie de test uniquement, simulant des
validations acquises, confirme les mêmes montants sur 84/2A/2B aux seuils et à
domicile ; elle ne modifie ni le brouillon livré ni le barème réel.

Tests ciblés (révision + politique 21J + calculateur 21K) : **40 tests,
7031 assertions**, aucun échec, erreur ou skip. RuboCop sur le nouveau test :
aucune infraction. `git diff --check` réussi ; vérification supplémentaire des
fins de ligne sur les trois nouveaux fichiers, non encore suivis par Git.
Empreintes des fichiers préexistants inchangées, dont configuration 21J et
calculateur 21K. Aucun test système relancé : aucune interface ni code applicatif
existant ne change.

Aucune migration, écriture en base development, activation produit, modification
de panier/checkout/paiement ou nouveau parcours client. Cet ajustement ne constitue
pas l'implémentation complète du ticket 21L.
