# Ticket 21I — Audit et conception du checkout commercial final

Audit du 15 octobre 2026, branche `boutique`. **Conception uniquement : aucune
implémentation, migration, activation, modification de base ou appel Stripe.**
Les éléments de 21H présents dans le répertoire de travail ne sont pas encore
commités ; ils sont inclus dans cet audit et préservés. Les constats portent sur
le code local, pas sur un environnement de production inspecté.

Décision structurante recommandée : calculer une seule fois selon les mêmes règles
pour l'aperçu et la validation, figer le résultat sur la commande, puis transmettre
ce résultat exact à Stripe. Les webhooks constatent un paiement ; ils ne recalculent
jamais une remise, des frais ou une taxe à partir des paramètres actuels.

## 1. Architecture actuelle et éléments à préserver

Sources : [audit technique](TECHNICAL_AUDIT.md), [README](../README.md) pour les
conventions 21A/21B, rapports [21C](TICKET_21C.md), [21D](TICKET_21D.md),
[21E](TICKET_21E.md), [21F](TICKET_21F.md), [21F-bis](TICKET_21F_BIS.md),
[correctif](CORRECTIF_CATALOGUE_21F.md), [import](IMPORT_CATALOGUE_21F.md),
[21G](TICKET_21G.md), [21H](TICKET_21H.md), et inspection des fichiers ci-dessous.
Les anciens constats documentaires sont confrontés au code, notamment pour les
snapshots de nom et l'indisponibilité ajoutés depuis l'audit initial.

| Composant inspecté | Fonctionnement réel | Conséquence pour l'intégration |
| --- | --- | --- |
| [SessionCart](../app/services/session_cart.rb) | Session : IDs et quantités, prix relus depuis Product.purchasable ; ajout et cumul bornés, quantité zéro retire une ligne | Garder le serveur comme autorité ; une lecture peut retirer une référence devenue indisponible |
| [CheckoutAttempt](../app/models/checkout_attempt.rb) | Token de génération du panier, empreinte du propriétaire de session ; ordre unique par tentative, token arbitraire non autoritaire | Conserver le verrou de tentative, la propriété et le retour de la commande existante avant tout nouveau calcul |
| [CheckoutOrder](../app/services/checkout_order.rb), lignes 11–58 | Verrou tentative puis produits par ID ; contrôle purchasable? ; prix base ; remise et port forcés à zéro ; commande, lignes et deux jobs atomiques | Point d'intégration du calcul final et de la réservation ; ne pas ajouter un calcul après sauvegarde |
| [Order](../app/models/order.rb) | subtotal_cents, discount_cents, shipping_cents, total_cents entiers non négatifs ; statuts pending/paid/sent/done/cancelled | Réutiliser les montants ; pas de contrainte actuelle imposant leur équation, pas de snapshot fiscal/livraison/promotion |
| [OrderItem](../app/models/order_item.rb) | Quantité et prix TTC unitaires conservés ; nom capturé à la création, readonly ; ancien nom absent signalé comme reconstitué | Base historique à garder ; manque SKU, ventilation de remise et taxes |
| [CreateStripeCheckoutSession](../app/services/create_stripe_checkout_session.rb), lignes 23–60 | Réutilise une session ouverte ; nouvelle session seulement après vérification d'une ancienne expirée ; vérifie port/remise nuls et égalité des totaux ; clé stable par prédécesseur | Le transport et les promotions ne peuvent pas être activés isolément dans CheckoutOrder |
| [StripeOrderLock](../app/services/stripe_order_lock.rb) | Verrou consultatif PostgreSQL de session par commande, sans transaction SQL autour du réseau | Préserver pour création/annulation ; connexion dédiée au verrou, pas de transaction pooling incompatible |
| [ExpireOrderCheckout](../app/services/expire_order_checkout.rb) et [OrderWorkflow](../app/services/order_workflow.rb) | Refus si issue inconnue, session payable ou paiement susceptible d'aboutir ; relecture distante puis contrôle local final | Aucun abandon ou délai local ne justifie seul une annulation/libération de quota |
| [Webhook](../app/controllers/stripe_webhooks_controller.rb) et [ProcessStripeWebhook](../app/services/process_stripe_webhook.rb) | Signature du corps brut, événement payé, mode, EUR, session attendue et total exact ; verrou Order ; transitions et jobs atomiques | Ajouter confirmation de promotion dans cette même transaction, sans tarif courant ni réseau |
| [StripePaymentIncident](../app/models/stripe_payment_incident.rb) | Paiement valide sur commande annulée : trace, pas de réouverture, une alerte par session | Conserver ; étendre le rapprochement aux réservations et aux générations de paiement |
| [PromotionCode](../app/models/promotion_code.rb), [registre](../app/models/promotion_code_redemption.rb), [ValidatePromotionCode](../app/services/validate_promotion_code.rb) | Normalisation, périodes, minimum, plafonnement et arrondi ; compte les confirmations ; aucune réservation ni consommation par validation | Devis consultatif uniquement : les quotas ne sont pas garantis entre deux commandes simultanées |

Les quatre prix TTC restent 1750, 3950, 2250 et 2500 centimes pour sachet 100 g,
pot PEHD 250 g, comprimés 100 g et Spirathlon 110 g. Le Duo est quantity: 2 du
pot, soit 7900 centimes avant promotion ; aucun produit pack. Le rapport d'import
et 21H indiquent quatre références inactives en development ; aucune activation
ou nouvelle interrogation de la base n'est effectuée pour cet audit documentaire.

Les vues de commande et courriels utilisent le snapshot du nom. Le payload Stripe
relit encore `item.product.name` : cette différence est réelle, pas corrigée ici.
Les notifications actuelles utilisent aussi `/ 100.0` pour le formatage : ne pas
reprendre ces flottants pour les futurs calculs, et uniformiser l'affichage avec
les montants entiers/décimaux lors de l'intégration. Les montants persistés restent
bien des centimes entiers aujourd'hui.

## 2. Risques identifiés et gravité

P0 = bloquant avant activation du checkout commercial ; P1 = à traiter dans son
intégration ; P2 = amélioration ciblée/limite connue. Il s'agit de risques de la
future intégration, pas d'une affirmation que des remises sont déjà encaissées.

