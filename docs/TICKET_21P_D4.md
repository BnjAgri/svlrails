# Ticket 21P-D4 — Création et téléchargement sécurisés des étiquettes Sendcloud

Branche `boutique`, base `69f307a`, 22 octobre 2026.
**Workflow exercé exclusivement avec des réponses simulées. Aucun appel métier
Sendcloud réel, achat, annonce distante, déploiement ou ouverture commerciale.**

## 1. Audit et architecture finale

Lecture intégrale des rapports [21P-C](TICKET_21P_C.md),
[21P-D1](TICKET_21P_D1.md), [21P-D2](TICKET_21P_D2.md),
[21P-D3](TICKET_21P_D3.md), [21P-D3-bis](TICKET_21P_D3_BIS.md),
[21O-B4](TICKET_21O_B4.md). Inspection des commandes, snapshots commerciaux,
incidents/générations Stripe, OrderWorkflow, authentification admin, préparation,
sélecteur d’emballage, fournisseur Relay, configuration et transport HttpJson.

`Delivery::SendcloudLabel` orchestre le workflow avec une unique factory
`for_test`, des clients obligatoirement injectés et une garde `Rails.env.test?`
à la construction et à chaque opération. Aucun client d’annonce réel ni nouvelle
origine HTTP n’est ajouté. **HttpJson conserve son allowlist consultative : il
ne sait toujours pas créer d’expédition ni télécharger d’étiquette.** Le contrat
du client injecté prévoit `post`, `get` et `document`; seuls les doubles de
`test/support` les implémentent pour les annonces/documents.

Réutilisation de `Delivery::Request`, `PackagingSelector#for_order_items`,
`SendcloudParcelPreparation`, `SendcloudConfiguration` et `SendcloudRelay`.
`with_parcel` adapte les réglages existants au poids réellement retenu et au
code enregistré. Le contrôle facultatif `printable` ajoute aux vérifications
Relay les exigences du document classique, du dernier kilomètre et des dimensions,
sans changer le comportement de l’aperçu existant. Le snapshot utilisé est bien
`selection.search_address`, produit par le préparateur existant : les nouvelles
fixtures le construisent avec `Preparation.search/select`, sans second format.

## 2. Parcours administrateur

La fiche conserve l’emballage recommandé, ses dimensions, le poids proposé et
les coordonnées/service enregistrés. Le même formulaire transmet directement le
poids à l’action finale grâce à un bouton avec `formaction` : **aucun clic sur
« Actualiser la préparation » n’est nécessaire**. Une case explicite confirme
la création potentiellement facturable ; son absence est refusée côté serveur.
Aucune pesée obligatoire, sélection de contrat ou de transporteur supplémentaire.

Dans le fonctionnement normal, case et bouton de création sont désactivés.
Les routes existent mais répondent 403 après les contrôles de session/rôle.
Seul le renderer explicitement chargé depuis `test/support/sendcloud_label_ui.rb`
peut raccorder un service simulé sous Rails test. La garde de l’action exige aussi
`Rails.env.test?`, indépendamment de ce renderer. Aucun paramètre, cookie, rôle ou
réglage ENV ne fournit cette capacité en development/production.

Après succès simulé : poids déclaré conservé, indication d’étiquette déjà créée,
liens PDF A4 et A6. Après résultat incertain : message de rapprochement et action
« Rechercher l’expédition existante », sans possibilité de nouvel achat.
Le POST de reprise conserve la confirmation serveur du rapprochement.

Routes : `POST /admin/orders/:id/create_label` et
`GET /admin/orders/:id/label?paper_size=A4|A6`. Authentification/rôle admin et CSRF
réutilisés ; téléchargement et mutations portent `Cache-Control: no-store`,
`X-Robots-Tag: noindex, nofollow`, `Referrer-Policy: no-referrer`.

## 3. Contrôles avant annonce simulée

Le service relit le rôle admin en base puis la commande sous le verrou existant.
Il exige statut paid/sent/done, `paid_at`, aucun incident non résolu et aucune
génération Stripe en review. Pending, cancelled et paiement sans date sont refusés.
Les mêmes critères sont revérifiés dans la courte transaction d’enregistrement.
Une transaction SQL englobante est refusée avant tout client : l’intention doit
être effectivement commitée avant l’annonce.

Identité/adresse vérifiées par Request et le résolveur existants ; email valide,
mobile français 06/07 ou +336/+337, mode enregistré relay et point exact requis.
L’expéditeur injecté doit correspondre à une unique entrée française active et
complète de la liste, avec adresse identique à celle de consultation des options.
Une liste paginée ou ambiguë est refusée, sans sélectionner un autre expéditeur.

