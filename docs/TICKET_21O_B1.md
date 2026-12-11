# Ticket 21O-B1 — Diagnostic webhook Stripe et préparation des tests

Branche `boutique`, 19 octobre 2026. Lecture des rapports [21C](TICKET_21C.md),
[21D](TICKET_21D.md), [21N](TICKET_21N.md), [21O-A](TICKET_21O_A.md), du handler,
du contrôleur, du workflow et des tests associés. Inspection expurgée du log local.

## Diagnostic confirmé

Le 422 du `stripe trigger checkout.session.completed` est un **refus métier
attendu**, pas une erreur de signature ni une incompatibilité de version constatée.
La trace `StripeWebhooksController#create` dans `log/development.log` contient :

| Champ | Valeur observée |
| --- | --- |
| api_version | `2026-09-30.endive` |
| type / data.object.object | `checkout.session.completed` / `checkout.session` |
| mode / status / payment_status | `payment` / `complete` / `paid` |
| livemode | `false` |
| metadata | `{}` ; aucune clé `order_id` |
| client_reference_id | `null` |
| currency / amount_total | `usd` / `3000` |
| Réponse locale | `422` |

Aucun identifiant Stripe réel, secret, nom, adresse, email ou payload brut du
compte n’est recopié dans ce rapport ou les fixtures. Stripe CLI local : `1.54.0` ;
gem du dépôt : `stripe 19.6.2`. La migration development 21O-A appliquée et le
compte de test dédié sont le contexte fourni par le propriétaire ; aucune
migration ni modification de base development effectuée pendant ce diagnostic.

Chemin exact dans [ProcessStripeWebhook](../app/services/process_stripe_webhook.rb) :

1. Le contrôleur vérifie la signature du corps brut puis parse le JSON.
2. Le handler reconnaît le type de paiement, l’objet Checkout et le statut paid.
3. Il recherche **`data.object.metadata.order_id`**, qui est absent.
4. Il lève `InvalidEvent, "Missing or invalid order ID"` **avant `Order.find`**.
5. Le contrôleur transforme cette seule catégorie d’erreur en HTTP 422.

Ainsi, « aucune commande locale ne correspond » signifie ici **absence de référence
locale exploitable**. Ce n’est pas une recherche SQL ayant échoué. Avec un order_id
valide mais inexistant, la recherche aurait lieu et retournerait 404. Avec un ID
local existant ajouté au scénario CLI, sa session distante distincte et son montant
USD ne satisferaient toujours pas les contrôles du contrat EUR persisté.

