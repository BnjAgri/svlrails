# Ticket 22B — Suppression des achats historiques

26 octobre 2026 — branche `preproduction`, base `b9b5441`.

**H01 corrigé dans le code local : les entrées de création de commande et de
paiement historiques ont disparu. Le checkout commercial reste fermé au public.**
Ce nettoyage ne constitue pas une autorisation d’ouverture live.

## 1. État repris et vérifications préalables

À la reprise, 24 fichiers étaient déjà modifiés ou supprimés : retrait du
parcours historique et adaptation de ses tests. Le rapport 22B était absent.
Ces modifications ont été relues et conservées ; les validations complètes et
ce livrable ont été réalisés pendant la reprise.

La section 5 de `TICKET_22A_AUDIT_PREPRODUCTION.md` a été lue intégralement.
Les routes, contrôleurs, services, vues et appelants applicatifs/de test ont été
rapprochés, y compris les composants retirés visibles dans le diff Git.
La recherche des noms des classes et helpers supprimés ne trouve plus aucun
appelant dans `app`, `config` ou `test`.

Inventaire PostgreSQL **local** effectué avec `BEGIN READ ONLY`, puis `ROLLBACK`,
sur `svlrails_development`, sans coordonnées ni secrets extraits :

| Marqueur | Résultat local |
| --- | --- |
| Commandes historiques | 2, toutes `pending`, sans version commerciale |
| Sessions Checkout référencées | 0 |
| Créations Stripe incertaines / dates de début de création | 0 / 0 |
| PaymentIntent référencé / date de paiement | 0 / 0 |
| Générations Stripe / incidents / recettes sandbox | 0 / 0 / 0 |

**L’état des sessions et événements historiques distants reste inconnu.** Aucun
compte Stripe ni environnement déployé n’a été interrogé. L’absence de marqueurs
locaux ne prouve pas l’absence de paiements distants. Les branches nécessaires
à leur réception, rapprochement et règlement sont donc conservées.

## 2. Routes et composants supprimés

| Route supprimée | Implémentation retirée |
| --- | --- |
| GET `/checkout/new` | `CheckoutsController#new`, formulaire historique |
| POST `/checkout` | `CheckoutsController#create`, `CheckoutOrder` |
| POST `/orders/:order_id/payment` | `OrderPaymentsController#create`, `CreateStripeCheckoutSession` |

Fichiers applicatifs supprimés :

- `app/controllers/checkouts_controller.rb`
- `app/controllers/order_payments_controller.rb`
- `app/services/checkout_order.rb`
- `app/services/create_stripe_checkout_session.rb`
- `app/views/checkouts/new.html.erb`

Aucune route de remplacement, redirection vers un achat ou garde supplémentaire
n’a été ajoutée pour maintenir ces fonctions.

## 3. Fichiers adaptés

- `config/routes.rb` : retrait des trois entrées historiques.
- `app/controllers/application_controller.rb` : retrait du contrôleur supprimé
  de la sélection du layout public.
- `app/models/checkout_attempt.rb` : panier vide signalé par son exception
  partagée `CheckoutAttempt::Invalid`, sans dépendance à `CheckoutOrder`.
- `app/controllers/orders_controller.rb` : chargement par `:id` pour les seules
  routes restantes ; message de retour Stripe sans promesse de reprise de paiement.
- `app/views/orders/show.html.erb` : suppression de « Pay with Stripe ».
- `app/views/carts/show.html.erb` : lien de consultation de la dernière commande,
  sans invitation à reprendre son paiement historique.
- `README.md` : retrait des instructions d’achat/paiement supprimées et mise à
  jour de la procédure de rapprochement des créations historiques incertaines.
- Tests mixtes adaptés : `test/integration/checkout_test.rb`,
  `order_payments_test.rb`, `admin_promotion_codes_test.rb`,
  `commercial_checkout_ui_test.rb`, `delivery_previews_test.rb` ;
  `test/models/checkout_attempt_test.rb`, `commercial_snapshots_test.rb` ;
  `test/services/commercial_checkout_test.rb`, `order_mail_transaction_test.rb`,
  `stripe_cancellation_concurrency_test.rb`.
- `test/system/shop_test.rb` : remplacement du scénario utilisant le formulaire
  retiré par la consultation et la suppression d’un produit devenu indisponible
  dans le panier fermé.
- Tests exclusivement dédiés aux créations retirées supprimés :
  `test/services/checkout_order_test.rb`, `checkout_concurrency_test.rb`,
  `create_stripe_checkout_session_test.rb`.

Les tests mixtes conservent notamment consultation/propriété, snapshots,
transactions des notifications, paiements et annulations concurrents. Les cas
de création/reprise commerciale, rollback et idempotence existent toujours dans
les suites du checkout cible.

## 4. Composants financiers historiques conservés

| Composant | Raison de conservation |
| --- | --- |
| GET `/orders/:id/cancel_payment` | Des URLs déjà émises peuvent encore revenir ; le GET change seulement la session et redirige vers le panier, sans preuve financière |
| `StripeWebhooksController`, branche historique de `ProcessStripeWebhook` | Recevoir les paiements déjà engagés, vérifier la session/devise/le montant, dédupliquer et tracer les paiements tardifs |
| `OrderWorkflow#mark_paid!` | Régler une commande historique après vérification serveur et envoyer les notifications atomiques |
| `OrderWorkflow#cancel!`, `ExpireOrderCheckout` | Refuser une annulation incertaine ; vérifier expiration et non-payabilité avec les verrous existants |
| `StripeOrderLock`, incidents, marqueurs financiers, helper `StripeStub` | Concurrence, rapprochement et couverture des traitements encore actifs |
| `Order`, `OrderItem`, mailers et jobs partagés | Consultation des commandes, noms/prix historisés et notifications transactionnelles |