Le fournisseur relit le point, sa portée dans l’intégration, son ouverture,
sa disponibilité, la géographie, le code exact de l’option et sa plage de poids.
La liste authentifiée complète des contrats et sa pagination D3-bis sont réutilisées.
L’identité, l’état et le type de point doivent correspondre au service enregistré.
La capacité d’annonce préparée ici est limitée au mode Sendcloud avec **broker
FR identifié et active** ; ni contrat nul ni mode direct ne sont autorisés à
l’annonce. Leur support historique dans l’aperçu reste intact.

**Un broker validating est refusé, jamais converti en active.** La référence des
conditions acceptées est injectée côté serveur uniquement dans les tests et
conservée dans la preuve locale. Elle ne constitue aucune validation réelle du
compte, de l’admission du contenu ou des enveloppes.

L’option doit déclarer `labelless: false`, le dernier kilomètre correspondant et
des champs requis pris en charge. Les limites dimensionnelles doivent être
complètes, positives et compatibles, rotation admise. Les zéros constatés pour
Point Relais en D3 restent une limite inconnue, signalée explicitement : aucune
annonce n’est admise sur cette preuve incomplète. Le test positif utilise un
Locker classique synthétique avec dimensions complètes.

Le préparateur conserve ses précautions physiques : poids produit absent,
composition nécessitant une préparation manuelle ou emballage non mesuré bloquent
l’annonce avec un message explicite. Aucun registre de compositions, circuit
informatique d’approbation ou nouvelle validation par combinaison n’est ajouté.
Home et Corse conservent leurs fermetures.

## 4. Requête Sendcloud préparée