| Gravité | Constat précis | Risque / mesure nécessaire |
| --- | --- | --- |
| P0 | Port et remise forcés à zéro ; Stripe les refuse non nuls | Une modification partielle bloque le paiement ou affiche de faux totaux ; livrer calcul, stockage, affichage et adaptateur Stripe ensemble |
| P0 | Routes checkout publiques, sans garde globale d’ouverture commerciale explicite dans le code inspecté | L’état réel de production est inconnu ; ajouter une activation explicite des nouvelles commandes commerciales, sans bloquer la reprise des contrats historiques |
| P0 | Quota 21H = count confirmé, sans réservation | Deux commandes pourraient obtenir la dernière utilisation ; réservation sous verrou promotion avant paiement |
| P0 | Tarifs, zones et fiscalité transport non validés | Impossible de produire un devis commercial fiable ; mode incomplet indisponible, jamais tarif implicite zéro |
| P1 | Payload Stripe reconstruit depuis le catalogue pour le nom, URLs fournies à chaque appel | Même clé et paramètres différents après renommage/déploiement ; figer la requête par génération de paiement |
| P1 | Pas de version de devis ; édition d'un panier non consommé conserve son token | Ancien formulaire et prix courants peuvent diverger ; empreinte de devis et reconfirmation, sans affaiblir 21D |
| P1 | Une session ouverte est retournée avant le contrôle local des montants (CreateStripeCheckoutSession, lignes 25–37) | À la reprise, comparer aussi session distante et contrat figé ; une session ouverte ne prouve pas leur égalité |
| P1 | Un seul identifiant de session Stripe courant sur Order | Historique des générations limité ; conserver chaque session et reconnaître un paiement tardif connu sans autoriser un deuxième paiement |
| P1 | Webhook peut précéder la sauvegarde de l'ID retourné par Stripe | Aujourd'hui il est refusé et doit être rejoué ; prévoir reprise durable et rapprochement, pas acquittement silencieux |
| P1 | Annulation/libération de quota ajoutée naïvement sur TTL ou retour navigateur | Session encore payable, quota revendu puis paiement tardif ; preuve distante et transition atomique selon 21C |
| P1 | Aucun pays, mode ni identifiant relais enregistré ; validation d'adresse actuelle surtout présence | Une adresse hors périmètre ou un relais inexistant peut être accepté ; contrôle géographique et sélection vérifiée avant paiement |
| P1 | Remise répartie et TVA non historisées ; invariants incomplets en base | Écart de centimes entre facture, commande et Stripe ; allocation déterministe et contrôles à la sauvegarde |
| P1 | Prix zéro autorisé et promotions jusqu'à 100 % ; très petits totaux possibles | Traiter explicitement montant nul/minimum de paiement, sans fausse preuve d'encaissement |
| P2 | Authentification optionnelle ; accès invité limité à sa dernière commande/session | Préserver la propriété et ne pas exposer les snapshots d'un autre client ; liens d'accès durables éventuels hors de ce ticket |
| P2 | Poids d'expédition non complétés ; coût du transporteur distinct du prix facturé | Pas de calcul au poids fiable sans poids du colis ; pas de tarif contractuel déduit des poids nets |

Les garanties 21C/21D sont des acquis à étendre : elles ne sont pas à remplacer
par une nouvelle clé fournie par le navigateur, un compteur en session ou une
transaction SQL maintenue pendant un appel réseau.

## 3. Architecture cible recommandée

### Un seul calculateur commercial, deux moments de lecture

Proposition : `CalculateCommercialCheckout`, service testable, sans écriture ni
appel réseau. Il reçoit des lignes relues côté serveur et une politique commerciale
versionnée : quantités, prix TTC, taux fiscaux validés, promotion éventuelle,
destination/mode vérifiés et règle de livraison. Aucun montant client n'est fiable.

Sortie immuable : lignes avec prix d'origine, remise répartie, net TTC, HT/TVA ;
sous-total avant remise, remise totale, produits après remise, livraison TTC,
total final TTC, HT/TVA par composant et taux, snapshots de politique, empreinte
canonique, version d'algorithme et erreurs métier compréhensibles.

Un seul endroit contient les formules. `ValidatePromotionCode` reste un adaptateur
compatible pour les validations ponctuelles ; lors du refactoring, il délègue les
formules à cette même autorité. Ne pas l'appeler en parallèle du calcul final avec
une seconde relecture des prix : les lignes et paramètres verrouillés doivent être
ceux du calcul définitif. La validation des quotas est coordonnée par la transaction
de réservation, pas par le seul résultat consultatif du calculateur.

```mermaid
flowchart TD
  A[Panier et choix de livraison] --> B[Devis serveur sans réservation]
  B --> C[Client confirme la version affichée]
  C --> D[Verrou de tentative 21D]
  D --> E{Commande déjà créée ?}
  E -->|Oui| F[Retour du snapshot existant]
  E -->|Non| G[Relecture verrouillée et même calculateur]
  G --> H{Devis toujours accepté et quota disponible ?}
  H -->|Non| I[Erreur métier ou nouveau devis à confirmer]
  H -->|Oui| J[Commande + lignes + réservation + jobs atomiques]
  J --> K[Requête Stripe figée, réseau hors transaction SQL]
  K --> L[Webhook signé et montant exact]
  L --> M[Paiement + confirmation du quota + jobs atomiques]
```

### Devis, confirmation et propriété

Avant création, conserver sur CheckoutAttempt une révision/empreinte de devis et
les choix nécessaires ; le client renvoie cette référence, pas un total autoritaire.
L'empreinte couvre lignes/quantités/prix, promotion, email normalisé si nécessaire,
zone/mode/relais, politiques de frais et taxes, version d'algorithme. Ne pas inclure
un simple horodatage de rendu qui changerait à chaque rafraîchissement ; vérifier
séparément la validité temporelle. Ne pas exposer l'empreinte comme un accès à la
commande : propriété de session 21D et autorisations habituelles restent obligatoires.

Lors de la confirmation : relire les données sous les verrous nécessaires. Si le
prix, le port, les conditions de remise ou les choix ont changé, présenter le nouveau
détail et demander confirmation avant toute commande et réservation. Si une référence
est indisponible, demander de modifier le panier. Ne jamais supprimer silencieusement
une ligne du devis final puis encaisser un contenu différent.

