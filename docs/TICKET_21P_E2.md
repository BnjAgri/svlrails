# Ticket 21P-E2 — Import Orders et consultation logistique à la demande

Branche `sendcloud-orders`, base `21301ac`, 22 octobre 2026. Le périmètre inclut
l’import simplifié et le suivi, conformément à la précision du propriétaire.
**Aucun import, achat, annonce, changement de compte ou déploiement pendant ce
ticket. Les seules opérations Sendcloud réelles sont cinq GET de diagnostic.**

## 1. Recette de lecture avant développement

Lecture des rapports [21P-E1](TICKET_21P_E1.md),
[21P-E1-bis](TICKET_21P_E1_BIS.md) et de l’intégration D4 existante. Le dépôt ne
contenait pas encore d’import applicatif Orders ou d’ID de commande Sendcloud.

Le compte déjà configuré a été relu : une intégration API, même identité que la
recette E1-bis (`***7229`). La commande fictive **891253850** est toujours lisible.
Les listes `GET /api/v3/shipments?integration_id=...&page_size=5`, puis la liste
sans filtre, sont **vides, sans page suivante**. Aucune commande avec étiquette
ou suivi n’était disponible. Aucun achat n’a été effectué pour en produire une.
Le catalogue authentifié `GET /api/v3/parcels/statuses` fournit les codes utilisés.

Le diagnostic réel établit donc l’accès aux endpoints et l’absence d’expédition,
**pas le rattachement d’une étiquette créée manuellement**. Celui-ci reste une
limite de recette à vérifier lorsqu’un cas réel sera disponible. Le complément
est implémenté de façon prudente avec des réponses simulées pour les colis.

Les GET Orders réels renvoient l’ID sous forme de chaîne ; la création peut
renvoyer un entier. Le service normalise les deux formats, avec validation de
l’identité et des bornes numériques. Les doubles reproduisent cette différence.
Les réponses détaillées restent privées dans `/tmp/svl-ticket21pe2-tracking/`.

## 2. Parcours administrateur simplifié

Sur une commande financièrement payée, « **Transmettre à Sendcloud** » envoie les
données serveur. Le bouton appartient au formulaire de préparation existant et
emploie directement le poids affiché/corrigé : aucune actualisation préalable
n’est imposée. Une commande sans poids fiable peut être importée sans cette
mesure indicative ; un poids explicitement invalide est refusé par le préparateur
existant. Les cas d’emballage à vérifier ne nécessitent aucun nouvel agrément
informatique pour l’import.

Après succès, la fiche affiche l’ID Sendcloud. Une nouvelle transmission est
idempotente et ne réécrit pas les corrections manuelles de l’exploitant dans
Sendcloud. L’étiquette est préparée et imprimée **manuellement dans Sendcloud**,
avec contrôle du Point Relais avant achat : la réserve visuelle E1-bis reste valable.

« **Actualiser le suivi** » effectue uniquement des lectures Sendcloud, affiche
le résultat et l’heure de consultation sur la réponse courante. Le GET normal
de la fiche ne contacte pas Sendcloud ; un retour ultérieur à la page indique
que le suivi n’a pas été actualisé. Aucun résultat de suivi n’est conservé en
base, cookie ou session, et aucun rafraîchissement n’est automatique.

Routes admin : `POST /admin/orders/:id/transmit_to_sendcloud` et
`POST /admin/orders/:id/refresh_sendcloud_status`. La seconde route ne déclenche
que des GET distants et aucune mutation métier locale. Session et rôle admin,
CSRF, réponses `no-store`, `noindex, nofollow` et `no-referrer` sont conservés.
Les IDs, montants, produits et statuts fournis par HTTP sont ignorés ; seul le
poids facultatif de la préparation est lu.

## 3. Import Orders et garantie de reprise

