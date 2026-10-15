# Ticket 21K — Calculateur commercial, TVA et snapshots

Branche `boutique`. **Moteur de simulation uniquement, sans raccordement au
checkout, sans réservation de promotion ni activation commerciale.** Lecture des
rapports [21I](TICKET_21I.md), [21J](TICKET_21J.md),
[fiche fiscale](VALIDATION_FISCALE_21J.md), [21C](TICKET_21C.md),
[21D](TICKET_21D.md), [21H](TICKET_21H.md), puis inspection du code réel.
Les travaux 21H–21J non commités au démarrage sont conservés.

## Architecture et API

- [CalculateCommercialCheckout](../app/services/calculate_commercial_checkout.rb)
  orchestre le calcul pur, version `21K-v1`.
- [CommercialMoney](../app/services/commercial_money.rb) centralise les formules
  exactes de remise et d'extraction HT ; aucune utilisation de Float.
- [CommercialQuote](../app/models/commercial_quote.rb) est un objet valeur,
  contenant résultat, JSON canonique, SHA-256 et attributs de snapshots. Aucun save.
- [CommercialPolicy](../app/models/commercial_policy.rb) et le
  [YAML 21J](../config/commercial_policy.yml) restent inchangés, non publiables.

Le calculateur n'effectue aucune requête SQL, écriture, lecture d'horloge, mise en
queue ou communication réseau. Les modèles Active Record ne sont pas ses entrées.
Le contrat impose des données préalablement validées et relues **par le serveur**.
Ce service ne peut pas attester leur origine : un futur contrôleur ne doit jamais
lui transmettre directement des prix, taux ou compteurs issus du navigateur.

Exemple d'appel interne de simulation, sans commande :

```ruby
rule = {
  rate_bps: 550,
  reference: "hypothese-21J",
  validation_state: "pending_validation"
}

quote = CalculateCommercialCheckout.new(
  lines: [{
    product_id: product.id, sku: product.sku, name: product.name,
    unit_price_cents: product.price_cents, quantity: 2
  }],
  policy: CommercialPolicy.load,
  delivery: {
    mode: "relay", country_code: "FR", department_code: "84",
    relay_reference: "000042"
  },
  fiscal: {
    version: "hypothese-21J",
    reference: "docs/VALIDATION_FISCALE_21J.md",
    validation_state: "pending_validation",
    products: { product.sku => rule },
    shipping: rule.merge(classification: "accessory_to_goods_sale_hypothesis")
  },
  payment_minimum_cents: 50
).call
```

Les 550 points de base sont fournis par cet exemple, pas par une constante du
moteur. Le minimum de paiement est également un paramètre serveur obligatoire ;
50 centimes sert aux tests techniques, pas de configuration nouvelle de Stripe.

## Entrées et résultat

Les clés de Hash peuvent être des symboles ou des chaînes, sans doublon après
normalisation. Montants entiers entre zéro et 2147483647, quantités entières
positives dans cette même borne ; product_id entier positif dans la borne bigint.
Une ligne par produit et SKU, nom et SKU non vides. Un panier vide est refusé.

| Entrée | Données et responsabilité |
| --- | --- |
| `lines` | ID, SKU, nom, prix unitaire TTC et quantité vérifiés côté serveur ; disponibilité à vérifier avant appel |
| `policy` | Instance CommercialPolicy versionnée et cohérente ; aucune politique implicite si absente |
| `delivery` | Mode `relay`/`home`, pays et département administratif résolu côté serveur ; référence relais opaque facultative pour une simulation |
| `fiscal` | Version, référence, état de validation, règle par SKU utilisé et règle du port ; chaque règle comprend taux entier `rate_bps`, référence et état ; classification explicite du port |
| `promotion` | Au plus un objet : `snapshot` des conditions 21H et `active` ; observations serveur `confirmed_uses` si quota, `customer_already_used` si usage unique |
| `at`, `customer_email` | Instant serveur explicite requis si promotion ; email normalisé inclus dans le devis si la limitation client le requiert |
| `payment_minimum_cents` | Minimum technique serveur strictement positif ; aucun ajustement artificiel du total |

La promotion conserve le format des conditions de `PromotionCode#commercial_snapshot` :
code normalisé, EUR, pourcentage décimal exact **ou** montant fixe, minimum,
quota, limitation client, début/fin ISO 8601 facultatifs. Début inclus, fin exclue,
code actif, minimum avant remise, observations de quota/email vérifiées sans
requête SQL. `at` n'a aucune valeur par défaut liée à l'heure courante.