Changer le panier/code/mode avant création invalide le devis, mais ne crée pas une
nouvelle identité de tentative à chaque rendu : deux clés arbitraires concurrentes
doivent encore aboutir au même résultat selon 21D. Une tentative déjà liée à Order
retourne toujours sa commande figée avant toute revalidation. Un nouvel achat
volontaire utilise la génération de panier suivante, comme aujourd'hui.

Après création, aucun changement de code, de relais ou de frais en place sur une
commande payable. Pour changer le contrat : annulation sécurisée 21C, résolution de
la réservation, puis nouvelle commande et nouvelle confirmation du client. Une
modification purement logistique après paiement doit être tracée, sans réécrire le
snapshot commercial ni augmenter le montant encaissé.

Une garde d'ouverture explicite doit contrôler les nouvelles commandes commerciales
et leur paiement. Ne pas déduire l'ouverture ou la fermeture de la seule présence
d'une clé Stripe. Les commandes historiques déjà créées conservent leur circuit
de reprise sécurisé ; ne pas les bloquer par une désactivation générale imprécise.
Les URLs success/cancel proviennent d'une configuration canonique validée, pas d'un
Host arbitraire ; la liste des hôtes de production est actuellement commentée.

### Politique simple à administrer

Pour 200 commandes/an, garder Rails/PostgreSQL, une seule administration et deux
modes. Pas de moteur générique de campagnes, microservice de prix, cache de quotas,
EDI ni orchestration distribuée. Des règles de livraison locales publiées et
versionnées suffisent ; pas d'appel transporteur pour recalculer chaque panier.
Une grille au poids n'est à ajouter que si la politique retenue l'exige réellement.

## 4. Modèles et migrations nécessaires, sans les exécuter

Toutes les propositions sont additives, avec champs nullable pour l'historique et
contraintes ciblées sur les nouvelles versions. Ne pas convertir les anciens prix
TTC en HT et ne pas renseigner arbitrairement les taxes des commandes anciennes.

| Support | Évolution recommandée | Autorité / contraintes |
| --- | --- | --- |
| Règles fiscales / Product | Catégorie ou référence de taux fiscal validée ; taux 550 points de base seulement après validation du périmètre | Éviter un taux mutable utilisé pour relire l'historique ; snapshot sur la ligne |
| ShippingRate, nouveau modèle simple | mode relay/home, zone, montant TTC, seuil relay de 6000, traitement fiscal explicite, actif, révision | Éditer/publier une nouvelle révision ; configuration incomplète non sélectionnable, ancien devis non repricé |
| CheckoutAttempt | Révision, empreinte et données de devis temporaire avant création | Token et association unique à Order inchangés ; aucune consommation au simple affichage |
| Order | commercial_version, currency EUR, pricing_policy_version, quote_digest ; promotion_snapshot, delivery_snapshot et tax_breakdown | Réutiliser subtotal_cents/discount_cents/shipping_cents/total_cents ; produits après remise dérivés, pas de colonne redondante |
| OrderItem | discount_cents de ligne, tax_rate_bps, total_excl_tax_cents, tax_cents ; snapshot SKU/conditionnement utile à la préparation | unit_price_cents reste TTC avant remise ; net TTC = prix × quantité − remise ; nom historique existant inchangé |
| PromotionReservation, nouveau modèle | FK promotion/commande/tentative, email normalisé figé, état held/confirmed/released/review, montants/conditions figés, échéance de contrôle, motif et timestamps de transition | Unicité commande et tentative ; vérification du quota sous verrou promotion ; pas de compteur client |
| PromotionCodeRedemption existant | Réutiliser le registre confirmé et son snapshot readonly ; liaison éventuelle à la réservation | order_id unique ; pas de double confirmation ni de second code ; le registre ne contient pas les simples réservations |
| StripeCheckoutAttempt, nouveau registre de requêtes | FK Order, génération, prédécesseur, clé idempotente unique, requête JSON figée et empreinte, version API/constructeur, session distante unique si connue, état et timestamps | Une requête immuable par génération ; pas une seconde commande ou un second montant payable |
| Préparation / expédition | shipping label reference, tracking_number, carrier et sent_at ; adresse opérationnelle corrigée séparée si nécessaire | Une petite extension Order suffit en V1 mono-colis ; Shipment séparé seulement si plusieurs colis deviennent nécessaires |

Les snapshots d'Order définissent le contrat avant paiement ; le registre promotionnel
confirmé en garde la trace au paiement. Ne pas attendre le webhook pour capturer
les conditions d'un code qui aurait pu être modifié entre-temps. La réduction exacte
reste Order.discount_cents ; ne pas maintenir une deuxième valeur recalculée ailleurs.

Contraintes à prévoir : montants non négatifs, discount ≤ subtotal,
`total = subtotal - discount + shipping`, chaque remise de ligne ≤ son brut, et
`HT + TVA = net TTC` pour chaque composant. Les égalités entre tables requièrent
une validation transactionnelle dédiée ; un simple CHECK Order ne peut pas sommer
les OrderItem. Index uniques et FK protègent identité et historique. Des colonnes
bigint monétaires sont optionnelles : garder d'abord les bornes actuelles et vérifier
**aussi le total avec port**, pas seulement le sous-total des produits.

Compatibilité : commercial_version NULL signifie ancien contrat, inchangé. Conserver
le chemin de paiement historique et ses garanties pour ces commandes ; ne pas leur
ajouter rétroactivement un port ou une promotion. Décider de les honorer telles
quelles ou de les annuler explicitement avec 21C puis proposer une nouvelle commande.
Une création Stripe déjà incertaine avant déploiement ne peut pas recevoir une
requête « corrigée » sous son ancienne clé : rétablir ses paramètres exacts ou
rapprocher manuellement, en conservant le refus de reprise au-delà de la fenêtre sûre.

## 5. Promotions, concurrence et cycle des réservations

### Moment où les conditions sont évaluées

