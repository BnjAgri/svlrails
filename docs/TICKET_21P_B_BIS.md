# Ticket 21P-B-bis — Simplification du poids d’expédition

Branche `boutique`, 21 octobre 2026. Le poids prudent calculé ou la référence
constatée directement applicable devient le poids proposé et utilisé par défaut
dans le brouillon de préparation. Aucune pesée individuelle systématique exigée.
Checkout public fermé ; aucun appel distant, achat d’étiquette ou envoi.

## Audit et modification

Inspection du rapport 21P-B, de PackagingSelector, SendcloudParcelPreparation,
SendcloudConfiguration, du helper et du partiel administrateur, des configurations
de poids/profils, des tests et des routes/services de livraison. Aucun flux de
création d’étiquette n’existe dans l’application.

L’obligation 21P-B reposait sur `weigh_before_label: true` dans le préparateur,
des assertions correspondantes et l’instruction de peser chaque colis dans la
fiche administrateur. Ce marqueur est supprimé, les tests vérifient son absence
et le texte présente désormais le poids par défaut et sa future correction.
Le rapport 21P-B porte un renvoi explicite vers cette nouvelle politique.

Les configurations de poids conditionnés, tares, dimensions et références
d’essai sont inchangées. Aucun changement de données development, produit,
commande, prix, frais client, calculateur commercial, réservation ou Stripe.
Les travaux précédents non commités restent présents.

## Proposition par défaut

Le sélecteur existant reste responsable du choix d’emballage. Son poids calculé
est la somme des poids conditionnés × quantités, augmentée de la tare.
SendcloudParcelPreparation conserve la règle de prudence 21P-B :

- estimation arrondie au multiple supérieur de 50 g ;
- lorsqu’une référence constatée est directement applicable, maximum entre son
  poids et l’estimation calculée, sans ajout arbitraire de marge.

| Composition | Calcul produits + tare | Proposition par défaut |
| --- | ---: | ---: |
| 1 pot en E/5 | 310 g | 350 g |
| Duo en E/5 | 610 g | 620 g, référence applicable |
| 6 paillettes en G/7 | 680 g | 700 g estimés |
| 6 Spirathlon en G/7 | 740 g | 750 g estimés |
| 3 pots en carton M | 1 045 g | 1 350 g, référence applicable |
| 1 pot + 1 sachet paillettes en carton M | 555 g | 600 g estimés, capacité à vérifier |

La proposition n’exige aucun essai individuel de chaque combinaison : elle est
disponible dès que les poids et la tare permettent le calcul. La capacité physique
et l’éligibilité transporteur restent des contrôles séparés. Une composition non
validée peut avoir un poids proposé tout en conservant son avertissement de
capacité et l’absence de colis automatiquement préparé.

Le poids générique de l’essai G/7 reste distinct du poids exact d’un panier, et
les écarts constatés ne sont pas généralisés à d’autres compositions.

## Correction facultative dans le composant existant

`Delivery::SendcloudParcelPreparation#call` accepte désormais `weight_grams:`.
Sans ce paramètre, ou avec `nil`, le poids proposé est utilisé. Une correction
valide remplace uniquement le poids du brouillon :

```ruby
selection = Delivery::PackagingSelector.load.call(lines: server_lines)
preparer = Delivery::SendcloudParcelPreparation.new
proposal = preparer.call(selection: selection)
# Future action administrateur authentifiée, après relecture serveur :
corrected = preparer.call(selection: selection, weight_grams: "615")
```

Pour le Duo, `suggested_weight_grams` reste 620 ; `weight_grams` et le poids de
`parcel` deviennent 615. `weight_basis: manual_correction` décrit seulement la
source du poids en mémoire ; aucun état métier persistant n’est ajouté.

Les corrections doivent être des entiers positifs en grammes, sous forme Integer
ou chaîne de chiffres sans signe, espace, décimale ou unité. Limite technique :
sept chiffres, comme SendcloudConfiguration, sans prétendre définir une limite
transporteur. Les valeurs nulles/négatives, chaînes vides, nombres décimaux,
structures et dépassements sont refusés avec
`Delivery::Preparation::Error`, code `invalid_parcel_weight`.

Contrôle de plausibilité : la correction ne peut être inférieure au calcul des
produits conditionnés et de la tare fiables. Elle peut réduire la marge ou le
poids de référence : 610/615 g sont acceptés pour le Duo proposé à 620 g ;
1 101 g sont acceptés pour trois pots proposés à 1 350 g (calcul 1 045 g).
Aucun arrondi n’est imposé à la correction. Une donnée produit manquante ne peut
pas être dissimulée par un poids total saisi manuellement.

