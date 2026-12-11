# Ticket 21P-E3 — Nettoyage de l’ancienne intégration Sendcloud

Branche `sendcloud-orders`, base `d0a5394`, 23 octobre 2026.
L’achat et le téléchargement d’étiquettes depuis Rails sont supprimés.
Le parcours conservé est : commande payée → import Orders API v3 → préparation,
achat et impression dans Sendcloud → consultation logistique à la demande.
**Aucun appel métier Sendcloud distant, achat, déploiement ou ouverture commerciale.**

## Audit des dépendances

Rapports lus : [21P-C](TICKET_21P_C.md), [21P-D4](TICKET_21P_D4.md),
[21P-E1](TICKET_21P_E1.md), [21P-E1-bis](TICKET_21P_E1_BIS.md) et
[21P-E2](TICKET_21P_E2.md). La confirmation visuelle du relais dans Sendcloud
est apportée par le propriétaire dans le présent ticket ; les réserves des
rapports antérieurs sur cette observation sont donc levées.

Recherche des appelants dans l’application, les routes, les tests, les scripts
et la configuration. `SendcloudLabel` était exclusivement raccordé aux actions
admin D4 et à leurs doubles Rails test. `SendcloudShipment` était utilisé par ce
service, le partiel colis, l’association Order et leurs tests. Aucun appelant
Orders, suivi, paiement ou sélection publique du relais n’en dépend.

`with_parcel` et l’argument `printable: true` avaient pour seul appelant le service
d’achat D4. Ils sont retirés avec les contrôles d’impression associés. Les
vérifications ordinaires du relais, de sa disponibilité, de son identité exacte,
de sa destination, du poids et des contrats de sélection sont conservées.
Il n’existait aucun transport réel d’annonce/PDF ni réglage serveur d’achat
supplémentaire à retirer : expéditeur et conditions D4 étaient injectés par les
seuls doubles supprimés.

## Fichiers supprimés

- `app/services/delivery/sendcloud_label.rb`
- `app/models/sendcloud_shipment.rb`
- `test/services/sendcloud_label_test.rb`
- `test/integration/admin_sendcloud_labels_test.rb`
- `test/system/admin_sendcloud_labels_test.rb`
- `test/support/sendcloud_label_helpers.rb`
- `test/support/sendcloud_label_ui.rb`

Les clients simulés d’annonce, de rapprochement d’achat et de téléchargement PDF
étaient contenus dans ces fichiers. Aucune fixture YAML dédiée n’était présente.
Les tests des fonctions retirées sont supprimés avec elles.

## Fichiers modifiés

- `app/controllers/admin/orders_controller.rb` : retrait des actions achat/PDF
  et de leur capacité Rails test ; actions Orders et protections inchangées.
- `config/routes.rb` : retrait de `POST create_label` et `GET label`.
- `app/models/order.rb` : retrait de l’association historique.
- `app/services/delivery/sendcloud_configuration.rb` : retrait de `with_parcel`.
- `app/services/delivery/sendcloud_relay.rb` : retrait de `printable` et du contrôle
  d’achat associé, sans modifier le chemin de sélection ordinaire.
- `app/views/admin/orders/_packaging.html.erb` : retrait des confirmations d’achat,
  de la reprise D4 et des liens PDF ; poids et transmission Orders conservés.
- `test/integration/admin_orders_test.rb` : routes attendues actualisées et
  vérification explicite que les anciennes URL ne sont plus routables.
- `test/integration/admin_sendcloud_orders_test.rb` : vérification de l’absence
  de commandes d’achat/PDF dans le parcours d’import conservé.
- `docs/TICKET_21P_E3.md` : présent rapport.

## Composants conservés

`Delivery::SendcloudOrders` et ses tests conservent import idempotent, reprise
par intégration/référence stable, référence exacte du relais (y compris les zéros
initiaux), correction directe du poids et suivi éphémère à la demande.
La lecture de `shipments` et des métadonnées `label` reste nécessaire pour
identifier une étiquette créée dans Sendcloud ; elle ne télécharge aucun document.

`SendcloudConfiguration`, `SendcloudRelay`, `Preparation`, `HttpJson`, les doubles
HTTP partagés, les diagnostics consultatifs, `PackagingSelector` et
`SendcloudParcelPreparation` restent nécessaires à l’authentification, la
sélection Point Relais/Locker ou la préparation indicative. Les champs de
configuration colis/expéditeur/option/contrat servent toujours à la sélection.
L’allowlist HTTP conserve le seul POST métier Orders ; aucun achat n’est ajouté.

