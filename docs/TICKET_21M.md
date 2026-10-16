# Ticket 21M — Réservation concurrente des codes promotionnels

Branche `boutique`, 16 octobre 2026. Lecture intégrale des rapports
[21I](TICKET_21I.md), [21H](TICKET_21H.md), [21K](TICKET_21K.md),
[21L](TICKET_21L.md), [21C](TICKET_21C.md) et [21D](TICKET_21D.md), puis
inspection des modèles, services de paiement, annulations, webhooks et tests.

**Persistance et opérations internes uniquement. Aucune promotion branchée au
checkout, à Stripe ou aux webhooks. Aucun job récurrent ni activation commerciale.**

## 1. Architecture

[PromotionReservation](../app/models/promotion_reservation.rb) conserve une
réservation par commande. Le rattachement à CheckoutAttempt est indirect et unique
via Order : l'unicité existante `checkout_attempts.order_id` et la nouvelle unicité
`promotion_reservations.order_id` évitent une seconde identité à synchroniser.
Pas de réservation sans commande, de compteur en session ni de backfill.

[PromotionReservations](../app/services/promotion_reservations.rb) est la seule
API d'écriture métier prévue. Elle recharge les données sous verrous PostgreSQL,
ne fait aucun appel réseau et ne produit aucun job ou email. Les méthodes prennent
des identifiants internes ; ce service ne contrôle pas les droits d'un utilisateur
et ne doit pas être exposé directement comme endpoint.

Les premières réservations exigent une commande commerciale pending avec les
snapshots 21K, sans session Stripe, PaymentIntent ou création incertaine. Les
commandes anciennes sont refusées et restent inchangées. Les totaux, la devise,
le snapshot et l'email sont relus en base ; aucun montant de formulaire n'est pris
comme autorité. La remise est vérifiée avec CommercialMoney, sans nouvelle formule.
Les conditions du snapshot doivent correspondre aux conditions actuelles du code,
avec l'email normalisé de 21K lorsqu'il est limité par client.

## 2. Migration et contraintes SQL

[20261016120000_create_promotion_reservations.rb](../db/migrate/20261016120000_create_promotion_reservations.rb)
est additive et réversible. Appliquée localement en development ; Rails a préparé
le schéma des bases de test. Aucun environnement de production visé.

La nouvelle table contient :

- FK obligatoires vers PromotionCode et Order ; index unique sur order_id.
- FK facultative et unique vers PromotionCodeRedemption, obligatoire uniquement
  en état confirmed. Le registre historique et ses lignes ne sont pas modifiés.
- Email normalisé, remise exacte en centimes integer, snapshot JSONB des conditions.
- État texte, held_at obligatoire, confirmed_at, released_at, reviewed_at,
  check_after facultatif, motif et preuve JSONB de libération.
- created_at et updated_at.

CHECK PostgreSQL : état reconnu et dates/motif cohérents, remise non négative,
email non vide trim/minuscules, snapshot objet non vide, lien registre présent
si et seulement si confirmed, preuve objet non vide lorsque released_at existe,
dates de transition postérieures ou égales à held_at. Index partiels sur
promotion/email et check_after pour held/review. Les FK empêchent les suppressions
de parents référencés ; aucun cascade de l'historique.

Les validations Active Record ajoutent format email, snapshot commercial complet,
bornes monétaires et unicité commande. Identité, email, montant, conditions et
held_at sont readonly ; destroy d'une réservation est refusé. Order et PromotionCode
gagnent uniquement leurs associations restrictives. Comme en 21H/21K, les écritures
SQL directes restent une responsabilité d'exploitation : pas de journal inviolable
ni de trigger global contrôlant toutes les transitions. La cohérence entre le
registre, la réservation et la commande relève des opérations transactionnelles.

## 3. États et transitions

| État | Capacité | Transition préparée |
| --- | --- | --- |
| held | Bloque une utilisation | Création avec commande ; vers confirmed, released ou review |
| review | Bloque une utilisation | Incertitude ou rapprochement ; vers confirmed si paiement régulier, ou released sur nouvelle preuve |
| confirmed | Compté uniquement dans le registre | Terminal ; aucune restitution sur remboursement |
| released | Ne bloque plus | Terminal pour les reprises ordinaires ; vers review pour une anomalie à rapprocher |

