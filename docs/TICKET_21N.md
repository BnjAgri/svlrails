# Ticket 21N — Requêtes Stripe figées, générations et idempotence

Branche `boutique`, 16 octobre 2026. Lecture des rapports complets
[21I](TICKET_21I.md), [21K](TICKET_21K.md), [21M](TICKET_21M.md),
[21C](TICKET_21C.md), [21D](TICKET_21D.md), et examen de
[21J](TICKET_21J.md) et [21L](TICKET_21L.md), puis inspection du code et des tests.

**Adaptateur préparatoire isolé. Aucun branchement au checkout réel, aucune
session Stripe réelle créée, aucun paiement ni activation commerciale.**

## 1. Audit du parcours et architecture retenue

Le parcours existant reste intégralement conservé :

| Élément audité | Comportement actuel, inchangé |
| --- | --- |
| CreateStripeCheckoutSession | Clé `order-ID-checkout-initial`, puis `order-ID-checkout-SESSION_PRECEDENTE` ; reprise incertaine limitée à 23 h |
| Paramètres Stripe | mode payment, email Order, client_reference_id et métadonnée order_id, mêmes métadonnées sur PaymentIntent |
| Lignes | Quantités et prix persistés sur OrderItem ; nom encore relu depuis Product à chaque construction |
| URLs | order_url et cancel_payment_order_url construits par OrderPaymentsController ; non historisés |
| Transport / total | Aucun shipping_option ; remise et port non nuls refusés ; somme des lignes égale sous-total et total Order |
| Session ouverte | Retournée sur statut open/unpaid avant le contrôle des totaux locaux ; vérifications renforcées uniquement dans le nouvel adaptateur isolé |
| Expiration / annulation | Preuves 21C, verrou consultatif par commande, relecture locale finale ; aucune transaction pendant le réseau |
| CheckoutOrder / CheckoutAttempt | Tentative propriétaire verrouillée, commande/lignes/jobs atomiques, reprise de la commande existante avant tout recalcul |
| Webhook / incidents | Session courante sur Order, montant EUR exact, paiement tardif sur cancelled tracé sans réouverture ; non raccordés au nouveau registre |

Ajouts séparés :

- [StripeCheckoutAttempt](../app/models/stripe_checkout_attempt.rb) : registre
  des générations, requêtes immuables et observations opérationnelles.
- [StripeCheckoutRequest](../app/services/stripe_checkout_request.rb) : constructeur
  depuis Order/OrderItem commerciaux persistés, vérification du contrat et des centimes.
- [PrepareStripeCheckoutSession](../app/services/prepare_stripe_checkout_session.rb) :
  préparation persistante, simulation des émissions/reprises et preuve de remplacement.

`prepare!` fige une première génération sans réseau ou retourne la génération
existante avec son état. `call` est **refusé hors environnement test et sans client
injecté**. Aucune factory StripeClient réelle n'est ajoutée ; les seuls clients
des nouveaux tests sont des doubles. Ni route, contrôleur, vue ni job ne les appelle.

Les anciennes commandes sont refusées par ce nouvel adaptateur ; aucun historique
n'est inventé et aucun identifiant Order existant n'est adopté automatiquement.

## 2. Migration et contraintes

[20261016140000_create_stripe_checkout_attempts.rb](../db/migrate/20261016140000_create_stripe_checkout_attempts.rb)
crée une seule table, sans backfill ni mise à jour d'Order. Migration appliquée en
development local ; schémas de test préparés par Rails. Aucun accès production.

Champs : order_id, generation, previous_attempt_id, idempotency_key,
request_payload JSONB, request_digest SHA-256, quote_digest, builder_version,
api_version, configuration_snapshot JSONB, total_cents et currency, stripe_session_id,
status, first_sent_at, last_sent_at, session_recorded_at, verified_at, nonpayable_at,
reviewed_at, last_error_code, nonpayment_proof JSONB, created_at et updated_at.

