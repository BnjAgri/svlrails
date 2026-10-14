# Ticket 21C — Annulations Stripe

## Risque et comportement retenu

L'annulation administrative ne changeait que le statut local. Une session encore
ouverte pouvait être payée, puis le webhook acquittait l'événement sans enregistrer
l'encaissement sur la commande annulée.

Désormais, l'annulation refuse tout paiement payé, terminé, en cours ou ambigu.
Une session ouverte non payée est expirée puis relue. Une session expirée doit
encore être non payée et sans PaymentIntent, ou avec un PaymentIntent confirmé
annulé. Sans session enregistrée, une commande pending peut être annulée sans API.
Les erreurs Stripe/configuration empêchent la confirmation locale et son email.

Un paiement signé valide reçu après annulation ne rouvre pas la commande. Son
événement est enregistré dans `stripe_payment_incidents`, avec les identifiants
d'événement/session/PaymentIntent, son type, le montant, la devise et la date de
réception. Un événement répété ne crée pas de doublon. D'autres événements payés
pour la même session sont conservés sans nouvelle alerte email. Seul l'admin est
notifié ; aucun email client de paiement, aucune expédition ou remboursement
automatique n'est déclenché.

## Concurrence et transactions

- Création Checkout et annulation : verrou consultatif PostgreSQL par commande,
  sans transaction SQL pendant les appels Stripe. Une requête concurrente reçoit
  une erreur explicite et peut être réessayée.
- Webhook pendant l'expiration : il peut prendre le verrou de ligne et enregistrer
  le paiement. La vérification finale de l'annulation relit l'état et la refuse.
- Paiement après la transition cancelled : trace durable et intervention admin.
- Course sur l'expiration distante : après une erreur d'état Stripe, une nouvelle
  lecture décide ; une erreur réseau ne vaut jamais confirmation d'annulation.
- Timeout/crash pendant la création Checkout : un marqueur et son horodatage,
  persistés avant l'appel, empêchent une annulation sans session connue. La reprise
  conserve la clé d'idempotence et ses paramètres, et est refusée après 23 heures.
- Incidents, transitions et jobs Solid Queue restent atomiques dans la base
  principale. Un échec de mise en queue fait échouer le traitement pour permettre
  la reprise du webhook, sans acquittement trompeur.

Les connexions PostgreSQL doivent préserver la session ; un proxy en mode
transaction pooling n'est pas compatible avec le verrou consultatif. Les services
ne doivent pas être enveloppés dans une transaction SQL externe en production.

## Fichiers

Code et vues :

- `app/services/stripe_order_lock.rb` (nouveau)
- `app/services/expire_order_checkout.rb` (nouveau)
- `app/services/create_stripe_checkout_session.rb`
- `app/services/order_workflow.rb`
- `app/services/process_stripe_webhook.rb`
- `app/models/stripe_payment_incident.rb` (nouveau)
- `app/models/order.rb`
- `app/mailers/order_mailer.rb`
- `app/views/order_mailer/payment_review_required.text.erb` (nouveau)
- `app/views/admin/orders/index.html.erb`
- `app/views/admin/orders/show.html.erb`

Base :

- `db/migrate/20261014180000_secure_stripe_cancellations.rb` (nouveau)
- `db/migrate/20261014180100_timestamp_uncertain_checkout_creation.rb` (nouveau)
- `db/schema.rb`

Tests :

- `test/services/stripe_cancellation_test.rb` (nouveau)
- `test/services/stripe_cancellation_concurrency_test.rb` (nouveau)
- `test/services/create_stripe_checkout_session_test.rb`
- `test/services/order_workflow_test.rb`
- `test/services/order_mail_transaction_test.rb`
- `test/integration/stripe_webhooks_test.rb`
- `test/integration/admin_order_transitions_test.rb`
- `test/mailers/order_mailer_test.rb`
- `test/support/stripe_stub.rb`
- `test/fixtures/stripe_payment_incidents.yml` (nouveau, vide)

Documentation : `README.md` et ce rapport.

Les migrations sont additives : une table de traçabilité, un booléen et un
horodatage sur Order. Elles sont appliquées localement ; à appliquer avant le code
lors du déploiement. Aucune modification de prix, fiscalité, livraison, rôles,
Devise, provisionnement 21B ou interface boutique.

## Validation

- `bin/rails test` : deux exécutions, chacune 194 tests et 2 116 assertions,
  aucun échec, aucune erreur, aucun test ignoré.
- RuboCop : 19 fichiers Ruby contrôlés, aucune infraction.
- `git diff --check` : aucune erreur.
- Cas couverts : annulation sans session, session ouverte, expirée, payée ou en
  cours ; API indisponible ; paiement tardif et répétitions ; demandes d'annulation
  répétées ; création incertaine et limite de reprise ; parcours normal
  pending → paid → sent → done ; atomicité des incidents et jobs.
- Cinq tests utilisent des connexions PostgreSQL distinctes et des synchronisations
  déterministes pour vérifier les courses et l'absence de transaction SQL pendant
  les appels réseau simulés. Tous les appels Stripe sont simulés. Aucun paiement,
  expiration ou remboursement réel n'est exécuté.

## Intervention administrative

L'admin existant voit une alerte dans la liste et le détail de la commande, avec
les références nécessaires au rapprochement Stripe. Il doit vérifier le paiement,
contacter le client et décider du traitement approprié. Un remboursement éventuel
reste une opération contrôlée dans Stripe : vérifier son résultat avant de réessayer.

Après rapprochement, conserver les incidents et la référence externe de résolution ;
une opération console explicite peut renseigner `resolved_at` pour lever l'alerte.
Aucun endpoint de remboursement/résolution ni droit administrateur n'est ajouté.
Le worker et la livraison SMTP des alertes doivent rester surveillés.

Une création Checkout incertaine ancienne exige de retrouver la session via Stripe
et les métadonnées `order_id` avant toute réparation du marqueur ou de l'identifiant.
Ne pas créer un nouveau paiement ni confirmer l'annulation à l'aveugle. Le code ne
reconstitue pas rétroactivement les sessions non enregistrées avant ce ticket :
les exceptions historiques doivent être rapprochées manuellement.

Références : [expiration Checkout](https://docs.stripe.com/api/checkout/sessions/expire),
[idempotence Stripe](https://docs.stripe.com/api/idempotent_requests).