Les intervalles fournis par le serveur sont évalués sur le poids effectivement
retenu, après correction éventuelle. `near_weight_boundary` reste une information
de proximité, sans obligation de pesée ni workflow d’approbation. Les contrôles
existants du service transporteur devront toujours porter sur ce poids retenu.

## Affichage et emplacement du futur champ

La fiche commande affiche désormais « Poids d’expédition proposé », avec sa
nature estimée ou fondée sur la référence, en plus du calcul et de l’essai de
référence existants. Elle explique que ce poids sera utilisé par défaut et pourra
être corrigé en grammes lors de la future création d’étiquette. Les données
proviennent exclusivement de la commande et des produits relus côté serveur.
Le GET ignore aussi un éventuel paramètre `weight_grams` fourni par le navigateur.

Comme aucun flux d’étiquette n’existe, aucun champ actif, formulaire, route ou
bouton factice n’est ajouté. Emplacement précis pour le prochain ticket :

1. Dans la section « Préparation du colis » de `app/views/admin/orders/show.html.erb`,
   après le récapitulatif actuel `_packaging.html.erb`, intégrer le véritable
   formulaire d’étiquette dans un futur `_label_form.html.erb`.
2. Prévoir un champ numérique **`weight_grams`**, libellé « Poids d’expédition (g) »,
   pas de 1 g, prérempli avec `suggested_weight_grams`. Il restera modifiable
   directement avant la soumission, sans case de pesée ni validation individuelle.
3. L’action future proposée est `Admin::OrderLabelsController#create`, sur
   `POST /admin/orders/:order_id/labels`, protégée par Admin::BaseController et
   CSRF. Cette route n’est pas créée ici. Elle devra relire la commande, reconstruire
   la sélection serveur et transmettre uniquement la correction de poids au même
   préparateur. Elle ne devra accepter aucun prix, SKU, quantité ou tare client.
4. Le futur appel d’étiquette utilisera `weight_grams`/`parcel` du résultat final,
   avec vérification effective du service, contrat, adresse, relais et conditions
   d’emballage. `suggested_weight_grams` conserve la proposition initiale pour
   distinguer le défaut et la correction.

Les autorisations administrateur, la garde commerciale et l’intégrité des commandes
restent inchangées. Une correction ne valide pas une capacité inconnue et ne
transforme jamais `shipping_authorized` ou `commercial_checkout_enabled` en vrai.
Aucun client réseau n’est construit par le préparateur ou par l’affichage.

## Fichiers et vérifications

Modifications limitées à :

- `app/services/delivery/sendcloud_parcel_preparation.rb` ;
- `app/views/admin/orders/_packaging.html.erb` ;
- `test/services/physical_packaging_profiles_test.rb` ;
- `test/integration/admin_order_packaging_test.rb` ;
- renvoi historique dans `docs/TICKET_21P_B.md` et le présent rapport.

Les tests vérifient les propositions, leur utilisation directe sans preuve de
pesée, les corrections à la hausse et à la baisse, les poids invalides et la
plausibilité, le recalcul de tranche, la proposition sur composition non validée,
la conservation des restrictions de capacité, les entrées navigateur ignorées,
l’absence de formulaire et la fermeture commerciale.

| Vérification | Résultat |
| --- | --- |
| Tests Rails ciblés | 47 tests, 771 assertions, aucun échec/erreur/skip |
| Suite Rails complète | **595 tests, 13 319 assertions**, aucun échec/erreur/skip |
| Suite système complète, Chrome local offline | **30 tests, 934 assertions**, aucun échec/erreur/skip |
| RuboCop ciblé, trois fichiers Ruby, cache désactivé | Aucune infraction |
| `git diff --check`, espaces, newline final et liens documentaires locaux | Conformes |

Journaux locaux : `/tmp/svl-ticket21pb-bis/`. Exécution autorisée hors sandbox
pour les sockets PostgreSQL et Chrome locaux ; aucun appel distant.
Les quinze captures régénérées par la suite système ont été restaurées et
comparées à leurs octets initiaux ; aucune capture historique modifiée.

Arrêt après 21P-B-bis. Aucune nouvelle table, migration, infrastructure, activation
commerciale, création d’expédition ou achat d’étiquette.