Index uniques : commande/génération, clé d'idempotence, session Stripe et
prédécesseur. Un index partiel unique sur order_id lorsque status != nonpayable
interdit deux générations potentiellement payables. Prepared, creating, open,
completed et review bloquent tous une nouvelle génération.

FK vers Order et FK composite `(previous_attempt_id, order_id) -> (id, order_id)`
empêchent de rattacher un prédécesseur d'une autre commande. CHECK : première
génération sans prédécesseur, générations suivantes avec prédécesseur distinct,
EUR et total strictement positif, empreintes hexadécimales, références non vides,
objets JSONB non vides, états et horodatages opérationnels cohérents, preuve
obligatoire pour nonpayable. La progression contiguë et la vérification effective
de la preuve sont assurées par le service sous verrou.

Order gagne uniquement une association restrictive. Le registre refuse destroy.
Identité, contenu de requête, versions, configuration, total et devise sont readonly
via Active Record ; session déjà connue et premier instant d'émission ne peuvent
plus être remplacés par une mise à jour normale. Comme en 21K/21M, les écritures
SQL directes restent réservées à l'exploitation : aucun journal SQL inviolable.

## 3. Structure et immutabilité de la requête

Le constructeur lit uniquement les attributs Order et OrderItem historisés, sans
association Product, lecture de code, tarif de livraison courant ou recalcul 21K.
Il exige des snapshots commerciaux, noms et SKU historiques, une ventilation de
ligne cohérente et des sommes de brut/remise correspondant à Order. Une commande
ou ligne incomplète est refusée au lieu d'utiliser le catalogue comme secours.

Le JSON canonique trie les clés récursivement avec les utilitaires 21K existants,
puis SHA-256 en donne request_digest. JSONB conserve les valeurs ; à chaque émission
et reprise, l'empreinte est recalculée sur la même représentation canonique. La
requête initiale est enregistrée **avant** le premier appel simulé. Une copie est
transmise au client afin qu'une coercition SDK ne modifie pas les valeurs conservées.

La requête contient : mode payment et devise eur, email, référence de commande,
métadonnées order_id/payment_generation/quote_digest sur Session et PaymentIntent,
lignes nettes TTC, option de livraison unique, URLs success/cancel figées.
Les options d'appel portent la clé stable et `stripe_version` persistée ; aucune
modification globale de Stripe.api_version.

`StripeCheckoutRequest::Settings` doit venir d'une configuration serveur vérifiée :
URLs HTTPS absolues sans identifiants ni fragment, minimum entier positif, version
d'API explicite, environnement livemode et référence de validation. Aucun Host ou
montant de navigateur, domaine réel, minimum réel ou secret n'est configuré ici.
Le marqueur verified et sa référence ne constituent pas une certification externe :
21O devra fournir une configuration effectivement validée pour le compte et le site.

## 4. Construction des lignes et exactitude des centimes

Pour chaque ligne locale : net = prix TTC × quantité − remise persistée.
`a, r = net.divmod(quantité)` produit quantité − r unités à a centimes et r unités
à a + 1 centimes, en omettant les groupes de quantité nulle. Ordre déterministe
par product_id, puis prix unitaire croissant. Chaque groupe porte le même nom et
des métadonnées order_item_id/SKU pour retrouver la ligne commerciale unique.

Exemples vérifiés : Duo = 2 × 3950 ; trois sachets à 1750 avec remise totale de
1 centime = 1 × 1749 + 2 × 1750 = 5249. Remise 12,5 % sur Duo = 988 centimes,
net 6912 = 2 × 3456. Aucune nouvelle ligne commerciale ou ventilation fiscale
locale n'est créée par ce découpage. Les unités à zéro restent possibles lorsque
le total, transport compris, est payable. Plus de 100 lignes techniques est refusé.

Avant toute émission, le service vérifie séparément le checksum, la commande,
l'empreinte de devis, les métadonnées, la devise et :
`somme(quantité Stripe × prix unitaire Stripe) + port Stripe = total TTC figé`.
Une erreur de centimes reste bloquante même si un opérateur a recomputé le checksum.

## 5. Transport et remises

