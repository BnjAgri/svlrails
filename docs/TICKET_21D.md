# Ticket 21D — Création de commande idempotente

## Origine du risque

Chaque POST construisait un nouvel objet Order. Le contrôle `new_record?` empêchait
seulement de réutiliser cet objet ; deux requêtes pouvaient chacune sauvegarder une
commande complète et ses deux jobs. Le verrouillage des produits sérialisait la
lecture des prix mais ne dédupliquait pas la validation commerciale.

## Stratégie

La session chiffrée conserve une génération de panier créée côté serveur.
`CheckoutAttempt` possède un token unique, une empreinte de propriétaire de session
et une association unique vers Order. Une clé arbitraire fournie par le navigateur
ne remplace pas cette génération. Deux clés différentes pour le même panier
aboutissent donc à la même ligne PostgreSQL.

`CheckoutOrder` verrouille cette ligne puis retrouve la commande existante ou crée
la commande, ses lignes, l'association de résultat et les deux jobs Solid Queue dans
une transaction unique. Les verrous produits et le recalcul serveur des prix sont
conservés. Une répétition ne relance pas ce calcul et ne modifie aucun snapshot.

Le propriétaire de session est vérifié avant tout résultat. Pour une commande
existante, le compte ou le caractère invité doit aussi correspondre. Une clé seule
ne permet pas de récupérer une commande invitée. Le contrôleur ne rétablit son
identifiant d'accès en session qu'après ces vérifications. Devise et les permissions
ne sont pas modifiés.

## Concurrence, erreurs et nouveaux achats

- Même clé : une transaction crée, l'autre attend et retourne son résultat.
- Clés différentes : le serveur conserve la même identité de panier ; pas de fork.
- Échec métier ou SQL/jobs : aucun faux succès, aucune commande partielle ; la
  tentative reste réutilisable.
- Première transaction échouée : une requête valide en attente peut réussir ensuite.
- Réponse perdue : le même POST, avec l'ancien cookie, récupère la commande et
  l'accès invité sans nouvelle notification.
- Nouvel achat : ajouter dans un panier vide crée une nouvelle génération, même
  pour des produits identiques. Un ajout explicite après réponse perdue réinitialise
  aussi un panier déjà consommé sans reprendre les quantités achetées.
- Ancien formulaire rejoué : retour à sa commande sans vider un nouveau panier.
- Nouvelle authentification avant la première validation : autorisée dans le même
  navigateur. Un compte différent ne peut pas réclamer le résultat déjà enregistré.

## Fichiers et migration

- `app/models/checkout_attempt.rb` (nouveau)
- `app/models/order.rb`
- `app/services/checkout_order.rb`
- `app/services/session_cart.rb`
- `app/controllers/checkouts_controller.rb`
- `app/views/checkouts/new.html.erb` : champ caché uniquement, sans refonte graphique
- `db/migrate/20261014190000_create_checkout_attempts.rb` (nouveau)
- `db/schema.rb`
- `test/models/checkout_attempt_test.rb` (nouveau)
- `test/services/checkout_concurrency_test.rb` (nouveau)
- `test/fixtures/checkout_attempts.yml` (nouveau, vide)
- `test/integration/checkout_test.rb`
- `test/services/checkout_order_test.rb`
- `test/services/order_mail_transaction_test.rb`
- `README.md` et ce rapport

Migration additive appliquée localement : une table avec index uniques sur token
et order_id, et clé étrangère vers orders. Les anciennes commandes restent valides
sans association. Aucun prix, taxe, remise, frais, statut ou identifiant Stripe n'est
modifié. Les tickets 21B et 21C sont préservés ; aucune dépendance ajoutée.

## Validation

- `bin/rails test` : deux passages finaux, 213 tests et 2 294 assertions chacun ;
  aucun échec, aucune erreur, aucun test ignoré.
- RuboCop : 11 fichiers Ruby concernés, aucune infraction.
- `git diff --check` : aucune erreur.
- Trois tests concurrents exécutent de vraies requêtes HTTP avec des connexions
  PostgreSQL distinctes et des jobs Solid Queue réels, sans les exécuter. Ils
  vérifient même clé, clés différentes et rollback du premier traitement pendant
  que le second attend. Les attentes de verrous sont observées dans PostgreSQL.
- Tests d'intégration : répétitions, réponse perdue, nouvel achat, ancien formulaire,
  deux clients, changement de compte, connexion en cours de checkout, absence de
  fausse annonce de paiement et validation échouée puis reprise.
- Les suites existantes de paiement, webhooks et annulations du ticket 21C passent.
  Aucun paiement réel n'est lancé.

## Limites et exploitation

L'idempotence s'applique à une génération de panier, pas à tous les achats ayant les
mêmes produits. Un nouveau panier volontaire reste indépendant. Une transaction
concurrente attend le verrou PostgreSQL ; après timeout HTTP, la même validation
peut être répétée. Le navigateur doit conserver sa session : une clé seule ne
remplace pas la preuve de propriété après perte/reset des cookies.

Le panier reste en session : les éditions simultanées et l'ordre d'arrivée des
réponses de cookies ne sont pas transformés en panier partagé côté serveur. Le
résultat de la première validation réussie reste toutefois figé et dédupliqué.

Conserver les tentatives complétées et déployer la migration avant le code. La
garantie ne reconstitue pas les identités des commandes créées avant ce ticket.
Les tentatives abandonnées sans commande pourront faire l'objet d'une politique de
nettoyage distincte si nécessaire ; aucun nettoyage automatique n'est introduit.
