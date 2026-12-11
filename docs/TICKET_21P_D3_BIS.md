# Ticket 21P-D3-bis — Vérification broker via la liste Sendcloud

Branche `boutique`, base `4340f1b`, 21 octobre 2026.
**Correction testée uniquement avec des doubles HTTP. Aucun appel authentifié
distant, achat, expédition, déploiement ou ouverture commerciale.**

## 1. Audit et cause

Rapports lus : [21P-D1](TICKET_21P_D1.md), [21P-D2](TICKET_21P_D2.md),
[21P-D3](TICKET_21P_D3.md). Inspection de SendcloudRelay, HttpJson,
SendcloudConfiguration, Preparation et des tests de livraison/checkout associés.

D3 a constaté un **404 sur le détail individuel** du broker connu, alors que
la liste authentifiée D1 avait effectivement retourné 21 contrats. La source
de preuve ajoutée en D2 empêchait donc la sélection malgré des options v3 visibles.

La réponse privée D1 a été réexaminée localement, sans réexécution réseau : objet
avec `data` tableau ; entrées à `id` entier, `carrier.code`, `country_code`,
`type`, `state`. L’entrée Mondial Relay France était `broker`, `validating`,
`is_default_per_carrier: false`. Les noms, client_id, identifiants et réponses
privées ne sont copiés ni dans les tests ni dans ce rapport.