Une seule shipping_option utilise shipping_rate_data/fixed_amount avec le montant
exact du snapshot, y compris zéro en relais offert. Le libellé relay/home est figé
par le constructeur. Aucun choix de port, relais ou adresse n'est délégué à Stripe.
Les traitements fiscaux et coordonnées 21K/21L ne sont pas modifiés.

Les prix transmis sont déjà nets et TTC ; tax_behavior inclusive ne produit aucun
supplément de taxe. Aucun coupon ou tax_rate distant ; allow_promotion_codes,
automatic_tax, adaptive_pricing et after_expiration.recovery sont explicitement
désactivés. Adaptive Pricing pouvant hériter du réglage Dashboard, sa désactivation
est explicite. Paramètres contrôlés dans la [référence officielle de création](https://docs.stripe.com/api/checkout/sessions/create).

## 6. Clés d'idempotence et montants non payables

Clé : `commercial-order-ID-generation-N`, persistée et unique. Elle ne dépend
ni du navigateur, ni de l'horloge, du catalogue ou du déploiement. Une génération
ne change jamais de clé, de paramètres ou de version d'API pour contourner une erreur.

Un total nul ou inférieur au minimum serveur vérifié est refusé explicitement
(`zero_total`, `below_minimum`), avant préparation initiale. Lors d'une reprise,
le minimum figé est vérifié ; si une nouvelle configuration serveur vérifiée est
fournie, son minimum est également contrôlé. Une hausse bloquante ne réécrit aucun
montant et ne crée aucune nouvelle clé. Aucun parcours gratuit ni arrondi au
minimum, aucune valeur monétaire ajoutée dans une vue. Les 50 centimes des tests
sont une hypothèse technique synthétique, pas une configuration du compte réel.

## 7. Reprises après erreur et verrouillage

Toutes les opérations utilisent StripeOrderLock sur la même clé PostgreSQL que 21C,
avec connexion de session conservée. Le nouvel adaptateur désactive le cache SQL
autour des fonctions consultatives, y compris après Busy, pour qu'une lecture en
cache ne remplace jamais une acquisition ou une libération de verrou.

Une transaction externe est refusée. Les transactions courtes prennent Order puis
StripeCheckoutAttempt, persistent la requête ou l'état et se terminent avant le
réseau. Une garde supplémentaire vérifie l'absence de transaction à chaque appel
du double Stripe. Aucun verrou de ligne n'est conservé pendant ces appels ; un
webhook simulé peut verrouiller la commande et gagner la course.

| Situation | Résultat préparé |
| --- | --- |
| Première émission | first_sent_at/last_sent_at et creating persistés avant l'appel |
| Timeout / erreur Stripe / erreur réseau | Même génération potentiellement payable ; code d'erreur conservé sans message sensible |
| Reprise incertaine avant 23 h | Même JSON et mêmes options ; first_sent_at reste inchangé |
| Reprise incertaine au-delà de 23 h | review, refus et rapprochement ; aucune nouvelle clé |
| Requête préparée mais jamais émise | Fenêtre démarrée seulement au premier envoi |
| Session ouverte connue | Lecture distante et comparaison ID, mode, EUR, montant entier, référence, métadonnées et environnement ; pas de nouveau create |
| Session inconnue/contradictoire | review, refus ; aucun remplacement implicite |
| Commande devenue paid/cancelled pendant create | Session valide retournée conservée dans le registre en review ; aucun changement de statut Order |
| Sauvegarde locale échouée après réponse distante | creating durable ; reprise sous la même clé pour récupérer le résultat |

La barrière de 23 h conserve la marge locale de 21C. Stripe peut supprimer une clé
après au moins 24 h : cette limite n'est ni un TTL de paiement ni une preuve
d'impayabilité. [Documentation officielle d'idempotence](https://docs.stripe.com/api/idempotent_requests).

## 8. Historique des générations

| État | Sens opérationnel |
| --- | --- |
| prepared | Requête persistée, aucun envoi commencé |
| creating | Envoi commencé, résultat encore inconnu ou sauvegarde locale incomplète |
| open | Session connue et dernière observation open/unpaid cohérente |
| completed | Observation de session terminée ; ne vaut jamais Order paid |
| nonpayable | Preuve distante conservée autorisant un successeur |
| review | Incohérence, paiement à rapprocher ou reprise trop ancienne ; bloquant |

Le remplacement exige une lecture distante expired/unpaid et soit aucun
PaymentIntent, soit un PaymentIntent dont **l'identifiant et le statut canceled**
ont été relus. Aucun expire réel n'est ajouté. Une session ouverte, payée, terminée,
un intent processing ou une réponse incomplète ne libèrent jamais la génération.

La preuve JSONB conserve source, instant, session et états constatés. Sous le même
verrou consultatif, une transaction relit Order, passe la précédente à nonpayable
et insère son unique successeur. Si l'insertion échoue, les deux écritures sont
annulées. La nouvelle requête reprend les paramètres, URLs, versions et configuration
figés du prédécesseur, en changeant uniquement la génération des métadonnées et sa
clé. Aucun catalogue ou barème courant n'est relu. Les anciens IDs de session restent
uniques et consultables, même après plusieurs générations.

## 9. Webhooks et paiements tardifs : raccordement prévu pour 21O

Le traitement effectif des webhooks, StripePaymentIncident et leurs notifications
est inchangé. Aucune confirmation 21M, transition Order ou résolution d'incident
n'est réalisée par le nouvel adaptateur.

| Événement futur | Traitement à intégrer en 21O |
| --- | --- |
| Webhook avant sauvegarde de l'ID de session | Après signature, retrouver commande/génération depuis les métadonnées et la requête persistée, vérifier identité/montant ; différer durablement ou demander une reprise tant que le lien n'est pas établi, sans faux acquittement |
| Événement répété | Dédupliquer l'événement et l'encaissement déjà reconnu ; consommation/notifications atomiques et uniques |
| Paiement d'ancienne génération | Retrouver son snapshot et sa session historique ; rapprocher le paiement au lieu de l'ignorer parce qu'Order référence une génération plus récente |
| Deux encaissements distincts | Comparer identifiants de paiement/génération ; enregistrer l'anomalie même si Order est déjà paid ; ne pas confondre avec un événement répété |
| Paiement valide après annulation | Incident 21C et alerte dédupliquée, Order reste cancelled, réservation 21M en revue ; aucune remise ou réouverture silencieuse |
| Montant reçu différent du snapshot | Refuser la confirmation normale, conserver l'événement et un incident de rapprochement ; aucun recalcul au tarif courant |
| Échec d'enregistrement d'incident ou notification | Rollback et réponse permettant la reprise Stripe ; ne pas acquitter un événement perdu |

L'unicité d'événement et l'alerte par session existantes de 21C ne suffisent pas à
prouver qu'un deuxième PaymentIntent est un doublon financier. 21O devra compléter
ce rapprochement et préserver les incidents/encaissements, même lorsqu'une ancienne
preuve nonpayable avait autorisé un successeur. Pas de remboursement automatique.

## 10. Compatibilité 21C/21D et conservation des données

Seuls deux fichiers préexistants changent : l'association restrictive Order et le
schéma généré. Aucun changement de SessionCart, CheckoutOrder, CheckoutAttempt,
CreateStripeCheckoutSession, StripeOrderLock, ExpireOrderCheckout, OrderWorkflow,
ProcessStripeWebhook, StripePaymentIncident, calculs 21K ou réservations 21M.
Le contrôleur de paiement continue d'appeler exclusivement le service historique.

Les empreintes des **23 tables de données préexistantes development** sont
identiques avant/après migration ; seule schema_migrations est exclue pour son
enregistrement attendu de la migration. Aucun contenu client affiché. Zéro
génération Stripe et zéro réservation réelle ; aucune modification des commandes,
prix, activation de produit, données de livraison ou publication 21J/21L.

## 11. Tests exécutés

43 nouveaux tests : constructeur, registre, reprises simulées et six scénarios
concurrents. Les connexions PostgreSQL ont des PID distincts ; le test d'index
unique observe pg_blocking_pids avant le commit du premier écrivain. Les courses
réseau sont synchronisées par Queue, sans mocks de verrous, et vérifient
transaction_open? == false. Aucun interblocage observé.

Couverture : Duo, remises fixe/proportionnelle/100 %, centime indivisible, ports
payant/offert, absence de lecture catalogue, nom/tarif/configuration modifiés,
zero/minimum, checksum et équation monétaire, contraintes/FK/index, timeout et
fenêtre 23 h, session payable/nonpayable/contradictoire, PaymentIntent annulé ou
incertain, reprise après sauvegarde échouée, rollback de remplacement, deux demandes
simultanées, conflit avec le verrou d'annulation 21C, paiement pendant réseau et
réponse conservée pour rapprochement. Les suites historiques Stripe 21C/21D sont
rejouées avec leurs doubles existants ; aucun endpoint financier réel appelé.

- `bin/rails test` : **424 tests, 10781 assertions**, aucun échec, erreur ou skip.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **21 tests, 661 assertions**, aucun échec, erreur ou skip.
- RuboCop : **10 fichiers Ruby concernés**, aucune infraction.
- `git diff --check` réussi ; espaces de fin de ligne et newline final vérifiés
  aussi sur les nouveaux fichiers non suivis par Git. Les treize captures
  historiques régénérées par les tests système ont été restaurées à leurs octets
  initiaux, sans modification visuelle conservée.

## 12. Raccordements restant pour 21O

1. Brancher le nouveau parcours derrière une activation commerciale distincte,
   après validation fiscale/livraison et devis confirmé 21D/21K/21L ; garder une
   branche explicite pour les contrats historiques.
2. Fournir la configuration serveur effectivement approuvée : domaines/URLs,
   compte/environnement Stripe, version d'API testée et minimum applicable. Ajouter
   le vrai transport et remplacer la garde test uniquement lors de cette intégration.
3. Autoriser un paiement commercial uniquement avec le contrat et la réservation
   21M cohérents ; ne pas utiliser les devis simulés comme autorisation d'encaisser.
4. Relier générations, marqueurs de création/reprise et annulation 21C ; une création
   incertaine du nouveau registre devra aussi bloquer une annulation sans session.
   La preuve d'expiration d'une génération ne libère pas à elle seule la promotion.
5. Intégrer les webhooks et incidents du §9, avec paiement/consommation/jobs atomiques,
   identification des encaissements distincts et reprise durable des courses.
6. Prévoir suivi administratif des review, recette du SDK et du compte en environnement
   Stripe de test autorisé, contrôle des montants/URLs/notifications et déploiement
   de la migration avant le code.

## 13. Limites et risques résiduels

Les doubles ne valident ni le compte, ni les moyens de paiement, ni l'acceptation
effective de tous les paramètres par Stripe. SDK local inspecté : stripe 19.6.2,
version par défaut `2026-08-26.dahlia` ; cette version est fournie explicitement
dans les tests, sans être imposée au parcours existant. Aucune clé secrète affichée
ou modifiée et aucun compte Stripe réel consulté.

Il faudra garantir le même compte/environnement et des connexions préservant la
session PostgreSQL ; le transaction pooling reste incompatible avec le verrou
consultatif. Une configuration minimum conservée devra être revalidée lorsque
les conditions du compte changent. Les requêtes contiennent email et références
de commande : accès interne et politique de conservation à préciser avant production.

Le checksum et les verrous protègent les écritures normales ; les modifications
SQL d'exploitation exigent un rapprochement documenté. Un paiement tardif réellement
encaissé après une preuve d'expiration reste une anomalie à tracer, sans prétendre
qu'un index SQL peut annuler un encaissement distant. Aucune résolution automatique
des review ni purge d'historique n'est ajoutée.

Arrêt après 21N. Aucun raccordement 21O ni activation commerciale effectué.