Les compteurs fournis constituent seulement une observation consultative. Ils ne
réservent rien et n'assurent aucune garantie concurrente. Le futur 21M devra
utiliser confirmés + réservations retenues/en revue sous verrou, puis la transaction
de création devra revalider les conditions. Une commande déjà créée se relira sans
réévaluer la date de son code ni recalculer sa remise.

`quote.data` contient : algorithme, EUR, `simulation: true`, politique figée,
paramètres fiscaux normalisés, promotion retenue ou NULL, lignes triées par ID,
livraison, ventilation par taux et totaux. Chaque ligne expose brut, remise, net
TTC, taux, HT net et TVA. Le port est un composant fiscal séparé, jamais remisé.

`quote.amount_payable?` indique uniquement l'adéquation du **montant** au minimum.
`payment.amount_status` distingue `zero_total`, `below_minimum`, `eligible_amount`.
Même dans ce dernier cas, `payment.checkout_enabled` reste false : ni autorisation
de payer ni preuve d'encaissement. Aucun parcours gratuit ou paiement minimal forcé.

Les refus sont des `CalculateCommercialCheckout::Invalid`, avec `code` et message :
notamment `invalid_lines`, `invalid_policy`, `invalid_fiscal`,
`destination_not_allowed`, `unavailable_delivery_mode`, `invalid_delivery`, erreurs
promotionnelles 21H, `invalid_promotion`, `invalid_payment_minimum` et `invalid_input`
pour les données structurelles/limites monétaires. Aucun résultat partiel exploitable.

## Formules et invariants

Pour chaque ligne i : `b_i = prix TTC unitaire × quantité`, `B = somme(b_i)`.
Le minimum promotionnel est comparé à B. La remise D est un montant fixe ou
`HALF_UP(B × pourcentage / 100)`, plafonné à B. Les pourcentages String décimaux
et BigDecimal sont convertis en rationnels exacts, sans limitation arbitraire du
nombre de décimales ; les Float sont refusés. Par exemple 12,5 % de 100 = 13
centimes, de 200 = 25. Le demi-centime s'arrondit vers le haut une seule fois.

Pour B > 0, allocation initiale `d_i = floor(D × b_i / B)`. Attribuer les centimes
restants par reste décroissant, puis **product_id croissant** en cas d'égalité.
Pour B = 0, D = 0 et toutes les allocations valent zéro. L'ordre de réception des
lignes n'a aucun effet ; les lignes gratuites restent présentes avec remise nulle.

`N = B − D`, puis F fourni par la politique sur N : relais 390 si N < 6000,
zéro dès N ≥ 6000 ; domicile 890 sans gratuité. `T = N + F`.
Pays étranger, département exclu/non résolu, Corse désactivée ou mode inconnu :
refus. Aucune vérification de relais réel ni couverture contractuelle prétendue.
Les coûts transporteur et poids ne participent jamais au calcul du prix client.

Les bornes sont contrôlées sur prix, quantité, brut de chaque ligne, sous-total
et **total port compris**, même lorsqu'une remise pourrait ensuite réduire un
sous-total hors borne. Les intermédiaires arithmétiques Ruby sont des entiers sans
débordement silencieux ; les valeurs destinées aux colonnes integer restent bornées.

## Extraction HT et TVA

Pour chaque ligne commerciale nette et le port, avec TTC c et taux t en points de
base : `HT = HALF_UP(c × 10000 / (10000 + t))`, `TVA = c − HT`.
Pour n ≥ 0 et d > 0 : `HALF_UP(n/d) = (2n + d) div (2d)`.
Les taux structurellement acceptés sont des entiers entre 0 et 10000 points de
base ; cette borne technique n'est pas une décision sur les taux commerciaux.

Extraction **une fois sur toute la ligne nette**, après remise. Pas d'arrondi à
l'unité avant multiplication ni d'extraction différente sur le total de facture.
Exemple technique à 100 % : une ligne de deux unités de 1 centime donne 2 TTC,
1 HT, 1 TVA ; arrondir chaque unité donnerait un autre résultat, volontairement
non utilisé. À 5,5 %, une ligne de 1750 TTC donne 1659 HT et 91 TVA.

Ventilation triée par taux : somme des TTC, HT et TVA des composants de ce taux,
transport compris au taux explicitement fourni. Pas de nouvel arrondi global.
Invariants : D entre 0 et B, aucune ligne négative, somme(d_i) = D,
somme(nets produits) = N, T = B − D + F, HT + TVA = TTC par composant et au total.