Checkout invité, Stripe, promotions, TVA, snapshots, états commerciaux,
authentification admin, CSRF, prix, catalogue et politique de livraison inchangés.
`CommercialCheckoutAccess.public!` et la fermeture publique restent inchangés.

## Données et migrations

Lecture SQL locale, sans écriture ni affichage de coordonnées :

| Base | Table `sendcloud_shipments` | Lignes | Colonnes Orders |
| --- | --- | ---: | --- |
| `svlrails_development` | présente | 0 | les deux présentes |
| `svlrails_test` | présente | 0 | les deux présentes |

Les données des environnements déployés ne sont pas accessibles ni vérifiées.
**La table, ses contraintes et sa migration historique sont donc conservées.**
Aucune nouvelle migration, aucun changement de `db/schema.rb`, aucune suppression
de données. `orders.sendcloud_order_id` et `orders.sendcloud_integration_id`
restent intacts, ainsi que leur index/contrainte et leur migration historique.
Le modèle peut être retiré sans supprimer la table ; sa clé étrangère continue
à empêcher la suppression SQL d’une commande qui porterait une ancienne trace.

Avant un retrait ultérieur de table, vérifier explicitement sur **chaque**
environnement concerné, avec une connexion de lecture :

```sql
SELECT COUNT(*) FROM sendcloud_shipments;
```

Si la table manque, le constater via le catalogue SQL. Si elle contient des
lignes, préserver et examiner ces traces sans les effacer. Après preuve de
vacuité partout seulement, prévoir une nouvelle migration de retrait ; ne pas
réécrire la migration D4 ni recycler la table pour Orders.

## Navigation Sendcloud

L’adresse observée par le propriétaire,
`https://app.sendcloud.com/v2/shipping/list/orders`, a été consultée publiquement,
sans connexion ni appel métier. Elle retourne l’enveloppe JavaScript Sendcloud,
sans permettre de vérifier l’écran après authentification ni sa stabilité.
La recherche dans les sources officielles n’a pas fourni de confirmation du
chemin. Le lien générique actuel et son libellé sont donc conservés, conformément
au repli du ticket. Aucune URL de commande individuelle n’est construite.

## Validation et bilan

| Vérification | Résultat |
| --- | --- |
| `bin/rails test` | **651 tests, 13 972 assertions**, aucun échec/erreur/skip |
| `bin/rubocop --cache false` | **226 fichiers**, aucune infraction |
| `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` | **32 tests, 955 assertions**, aucun échec/erreur/skip |
| `git diff --check` | Conforme |

La baisse depuis E2 correspond au retrait de 25 tests Rails et d’un parcours
système dédiés aux étiquettes D4. Les tests conservés couvrent Orders et sa
reprise/concurrence, les contrôles financiers, le poids corrigé, le relais exact,
le suivi sans mutation commerciale, les rôles et CSRF, Stripe et le checkout
public fermé. L’allowlist de transport continue à refuser les annonces/labels.
Les anciennes routes sont vérifiées comme absentes et le parcours Orders ne
présente plus d’action achat/PDF. Aucun contrôle métier n’a été assoupli.

Journaux locaux : `/tmp/svl-ticket21pe3/rails.log`, `rubocop.log` et `system.log`.
Les tests utilisent des doubles pour Sendcloud, Stripe et IGN ; aucun banc réel
n’a été exécuté. PostgreSQL et Chrome nécessitent l’accès local hors sandbox.
Les quinze captures historiques régénérées par la suite système ont été
restaurées à partir de la sauvegarde préalable ; les empreintes des 46 captures
versionnées sont identiques à celles du début du ticket.

Hors rapport, environ **868 lignes supprimées et 14 ajoutées** : sept fichiers
retirés, un modèle et un service en moins, deux routes et deux actions en moins.
Rapport inclus, environ **180 lignes ajoutées pour 870 supprimées**, soit
**690 lignes nettes en moins**. Bilan net : réduction
du code et de sa maintenance ; aucun nouveau modèle, service, état, workflow,
réglage, cache, webhook, job ou dépendance. Une table historique reste volontairement
en attente de vérification de tous les environnements.

## Réserves avant fusion dans `boutique`

- Conserver la table tant que la vérification des données déployées manque.
- Le rattachement logistique d’une étiquette réellement créée manuellement reste
  à recetter lorsqu’un cas réel existera, comme indiqué en E2 ; aucun achat n’est
  effectué pour produire un exemple. Le relais présélectionné a, lui, été confirmé
  par le propriétaire.
- La stabilité du lien direct des commandes entrantes reste à confirmer dans
  une session Sendcloud authentifiée ; le lien générique fonctionne en repli.

Arrêt après 21P-E3. Aucune fusion, publication, ouverture commerciale ou modification
de configuration distante.
