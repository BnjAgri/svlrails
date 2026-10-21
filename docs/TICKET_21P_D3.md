# Ticket 21P-D3 — Recette authentifiée Sendcloud v3 sans achat

Branche `boutique`, base `4340f1b`, 21 octobre 2026.
**Diagnostic uniquement : aucun achat, création d’expédition, annonce,
déploiement ou ouverture commerciale. Aucun fichier applicatif ni réglage changé.**

## 1. Résultat et limite bloquante

La consultation Shipping Options v3 retourne **cinq options**, couvrant Point
Relais, Locker et Home Domestic, pour le Duo de **620 g, 24 × 28 × 5 cm**,
France → France. Toutes désignent exactement le contrat identifié en D1 comme
broker Mondial Relay France ; toutes portent `direct_contract_only: false`.
Les codes v3 ci-dessous sont reconfirmés par une réponse réelle, sans devis.

**Le GET de détail de ce contrat retourne toutefois HTTP 404.** La nouvelle
lecture de 21P-D2 ne fonctionne donc pas pour cet identifiant sur ce compte.
Le détail ne fournit aucune preuve fraîche de type, pays ou état. `validating`
reste le dernier état constaté dans la liste authentifiée de D1, **pas un état
reconfirmé par D3**. L’accès au catalogue ne vaut pas autorisation d’achat.

Conséquence du code actuel, par inspection : même après configuration du mode
`sendcloud`, la qualification D2 rencontrerait ce 404 ; la recherche filtrerait
ce point sans choix admissible et une confirmation échouerait. La configuration
locale est encore incomplète et bloque déjà plus tôt. Aucun contournement ni
correctif applicatif n’est introduit dans ce ticket de diagnostic.

## 2. Audit et sémantique vérifiée avant exécution

Lecture intégrale de [21P-D1](TICKET_21P_D1.md), [21P-D2](TICKET_21P_D2.md),
[21L-bis](TICKET_21L_BIS.md), [21P-C](TICKET_21P_C.md). Inspection de
SendcloudRelay, SendcloudConfiguration, HttpJson, Preparation, du service de
diagnostic et du script manuel existants.

Documentation officielle consultée publiquement avant les appels authentifiés :