Une confirmation ne relit jamais l'activation, la période ou le quota courant.
Les conditions déjà accordées restent figées même si le code est désactivé,
modifié ou son quota abaissé pendant le paiement. Les nouvelles réservations
appliquent les règles actuelles et refusent un ancien snapshot devenu différent.

Une réservation libérée puis remise en revue conserve released_at et sa preuve,
mais rebloque la capacité. Elle ne peut plus être confirmée par cette API : le
rapprochement administratif est explicite, sans réouverture ni consommation
silencieuse supplémentaire. Un éventuel dépassement exceptionnel du quota après
réattribution doit être signalé lors du raccordement 21O, jamais masqué.

## 4. Opérations métier et atomicité

```ruby
service = PromotionReservations.new
service.reserve!(order_id: order.id, promotion_code_id: promotion.id, check_after: nil)
service.confirm!(order_id: order.id)
service.release!(order_id: order.id, proof: server_proof, reason: "Motif documenté")
service.review!(order_id: order.id, reason: "État du paiement incertain", check_after: nil)
service.read(order_id: order.id)
```

Ces exemples décrivent l'API interne ; ils ne sont pas à exécuter sur des commandes
réelles pour ce ticket. `Invalid#code` distingue les refus métier ; une absence
d'identifiant renvoie les erreurs Active Record habituelles.

`reserve!` contrôle activation, début inclus/fin exclue à l'instant serveur capturé
après les verrous, minimum avant remise, email, correspondance du contrat, montant
exact et quotas. Une répétition commande/code renvoie la réservation existante
avant toute revalidation courante, avec son état actuel, même released. Elle ne
crée jamais un second usage et ne réactive jamais une réservation. Un autre code
sur la même commande est refusé, y compris après libération.

`confirm!` exige Order paid/sent/done et paid_at. Le futur appelant doit d'abord
authentifier le paiement : ce statut local ne prouve pas un encaissement. Insertion
du registre depuis les conditions réservées, lien et transition confirmed sont
atomiques. Une ligne du registre déjà présente doit correspondre exactement à
commande, promotion, email, montant et snapshot ; sinon `ledger_mismatch`. Une
répétition ou deux callbacks simulés concurrents ne créent qu'une confirmation.

`release!` exige Order cancelled, aucun paid_at, PaymentIntent local, création
incertaine ou incident Stripe non résolu. Motif et preuve serveur sont requis.
Le replay d'une libération renvoie son résultat initial ; une réservation confirmed
ne peut jamais être libérée ou remise en revue.

`review!` exige un motif et conserve le quota bloqué. Le même motif et la même
échéance ne réécrivent pas les dates lors d'un replay. `read` recharge sous les
mêmes verrous et renvoie un objet readonly représentant l'état observé ; après
fin de transaction, un autre traitement peut évidemment le faire évoluer.

Chaque opération ouvre une transaction ou un savepoint `requires_new`. Un échec
de transition après insertion du registre annule aussi cette insertion, même si
l'appelant intercepte l'erreur. Une transaction externe reste nécessaire pour
inclure création de commande/lignes/tentative/jobs ou changement de statut Order.
Le service ne modifie jamais le statut de commande lui-même.

## 5. Quotas globaux et individuels

Sous le verrou de promotion : `consommé = COUNT(redemptions) + COUNT(held/review)`.
Une nouvelle réservation est acceptée uniquement si consommé < max_uses, quand
ce maximum existe. Les réservations confirmed sont exclues du second compte,
car représentées dans le registre. Les usages historiques sans réservation
restent comptés. Aucun compteur dénormalisé ou cache n'est nécessaire.

La même union des états bloque l'email lorsque once_per_customer est actif.
Normalisation trim/downcase pour invités et comptes, sans suppression des alias +,
points ou règles de fournisseur. Deux adresses différentes peuvent réserver
séparément, sous réserve du quota global. L'email reste déclaré : plusieurs
adresses contournent la limitation et une adresse partagée peut limiter plusieurs
personnes. Aucun rapprochement d'identité physique n'est promis.