Les hypothèses fiscales 21J restent `pending_validation`. Un état global validé
avec une composante en attente est refusé. Le moteur n'approuve pas un taux et ne
l'utilise jamais dans le checkout réel. Une ventilation du port entre plusieurs
taux selon une qualification validée n'est pas implémentée : un seul traitement
explicite du port par devis dans 21K, à étendre si la validation fiscale l'exige.

## Canonisation et empreinte

`quote.canonical_json` trie récursivement les clés, normalise les pourcentages
décimaux et les dates promotionnelles en UTC, trie les lignes par ID et les groupes
fiscaux par taux. SHA-256 de ce JSON donne `quote.quote_digest` (64 caractères).
L'algorithme, les conditions promotionnelles, les lignes, la politique, les
paramètres fiscaux, le mode, la zone et la référence relais sont couverts.
Les zéros initiaux d'une référence relais sont préservés.

Aucun horodatage de rendu ni compteur d'utilisation changeant ne figure dans le
résultat canonique ; changer seulement l'ordre des Hash/lignes ou l'instant d'un
calcul encore valide ne change pas le résultat. Si pertinent, l'email normalisé
fait partie des conditions. Un changement de prix, fiscalité, relais ou remise
change l'empreinte. Le résultat et les attributs de snapshots sont récursivement
figés sans figer ni modifier les entrées du demandeur.

**Une empreinte n'est ni une signature ni une identité ni un droit d'accès.** Son
rattachement à la tentative et au devis accepté est à réaliser en 21O avec les
garanties 21D. Le JSON complet est disponible en mémoire ; aucune conservation de
devis sur CheckoutAttempt ni endpoint public n'est ajouté ici.

## Migration additive et historisation

[20261015200000_add_commercial_snapshots.rb](../db/migrate/20261015200000_add_commercial_snapshots.rb),
appliquée en development ; schéma de test préparé par Rails. Aucun environnement
de production visé. Les ajouts sont sans défaut ni backfill, donc NULL sur toutes
les commandes/lignes existantes. Aucune TVA historique inventée.

| Support | Nouveaux champs |
| --- | --- |
| Order | `commercial_version`, `currency`, `pricing_policy_version`, `quote_digest`, `fiscal_snapshot`, `promotion_snapshot`, `delivery_snapshot`, `tax_breakdown` |
| OrderItem | `product_sku`, `discount_cents`, `tax_rate_bps`, `total_excl_tax_cents`, `tax_cents` |

Les quatre montants existants d'Order sont réutilisés. Les nets produits se
déduisent du sous-total et de la remise. Les totaux HT/TVA se déduisent de
tax_breakdown, sans colonnes supplémentaires redondantes. Sur les lignes,
`unit_price_cents` reste le prix TTC avant remise, `product_name` et sa capture
21F-bis ne changent pas. Net TTC = prix × quantité − remise.

`quote.order_attributes` et `quote.item_attributes` fournissent les valeurs à
enregistrer plus tard, sans rien sauvegarder. Les attributs de ligne n'écrasent
pas product_name : sa capture existante exige que le futur écrivain conserve les
produits verrouillés correspondant au devis. Seuls les tests de persistance créent
des commandes commerciales dans la base de test.

Contraintes SQL conditionnelles : version Order NULL = contrat ancien inchangé ;
sinon métadonnées/snapshots requis, EUR et équation des montants. Sur OrderItem,
nouveaux champs tous NULL ou ensemble complet avec taux/bornes cohérents et
HT + TVA = brut − remise ; produit prix × quantité calculé en bigint dans le CHECK.
Validations Active Record supplémentaires des totaux et snapshots. Les nouveaux
champs historiques sont readonly, et les changements de montants d'une commande
commerciale ou de prix/quantité/produit d'une ligne commerciale sont refusés.
Les transitions de statut restent possibles, ainsi que le comportement des anciens
contrats. Les écritures SQL directes restent une responsabilité d'exploitation.

Les égalités **entre Order et toutes ses lignes** devront être vérifiées dans la
future transaction de création : les CHECK locaux ne peuvent pas sommer une autre
table. Aucun callback ne tente de réparer ou de recalculer une ancienne commande.

## Compatibilité et vérifications

CheckoutOrder, CheckoutAttempt, SessionCart, CreateStripeCheckoutSession,
ProcessStripeWebhook, ExpireOrderCheckout, OrderWorkflow, StripePaymentIncident et
PromotionCodeRedemption restent inchangés. Aucun appel au nouveau calculateur dans
ces chemins. Le checkout continue de créer remise et port à zéro et de retourner
la commande déjà créée avant toute relecture commerciale.

