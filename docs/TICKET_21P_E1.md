# Ticket 21P-E1 — Orders API v3 : diagnostic de simplification

Branche `sendcloud-orders`, base `21301ac`, 22 octobre 2026.
**Arrêt au diagnostic : le prérequis du Point Relais dans le parcours manuel
Sendcloud n’est pas établi. Seul ce rapport est ajouté.**

## 1. Résultat et blocage

Le schéma officiel actuel de `POST /api/v3/orders` accepte bien
`service_point_details.id` comme chaîne Sendcloud exacte, mais précise :

> service_point_details is intended for API usage only and will not be reflected in the Incoming Order View (IOV).

Cette restriction figure dans la [référence Create/Update orders in batch](https://sendcloud.dev/api/v3/orders/create-update-orders-in-batch)
et dans le [schéma Orders v3](https://sendcloud.dev/.openapi/v3/orders/openapi.yaml),
composants `service-point` et mise à jour partielle. Le YAML public a été téléchargé
pour ce diagnostic dans `/tmp/svl-ticket21pe1/orders.yaml`.

La [liste Orders](https://sendcloud.dev/api/v3/orders/retrieve-a-list-of-orders)
est documentée comme correspondant à l’aperçu des commandes entrantes. La création
d’une commande seule ne génère ni expédition ni étiquette et ne contacte pas le
transporteur. [Guide officiel](https://sendcloud.dev/docs/orders/creating-and-managing-orders).

**Conclusion : l’import Orders convient au transfert de commandes, mais l’API ne
garantit pas ici la reprise du relais sélectionné dans l’interface utilisée pour
acheter manuellement l’étiquette.** L’avertissement ne prouve pas que toutes les
étapes ultérieures perdent ce relais ; il interdit de présenter cette continuité
comme acquise. Un double HTTP ne peut pas vérifier le comportement du tableau de
bord. Aucun contournement par adresse de relais ou note libre n’est proposé.

Conformément à « Si un prérequis manque, s’arrêter à un diagnostic court et ciblé »,
aucune implémentation, migration ou écriture distante n’est entreprise.

## 2. Audit et workflow proposé

Rapports lus : [21P-C](TICKET_21P_C.md), [D1](TICKET_21P_D1.md),
[D2](TICKET_21P_D2.md), [D3](TICKET_21P_D3.md),
[D3-bis](TICKET_21P_D3_BIS.md), [D4](TICKET_21P_D4.md).
Code inspecté : contrôleur/routes/authentification admin, Order/OrderItem et
snapshots, helper/fiche colis, PackagingSelector, SendcloudParcelPreparation,
SendcloudConfiguration, SendcloudRelay, HttpJson, SendcloudLabel et sa persistance.

Après levée du blocage : commande payée → « Transmettre à Sendcloud » → un POST
Orders contenant une seule commande → conservation de l’ID retourné → traitement
et impression manuels dans Sendcloud. Succès : « Commande transmise », sans
prétendre qu’une étiquette existe. Erreur : message clair et reprise manuelle
avec les mêmes identifiants. Aucun job, webhook, suivi ou nouvelle vérification
broker/transporteur pour importer. La préparation reste indicative et ne requiert
ni essai informatique de chaque combinaison ni validation de transport.

Le serveur devra relire paiement confirmé et date, annulation et incidents
financiers avant l’envoi, après authentification admin et contrôle CSRF. Les
montants et lignes proviendront des snapshots Rails, jamais des paramètres HTTP.
L’achat sera exclusivement réalisé par le propriétaire dans Sendcloud.

## 3. Payload documenté, non implémenté

Le corps de `POST /api/v3/orders` est un **tableau d’un objet**. L’upsert repose
sur `order_id` + `order_details.integration.id`. Retenir un `order_id` stable tel
que `svlrails:<Order.id>`, sans UUID renouvelé. Le numéro affiché peut rester
`Order.id.to_s`. [Contrat d’upsert](https://sendcloud.dev/api/v3/orders/create-update-orders-in-batch).

| Champ Orders | Source Rails prévue |
| --- | --- |
| `order_id`, `order_number` | Identité stable de la commande |
| `order_details.integration.id` | ID entier de l’intégration API effectivement vérifiée |
| `order_details.status.code`, `order_created_at` | État local, sans déclarer une expédition ; date ISO 8601 |
| `order_details.order_items[]` | Nom/SKU historisés, quantité, prix unitaires et totaux de ligne |
| `payment_details.total_price`, `status.code` | Total historisé, EUR et paiement confirmé `paid` |
| `customer_details`, `shipping_address` | Identité, email, mobile et adresse client ; champs documentés seulement |
| `shipping_details.delivery_indicator` | Libellé du mode enregistré, par exemple Mondial Relay Point Relais |
| `service_point_details.id` | `delivery_snapshot.selection.service.reference`, chaîne exacte, zéros préservés |
| `shipping_details.measurement.weight` | Poids proposé/corrigé, valeur numérique et unité `g` |
| `shipping_details.measurement.dimension` | Longueur/largeur/hauteur numériques et unité `cm`, si connues |

Attention : `dimension` est **au singulier** ; poids, dimensions et montants sont
des nombres dans ce schéma, contrairement aux chaînes du payload Shipments D4.
Les prix de ligne distinguent `unit_price` avant remise et `total_price` après
remise ; le tableau de bord recalcule ses propres totaux de ligne. Ne pas
recalculer ou modifier les montants Rails pour s’y conformer.
[Source des champs et de leur affichage](https://sendcloud.dev/.openapi/v3/orders/openapi.yaml).
Aucun `ship_with`, contrat, endpoint de création d’étiquette ou téléchargement PDF
n’est nécessaire à ce transfert minimal.

## 4. Intégration réelle et lien Sendcloud

La configuration applicative actuelle ne charge aucun ID d’intégration Orders.
**L’identifiant réellement applicable n’est pas établi par ce diagnostic.**
Aucun ID d’exemple de la documentation, de contrat ou d’expéditeur ne le remplace.
Le blocage documentaire étant identifié, aucune lecture authentifiée du compte
n’a été effectuée. La vérification restante consiste à rapprocher l’intégration
API de cette boutique avec [GET /api/v3/integrations](https://sendcloud.dev/api/v3/integrations/retrieve-a-list-of-integrations)
ou avec sa fiche Paramètres → Intégrations. [Procédure officielle](https://support.sendcloud.com/hc/fr/articles/7789894544276-FAQ-API-Sendcloud).
Son ID devra ensuite être fixé côté serveur, sans changement silencieux entre
deux reprises de la même commande.

Aucune URL de fiche de commande ou route directe des commandes entrantes n’a été
vérifiée. **Aucun format d’URL n’est inventé.** Le seul repli vérifié est le
[portail officiel Sendcloud](https://app.sendcloud.com), puis navigation vers les
commandes entrantes ; un futur lien serait nommé « Ouvrir Sendcloud », sans
promettre une fiche précise. Aucun lien applicatif n’est ajouté à ce stade.

## 5. Conservation et suppression ultérieure maîtrisée

| Parties | Décision proposée ; aucun changement effectué ici |
| --- | --- |
| Order/OrderItem, snapshots, paiement, admin et CSRF | Conserver |
| PackagingSelector, SendcloudParcelPreparation et préparation locale | Conserver ; utiliser le poids indicatif sans exiger l’autorisation d’achat D4 |
| Preparation, SendcloudRelay, sélection et référence du relais | Conserver pour le choix du client ; ne pas appeler les contrôles broker depuis l’import |
| SendcloudConfiguration/HttpJson | Réutilisation future limitée : ID d’intégration serveur, seul POST `orders`, réponse 201 adaptée au transport actuel qui exige 200 |
| SendcloudLabel, actions/routes `create_label`/`label`, blocs d’achat/PDF et tests/support D4 | Devenus inutiles pour la nouvelle cible ; suppression dans un changement distinct après validation du remplacement |
| SendcloudShipment, association Order, table/migration D4 | Ne pas réutiliser pour Orders ; vérifier les données présentes avant toute suppression de table ; conserver l’ancienne migration dans l’historique |
| `with_parcel` et contrôles `printable` de D4 | Candidats au retrait après vérification de leurs derniers appelants ; préserver l’aperçu et la sélection existants |

Pour mémoriser le résultat futur : un champ nullable `orders.sendcloud_order_id`
suffirait, sans modèle d’expédition ni registre d’essais. Aucun nouveau statut
métier n’est proposé. Un envoi réussi serait retrouvé localement ; une reprise
après timeout conserverait le même couple d’upsert. Une mise à jour d’une commande
déjà transmise ne doit pas écraser les corrections manuelles faites dans Sendcloud.

Gain **réalisé ici** : aucun ajout de complexité applicative ; aucune suppression
encore réalisée. Gain **attendu après remplacement** : retrait de l’achat, du
rapprochement d’expéditions et des PDF D4 au profit d’un envoi manuel de commande
et d’un identifiant mémorisé. Aucun moteur de synchronisation Orders.

## 6. Vérifications et suite nécessaire

Lecture/parse du YAML public : POST en tableau, statut documenté 201,
identité d’upsert, mesures et avertissement IOV confirmés. Le guide général
mentionne 200, alors que la référence et le schéma annoncent 201 : privilégier le
contrat de l’endpoint et tester explicitement les réponses retenues lors de
l’implémentation. Un succès 201 correspond à une acceptation avec sauvegarde
asynchrone, pas à une apparition immédiate dans l’interface.

Aucun nouveau test applicatif : aucune implémentation. Suites Rails/système et
RuboCop non relancés pour ce seul rapport. Les résultats 656 Rails/32 système de
D4 restent historiques. Contrôles de ce ticket : diff, espaces/newline et liens
locaux du rapport. Aucun appel authentifié, écriture distante, étiquette,
expédition, migration, changement ENV ou déploiement. Checkout public fermé.

Avant reprise : obtenir une confirmation Sendcloud ou une observation autorisée
prouvant l’usage du **relais exact** dans le parcours manuel, puis vérifier l’ID
réel d’intégration. Un essai d’import distant nécessitera l’autorisation distincte
prévue par ce ticket. Les futurs tests utiliseront uniquement des doubles HTTP :
payée/impayée/annulée, incident, relais exact, payload, succès/erreur/timeout,
upsert sans doublon, accès admin/CSRF et absence de création d’étiquette.

**Arrêt après 21P-E1, au diagnostic demandé.**