Un quota abaissé sous les utilisations déjà promises ne révoque aucune réservation.
Les admissions suivantes sont bloquées jusqu'à capacité suffisante. Les écrivains
futurs du registre doivent tous suivre le protocole ; une écriture directe hors
service ne bénéficie pas de la garantie de quota.

## 6. Verrous et cycle de paiement préparé

Pour une commande existante : `Order FOR UPDATE -> PromotionCode FOR UPDATE ->
PromotionReservation FOR UPDATE`, conformément à 21I. La recherche initiale de
l'identité de réservation ne la verrouille pas avant la promotion. Le compte et
l'insertion sont protégés par le même verrou promotion. Les modifications admin
d'un code prennent naturellement son verrou de ligne PostgreSQL ; elles ne
parcourent pas les commandes.

En 21O, une nouvelle commande devra être créée sous `CheckoutAttempt ->
PromotionCode -> Product par ID croissant`, calculée et insérée dans la même
transaction que réserve/tentative/lignes/jobs. reserve! peut alors reprendre le
verrou de l'Order qu'elle vient d'insérer : elle n'est visible d'aucune autre
transaction. **Ne jamais appeler ainsi reserve! sur une Order préexistante en
ayant pris PromotionCode avant Order.** Un test exerce la séquence de nouvelle
commande sans modifier CheckoutOrder.

La future confirmation devra verrouiller Order, enregistrer paid/paid_at et appeler
confirm! dans la même transaction que les notifications. La future annulation
devra garder StripeOrderLock pendant la phase réseau et la transaction locale
finale, puis écrire cancelled et appeler release! atomiquement. Aucun réseau sous
transaction SQL ou verrou de ligne ; le webhook doit pouvoir gagner la course.
Les tests existants 21C continuent de vérifier ce comportement actuel.

## 7. Échéances, preuves et rapprochement

`PromotionReservation.due_for_check(at)` sélectionne uniquement held/review dont
check_after est renseigné et atteint. Aucune échéance par défaut, libération TTL,
tâche récurrente ou politique de durée n'est ajoutée.

Procédure future : sélectionner sans verrou durable, prendre StripeOrderLock,
relire la commande, vérifier le paiement hors transaction, puis ouvrir une courte
transaction Order -> promotion -> réservation. Recontrôler l'état et la session,
annuler et libérer seulement si toutes les preuves restent valables. Si paiement
gagnant ou réponse inconnue : conserver/revoir, sans libérer.

Preuve attendue, Hash à clés chaînes issu exclusivement du serveur :

- `checked_at` ISO 8601, non futur et au moins égal à held_at et à la dernière
  reviewed_at ; `checkout_session_id` correspondant à l'Order relue.
- Sans session : `source: "no_checkout"`, identifiants session/PaymentIntent nuls,
  absence locale de création incertaine et de paiement.
- Avec session : `source: "stripe"`, `checkout_status: "expired"`,
  `payment_status: "unpaid"`, clé payment_intent_id explicitement présente ;
  soit NULL, soit un identifiant non vide accompagné de
  `payment_intent_status: "canceled"` vérifié auprès de Stripe.

La preuve est conservée pour audit, mais ce Hash n'est pas un certificat signé.
L'API ne fait pas elle-même la vérification distante et ne doit jamais accepter
ce Hash depuis un navigateur. 21O devra produire ces observations depuis 21C et
les générations connues préparées en 21N, sous le verrou consultatif. Un statut
expiré local, retour cancel, erreur de carte ou timeout ne sont pas des preuves.

Paiement tardif sur commande annulée : conserver l'incident StripePaymentIncident
21C et son alerte dédupliquée, laisser la commande cancelled et demander review!.
Si la réservation était released, elle rebloque le quota en gardant sa preuve.
Ni remboursement, réouverture, nouvelle remise ni effacement du registre. La
résolution reste administrative ; aucun nouvel écran ou endpoint ajouté ici.

## 8. Vérifications et concurrence PostgreSQL

34 nouveaux tests : modèle, opérations et 12 scénarios concurrents. Les courses
utilisent de vraies connexions PostgreSQL avec PID distincts, deux threads et
une transaction retenue par une Queue. Le second traitement est observé en attente
via `pg_blocking_pids` avant libération du premier, sans mocks de verrous. Timeout
SQL borné pour détecter les blocages. Aucun interblocage observé.