La seule adaptation du service 21H est sa délégation de la formule de remise à
CommercialMoney. Prix relus depuis la base, périodes, minimum, quotas, email,
erreurs et absence d'écriture restent ceux de 21H. Les tests de 21H passent ;
aucun code promotionnel réel n'est créé ni consommé.

Les empreintes des colonnes préexistantes des **21 tables development** sont
identiques avant/après migration. Cette vérification comprend commandes, lignes,
produits, tentatives, promotions, incidents et jobs ; aucun contenu client n'a été
affiché. Les données de production n'ont pas été consultées.

Résultats finaux :

- `bin/rails test` : **320 tests, 10019 assertions**, aucun échec, erreur ou skip.
- `bin/rails test:system` avec Chrome local en mode offline : **18 tests,
  639 assertions**, aucun échec, erreur ou skip.
- RuboCop : **9 fichiers Ruby concernés**, aucune infraction.
- `git diff --check` : aucune erreur ; espaces de fin de ligne et newline final
  également vérifiés sur les sept nouveaux fichiers non suivis par Git.
- Liens documentaires locaux vérifiés. Les captures historiques régénérées par
  les tests système ont été restaurées après comparaison avec leurs empreintes
  initiales, sans conserver de modification visuelle étrangère au ticket.

Les 28 nouveaux tests couvrent le produit unique, le Duo, remises fixes et
proportionnelles, précision décimale longue, demi-centime, quantités multiples,
allocation et égalités de restes, plafonnement/100 %, panier nul, minimum payable,
seuils 5999/6000/6001 et remise de 1 centime sous seuil, domicile payant, zones/
modes/configurations refusés, taux multiples, port distinct, arrondis par ligne,
débordements, canonisation/immutabilité, absence de SQL/jobs lors du calcul,
persistance et conservation des anciens contrats, contraintes SQL et remise
historique inchangée après modification/expiration d'un code.

Jeu de propriétés reproductible : graine **21011**, 160 paniers de une à six
lignes, quantités/prix/taux variables, pourcentages fractionnaires ou fixes. Chaque
panier est recalculé après permutation, avec même empreinte ; contrôles des sommes,
plafonds, nets non négatifs et HT/TVA par composant/groupe, avec oracle rationnel
indépendant pour les arrondis HT.

Les cas zéro et inférieur au minimum utilisent uniquement une politique synthétique
de test avec port nul : sous le vrai barème 21J, même une remise de 100 % laisse
390 centimes de port relais. Aucun tarif réel supplémentaire proposé ou publié.

Au titre de 21K, seuls quatre fichiers préexistants changent : Order, OrderItem,
la délégation arithmétique de ValidatePromotionCode et le schéma généré. Les 315
autres fichiers préexistants conservent leurs empreintes initiales. Aucun nouveau
test navigateur n'est ajouté puisque le ticket ne modifie aucune interface ; toute
la suite système existante a été rejouée.

## Raccordements restant à réaliser, hors 21K

- **21L** : adresse vérifiée, sélection relais/Locker, pays + référence opérateur,
  couverture/service et coordonnées exigées ; la référence facultative de simulation
  doit devenir une sélection réellement contrôlée avant tout paiement en relais.
- **21M** : réservations et quotas concurrents, comptage confirmés + held/review,
  confirmation/libération atomiques et incidents, sans libération sur seul TTL.
- **21N** : requêtes Stripe figées depuis snapshots, exactitude des centimes,
  générations/idempotence/reprises et montants non payables.
- **21O** : garde d'activation explicite distincte de Stripe, devis accepté attaché
  à CheckoutAttempt, revalidation sous verrous et persistance atomique complète,
  égalités inter-tables, affichage et communications depuis les snapshots.

Décisions non résolues : validation fiscale complète, ventes mixtes/traitement du
port, régime du vendeur et arrondis de facture ; contrat Start et coût réel du
transport ; Corse ; politique du total nul/minimum payable et moyens de paiement.
Le fichier fiscal et `21J-v1` restent en attente, sans changement de publication.
L'effet de seuil 6000 → 5999 puis port 390 (total 6389) doit être affiché au client
lors de l'intégration, sans masquer les frais ni recalculer une commande existante.

Arrêt après 21K. Aucun ticket suivant commencé, aucun produit activé, aucun
paiement ou commande commerciale réelle créé.