- [GET Contracts de détail](https://sendcloud.dev/api/v3/contracts/retrieve-a-contract) : lecture d’un contrat identifié, réponse documentée `data` objet ; aucune opération de création ou d’activation.
- [POST Shipping Options](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options) : consultation d’options pour des adresses et colis. `calculate_quotes: false` retourne les options sans demander de devis.
- Le [guide des options](https://sendcloud.dev/docs/shipments/shipping-options-and-quotes) distingue la recherche de codes du futur appel de création ; un point précis est un filtre facultatif, pas une réservation.
- La [création/annonce Shipments](https://sendcloud.dev/api/v3/shipments/create-and-announce-a-shipment-synchronously) est une autre opération, sur `/shipments/announce`, exclue et jamais appelée ici.

Ces contrats documentaires établissent le caractère consultatif des deux appels
autorisés : aucune annonce, étiquette ou prestation de transport achetée. La
consommation éventuelle du quota API ne doit pas être confondue avec un achat.
Aucune vérification de factures ni autre consultation du compte n’est ajoutée.

## 3. Appels réellement effectués

Deux requêtes authentifiées, le **21 octobre 2026 à 17:32:56 UTC** :

| Méthode | Endpoint sur `https://panel.sendcloud.sc` | Résultat |
| --- | --- | --- |
| GET | `/api/v3/contracts/{id_broker_FR_D1}` | **404**, traduit en `not_found` par HttpJson |
| POST | `/api/v3/shipping-options` | **200**, cinq options |

L’ID concret du GET est exclusivement celui de la réponse privée D1 ; égalité
vérifiée en mémoire, aucune autre identité essayée. Il reste dans le journal
privé. Aucun retry, changement de chemin, suivi de redirection ou essai de contrat
voisin. Aucun GET de liste de contrats, d’expéditeur ou de relais dans D3.
Aucun autre POST, PUT, PATCH ou DELETE. Aucun appel Stripe ou IGN.

Le premier lancement local s’est arrêté sur l’accès PostgreSQL interdit par le
sandbox, **avant toute requête HTTP**. Le lancement autorisé hors sandbox a
effectué les deux appels ci-dessus, sans autre tentative réseau authentifiée.

Réemploi de **Delivery::HttpJson** avec l’authentification fournie par
SendcloudConfiguration. Un runner temporaire ajoute seulement une trace limitée
et une vérification stricte des deux couples méthode/chemin et du payload ; il
délègue au transport existant. Aucun second transport permanent, registre ou
nouvelle infrastructure. TLS, origine fixe, absence de proxy implicite,
timeouts, plafond JSON, absence de redirection/retry et garde SQL sont conservés.
Le runner temporaire est supprimé après usage.

## 4. Colis et route de consultation

- Duo de la Ferme : **deux pots PEHD de 250 g**, emballage de référence **E/5**.
- Un colis : `weight: {value: "620", unit: "g"}` et dimensions
  `length: "24", width: "28", height: "5", unit: "cm"`.
- Origine : champs postaux de l’unique expéditeur français actif archivé en D1,
  utilisés dans `from_address`, sans nom, email ou téléphone personnel transmis.
- Destination de test : **5 avenue Anatole France, 75007 Paris, FR**, sans
  identité ni coordonnées d’un client. Aucune validation d’adresse payante.
- `carrier_code: "mondial_relay"`, `calculate_quotes: false`.
- Aucun `contract_id`, filtre de code d’option ou assurance demandé.

Le code n’envoie pas le nom du Duo, sa composition ou le libellé E/5 au transporteur :
ce sont les données de référence locales, pas une validation du contenu par l’API.
Les produits et mesures physiques ne sont pas modifiés. Les anciennes valeurs
diagnostiques de 700 g ne sont pas utilisées.

La consultation est générale pour cette route : aucun `to_service_point` n’est
inventé. Le catalogue peut répondre sans ce filtre facultatif. Pour une future
consultation ciblée, utiliser la structure documentée `to_service_point: {id: ...}`
avec une référence réellement recherchée. La recherche et la disponibilité d’un
point précis restent hors des deux endpoints autorisés ici.

## 5. Options v3 effectivement retournées

| Service | Code exact confirmé | Poids min/max bruts en kg | Max. L × l × H en cm | Point requis | `labelless` |
| --- | --- | --- | --- | --- | --- |
| Locker QR | `mondial_relay:locker_delivery,dualapi/labelless` | 0.011 / 25.001 | 64 × 40 × 38 | oui | true |
| Locker classique | `mondial_relay:locker_delivery,dualapi` | 0.011 / 25.001 | 64 × 40 × 38 | oui | false |
| Point Relais QR | `mondial_relay:service_point_qr,dualapi/size=l,c2c` | 0.015 / 30.001 | 120 × 0 × 0 | oui | true |
| Point Relais classique | `mondial_relay:service_point,dualapi/size=l,c2c` | 0.015 / 30.001 | 120 × 0 × 0 | oui | false |
| Home Domestic | `mondial_relay:home_domestic,dualapi/c2c` | 0.015 / 25.001 | 64 × 40 × 38 | non | false |

**620 g est strictement à l’intérieur des cinq intervalles** : aucune décision
de frontière n’est nécessaire pour ce colis. Les trois dimensions respectent
numériquement les limites complètes Locker/Home, y compris avec rotation. Les
zéros de Point Relais indiquent des limites partielles : ils ne prouvent ni une
interdiction ni une capacité illimitée. La compatibilité complète reste inconnue.

Chaque option contient `requirements.fields: ["to_email"]`,
`export_documents: false`, `returns: false`, `direct_contract_only: false`.
`last_mile` distingue `locker`, `service_point` et `home_delivery`.
`first_mile` vaut `pickup_dropoff` pour Locker, `dropoff` pour Point Relais/Home ;
cela ne prouve pas l’accès à un enlèvement pour le volume de cette boutique.

Les cinq `contract.id` correspondent à l’ID broker français D1 et les cinq
`contract.carrier_code` désignent Mondial Relay. L’objet réel d’option contient
seulement `id`, `carrier_code`, `client_id`, `name` : **ni `type`, ni `state`,
ni `country_code`**. Les noms et client_id ne sont pas consignés ici. Les codes
v2 ne sont jamais utilisés pour fabriquer ces codes v3.

Les cinq réponses portent `quotes: []`, `quote_source: null`, `quote_error: null`.
Le champ indicatif `parcel_billed_weights` retourne `0.620 kg`, `volumetric: false`,
avec le calcul `28 x 24 x 5 / 20000 = 0.168kg`. C’est une donnée de consultation,
pas une facture ou une validation d’un coût final. Aucun prix n’a été demandé,
aucun montant aperçu dans l’interface n’est transformé en barème.

## 6. Coordonnées, QR et expéditeur

Le tableau de champs requis de l’option ne remplace pas l’adresse de base d’une
future requête Shipments : identité, adresse, code postal, ville et pays doivent
provenir des données serveur de la commande, avec email et coordonnées utiles.
[Contrat Shipments v3](https://sendcloud.dev/api/v3/shipments/create-and-announce-a-shipment-synchronously).

L’API d’options demande ici l’email mais n’énumère pas `to_telephone`. Cela ne
supprime pas l’exigence transporteur : les conditions Mondial Relay imposent un
**mobile valide**, refusent les fixes et distinguent le service QR de l’impression
classique. Le QR permet de présenter le code au point de dépôt pour y faire
imprimer l’étiquette ; le PDF classique est imprimé avant dépôt. L’API reconfirme
ici cette distinction par `labelless: true/false`, sans produire de document.
Le format PDF demandé plus tard ne remplace pas le choix d’option QR/classique.
[Conditions Mondial Relay France](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France).

L’expéditeur D1 possède un ID entier positif et était actif en France. La
documentation actuelle accepte **`from_address.sender_address_id`** pour
référencer un expéditeur du compte : cet ID est donc exploitable dans cette
structure pour le futur ticket, sans ressaisie ni nouvelle table. Son acceptation
dans un appel Shipments n’est pas testée. L’expéditeur n’a pas été relu à distance
dans D3 et ses coordonnées complètes/son ID ne sont pas publiés.
[Référence officielle du champ](https://sendcloud.dev/api/v3/shipments/create-and-announce-a-shipment-synchronously).

## 7. Portée de `validating` et incompatibilité D2

Trois constats doivent rester distincts :

1. **Identité technique** : type broker, transporteur Mondial Relay et pays FR
   établis par la liste authentifiée D1 ; les options actuelles renvoient le même ID.
2. **Visibilité des offres** : les cinq options sont retournées pour le colis et
   la route actuels, même sans contrat personnel imposé.
3. **Acceptation d’une opération facturable** : inconnue et non testée ; le GET
   404 ne donne pas l’état actuel et l’API d’options ne le fournit pas.

La documentation de [création de contrat](https://sendcloud.dev/api/v3/contracts/create-a-contract-for-a-carrier)
décrit `validating` comme un traitement préalable à `active`, `inactive` ou
`validation_failed`. Elle ne garantit pas explicitement le droit d’acheter avec
un **broker** dans cet état. L’[aperçu Contracts](https://sendcloud.dev/api/v3/contracts)
est orienté contrats directs : une différence de visibilité du détail broker
est une explication possible du 404, **pas une cause démontrée** par ce diagnostic.
Ni le 404 ni la présence des options ne prouvent une suppression ou une activation.

Un prochain correctif pourrait qualifier le même ID à partir d’une **liste
authentifiée filtrée**, comme celle qui a effectivement répondu en D1, plutôt
que dépendre d’un détail inaccessible. Cette consultation supplémentaire n’est
pas autorisée dans D3 et n’est donc pas effectuée. Il faudrait conserver la
correspondance exacte ID/type/transporteur/pays, l’état réel et la protection
contre les substitutions D2, sans registre ni synchronisation périodique.

## 8. Minimum avant un futur achat

- Résoudre la source de preuve contractuelle après ce 404 et clarifier auprès
  de Sendcloud l’état broker applicable aux opérations facturables.
- Choisir explicitement `contract_mode: sendcloud`, sans ID personnel dans la
  configuration existante ; garder l’identité broker vérifiée côté serveur.
- Retenir le code v3 exact adapté au mode enregistré et au document voulu,
  puis réutiliser l’ID expéditeur réel D1. Aucun ID ou code n’est inventé.
- Fournir destinataire réel, adresse/email/mobile, et référence de relais/Locker
  relue lorsqu’elle est requise. Aucune disponibilité de point précis n’est attestée ici.
- Réutiliser le préparateur et la correction facultative en grammes, sans nouvelle
  pesée systématique ni validation individuelle de chaque combinaison.
- Confirmer l’admission du contenu et des enveloppes E/5/G/7 ; la réponse d’options
  ne certifie pas cette admission. Les conditions transporteur restent distinctes
  des mesures du colis. Home conserve son refus applicatif actuel.
- Implémenter ultérieurement une action d’achat admin explicite avec contrôle
  d’intégrité/paiement de la commande et reprise évitant les achats dupliqués,
  selon [21P-C](TICKET_21P_C.md). Aucune de ces opérations n’est ajoutée ici.

## 9. Intégrité, confidentialité et contrôles

Résultats privés uniquement dans `/tmp/svl-ticket21pd3/` : dossier **0700**,
fichiers JSON **0600**. Payload postal privé, réponse d’options brute et journal
des méthodes/chemins/statuts ne sont jamais placés dans Git. Le corps du 404 est
écarté par HttpJson. Les clés et l’Authorization ne sont ni affichées ni
enregistrées ; leur absence est contrôlée avant l’écriture des traces du runner.
Les sorties visibles sont des projections techniques sans coordonnées privées.

Contrôles réussis :

- exactement **un GET 404 et un POST 200** ; seuls les deux chemins autorisés ;
- `calculate_quotes: false`, aucun endpoint de création, annonce, achat ou étiquette ;
- empreintes des lignes Order, OrderItem, Product, CheckoutAttempt,
  StripeCheckoutAttempt et PromotionReservation identiques avant/après ;
- `CommercialCheckoutAccess.public!` refuse avant/après : checkout public fermé ;
- mode local toujours `direct`, aucun ID personnel, option ou profil complet configuré ;
- empreintes des fichiers suivis, fichiers ENV locaux et clé maître inchangées ;
- syntaxe du runner temporaire conforme ; aucun code permanent ajouté ;
- `git diff --check`, espaces/newline du rapport et permissions privées vérifiés.

Seul ce rapport est ajouté. Les **619 tests Rails et 31 tests système réussis
en D2** ne sont pas relancés, conformément au périmètre : aucun code applicatif
ou test modifié. Aucun besoin de nouvelle infrastructure, de fiche par composition
ou de workflow d’approbation n’est établi par la recette.

Arrêt après 21P-D3, sans achat, expédition réelle ou ouverture commerciale.