Documentation officielle publique consultée, sans credentials ni appel de compte :
[annonce synchrone](https://sendcloud.dev/api/v3/shipments/create-and-announce-a-shipment-synchronously),
[schéma Shipments v3](https://sendcloud.dev/.openapi/v3/shipments/openapi.yaml),
[recherche des expéditions](https://sendcloud.dev/api/v3/shipments/retrieve-shipments),
[liste des expéditeurs](https://sendcloud.dev/api/v3/sender-addresses/retrieve-a-list-of-sender-addresses).
Le YAML public est conservé dans `/tmp/svl-ticket21pd4/shipments.yaml`.

Le double reçoit `POST shipments/announce`, correspondant au chemin officiel
`POST /api/v3/shipments/announce`, avec uniquement :

| Champ | Donnée serveur |
| --- | --- |
| `external_reference_id` | `svl-` + UUID, enregistré avant émission et jamais renouvelé |
| `order_number` | ID de commande converti en chaîne |
| `from_address.sender_address_id` | ID d’expéditeur du compte vérifié, entier positif |
| `to_address` | Nom de la commande, adresse canonique revérifiée, code postal, ville, FR, email et mobile |
| `to_service_point.id` | Référence Sendcloud exacte enregistrée puis revérifiée, zéros préservés |
| `ship_with.type` | `shipping_option_code` |
| `ship_with.properties.shipping_option_code` | Code v3 exact de la commande, revérifié pour le colis courant |
| `parcels` | Un colis, poids retenu sous forme de chaîne en g, dimensions mesurées arrondies au cm supérieur |
| `label_details` | `mime_type: application/pdf`, `dpi: 72` |

Exemple synthétique testé : code
`mondial_relay:locker_delivery,dualapi`, Duo 620 g ou correction 650 g,
24 × 28 × 5 cm, point `000042`, expéditeur fictif 42.
Aucun ID réel ou code produit v2 n’est injecté. Aucun `contract_id` direct inventé,
assurance, règle d’expédition, validation d’adresse facturable ou prix demandé.
Le broker vérifié est conservé dans la preuve locale ; un ID contractuel enrichi
dans la réponse doit correspondre à cette preuve.

## 5. Idempotence, persistance et reprise

Une migration crée **une seule table `sendcloud_shipments`**, indispensable pour
ne pas perdre la trace d’un achat possible après timeout ou arrêt du processus.
Elle ajoute la relation Order, la référence externe, l’enveloppe de requête et de
preuve, le résultat distant et les dates. Index uniques : commande, référence
externe et ID d’expédition distante. FK et contrainte de cohérence des résultats.
Suppression d’une commande possédant cette trace refusée.

Deux seuls états, propres à cette trace et indépendants du statut financier :

- `uncertain` : enregistré et commité **avant** l’émission ; l’achat peut avoir eu
  lieu, y compris si la réponse est une erreur ou si le processus s’arrête avant
  d’émettre. Aucun nouvel essai de création autorisé ;
- `ready` : réponse rapprochée, sans erreurs d’annonce, un colis prêt et document
  label présent ; IDs distants persistés, permettant les téléchargements ultérieurs.

`request_payload` conserve `{body, verification}` : requête exacte, contrat
qualifié, référence des conditions et emballage. C’est une copie privée minimale
pour expliquer le poids/service utilisés et rapprocher une réponse incertaine,
sans recalcul sur un catalogue ultérieurement modifié. Aucun secret ni URL privée
n’y figure. Ces coordonnées restent des données personnelles serveur, à inclure
dans la future politique de conservation des commandes.

Le verrou PostgreSQL `StripeOrderLock` existant est réutilisé sans changement de
son code. L’appel du service étiquette est sous `Order.uncached`, car le résultat
d’un verrou consultatif est volatil : une réponse SQL false mise en cache pouvait
maintenir un refus après libération du verrou. Le test concurrent exerce deux
connexions réelles, observe l’intention commitée pendant l’émission, refuse le
second clic puis retrouve l’unique résultat après libération. Les commandes
synthétiques utilisent des IDs distincts entre bases des workers de tests.

Une intention ready est retournée immédiatement, sans consultation d’option ni
nouvelle annonce. Une intention uncertain déclenche seulement
`GET /api/v3/shipments?external_reference_id=...&page_size=2`, filtre documenté.
Résultat vide, multiple, pagination annoncée ou données incompatibles : maintien
de l’incertitude et vérification manuelle dans Sendcloud, **jamais de POST répété**.
Il n’existe ni bouton de remise à zéro, job de retry, seconde étiquette ni
transition d’échec permettant implicitement de racheter.

La réponse doit correspondre à la référence, commande, option/contrat, relais,
email et mesures. Les unités g/kg et décimales cm sont comparées numériquement ;
les enrichissements documentés du point sont admis sans substitution de son ID.
Une erreur d’annonce même accompagnée d’un ID ne devient pas ready. La reprise
préparée accepte uniquement un colis READY_TO_SEND avec label ; une situation
plus tardive ou différente reste à rapprocher manuellement sans achat.
Le contrat officiel indique également qu’une référence externe réutilisée produit
409 avec l’objet existant ; ce ticket ne s’appuie pas sur un second POST pour
obtenir cette protection et ne nécessite pas de transport 409 réel.

Migration appliquée et aller-retour vérifié **uniquement dans la base test**.
Aucune migration ou donnée métier development/production modifiée.

## 6. PDF et impression

Contrat officiel : [Retrieve a parcel document](https://sendcloud.dev/api/v3/parcel-documents/retrieve-a-parcel-document).
Le service reconstruit `GET /api/v3/parcels/{parcel_id}/documents/label` à partir
de l’ID persisté, avec `Accept: application/pdf`, `dpi=72` et `paper_size=A4|A6`.
Il ne suit jamais les liens renvoyés dans `documents` et n’expose aucune URL
Sendcloud dans le HTML. Le double renvoie statut, MIME et octets ; statut 200,
MIME PDF, signature `%PDF-` et limite 2 Mio sont contrôlés. La limite est un contrôle
du résultat injecté ; un futur transport devra aussi borner la lecture en flux.

Le PDF est servi par Rails en pièce jointe à l’admin autorisé. Réimpression = même
GET de document, aucun POST d’annonce. Le PDF A4 s’imprime sur A4 ; A6 peut être
ajusté dans le dialogue d’impression au support thermique 100 × 150 mm, en
contrôlant la lisibilité du code-barres. A6 n’est pas annoncé comme une dimension
exacte de 100 × 150 mm. Aucun Print Client, pilote ou moteur PDF supplémentaire.

## 7. Tests et corrections de validation

Les clients d’annonce/documents sont entièrement en mémoire ; les consultations
existantes utilisent le transport avec factory HTTP synthétique. Les tests de
service/HTTP interdisent la construction Net::HTTP réelle. Le parcours navigateur
interdit la construction de clients Delivery réels ; seuls Chrome/Puma locaux
communiquent. Aucun script diagnostique authentifié n’est exécuté.

Couverture : paiement/date, annulation et incident financier ; poids suggéré et
correction directe ; coordonnées/mobile/mode incomplets ; poids/emballage manuel ;
contrat validating, non éligible ou substitué ; relais expiré ; QR, dimensions
incompatibles/incomplètes et exigences inconnues ; expéditeur/configuration/
conditions incomplets ; confirmation explicite ; double clic séquentiel et
concurrent ; timeout et panne fournisseur ; erreur d’annonce partielle ; reprise
vide/ambiguë/paginée/discordante ; normalisation des mesures ; document existant,
PDF et téléchargements répétés ; accès visiteur/client/rôle révoqué ; CSRF ;
fermeture normale et sous environnements development/production substitués,
même avec la capacité test déjà construite et des paramètres/cookies forgés.

Les premiers tests ont corrigé les fixtures sous transaction SQL et leur code
d’option synthétique discordant, puis leur nettoyage d’associations restrictives.
La revue a remplacé le snapshot initialement fabriqué par celui du vrai
préparateur. Le test concurrent a identifié le cache SQL du verrou ; la correction
est locale au service étiquette. L’assertion de routes existante a été adaptée
aux deux routes fermées supplémentaires. Aucun contrôle métier n’a été supprimé.

| Vérification finale | Résultat |
| --- | --- |
| `bin/rails test` | **656 tests, 13 990 assertions**, zéro échec/erreur/skip |
| `bin/rubocop --cache false` | **227 fichiers**, aucune infraction |
| `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` | **32 tests, 955 assertions**, zéro échec/erreur/skip |
| `git diff --check`, espaces/newline des nouveaux fichiers et liens locaux du rapport | Conformes |

Les quinze captures historiques régénérées par la suite système ont été
restaurées et comparées à leurs octets initiaux. Aucun fichier de captures n’est
conservé modifié. Journal système : `/tmp/svl-ticket21pd4/system.log`.
L’accès aux sockets PostgreSQL/Chrome a nécessité les exécutions autorisées hors
sandbox ; seules les pages et le schéma de documentation publics ont été lus
sur Internet. Aucun appel authentifié de compte Sendcloud, Stripe ou IGN réel.

## 8. Protections et simplifications maintenues

`CommercialCheckoutAccess.public!` inchangé et fermé. Aucune ENV activée ou
modifiée, aucun statut broker modifié, aucun accès public au document. Aucune
modification des montants, taxes, promotions, paiements Stripe, notifications,
produits, mesures physiques, emballages ou conditions Home/Corse. Le poids de
préparation garde `shipping_authorized: false` ; la capacité simulée ne découle
jamais de ce poids ni de la seule visibilité d’une option.

Un service, un modèle et une table ; pas de transport d’achat réel, moteur général
de transport, synchronisation, cache de contrat, job, nouveau statut Order ou
registre de compositions. Réemploi du formulaire et du verrou existants. Le choix
prudent après toute incertitude remplace une mécanique complexe de retries.
Les snapshots commerciaux et le transport consultatif restent inchangés.

## 9. Conditions restantes avant essai réel

1. Autorisation distincte d’un essai potentiellement facturable et réalisation
   d’un transport réel borné et sans retry/redirection, avec authentification fixe,
   traitement HTTP 201/409/erreurs et PDF en flux. La capacité test ne sera pas
   réutilisable telle quelle en development/production.
2. Confirmer avec Sendcloud l’usage des brokers validating, les droits du compte
   et les conditions d’achat ; garder l’état réel. Ce code exige active et ne
   pourra accepter validating sans une décision explicite ultérieure.
3. Configurer explicitement le mode Sendcloud, l’expéditeur réel et la référence
   des conditions acceptées, puis recetter leur lecture et le code classique
   exact. Aucun ID ou réglage réel n’a été déduit ou modifié ici.
4. Confirmer l’admission des contenus/enveloppes et les limites dimensionnelles,
   notamment les maxima partiels Point Relais. Corriger manuellement les commandes
   historiques incomplètes ; vérifier mobile et disponibilité du relais choisi.
5. Recetter séparément la réponse réelle, ses normalisations et la réconciliation,
   l’impression A4/thermique et la conservation de la trace, sans créer de nouvel
   achat lors d’une reprise. L’unicité fournisseur n’a pas été éprouvée à distance.
6. Préparer la migration opérationnelle et la procédure manuelle de rapprochement
   des résultats incertains, sans effacer l’intention ni inventer une preuve
   d’absence d’achat. Aucun déploiement n’est inclus.

**Arrêt après 21P-D4. Aucun achat réel, appel d’annonce distant, ouverture
commerciale ou déploiement.**