Code normalisé vérifié à l'aperçu, sans réservation. À la création effective,
revalidation de l'activation, début inclus/fin exclue, minimum avant remise, email,
quota global et limitation client, à un instant serveur capturé dans la transaction.
La règle proposée est d'honorer ensuite cette remise sur la commande créée, même
si le code expire ou est désactivé pendant le paiement. Une simple vue antérieure
à l'expiration ne crée aucun droit à la remise. Politique à valider par le propriétaire.

Soit C le nombre de confirmations dans PromotionCodeRedemption et H les réservations
en held ou review : une nouvelle réservation n'est admise que si C + H < max_uses.
Une réservation confirmed n'est plus comptée dans H : elle est déjà représentée
dans C. Même vérification pour l'email lorsque la limitation par client s'applique.
Le snapshot de cette limitation est conservé, mais les nouveaux usages sont admis
selon la règle courante. Un email reste une adresse déclarée, pas une identité
prouvée ; conserver les limites de 21H et ne pas exposer les usages des autres clients.

### Ordre de verrouillage concret

- **Nouvelle commande :** verrou CheckoutAttempt ; si Order existe, retour immédiat
  du résultat, sans verrou promotion. Sinon, verrou PromotionCode s'il y a un code,
  puis Product par ID croissant ; calcul final, création de la nouvelle Order,
  lignes, réservation, association de tentative et jobs dans une transaction.
- **Paiement confirmé / annulation locale / rapprochement :** verrou de l'Order
  existante, puis PromotionCode, puis réservation. Les politiques de livraison/taxe
  chargées doivent être des révisions publiées immuables, pas des réglages modifiés
  au milieu du calcul.
- Ne jamais prendre PromotionCode puis tenter de verrouiller une **Order existante**.
  L'insertion d'une Order nouvelle, non visible avant commit, ne constitue pas ce
  chemin inverse. L'administration d'une promotion ne parcourt pas ses commandes
  avec le verrou promotion maintenu.
- Création/annulation Stripe : conserver le verrou consultatif par commande, avant
  la phase de réseau, **sans transaction SQL ni verrou de ligne pendant ce réseau**.
  Le webhook conserve son verrou Order autonome et peut gagner la course pendant
  une expiration distante, comme dans les tests 21C.

Le compte, sa vérification et l'insertion d'une réservation sont protégés par le
même verrou promotion. Tous les écrivains, y compris reprise, libération et actions
administrateur, respectent ce protocole. L'unicité SQL d'une réservation/commande
et du registre complète le verrou, elle ne remplace pas le calcul de capacité.
Une transaction échouée ne laisse ni commande partielle ni quota bloqué ni job isolé.

### Transitions recommandées

| Situation | Réservation et commande |
| --- | --- |
| Devis affiché / code saisi | Aucun enregistrement de consommation ; aucune réservation |
| Commande créée avec code | held, snapshot et remise figés atomiquement avec Order pending |
| Paiement valide sur pending | Sous verrous, insertion unique du registre, held → confirmed, Order paid et deux notifications atomiques |
| Webhook répété / second événement équivalent | Aucun nouvel usage, mail ou changement de remise ; vérifier l'identité de session et le snapshot |
| Paiement encore en cours ou inconnu | held/review continue de bloquer la capacité ; pas de libération |
| Annulation/expiration prouvée non payable | Order cancelled et held → released dans la même transaction finale |
| Paiement valide après annulation | Incident 21C, Order reste cancelled, pas de mail client de confirmation ; réservation en revue et rapprochement financier |

Ne pas ajouter la confirmation du quota dans un job asynchrone après mark_paid! :
un crash pourrait séparer paiement local et consommation. Étendre la transaction
existante de ProcessStripeWebhook/OrderWorkflow et les contraintes uniques, plutôt
que compter seulement les IDs d'événements. Une commande déjà paid/sent/done ne
reçoit pas une nouvelle remise à la réception d'un événement. Produit devenu
indisponible avant création : refus métier ; après création : ne pas repricer ni
effacer la commande. Si elle ne peut plus être honorée, intervention explicite et
annulation sécurisée si encore possible ; après paiement, rapprochement commercial
séparé, sans prétendre qu'un simple changement de catalogue annule l'encaissement.

### Abandon, expiration et paiement tardif

Une échéance de réservation déclenche un **contrôle**, pas sa libération aveugle.
Pour une commande sans session et sans création incertaine, prendre le verrou
consultatif, vérifier l'absence de paiement/création, puis annuler et libérer sous
verrous locaux : un nouveau clic payer sera ensuite refusé par le statut annulé.
Avec session, appliquer les preuves 21C : expiration/relecture, statut impayé et
PaymentIntent absent ou annulé. Un simple échec de carte, retour cancel, cookie
perdu, webhook en retard ou timeout ne satisfait pas ces preuves.

Ne pas faire tout le job d'expiration dans une transaction. Lecture et preuve réseau
sous verrou consultatif, puis transaction locale courte avec relecture Order et
réservation : si le webhook a gagné, confirmer le paiement et ne pas libérer.
Un job Solid Queue périodique peut sélectionner les échéances, avec reprises
idempotentes et liste admin des cas bloqués. Ne pas choisir un TTL ni un nombre de
relances comme décision commerciale implicite dans ce rapport.

Un paiement anormal réellement reçu après une libération ne doit jamais être rejeté
pour « préserver le quota » : enregistrer l'incident, conserver les montants encaissés
et le snapshot, bloquer/rapprocher l'usage litigieux. Si la capacité avait déjà été
réattribuée, signaler l'exception à l'admin ; ne pas prétendre garantir l'absence
mathématique de dépassement en ignorant un encaissement. Une preuve de non-payabilité
avant libération reste la protection normale. Les remboursements ne restituent pas
le quota automatiquement dans la proposition initiale ; décision commerciale séparée.

## 6. Calcul TTC, réduction, livraison, HT et TVA

### Chaîne de calcul unique

Tous les montants de sortie sont des centimes entiers, devise EUR.

1. Brut de ligne `b_i = unit_price_cents_i × quantity_i` ; `B = somme(b_i)`.
2. Vérifier le minimum de promotion sur B, hors port et avant remise.
3. Pourcentage : valeur décimale exacte de 21H, calcul rationnel/BigDecimal,
   arrondi HALF_UP une seule fois sur B. Fixe : entier. `D = min(remise, B)`.
   Ne pas tronquer les pourcentages fractionnaires autorisés en 21H en les
   convertissant arbitrairement en pourcentages entiers ou points de base entiers.