Scénarios concurrents réussis : dernière place globale, replay même commande,
même email normalisé, emails distincts, rollback du premier détenteur, deux
callbacks de paiement simulés, confirmation face à une nouvelle demande,
libération face à une nouvelle demande, confirmation contre libération,
désactivation admin, changement de quota, lecture pendant transition.

Les autres tests couvrent held/review/confirmed/released, absence de double compte,
registre historique, snapshot figé, limites email, preuve absente/incohérente,
création incertaine/incidents, remboursement refusé, paiement tardif, reprise du
registre conforme ou divergent, contraintes SQL, commande ancienne, rollback
complet commande/tentative/réservation/registre et erreur SQL après insertion du
registre. Les callbacks simulés appellent uniquement l'API préparée ; les webhooks
existants ne sont pas branchés aux promotions pour les besoins des tests.

Résultats :

- `bin/rails test` : **381 tests, 10445 assertions**, aucun échec, erreur ou skip.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **21 tests, 661 assertions**, aucun échec, erreur ou skip.
- RuboCop : **9 fichiers Ruby concernés**, aucune infraction.
- `git diff --check` : réussi ; espaces de fin de ligne et newline final vérifiés
  aussi sur les nouveaux fichiers non suivis par Git. Les treize captures
  historiques régénérées par les tests système ont été restaurées à leurs octets
  initiaux ; aucune modification visuelle étrangère au ticket conservée.

## 9. Compatibilité et raccordements 21O

21C : aucun changement à StripeOrderLock, expiration, workflow, webhook ou incidents.
21D : aucune modification de CheckoutAttempt, SessionCart ou CheckoutOrder ; les
replays historiques gardent leur comportement. 21H : registre et quotation
consultative conservés ; ValidatePromotionCode ne devient pas une réservation et
son compteur historique n'est pas une autorisation de quota. 21K : calculateur,
snapshots et arithmétique inchangés. 21L : aucune modification de l'aperçu livraison.

Les empreintes avant/après des **22 tables de données préexistantes development**
sont identiques ; schema_migrations est exclue car la nouvelle version y est
normalement enregistrée. Vérification sans affichage de données clients : zéro
promotion, zéro utilisation et zéro réservation réelle. Aucun prix ou produit
activé, aucune commande existante modifiée, aucune publication de politique.

Reste pour 21O :

1. Garde d'activation, propriété de session et devis accepté 21D/21K/21L ; relecture
   sous les verrous 21I, création atomique commande/lignes/réservation/tentative/jobs.
2. Observations de quotas depuis confirmés + held/review pour les devis ; ces
   observations restent consultatives jusqu'à reserve! sous verrou.
3. Confirmation du paiement authentifié, consommation et notifications dans la
   même transaction, avec compatibilité des commandes sans réservation.
4. Émission des preuves de non-payabilité depuis 21C/21N hors SQL, puis annulation
   et libération atomiques ; reprise et supervision des états incertains.
5. Incidents tardifs et générations de paiement, review! et signalement d'un quota
   exceptionnellement dépassé après réattribution ; rapprochement administratif.
6. Tests intégrés Stripe simulé/notifications/pannes ; aucune activation avant
   intégration coordonnée et recette.

Les contraintes Stripe actuelles refusent encore les remises non nulles : elles
ne sont pas assouplies dans ce ticket. La restitution d'une preuve structurée par
ExpireOrderCheckout et la connexion de confirm! au webhook restent à réaliser en
21O ; aucune modification silencieuse de ces services.

## 10. Décisions restantes

Confirmer commercialement l'honneur d'un code expiré/désactivé après création,
le choix conservateur préparé ici étant de garder les conditions réservées.
Définir durée et fréquence des contrôles, responsable du rapprochement et procédure
de résolution des paiements tardifs ; aucune valeur TTL choisie implicitement.
Une restitution après remboursement demanderait une politique séparée et une trace
explicite ; confirmed demeure terminal. Les validations fiscales, livraison et
montants non payables de 21J–21L restent ouvertes dans leurs tickets respectifs.

Arrêt après 21M. Aucun travail 21N/21O commencé et aucune activation commerciale.