La fixture officielle de la CLI crée ses propres produit, prix USD et session,
sans référence de commande SVL. Ce n’est pas le parcours de création de la
boutique. [Fixture officielle Stripe CLI](https://github.com/stripe/stripe-cli/blob/master/pkg/fixtures/triggers/checkout.session.completed.json).
La commande trigger effectue des appels API et crée des objets dans l’environnement
Stripe sélectionné ; elle n’a pas été relancée pour cette intervention.
[Documentation officielle de trigger](https://docs.stripe.com/cli/trigger).

## Compatibilité et frontière avec 21O-A

Le JSON observé possède bien l’enveloppe snapshot `data.object` attendue. La
vérification Ruby utilisée ici est celle de la signature, suivie de `JSON.parse` ;
elle ne rejette pas l’événement sur une comparaison avec la version API de création
21N. Le champ api_version décrit la version de rendu des données de l’événement.
[Objet Event Stripe](https://docs.stripe.com/api/events/object).

Les champs utilisés par le handler restent documentés ; `metadata` est l’endroit
prévu pour les références applicatives et `client_reference_id` peut être nul.
Une signature valide authentifie l’origine et l’intégrité, pas l’appartenance à une
commande locale. [Objet Checkout Session](https://docs.stripe.com/api/checkout/sessions/object).

Un nouveau test prouve qu’un snapshot avec `api_version: 2026-09-30.endive` est
traité correctement lorsque ses métadonnées, session, EUR et montant correspondent
à une commande historique de test. Cela valide ce format utilisé ; ce n’est ni
une recette complète du SDK/compte ni une garantie sur de futures versions.
Les événements thin, qui ne fournissent pas cet objet complet, ne sont pas le
contrat de cet endpoint snapshot.

La garde commerciale 21O-A est une autre cause possible de 422 : elle s’applique
après récupération d’une commande commerciale. Elle **n’est pas atteinte par
l’événement CLI observé**, puisque le refus order_id intervient avant. La présence
de clés Stripe de test et l’application de la migration ne lèvent pas cette garde.
`for_test` reste réservé à Rails test ; aucune activation development ajoutée.

## Décision sur les statuts HTTP

Les réponses applicatives existantes sont conservées :

| Situation | HTTP | Effet métier |
| --- | --- | --- |
| Signature absente, invalide, expirée ou JSON invalide | 400 | Aucun traitement financier |
| Paiement sans order_id exploitable, dont ce trigger | **422** | Refus sans acquittement de paiement |
| order_id syntaxiquement valide mais commande absente | 404 | Événement non marqué traité |
| Commande trouvée mais session, EUR ou montant incohérents | 422 | Aucune confirmation de paiement |
| Contrat commercial reçu sur le handler public fermé | 422 | Garde 21O-A conservée |
| Type hors périmètre ou session non encore payée | 200 | Aucun paiement confirmé ; le futur événement de succès reste distinct |
| Paiement valide, doublon déjà traité ou incident durablement enregistré | 200 | Écritures validées et notifications idempotentes |
| Erreur non gérée de base, insertion d’incident ou file de notifications | 500 | Rollback ; reprise du même événement possible |
| Secret de signature non configuré | 503 | Refus avant traitement |

Le choix 422 est adapté à un JSON compris dont le contenu ne permet pas l’opération
métier demandée. C’est une décision de ce système, pas un code imposé par Stripe.
[RFC 9110, §15.5.21](https://www.rfc-editor.org/rfc/rfc9110.html#name-422-unprocessable-content).

Pas de conversion générale des exceptions en 200, ni de détection « démonstration »
fondée sur metadata vide, devise USD ou livemode false : ces seuls champs ne
prouvent pas qu’un paiement inconnu soit sans intérêt financier. Ignorer un type
non pris en charge est différent d’acquitter un type de paiement pris en charge
qui n’a pas pu être rapproché.

Stripe considère les réponses non 2xx comme des échecs de livraison et permet des
reprises selon la destination. Le 422 n’empêche pas une répétition ultérieure ;
un paiement légitime dont la session locale manque peut être renvoyé après
rétablissement de cette association. Il ne faut pas confondre la politique de
reprise des destinations enregistrées avec le comportement du forwarding CLI
local, pour lequel aucun retry automatique n’est présumé ici.
[Livraisons et reprises Stripe](https://docs.stripe.com/webhooks#automatic-retries).

## Tests ajoutés et garanties exercées

[stripe_cli_checkout_completed.json](../test/fixtures/files/stripe_cli_checkout_completed.json)
est une **projection minimale reconstruite**, avec IDs inventés et sans données
client. Elle reproduit les champs déterminants de la trace, pas sa signature
originale. Chaque requête de test est signée avec un secret synthétique via la
gem officielle, puis traverse le véritable contrôleur et le handler public.

[StripeWebhookDiagnosticsTest](../test/integration/stripe_webhook_diagnostics_test.rb)
ajoute dix scénarios :

- Démonstration CLI rejetée deux fois en 422, avec raison exacte et interdiction
  explicite d’atteindre `Order.find`.
- Ajout d’un order_id seul insuffisant pour accepter la session CLI.
- Type non pris en charge acquitté sans écriture financière.
- Signature invalide rejetée avant construction du handler.
- Commande explicitement inconnue : 404, y compris au rejeu.
- Version snapshot observée compatible avec le contrat historique local ; même
  événement puis autre événement du même paiement sans nouvelles notifications.
- Webhook avant sauvegarde locale de session : 422, puis 200 et paiement unique
  lorsque l’association est enregistrée, avec le même event ID.
- Panne sur le second job de paiement : HTTP 500, rollback de paid, paid_at,
  PaymentIntent et premier job, puis reprise et replay sans doublon.
- Échec de persistance d’un incident de paiement tardif : HTTP 500, puis reprise
  enregistrant incident et alerte une seule fois, commande toujours cancelled.
- Échec de mise en queue de l’alerte : HTTP 500 et rollback de l’incident, puis
  reprise cohérente.

Les tests de panne n’utilisent pas de transaction de test enveloppante : ils
observent les vrais commits/rollbacks PostgreSQL et les insertions Solid Queue
dans le même pool que Order. Le rendu des exceptions est activé uniquement pendant
chaque requête de cette classe afin de vérifier le **HTTP 500 réel**, puis restauré.
Aucun rescue applicatif ajouté. Une factory Stripe réelle ferait échouer le test.
Aucun job mail exécuté, aucun email client envoyé.

Les suites existantes conservent les cas signature falsifiée/expirée, montants,
devises, sessions, retards, incidents, replays et tests commerciaux 21O-A avec
confirmations promotionnelles et génération persistée.

## Préparation de la prochaine recette

La démonstration CLI valide ici le transport et la signature jusqu’au refus métier.
Pour tester une confirmation, utiliser les scénarios signés locaux rattachés à une
commande/session de test cohérente :

```sh
bin/rails test test/integration/stripe_webhook_diagnostics_test.rb
bin/rails test test/integration/stripe_webhooks_test.rb test/integration/commercial_checkout_webhook_test.rb
```

Une future recette avec le compte Stripe de test doit créer la session depuis le
contrat local autorisé, conserver ses identifiants/génération puis laisser Stripe
émettre le paiement correspondant. Ne pas ajouter arbitrairement un order_id à un
trigger pour le faire passer, réécrire les références historiques, ni marquer une
commande paid manuellement. L’interface de recette réelle et la levée éventuelle
de la garde nécessitent un ticket distinct ; elles ne sont pas implémentées ici.

## Validation et portée

Résultats :

- Tests ciblés : **10 tests, 141 assertions**, zéro échec, erreur ou skip.
- `bin/rails test` : **511 tests, 11 799 assertions**, zéro échec, erreur ou skip.
- RuboCop sur le fichier Ruby ajouté : aucune infraction.
- `git diff --check`, contrôle des espaces/newlines et liens locaux : réussis.
- Tests système non relancés : aucun code applicatif, formulaire ou rendu modifié.
  Les suites HTTP et tous les tests Rails de 21C–21O-A ont été exécutés.

Logs de validation locaux dans `/tmp/svl-ticket21ob1/`. Modifications limitées aux
tests, à leur fixture et à la documentation : **aucun correctif applicatif nécessaire
pour ce 422**, aucun changement des statuts HTTP, du handler, de la signature,
des verrous, du registre financier ou de la garde 21O-A. Aucune valeur de clé
inspectée, affichée ou modifiée,
aucun trigger, création de session, paiement, expédition, déploiement ou migration
exécuté par cette intervention. Documentation publique et sources officielles
consultées ; aucun appel à l’API de paiement Stripe ou à Sendcloud.