4. `N = B - D`, produits TTC après remise.
5. Livraison relais : gratuite si N ≥ 6000, sinon tarif publié de la zone retenue.
   À domicile : tarif publié payant même si N ≥ 6000. Mode non configuré ou zone
   non couverte : erreur métier, jamais fallback gratuit.
6. `F = port TTC` ; `T = N + F`, avec contrôles de bornes et d'égalité.
7. Ventiler D entre lignes puis extraire HT/TVA des nets produits et du transport
   selon leurs traitements fiscaux explicitement validés.

Une allocation proportionnelle déterministe convient : pour B > 0, attribuer
`floor(D × b_i / B)` à chaque ligne, puis les centimes restants selon les plus grands
restes, départagés par product_id croissant. Conserver cette règle/version et les
montants alloués. Pour B = 0, D = 0, aucune division. Invariants : somme des remises
= D, remise de ligne ≤ b_i, somme des nets = N. Les frais de transport ne reçoivent
aucune partie de la remise.

### TVA : règle arithmétique proposée, validation fiscale préalable

Le propriétaire annonce 5,5 % sur les produits ; le statut TVA du vendeur et
l'applicabilité par référence/territoire doivent être confirmés avant publication.
Ne pas ajouter 5,5 % aux prix TTC existants. Représenter les taux fiscaux confirmés
par des entiers, par exemple 550 points de base pour 5,5 %.

Pour un composant TTC c et un taux t en points de base :

- `HT = HALF_UP(c × 10000 / (10000 + t))` ; `TVA = c - HT`.
- Pour n ≥ 0 et d > 0 entiers : `HALF_UP(n/d) = (2n + d) div (2d)`.
- Extraction une fois **par ligne commerciale entière**, après répartition de la
  remise, pas par unité avant multiplication. Une ligne de quantité deux reste
  une ligne fiscale ; sommer les HT/TVA des lignes, sans réarrondir le total par
  une autre méthode. Total HT + total TVA = T, transport compris.
- Conserver les bases et montants par taux dans tax_breakdown. Si un transport
  devait être ventilé entre plusieurs traitements, sa règle de ventilation doit
  être validée puis figée de la même façon ; pas de taux transport implicite.