Le schéma officiel est [POST Orders v3](https://sendcloud.dev/api/v3/orders/create-update-orders-in-batch),
avec [son YAML](https://sendcloud.dev/.openapi/v3/orders/openapi.yaml).
Un seul objet est envoyé dans un tableau, sans création de label ou d’expédition :

| Donnée | Origine |
| --- | --- |
| `order_id` | `svlrails:<Order.id>`, stable |
| `order_number` | `Order.id.to_s` |
| `order_details.integration.id` | Unique intégration de type API de la liste authentifiée, jamais un ID inventé |
| Statut/date/articles | État et date Rails ; noms/SKU/prix/quantités historisés |
| `payment_details` | Total Rails en EUR et état payé |
| `customer_details`, `shipping_address` | Identité, adresse client, email, téléphone enregistrés |
| `shipping_details.delivery_indicator` | Mode enregistré Domicile, Point Relais ou Locker |
| `service_point_details.id` | Référence Sendcloud exacte du choix enregistré, zéros préservés |
| `shipping_details.measurement` | Poids indicatif en g et `dimension` au singulier en cm, lorsqu’ils sont connus |

Les mesures et montants sont numériques. Les prix de ligne conservent la
séparation prix unitaire avant remise / total après remise ; aucun calcul de
prix client ou de fiscalité n’est modifié. Le service ne consulte ni IGN, ni les
options, ni les contrats broker pour cet import. Un mode/relais historique absent
n’est pas déduit des frais de livraison. Aucune méthode de transport n’est achetée.

Avant émission : admin courant relu en base, état paid/sent/done avec `paid_at`,
sans incident financier non résolu ni génération Stripe en review. Ces contrôles
sont locaux ; aucun client Stripe n’est utilisé. Les commandes pending/cancelled
ou sans date de paiement sont refusées avant tout HTTP.

Une migration ajoute **deux colonnes nullable à `orders`**, sans nouvelle table :
`sendcloud_order_id`, unique, et `sendcloud_integration_id`. La seconde est
indispensable pour conserver la même identité d’upsert si la réponse se perd :
l’unicité fournisseur repose sur le couple référence externe + intégration.
L’intégration est enregistrée avant émission, l’ID de commande après réponse
cohérente. Une contrainte SQL protège la cohérence de ces références.

Le verrou PostgreSQL existant `StripeOrderLock`, utilisé sous `Order.uncached`,
sérialise les doubles clics sans transaction SQL pendant HTTP. Une transaction
englobante est refusée. Une reprise recherche d’abord la commande avec le couple
original ; si elle existe, son ID est mémorisé sans POST. Sinon, un clic explicite
peut renvoyer le même upsert. Aucun retry automatique, nouvelle clé, registre
d’essais ou état métier supplémentaire. Une réponse vide, multiple ou discordante
est refusée et reste reprenable. L’ID d’intégration est figé pour cette reprise.

## 4. Rattachement et statut logistique minimal

Contrats étudiés : [GET Orders](https://sendcloud.dev/api/v3/orders/retrieve-an-order),
[GET Shipments](https://sendcloud.dev/api/v3/shipments/retrieve-shipments),
[schéma Shipments](https://sendcloud.dev/.openapi/v3/shipments/openapi.yaml),
[statuts de colis](https://sendcloud.dev/api/v3/parcel-statuses/retrieve-a-list-of-parcel-statuses)
et [API de tracking v3](https://sendcloud.dev/api/v3/parcel-tracking/retrieve-tracking-information-for-a-parcel).

Parcours retenu :

1. `GET orders/<sendcloud_order_id>` ; vérifier ID, référence externe, numéro et
   intégration contre les identifiants serveur de la commande Rails.
2. `GET shipments?integration_id=...&order_number=...&page_size=2`, à partir des
   données de cette commande vérifiée. Ces filtres sont documentés ; aucun champ
   `shipment_id` n’est supposé exister dans Orders.
3. Exiger une unique expédition, le même numéro, aucune erreur d’annonce, et un
   unique colis identifié. Lire directement `parcels[].status.code`.

Le statut courant de Shipments suffit pour la version minimale. Aucun appel
au tracking par numéro, stockage d’événements ou parcours de son historique n’est
ajouté. Les états commerciaux/personnalisés de `order_details.status` ne servent
**jamais** de statut de livraison.

| Preuve API | Affichage |
| --- | --- |
| Commande vérifiée, aucune expédition trouvée | Importée ; préciser qu’aucun colis rattaché n’a été trouvé |
| READY_TO_SEND, ANNOUNCED, ANNOUNCED_UNCOLLECTED + date d’annonce + document label | Étiquette créée ; aucun dépôt ou transport n’est affirmé |
| PICKED_UP_BY_DRIVER | Expédiée |
| TO_SORTING, SORTED, UNSORTED, SORTING, SHIPMENT_ON_ROUTE, DRIVER_ON_ROUTE, AT_CUSTOMS, AT_SORTING_CENTRE | En transit |
| AWAITING_CUSTOMER_PICKUP | À retirer |
| DELIVERED, COLLECTED_BY_CUSTOMER | Livrée |
| RETURNED_TO_SENDER | Retour à l’expéditeur ; ne pas affirmer la réception finale du retour |
| Retard, collecte/livraison impossible, adresse invalide, refus, exception ou annonce échouée | Incident avec précision disponible |
| CANCELLED / CANCELLED_UPSTREAM | Étiquette annulée ; aucun statut Rails changé |
| Code inconnu, NO_LABEL, ANNOUNCING, champ nécessaire absent ou erreur HTTP | Suivi indisponible |

Un résultat vide ne prouve pas qu’aucune étiquette n’a été achetée : le message
invite à vérifier Sendcloud si une préparation manuelle a déjà eu lieu. Un colis
créé séparément dans Sendcloud sans conserver le numéro et l’intégration ne peut
pas être rapproché avec certitude. Plusieurs expéditions, plusieurs colis,
pagination annoncée ou discordance affichent « Suivi indisponible » ; aucune
recherche approximative par nom, adresse ou dernier colis n’est entreprise.

Les statuts exposés restent les informations déclarées par Sendcloud, pas une
preuve financière, de remboursement ou de contrôle physique supplémentaire.
**Aucune écriture de `Order.status`, `sent_at`, `completed_at`, `paid_at`, montants
ou autres données commerciales n’est effectuée par l’actualisation.**

## 5. Lien Sendcloud et parties D4

Le lien « Commandes entrantes Sendcloud » utilise le portail officiel
`https://app.sendcloud.com`. Son écran d’arrivée est documenté comme l’aperçu des
commandes entrantes dans [Process your orders](https://support.sendcloud.com/hc/en-us/articles/360025263691-Process-your-orders).
Aucun format d’URL de fiche, identifiant dans l’URL ou lien privé du fournisseur
n’est inventé ou suivi. La navigation dans le compte reste manuelle si son écran
d’arrivée est personnalisé.

Nouveaux composants : un service `Delivery::SendcloudOrders`, un partiel admin,
deux actions/routes et la migration de deux identifiants. `HttpJson` est réutilisé
avec un service à chemins stricts : GET intégrations/Orders/Shipments et le seul
POST `orders`. Un POST d’annonce, de création de label ou de tracking externe
reste interdit. Le transport conserve TLS, origine fixe, délais/taille bornés,
absence de redirection, de retry et d’appels sous transaction SQL ; 201 est accepté
uniquement pour le POST Orders, les lectures exigent 200.

D4 est conservé : SendcloudLabel, SendcloudShipment, sa table et ses routes de
test restent fermés hors capacité Rails test. Les contrôles achat/PDF D4 ne sont
plus présentés dans l’interface normale ; ils restent exercés par leurs tests.
La préparation locale, la sélection du relais et leurs contrats existants sont
conservés. Le retrait physique ultérieur de D4 devra vérifier ses données et
appelants sans recycler sa table en moteur Orders.

## 6. Vérifications

Les nouveaux tests utilisent exclusivement des doubles HTTP. Aucun banc réel
Stripe, Sendcloud ou IGN n’est exécuté dans les suites. Couverture : paiement,
incident/annulation, données incomplètes, poids corrigé, emballage indicatif,
relais exact, Home sans relais inventé, intégration ambiguë, double clic et course
PostgreSQL réelle, timeout/récupération, IDs chaîne/entier, réponse malformée,
préservation des corrections Sendcloud, suivi par ID et filtres exacts, codes
logistiques distincts, réponses inconnues/incomplètes/paginées/multiples,
absence de mutation commerciale, accès admin/CSRF et allowlist des seules opérations
permises. Le navigateur mobile transmet le poids directement puis actualise
l’étiquette simulée en gardant la commande Rails payée, sans la déclarer expédiée.

| Vérification finale | Résultat |
| --- | --- |
| Rails ciblés après adaptation aux IDs réels | 20 tests, 191 assertions, aucun échec/erreur/skip |
| `bin/rails test` | **676 tests, 14 184 assertions**, aucun échec/erreur/skip |
| `bin/rubocop --cache false` | **233 fichiers**, aucune infraction |
| `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` | **33 tests, 966 assertions**, aucun échec/erreur/skip |
| `git diff --check`, espaces/newline des nouveaux fichiers et liens locaux du rapport | Conformes |

Les assertions historiques sur les routes et les formulaires ont été adaptées
aux deux actions nouvelles : les valeurs financières restent en lecture seule,
l’envoi admin est une action explicite supplémentaire. L’UI normale ne présente
plus la confirmation d’achat D4. Aucun contrôle de paiement ou d’accès n’a été
assoupli. La migration est appliquée à la base test uniquement ; aucune ENV ni
donnée métier development/production n’est modifiée.

Les quinze captures historiques régénérées ont été restaurées et comparées à
leurs octets initiaux. Journal système : `/tmp/svl-ticket21pe2-tracking/system.log`.
L’accès PostgreSQL/Chrome et aux GET authentifiés a nécessité les exécutions
locales autorisées hors sandbox. Le runner de lecture temporaire a été supprimé ;
réponses et journal privés restent en 0600 dans le dossier 0700. Les seuls
fichiers permanents de diagnostic sont les rapports, sans coordonnées privées.

## 7. Limites restantes et simplicité

Le compte vide empêche de certifier le rattachement d’une préparation manuelle
réelle : dès qu’une étiquette existera, vérifier ce parcours par GET et dans la
fiche, sans nouvel achat pour la recette. L’intégration doit rester unique de
type API pour un premier import ; une ambiguïté exige une identification serveur
explicite dans un prochain changement, pas une sélection complexe du propriétaire.
La transmission du relais dans le parcours graphique reste à confirmer selon
E1-bis. Aucun import réel supplémentaire n’a été fait pour tester l’application.

Aucun webhook, job, polling, synchronisation permanente, historique de tracking,
nouvelle table ou statut financier ajouté. Le suivi tient en deux lectures à la
demande et un résultat éphémère ; les cas exceptionnels retournent vers Sendcloud.
La garde `CommercialCheckoutAccess.public!`, les prix et la politique commerciale
restent inchangés. Aucun achat ou déploiement. Arrêt après 21P-E2 et son complément.