L’ancienne création Stripe à résultat inconnu reste un cas de rapprochement
manuel : son marqueur continue à bloquer l’annulation. Le service de création
retiré ne doit pas être réintroduit pour la rejouer automatiquement.

## 5. Protections et fonctions préservées

- `SessionCart` et toutes les actions panier sont inchangés.
- Les commandes restent consultables par leur compte propriétaire ou leur
  session invitée ; l’administrateur les consulte par le back-office authentifié.
  Deviner un ID, présenter un faux retour Stripe ou utiliser un autre navigateur
  ne confère pas la propriété ni ne confirme un paiement.
- Le checkout cible conserve `CheckoutAttempt`, `CalculateCommercialCheckout`,
  `CommercialCheckout`, `PrepareStripeCheckoutSession`,
  `CommercialCheckoutPayment` et `CommercialCheckoutCancellation`.
- Signature Stripe sur le corps brut, refus des signatures invalides,
  montants/devise, générations, idempotence, verrous et incidents sont inchangés.
- Réservations/confirmations promotionnelles et notifications atomiques restent
  couvertes, y compris les échecs et reprises.
- Import et suivi Sendcloud Orders API, sélection Point Relais/Locker,
  authentification, droits et formulaires administrateur sont inchangés.
- Les noms/prix enregistrés et les snapshots commerciaux restent conservés.
  Aucune migration ou réécriture des commandes existantes n’est effectuée.

## 6. Démonstration de fermeture de H01

`CheckoutTest` prépare un produit achetable et un panier non vide, puis vérifie :

1. Le routeur lève `ActionController::RoutingError` pour les trois anciennes routes.
2. Leurs requêtes HTTP répondent 404, sans commande, ligne, tentative, génération
   ni notification créée ; toute construction de client Stripe ferait échouer le test.
3. Le panier est conservé, « Commander » reste désactivé, aucun lien/formulaire
   d’achat historique n’y apparaît. Les pages des commandes n’offrent plus le paiement.
4. GET `/commande` et `/commande/status`, et les sept actions POST commerciales,
   répondent 403 sans écriture métier, notification ni client Stripe.

La revue des autres routes ne trouve aucune autre entrée historique créant une
commande ou une session Stripe. Les routes admin changent uniquement les statuts
autorisés ou utilisent les fonctions logistiques ; les webhooks règlent un
paiement existant. Le banc sandbox reste une opération explicite console/runner,
sans route publique. Le parcours cible est le seul orchestrateur d’achat conservé.

## 7. Validation et bilan de lignes

- `bin/rails test` : **607 tests, 13 525 assertions**, aucun échec, erreur ou skip.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **32 tests, 958 assertions**, aucun échec, erreur ou skip.
- `bin/rubocop` : **219 fichiers, aucune infraction**.
- `git diff --check` : conforme.

Preuves d’exécution locales : `/tmp/svl-ticket22b-rails.log`,
`/tmp/svl-ticket22b-system.log`, `/tmp/svl-ticket22b-rubocop.log`.
L’accès initial à PostgreSQL et au cache RuboCop était refusé par le sandbox ;
les commandes ont été relancées avec l’autorisation d’accès local nécessaire.
Les tests utilisent la base de test, les fournisseurs simulés et le navigateur
local ; aucune transaction réelle ni opération distante n’est effectuée.
La première passe système a détecté un appel résiduel à `new_checkout_url` dans
`ShopTest` (32 tests, une erreur). Le scénario a été adapté, puis la suite complète
a été relancée. Son journal initial est conservé dans
`/tmp/svl-ticket22b-system-initial.log`.
Les captures régénérées sont conservées dans `/tmp/svl-ticket22b-screenshots` ;
leurs versions initiales ont été rétablies dans le dépôt.

Diff applicatif, tests et README, hors présent rapport : **200 lignes ajoutées,
1 310 supprimées, soit 1 110 lignes de moins**, sur 26 fichiers.
Rapport inclus : **382 lignes ajoutées, 1 310 supprimées, soit 928 lignes de moins**, sur 27 fichiers.

## 8. Dépendances restantes et conditions avant le live

- Rapprocher les commandes/sessions/événements historiques de l’environnement
  effectivement déployé avant tout retrait de réception, règlement, retour Stripe
  ou marqueur financier. Les deux commandes locales sans marqueur n’en dispensent pas.
- Conserver les actions admin `mark_sent`, `mark_done`, `cancel` et leurs gardes
  actuelles. Leur adaptation au contrat commercial reste un travail ultérieur
  (O01 de 22A) ; aucun statut Sendcloud n’est converti en statut financier Rails.
- `ValidatePromotionCode` et `PricingRule` sont laissés en place : leur retrait P2
  et l’éventuel devenir de leurs données ne sont pas nécessaires à la correction H01.
- Raccorder et recetter le checkout live existant de bout en bout (C01), corriger
  les formulaires multi-actions/CSRF signalés en C02, valider fiscalité, transport,
  colis, contenus, contrats et emails, puis qualifier configuration Stripe,
  hébergement, worker, SMTP, sauvegardes et environnement fermé selon 22A.

**Arrêt après 22B.** Aucun lancement de 22C ou 22E2, aucune fusion dans `boutique`,
aucun déploiement, aucune ouverture de vente et aucune modification distante.