Le BOFiP distingue les frais accessoires intégrés à la vente et les cas où une
prestation de transport est réellement distincte. Une ligne de port séparée ne
permet donc pas de conclure seule au taux ou à une exclusion de TVA. Faire valider
la qualification du transport, son traitement et la méthode de ventilation par le
comptable à partir de la vente et du contrat réels ; ce rapport ne fixe ni 5,5 %
ni 20 % sur le transport. [BOFiP, BOI-TVA-BASE-10-20-10, II-A](https://bofip.impots.gouv.fr/bofip/705-PGP.html/identifiant=BOI-TVA-BASE-10-20-10-20220629).

La méthode d'arrondi ci-dessus est une recommandation de conception à faire valider
avec la facture, pas une obligation fiscale déduite de cette source. Ne pas décider
que la TVA déductible sur une facture transporteur impose automatiquement le taux
à refacturer au client. Un port offert a un TTC facturé nul ; ce n'est pas une
preuve d'exonération ni un transfert du coût du transporteur vers le client.

### Exemples d'acceptation, sans tarif de transport inventé

R = tarif relais TTC confirmé sous seuil ; H = tarif domicile TTC confirmé.
Ces lettres restent des variables, pas des montants contractuels proposés.

| Panier / promotion d'exemple | B | D | N | Port relais | Total relais | Total domicile |
| --- | ---: | ---: | ---: | --- | --- | --- |
| Duo sans code | 7900 | 0 | 7900 | 0 | 7900 | 7900 + H |
| Duo −10 % | 7900 | 790 | 7110 | 0 | 7110 | 7110 + H |
| Duo −1900 centimes | 7900 | 1900 | 6000 | 0 | 6000 | 6000 + H |
| Duo −1901 centimes | 7900 | 1901 | 5999 | R | 5999 + R | 5999 + H |
| Duo −25 % | 7900 | 1975 | 5925 | R | 5925 + R | 5925 + H |

Ces remises servent uniquement à définir des tests ; aucun code réel créé.
Exemple fiscal de la méthode, sous hypothèse produit à 5,5 % : 1750 TTC donne
1659 HT et 91 TVA en centimes. Ces exemples arithmétiques ont été vérifiés
séparément en calcul entier pendant l'audit, sans toucher aux données.

### Égalité avec Stripe et historique des requêtes

Recommandation : Rails conserve l'unique moteur de promotion/tarification. Envoyer
les lignes **déjà nettes TTC** à Stripe ; ne pas activer une saisie de code Stripe,
un coupon distant supplémentaire, une quantité modifiable ou une option susceptible
de changer le contrat à l'intérieur de Stripe.

Si le net d'une ligne n'est pas divisible par sa quantité q, ne pas arrondir le prix
unitaire puis multiplier : diviser le net en `a, r = divmod(net, q)`, transmettre
q − r unités à a et r unités à a + 1, avec le même libellé historique et une
correspondance vers la ligne locale. Omettre les groupes de quantité zéro. Exemple
technique : trois sachets à 1750, remise de ligne 1, net 5249 ; deux unités à 1750 et
une à 1749 donnent exactement 5249. Le découpage technique ne crée pas plusieurs
lignes fiscales locales ni des stocks distincts.

Envoyer **une seule** shipping_option correspondant au mode déjà choisi, pour le
montant F figé, y compris zéro en relais offert. Stripe documente des shipping rates
fixes par commande et `shipping_rate_data` lors de la création de session. Le choix
commercial et le calcul restent ici côté Rails. Ne pas activer Stripe Tax ou un
supplément fiscal qui ajouterait une taxe aux TTC déjà arrêtés. Si la TVA doit être
affichée fiscalement dans les reçus Stripe, traiter cette exigence séparément et
vérifier ses arrondis ; sinon la ventilation locale et la facture locale font foi,
le reçu Stripe n'est pas utilisé comme facture TVA de référence.
[Stripe, frais de livraison Checkout](https://docs.stripe.com/payments/during-payment/charge-shipping?payment-ui=stripe-hosted).

Avant l'appel, contrôler `somme(lignes Stripe) + shipping = T`. Au retour ou au
rapprochement d'une session ouverte, vérifier session, commande, EUR, montant et
empreinte attendus. Garder la collecte du relais et de l'adresse de livraison dans
Rails ; ne pas remplacer les coordonnées figées par une adresse différente saisie
pour le paiement. Si Stripe collecte une adresse de facturation, son usage est
distinct et ne doit pas changer la zone ou le prix d'expédition.

La requête complète, son hash, ses libellés, URLs et paramètres sont figés dans
StripeCheckoutAttempt avant la première émission ; une reprise rejoue exactement
cet objet, pas un constructeur dépendant du code/catalogue désormais courant.
Une clé stable identifie une génération ; une nouvelle génération exige la preuve
que la précédente n'est plus payable, comme 21C.

Stripe API v1 compare les paramètres d'une reprise et peut supprimer une clé après
au moins 24 heures. La barrière locale existante de 23 heures pour une création
incertaine doit être conservée ; ce n'est pas un délai d'expiration du paiement ou
du quota. Au-delà, rapprocher la session distante plutôt que réémettre aveuglément.
[Stripe, requêtes idempotentes](https://docs.stripe.com/api/idempotent_requests).

### Montants nuls et très petits montants

Ne pas assouplir globalement le contrôle `payment_status == paid`. Stripe propose
un parcours de commande sans coût, sans PaymentIntent, qui nécessite une gestion
dédiée. Le minimum publié pour un règlement en EUR est 0,50 €, sous conditions de
règlement/moyen de paiement à vérifier pour le compte réel.
[Stripe, commandes sans coût](https://docs.stripe.com/payments/checkout/no-cost-orders.md?payment-ui=stripe-hosted),
[Stripe, montants minimaux](https://docs.stripe.com/currencies#minimum-and-maximum-charge-amounts).

Décision nécessaire : bloquer explicitement avant création un total non payable
avec message métier, ou développer un parcours gratuit distinct, validé côté
serveur et sans fausse affirmation d'encaissement. Ne jamais arrondir T vers le
minimum Stripe ni supprimer silencieusement la remise. Un code à 100 % ne remise
pas le transport ; son effet sur un total nul dépend donc aussi de F. Tester les
lignes nettes nulles dans un panier dont le port reste payant.

## 7. Mondial Relay et livraison à domicile

### Quatre fonctions séparées

| Fonction | Source de vérité et moment |
| --- | --- |
| Calcul de frais | Règle Rails publiée, zone/mode et N après remise ; figée avant paiement |
| Choix du relais | Sélection du client puis contrôle de référence/pays/service ; snapshot avant paiement |
| Création de l'étiquette | Après paiement confirmé et contrôle de préparation ; manuelle en première version |
| Suivi et expédition | Numéro et transporteur enregistrés par l'admin ; mark_sent! au départ effectif, pas à la simple création du PDF |

Le prix facturé au client n'est pas automatiquement le prix d'achat de l'étiquette.
Les paramètres/limites dépendent du compte et du contrat : aucun tarif, dimension,
poids maximum contractuel ou promesse de délai n'est déduit d'une page publique.
Poids du pot vide 39 g + 250 g net = 289 g avant carton/calage ; deux pots = 578 g
avant emballage de colis. Ne pas utiliser 250, 289, 500 ou 578 comme poids final
d'expédition sans pesée et confirmation de l'emballage.

### Données à enregistrer

Commun : mode, transporteur/service commercial, pays, zone appliquée, révision du
barème, montant de port et motif de gratuité, identité du destinataire, contacts
nécessaires au contrat, poids de colis confirmé si pertinent au tarif. Pays et
code postal contrôlés côté serveur ; une valeur `FR` ou cinq chiffres seuls ne
résolvent pas le périmètre Corse/outre-mer. Pas d'acceptation automatique de toutes
les destinations d'un widget parce que le vendeur annonce « France ».

Relais : identifiant stable **pays + référence opérateur**, type Point Relais ou
Locker si admis au contrat, nom et adresse canonique, date/source de vérification,
snapshot de la sélection et coordonnées du destinataire, dont téléphone si requis.
Conserver l'adresse de facturation/client séparément ; ne pas la remplacer par
celle du commerce relais. L'identifiant est une chaîne opaque, sans conversion
en entier qui perdrait des zéros ou hypothèse de longueur inventée.

Domicile : adresse complète structurée, destinataire, pays/code postal et téléphone
si requis, transporteur/service retenu. Le transporteur domicile en France reste à
choisir : ne pas supposer que le contrat Mondial Relay le couvre.

Étiquette/suivi : référence externe, date de création, numéro de suivi, transporteur,
expédié le et auteur de la saisie. Éviter de conserver publiquement un PDF contenant
des adresses ; une URL de suivi est produite depuis un modèle de transporteur
connu, pas exécutée ou téléchargée arbitrairement depuis une saisie client.

### Solutions envisageables pour sélectionner un relais

La documentation officielle expose widget, Connect et web services ; la boîte à
outils distingue recherche/détail de relais et création d'étiquette en API. Ce sont
des fonctions séparables, pas une obligation d'automatiser tout le transport.
[Mondial Relay, outils techniques](https://www.mondialrelay.fr/documentation-technique/boites-a-outils/).

| Option | Avantage | Limite / condition de lancement |
| --- | --- | --- |
| Lien vers le chercheur officiel + référence saisie | Aucun SDK ni API immédiate ; utile pour maquette/pilote | Champ caché ou saisie libre non fiables ; prévoir vérification opérateur et confirmation avant de rendre payable, pas un relais arbitraire encaissé sans contrôle |
| Petit référentiel de relais validés manuellement | Sélection contrôlée sans API ; adapté à un périmètre local limité | Ne couvre pas de fait toute la France, se périme ; horodatage de contrôle et procédure de remplacement nécessaires |
| Widget officiel + vérification côté serveur | Parcours client plus direct ; pas besoin d'automatiser les étiquettes | Vérifier la version/support du compte, accessibilité, scripts et dépendances, puis revalider l'ID via une source opérateur avant validation |
| Recherche/détail via web service avec liste Rails accessible | Contrôle des données et du parcours, secrets serveur | Petit adaptateur réseau, erreurs/timeout/cache à tester ; à développer dans un ticket dédié, sans création d'étiquettes obligatoire |

Un guide officiel de widget V4.1 daté de 2019 décrit jQuery ; ce n'est pas une
preuve que cette version convient aujourd'hui au projet Importmap/Stimulus. Faire
confirmer la solution supportée et ses conditions avant de choisir un SDK ; ne pas
copier les anciennes versions de dépendances du guide.
[Guide widget officiel daté](https://www.mondialrelay.fr/media/122714/widget-v-41.pdf).

Recommandation : étudier dès maintenant l'interface et les données sans appeler
l'API ; pour une ouverture nationale en paiement immédiat, retenir une sélection
vérifiée avant paiement, par widget supporté + contrôle serveur ou liste de recherche
Rails. Une panne ou un relais fermé oblige à choisir un autre relais et reconfirmer,
pas à remplacer silencieusement la destination. Un relais changé après paiement
nécessite accord client et trace logistique, sans altération du contrat financier.
Un secret d'API opérateur ne figure jamais dans le HTML ; seuls les identifiants
explicitement publics du mécanisme choisi y ont leur place.

### Première version avec étiquettes manuelles

À 200 colis/an, soit environ quatre par semaine, la création manuelle puis saisie
du suivi paraît proportionnée : préparer l'envoi depuis les données figées de la
commande payée, créer l'étiquette dans l'outil professionnel disponible, peser le
colis, saisir le suivi et marquer l'envoi au départ effectif. Une interruption de
ce travail ne doit ni refaire payer le client ni recréer sa commande.

Connect est présenté par Mondial Relay comme un extranet de création d'expéditions
et de suivi. Vérifier son accès dans le contrat du propriétaire ; cela n'impose pas
une API d'étiquette dans Rails.
[Mondial Relay, Connect](https://www.mondialrelay.fr/solutions-professionnels/nos-services-ecommercants/integrations-techniques?tab=connect).

Déclencher une automatisation des étiquettes seulement si les doubles saisies
posent réellement problème. Son coût doit être séparé de la sélection du relais,
du calcul de frais et du simple stockage d'un numéro de suivi.

## 8. Décisions commerciales et fiscales encore nécessaires

| Décision à obtenir | Responsable proposé | Effet si absente |
| --- | --- | --- |
| Pays et zones exactes : métropole continentale, Corse, outre-mer, exclusions et adresses particulières | Propriétaire + transporteurs ; comptable pour juridictions | Bloquer les destinations non explicitement couvertes |
| Contrat et services relais/Locker admis, téléphone requis, sélection supportée | Propriétaire / Mondial Relay | Pas de choix payable non validé |
| Transporteur et tarif domicile ; tarif relais sous seuil, forfait ou tranches de poids, limites de colis | Propriétaire / transporteurs | Mode incomplet désactivé ; aucun montant estimé utilisé comme tarif contractuel |
| Confirmer seuil 6000 TTC après remise, inclusif, uniquement relais, et éventuelles exceptions de zone | Propriétaire | Ne pas annoncer une gratuité plus large que la règle publiée |
| Régime TVA du vendeur, taux de chaque référence et territoire, traitement du transport et remises, arrondis/facturation | Comptable / propriétaire | Pas de ventilation fiscale commerciale déclarée définitive |
| Durée des commandes/réservations et règle d'honneur d'un code expiré après création | Propriétaire | Pas de libération arbitraire par TTL ; paramètres de devis non définitifs |
| Sort des anciennes commandes pending et des réservations après remboursement | Propriétaire | Ne pas repricer l'historique ni libérer un usage confirmé sans décision |
| Totaux nuls ou inférieurs au minimum payable | Propriétaire + validation technique Stripe | Refus métier explicite ou parcours gratuit spécifique, sans ajuster les centimes |
| Moyens de paiement autorisés et version API Stripe du compte | Propriétaire / intégrateur | Impossible de valider uniquement sur un happy path carte |

Le coût d'un pot, les tarifs publics d'un transporteur et ses factures ne deviennent
pas des prix de livraison client par déduction. Aucune de ces décisions n'est
prise automatiquement par cet audit.

## 9. Plan d'implémentation en petits tickets

Noms indicatifs, pas des tickets commencés ni une autorisation d'implémentation.

| Lot proposé | Livrable limité | Dépendance / critère de sortie |
| --- | --- | --- |
| 21J — Politique commerciale et fiscale | Choix du §8, règles de livraison publiées/versionnées et validation des taux | Tarifs et zones confirmés ; aucune valeur contractuelle inventée |
| 21K — Calculateur et snapshots | Service unique, allocation/remise/TVA, migrations additives et compatibilité historique, devis non encaissable | Tests de centimes, propriétés et arrondis ; feature d'application désactivée |
| 21L — Sélection de livraison | Mode/adresse/relais vérifié, snapshot et interface accessible ; pas d'API d'étiquette | Contrat, données nécessaires et preuve de sélection définis ; erreurs réseau simulées |
| 21M — Réservations de promotion | Modèle et transitions, verrouillage, jobs de contrôle et écritures confirmées préparées | Courses réelles PostgreSQL et rollback ; aucun branchement partiel sur paiement |
| 21N — Requêtes Stripe figées | Registre de générations, adaptateur depuis snapshots, montant TTC exact, reprise inchangée | Remplacement/reprise/23 h, aucune double session payable, anciens contrats couverts |
| 21O — Intégration coordonnée | Brancher devis confirmé → Order/réservation → Stripe → webhook/annulation/confirmation | Livrer tous les côtés ensemble, derrière activation explicite ; aucune fenêtre où seuls les totaux locaux changent |
| 21P — Préparation manuelle et recette | Administration du suivi, confirmation d'expédition, recette en environnement de test et procédures de rapprochement | Validation des factures, montants, suivi, jobs et incidents ; autorisation séparée d'ouverture |

Tous les ajouts restent inactifs jusqu'à l'intégration coordonnée et à sa recette.
Le compte propriétaire demeure la seule administration nécessaire. Aucun besoin
de workflow multi-administrateur, d'outil promotionnel externe ou de Stripe Tax
n'est déduit du volume annoncé.

## 10. Plan de tests et non-régression

### Calculs et contrats

- Cas du tableau §6 ; seuil 5999/6000/6001 après remise, domicile jamais offert par
  le seul seuil relais, minimum promotion évalué avant réduction.
- Remises fixes/proportionnelles, 100 %, très petites fractions acceptées en 21H,
  arrondis à demi-centime, prix nuls, plafonnement, grandes quantités et dépassement
  de stockage après ajout du port. Aucun flottant dans le calcul monétaire.
- Allocation : somme exacte, plafonds par ligne, égalités HT+TVA, réordonnancement
  d'entrée sans changement, égalités par taux ; distinguer arrondi par ligne et
  par unité. Transport explicitement paramétré, configurations fiscales absentes
  refusées, transport à autre taux et cas de ventilation validée si nécessaire.
- Propriétés sur jeux de paniers : D entre 0 et B, N + F = T, agrégats égaux aux
  lignes et à la requête Stripe, pas de mutation des paramètres d'entrée.
- Devis périmé : changement prix, code, email, quantité, adresse, relais ou politique
  demande reconfirmation, sans ordre ni réservation partiels ; référence devenue
  inachetable refusée. Un ancien devis ne publie pas de produit inactif.

### Concurrence et idempotence, avec vraies connexions PostgreSQL

- Deux commandes sur la dernière utilisation globale : une seule réservation.
  Même email normalisé, codes distincts, plusieurs emails, passage held → confirmed
  sans double compte. Quotas abaissés et désactivation pendant une réservation.
- Deux POST, même tentative ou clés arbitraires distinctes : une Order, une
  réservation, un snapshot, deux jobs initiaux ; erreur sur la deuxième ligne ou
  mise en queue : rollback de tous ces objets, requête concurrente en attente
  capable de réussir ensuite.
- Tentative déjà consommée, ancien cookie/requête rejouée, authentification en
  cours de checkout, autre compte/visiteur, achat volontaire suivant : mêmes
  garanties que [CheckoutConcurrencyTest](../test/services/checkout_concurrency_test.rb)
  et [CheckoutTest](../test/integration/checkout_test.rb), sans quota supplémentaire.
- Annulation contre création de session, webhook contre expiration/libération,
  job contre clic payer : ordre des verrous observé, aucune transaction SQL pendant
  le réseau, pas de réservation libérée sous un paiement gagné par le webhook.

### Stripe, sécurité et opérations

- Total et devis figés : prix/nom produit, code et frais modifiés ensuite sans
  altérer Order, lignes, taxes, montant reçu ni payload idempotent.
- Payload exact réémis après timeout et renommage/déploiement, limite locale 23 h,
  session ouverte réutilisée avec vérification, session terminée non remplacée,
  session expirée dont PaymentIntent reste payable refusée.
- Signature, EUR, mode, montant, session et métadonnées ; event ID rejoué et deux
  événements de même paiement ; paiements retardés et webhook précédant le retour
  create ; échec d'insertion du registre ou job → pas d'acquittement mensonger.
- Paiement finalement réussi sur commande annulée : même incident 21C, alerte
  dédupliquée, pas de réouverture automatique, quota en rapprochement. Stripe
  prévoit doublons et ordre non garanti des événements : ne pas dépendre de leur
  ordre d'arrivée. [Stripe, comportements des webhooks](https://docs.stripe.com/webhooks#event-delivery-behaviors).
- Reconnaître les sessions connues des générations précédentes pour rapprochement,
  sans accepter un ID arbitraire ni laisser deux générations payables. Un encaissement
  distinct sur une autre génération connue est un incident à rapprocher, même si
  Order est déjà paid : ne pas le confondre avec un doublon de webhook ou recréditer
  automatiquement un quota. Montant nul,
  minimum payable et lignes nettes nulles couverts selon la décision du §8.
- CSRF et propriété de session pour les choix/devis, refus de montants/relai/code
  forgés, admin seulement pour tarifs/promotions/suivi ; aucune donnée d'un autre
  client dans les erreurs. Point relais fermé, pays non couvert et panne opérateur
  bloquent proprement le choix. Secrets opérateurs/Stripe jamais dans le navigateur.
- Recette Stripe en environnement de test dédié avec moyens de paiement retenus,
  facture et emails conformes au même snapshot ; étiquettes manuelles et saisie de
  suivi sans nouveau paiement. Aucune modification de montant après création.

Rejouer `bin/rails test`, les tests système, RuboCop sur les fichiers modifiés et
`git diff --check` à chaque lot de code. Conserver explicitement les suites
[annulations](../test/services/stripe_cancellation_test.rb),
[courses 21C](../test/services/stripe_cancellation_concurrency_test.rb),
[Stripe Checkout](../test/services/create_stripe_checkout_session_test.rb),
[webhooks](../test/integration/stripe_webhooks_test.rb),
[transactions courriels](../test/services/order_mail_transaction_test.rb) et les
tests 21G/21H. La dernière exécution rapportée par 21H est 280 tests Rails et
18 tests système réussis ; ces résultats ne constituent pas une exécution 21I.

### Vérifications effectuées pour ce rapport

Inspection du code et des tests, lecture des rapports, consultation de sources
primaires officielles Stripe/Mondial Relay/BOFiP au 15 octobre 2026, contrôle des
exemples numériques en arithmétique entière. Aucun compte transporteur ou Stripe,
contrat, état fiscal du vendeur ou environnement de production vérifié en direct.
Aucun appel de création/expiration/paiement et aucune API métier transporteur.

Modification 21I limitée à `docs/TICKET_21I.md` ; travaux 21H conservés. Aucun
code métier, migration, dépendance ou donnée modifié. Tests applicatifs non
relancés pour cette modification documentaire ; contrôle `git diff --check` et
vérification de conservation des fichiers préexistants réussis à la clôture.

**Arrêt après le rapport. Aucun lot proposé ci-dessus n'est implémenté.**