Le [contrat officiel de liste](https://sendcloud.dev/api/v3/contracts/retrieve-a-list-of-contracts)
documente `GET /api/v3/contracts`, `data` tableau, `page_size` et `cursor`.
La [pagination v3](https://sendcloud.dev/api/v3/pagination) place `next`/`prev`
dans l’en-tête HTTP `Link`, pas dans le JSON ; les curseurs sont opaques et
doivent être retransmis sans décodage de leur contenu. Seule cette documentation
publique a été consultée à distance pendant le ticket.

Les exemples de liste montrent encore `country`, tandis que le schéma et la
réponse réellement observée D1 utilisent `country_code`. Le contrôle conserve
**`country_code: FR`**, sans repli implicite sur un autre champ ni déduction du pays.
Un objet contractuel d’option v3, dépourvu de type/état/pays, ne constitue toujours
pas une preuve broker suffisante.

## 2. Correction exacte

En mode explicite `sendcloud`, une option non nulle admissible déclenche désormais
la lecture authentifiée de la **liste des contrats**, avec `page_size: 100`.
L’identifiant entier de l’option doit correspondre exactement à une unique entrée.
Cette entrée doit déclarer :

- `type: broker` ;
- `carrier.code: mondial_relay` ;
- `country_code: FR` ;
- `state: active` ou `validating`, sans conversion.

Une liste complète sans cet ID ne permet aucun choix. Les entrées malformées,
IDs absents/non entiers/non positifs, IDs dupliqués ou discordances de
type/transporteur/pays/état sont refusés. Les contrats personnels non autorisés,
subbrokers non qualifiés et états inconnus/inactifs/en échec restent refusés.
Les métadonnées alléguées dans une option ne remplacent pas la liste authentifiée.

Le mode direct conserve son ID serveur épinglé et n’appelle pas la liste.
Le cas historique **`contract: null` explicite** reste accepté sans lecture de
contrats lorsque `direct_contract_only: false` et les autres contrôles passent.
Aucun repli d’un ID absent/incompatible vers un autre contrat ou vers le cas nul.

Le code exact de service, le transporteur de l’option, l’unicité de l’offre,
la plage de poids, le relais requis, sa portée/disponibilité/ouverture,
la géographie et le profil serveur restent contrôlés comme auparavant.

L’ancienne branche HTTP `GET contracts/{id}` est **supprimée** de l’allowlist.
Pour le service `shipping`, seuls `GET contracts` et le POST consultatif
`shipping-options` demeurent autorisés. Aucun POST Contracts ni chemin
Shipments/Labels/achat n’est ajouté.

## 3. Pagination et durée de vie des lectures

La lecture est bornée à **trois pages de 100 entrées**, soit 300 contrats au plus.
Ces limites concernent des contrats, pas un nombre de commandes ou une capacité
d’emballage. D1 ne comptait que 21 entrées sur une page.

Le transport existant expose facultativement le seul en-tête `Link` à l’appelant,
sans changer sa réponse JSON. SendcloudRelay suit uniquement les relations
`next` documentées et s’arrête en l’absence de `next` ; `prev` n’est pas suivi.
Il parcourt la liste complète annoncée, même si l’ID recherché apparaît déjà,
pour détecter une ambiguïté sur une page suivante.

Les liens admis restent sur l’origine HTTPS fixe, chemin `/api/v3/contracts`
avec ou sans slash final, sans identifiants d’URL ni fragment. Seuls `cursor`
et éventuellement `page_size: 100` sont admis dans leur query. Le curseur est
transmis tel quel via l’encodage d’URL normal, jamais interprété ou fabriqué.
La requête est reconstruite sur le chemin fixe ; aucune URL arbitraire n’est suivie.

Refus explicite en cas de lien malformé/ambigu, paramètres dupliqués, boucle,
page intermédiaire vide, page trop grande, ID répété entre pages, erreur HTTP,
réseau ou JSON, ou `next` restant après la troisième page. L’en-tête est limité
à 4 096 octets et chaque curseur à 1 024 octets. Un format de pagination non
pris en charge est refusé ; aucune liste partielle ne devient une preuve.
L’absence d’un Link `next` signifie la fin selon le contrat API ; une omission
non signalée par le fournisseur ne peut pas être détectée localement.

Une seule lecture de chaque page est partagée entre les options et points
d’une même recherche. Un échec de liste n’est pas retenté pour chaque relais.
La confirmation effectue une nouvelle lecture ; aucune donnée ou erreur n’est
conservée entre deux recherches/confirmations. Tout reste dans une variable
locale de l’appel, sans cache persistant, registre, job ou synchronisation.

## 4. Non-substitution et état déclaré

La projection serveur existante `sendcloud_contract` conserve seulement `id`,
`type`, `state`, `country_code`, `carrier_code`. Preparation inclut déjà cette
preuve dans le choix signé et la copie dans le snapshot immuable. **Son code
et le format des tokens n’ont pas besoin de changer.**

Un changement d’ID ou d’état entre recherche et confirmation invalide donc le
choix signé ; un changement de type/pays/transporteur rend le contrat incompatible.
Un passage entre contrat nul et broker impose aussi une nouvelle sélection.
Le profil et le code de service gardent leurs protections existantes.

**`validating` reste `validating`.** La reconnaissance de l’identité broker est
une qualification d’aperçu, pas la preuve qu’une opération facturable est permise.
Le drapeau historique interne `contract_validated` n’est pas une activation du
contrat Sendcloud. `commercial_checkout_enabled` reste false et la garde publique
continue de refuser l’accès. Aucun achat n’est possible par le code ajouté,
y compris pour un broker `active`.

## 5. Fichiers et bilan de complexité

| Fichier modifié | Changement |
| --- | --- |
| `app/services/delivery/sendcloud_relay.rb` | Source de preuve par liste complète, pagination bornée, partage local entre points |
| `app/services/delivery/http_json.rb` | Allowlist de liste à la place du détail ; accès facultatif au seul en-tête Link |
| `app/services/delivery/sendcloud_configuration.rb` | Commentaire précisant la source de preuve ; aucun réglage changé |
| `test/support/sendcloud_http_fakes.rb` | Liste synthétique au lieu du détail individuel |
| `test/services/sendcloud_broker_contract_test.rb` | Adaptation et cas de liste/pagination/non-substitution |
| `test/services/delivery_http_json_test.rb` | Allowlist, garde SQL, Link et contrat de retour JSON |

Avant : un GET de détail par ID rencontré pour un point, incompatible avec le
broker réel, avec possibilité de répéter la lecture pour plusieurs points.
Après : une liste complète bornée par recherche, relue à la confirmation.
Le choix signé et la configuration métier sont réutilisés.

La pagination est le seul ajout substantiel : elle est indispensable au contrat
documenté de liste pour ne pas accepter une preuve tronquée ou une ambiguïté
cachée. Elle tient dans le fournisseur existant, sans framework de pagination
ni couche HTTP supplémentaire. Aucun modèle, table, migration, dépendance,
configuration exhaustive ou workflow d’approbation n’est créé.

## 6. Tests et vérifications

Tests exclusivement avec doubles HTTP et identifiants synthétiques. Couverture :
brokers FR Mondial Relay `validating`/`active`, autres transporteurs/pays,
contrats directs/subbrokers refusés, ID absent/discordant/dupliqué, listes
malformées/incomplètes, état modifié à la confirmation, passage nul/broker,
pagination normale/ambiguë/bouclante/tronquée, erreurs sur une page suivante,
absence de fuite de secrets, lecture unique pour plusieurs points et relecture
à la confirmation, maintien du cas nul et du mode direct, garde commerciale,
absence de création d’expédition et de mutation métier.

- Ciblés : `bin/rails test test/services/sendcloud_broker_contract_test.rb test/services/sendcloud_delivery_test.rb test/services/delivery_http_json_test.rb test/services/commercial_checkout_sendcloud_test.rb test/services/delivery_preparation_test.rb` : **69 tests réussis**, aucun échec/erreur/skip.
- RuboCop ciblé sur les six fichiers Ruby modifiés : **aucune infraction**.
- `bin/rails test --seed 15944` : **631 tests, 13 775 assertions**,
  aucun échec/erreur/skip.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **31 tests, 944 assertions**, aucun échec/erreur/skip.
- `git diff --check` et contrôle des espaces/newline du rapport : conformes.
  Les quinze captures historiques régénérées sont restaurées et comparées à
  leurs octets initiaux. ENV locales et clé maître inchangées ; garde publique,
  Preparation et politique de livraison identiques à la base Git.

Le premier passage des tests a révélé un compteur de requêtes de test qui
comparait le chemin avec la query ajoutée à la liste ; corrigé en comparant
`uri.path`. Deux guillemets de test ont aussi été corrigés pour RuboCop.
Aucun contrôle métier n’a été assoupli pour faire passer les tests.

La première suite complète a rencontré une erreur de fraîcheur de preuve dans
un setup de `CommercialCheckoutWebhookTest`, qui utilise le fournisseur simulé
préexistant et non SendcloudRelay. Le fichier isolé passe (**3 tests,
34 assertions**) ; la suite complète relancée avec la même graine `15944` passe
aussi. Incident non reproduit, cause non déterminée ; aucun changement des
mécanismes de paiement ou de leurs tests. Les journaux restent dans
`/tmp/svl-ticket21pd3-bis/`. L’accès aux sockets PostgreSQL/Chrome et au cache
RuboCop a nécessité les exécutions locales autorisées hors sandbox.

## 7. Avant tout achat réel

Une recette authentifiée de cette source de liste et du rapprochement avec
l’option reste à autoriser séparément ; aucun appel réel n’a lieu ici.
Clarifier l’effet du statut broker `validating` auprès de Sendcloud, sans
présumer une activation. Les codes v3 observés en D3 n’imposent aucun tarif ni
ne garantissent une disponibilité future.

Réutiliser l’expéditeur réel du compte, les coordonnées serveur du destinataire,
son mobile et le relais/Locker effectivement sélectionné et revérifié ; confirmer
l’admission du contenu et des enveloppes. La future action d’achat reste à
réaliser avec contrôle du paiement et protection contre les achats dupliqués,
selon [21P-C](TICKET_21P_C.md). Aucune nouvelle pesée systématique n’est exigée.

Aucune ENV réelle modifiée. Aucun changement de poids, emballages, prix client,
commandes, Stripe, Home, Corse ou garde publique. Le rapport D3 préexistant est
conservé intact. Arrêt après 21P-D3-bis, sans achat, expédition ni déploiement.
