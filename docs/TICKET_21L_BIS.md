# Ticket 21L-bis — Connexion Sendcloud / Mondial Relay

Branche `boutique`, 16 octobre 2026. Lecture de [21L](TICKET_21L.md),
[21K](TICKET_21K.md), [21N](TICKET_21N.md), inspection des interfaces Delivery,
de l'aperçu administrateur, de la configuration et des tests.

**Adaptateur HTTP réel implémenté, sans checkout commercial ni achat d'étiquette.
État lors de la livraison initiale : connexion au compte non vérifiée,
identifiants absents dans l'environnement contrôlé. Aucun appel métier externe
n'avait été effectué. Le correctif `contract: null` figure en section 11 ; le
diagnostic réel avec colis provisoire et clés présentes figure en section 12.**

Le propriétaire a confirmé pendant ce ticket : poids/dimensions du colis non
encore mesurés/validés, donc **conserver la sélection bloquée jusqu'à configuration
du colis**. Aucun profil de colis réel, poids, dimensions ou service n'a été inventé.

## 1. API actuelle et endpoints utilisés

Les anciens guides et résultats de recherche pointent encore vers la v2, entrée
en maintenance et fermée aux nouvelles intégrations. Le client livré utilise
exclusivement la **v3**, vérifiée dans les schémas OpenAPI officiels téléchargés
pour Service Points et Shipping Options. Aucune URL v2 conservée dans le code.
[Index/version des API](https://sendcloud.dev/llms.txt).

| Opération | Méthode et URL fixe | Réponse contrôlée |
| --- | --- | --- |
| Recherche et transporteurs de l'intégration | `GET https://panel.sendcloud.sc/api/v3/service-points` | data.results et data.geocoding |
| Détail d'un relais | `GET https://panel.sendcloud.sc/api/v3/service-points/{id}` | data : point, adresse et transporteur |
| Disponibilité | `POST https://panel.sendcloud.sc/api/v3/service-points/{id}/check-availability` | data.is_available booléen |
| Éligibilité de l'option | `POST https://panel.sendcloud.sc/api/v3/shipping-options` | data : options de transport |
| Résolution d'adresse indépendante | `GET https://data.geopf.fr/geocodage/search` | FeatureCollection, adresse et contexte administratif |

Les deux POST Sendcloud sont des **consultations**, sans création de colis. Pour
shipping-options, `calculate_quotes: false` est toujours transmis ; aucune
assurance, achat, annonce, étiquette ou tarification de colis n'est demandé.
Le transport HTTP n'autorise aucun endpoint shipments, parcels, orders ou labels.
[Disponibilité v3](https://sendcloud.dev/api/v3/service-points/check-availability-of-a-service-point),
[options v3](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options).

Recherche : FR, `use_integration_carriers=true`, adresse canonique, rayon 10 km,
limite de cinq points. Les points d'autres transporteurs sont refusés. La
précision Sendcloud doit être matched et street/house_number. La confirmation
relit le détail et la portée actuelle de l'intégration, filtrée par identifiant
transporteur, puis revérifie disponibilité et option. Désactiver Mondial Relay
après recherche empêche la sélection.
[Recherche officielle v3](https://sendcloud.dev/api/v3/service-points/retrieve-a-list-of-service-points).

Les références restent des chaînes opaques, sans perte de zéros initiaux. Un ID
JSON entier positif est converti une fois en chaîne ; les Float sont refusés.
L'identifiant transporteur est aussi conservé lors des requêtes de portée. Le
schéma Shipping Options accepte une chaîne dans to_service_point.id, donc aucune
reconversion numérique des références locales n'est nécessaire.
[Schéma officiel Shipping Options](https://sendcloud.dev/.openapi/v3/shipping-options/openapi.yaml).

## 2. Adresse, relais et preuves conservatrices

Le contrat 21L exigeait un département résolu et une adresse non ambiguë. Sendcloud
v3 ne fournit pas ce département dans l'adresse d'un relais. Son API de validation
d'adresse est distincte et comporte des conditions d'accès/coût selon contrat ;
elle n'est pas appelée ici. Un résolveur IGN indépendant remplit cette dépendance.
[Validation d'adresse Sendcloud](https://sendcloud.dev/docs/addresses/address-validation).

IGN reçoit uniquement rue/numéro, code postal et commune, sans nom du destinataire,
téléphone ni identifiants Sendcloud. L'adresse doit être une correspondance précise
de numéro/rue, code postal et commune, avec un unique candidat de confiance. Un
score seul ne suffit jamais. Le département vient du contexte administratif résolu,
croisé avec le code commune, jamais d'une déduction depuis le code postal. Une
correspondance faible, ambiguë, partielle ou différente est refusée.
[Service Géoplateforme IGN](https://cartes.gouv.fr/aide/fr/guides-utilisateur/utiliser-les-services-de-la-geoplateforme/geocodage/),
[description BAN des champs](https://www.data.gouv.fr/dataservices/api-adresse-base-adresse-nationale-ban).

L'adresse du relais est obtenue depuis Sendcloud puis résolue séparément. Sont
requis : pays FR, transporteur mondial_relay, fraîcheur is_expired=false, prochaine
ouverture exploitable, type relais/Locker, disponibilité et option compatibles.
is_expired n'est pas utilisé comme seule preuve d'ouverture. Le contrôle de
disponibilité Sendcloud peut, selon le transporteur, être une estimation ; il ne
garantit pas qu'un colis futur sera accepté. Une revérification avant la future
commande restera obligatoire.
[Détail du point](https://sendcloud.dev/api/v3/service-points/retrieve-a-service-point).

Le profil serveur exige poids emballé, trois dimensions, adresse expéditeur,
code d'option, mode contractuel et référence de validation des conditions. Un ID
est exigé uniquement en mode contrat direct ; le mode Sendcloud explicite est
décrit en section 11. L'option renvoyée doit correspondre au code et au mode
contractuel Mondial Relay configurés, exiger un
relais et accepter le poids mesuré. La borne minimale est inclusive et la maximale
exclusive. Aucun tarif renvoyé n'entre dans le calcul client.
[Intervalles de poids Sendcloud](https://support.sendcloud.com/hc/en-gb/articles/5163547066004-How-to-upload-your-own-prices-from-your-direct-carrier-contract).

La référence de preuve inclut l'empreinte du profil complet : modifier poids,
dimensions, expéditeur, mode contractuel, contrat ou option invalide une ancienne sélection signée.
Le token reste lié à la session, l'adresse, la saisie et la politique 21L, avec
expiration de dix minutes. Les snapshots préparatoires sont immuables en mémoire,
sans écriture sur Order, CheckoutAttempt ou une réservation.

## 3. Abonnement et accès Sendcloud

Le propriétaire indique une intégration API créée et Mondial Relay seul activé
pour les points relais. Ce paramétrage n'a pas été contrôlé dans le compte : aucun
identifiant exploitable n'est installé ici.

L'aide officielle présente l'intégration API pour les offres Free/Lite/Growth/
Premium/Pro ; cela ne prouve pas que toutes les API, contrats ou validations sont
ouverts sur ce compte. Toute réponse 401/403 reste un refus explicite. L'utilisation
d'un contrat transporteur propre est notamment liée à des conditions d'abonnement
payant et à son activation ; la demande de contrat direct Mondial Relay en attente
n'est pas traitée comme un contrat acquis.
[Guide API et activation relais](https://support.sendcloud.com/hc/en-us/articles/360024967012-Sendcloud-API-documentation-and-Quick-Start-Guide),
[conditions de contrat propre](https://support.sendcloud.com/hc/en-us/articles/360037683211-Mondial-Relay-contract-activation).

Pas de widget de démonstration, contournement d'offre, fallback v2 ou faux relais
si l'accès est refusé. Aucun contrôle d'accès n'est assoupli pour l'offre gratuite.

## 4. Installation locale des identifiants

`dotenv-rails` est déjà installé pour development/test. Aucun fichier .env réel ou
secret n'est créé dans ce ticket. Pour utiliser un fichier local : créer `.env`
à la racine, limiter ses permissions à 600 et l'éditer uniquement sur la machine.
Les fichiers `.env*` sont déjà ignorés par Git. Variables à renseigner localement :

```dotenv
SENDCLOUD_PUBLIC_KEY=
SENDCLOUD_SECRET_KEY=
```

Ne pas fournir les valeurs dans un prompt, un ticket ou un rapport. Redémarrer
Rails après modification du .env. En production, fournir les variables via le
déploiement ou utiliser Rails credentials ; dotenv n'y est pas chargé par cette
déclaration Gemfile.

Alternative : `bin/rails credentials:edit`, section sendcloud avec public_key et
secret_key. ENV prévaut sur credentials pour chaque champ. Aucun secret n'est
exposé au navigateur ; inspect masque les credentials. L'authentification Basic
utilise la clé publique comme identifiant et la clé privée comme mot de passe,
uniquement sur panel.sendcloud.sc.
[Authentification officielle](https://sendcloud.dev/docs/authentication/).

Après mesure du colis et validation des conditions, les paramètres **non secrets**
suivants pourront être fournis par ENV ou les mêmes clés minuscules dans credentials :

| Variable | Valeur à obtenir, sans défaut inventé |
| --- | --- |
| SENDCLOUD_SHIPPING_OPTION_CODE | Code v3 exact de l'option Mondial Relay retenue |
| SENDCLOUD_CONTRACT_MODE | `direct` par défaut ; `sendcloud` uniquement après validation explicite des conditions Sendcloud |
| SENDCLOUD_CONTRACT_ID | ID réel en mode `direct` ; absent en mode `sendcloud`, aucun ID inventé |
| SENDCLOUD_WEIGHT_GRAMS | Poids total emballé réellement mesuré |
| SENDCLOUD_LENGTH_CM / WIDTH_CM / HEIGHT_CM | Trois dimensions extérieures en centimètres entiers |
| SENDCLOUD_SENDER_STREET / SENDER_POSTCODE / SENDER_CITY | Expéditeur réel en France |
| SENDCLOUD_PARCEL_VALIDATION_REFERENCE | Référence de validation du profil et des conditions applicables |

**Ces champs restent non configurés conformément à la réponse du propriétaire.**
La référence ne valide pas à elle seule un colis : elle atteste le contrôle humain
des dimensions, marchandises et conditions, complété par l'éligibilité API.
21O devra calculer/vérifier un profil adapté au panier courant, au lieu de réutiliser
aveuglément ce profil unique d'aperçu.

## 5. Transport, erreurs et quotas

Origines HTTPS fixes, vérification TLS, proxy implicite désactivé, aucune redirection
suivie et aucun retry automatique. Timeouts connexion/lecture/écriture : 3/5/3 s,
plafond global par requête de 10 s. Réponse limitée à 2 Mio pendant le streaming,
type JSON requis, profondeur JSON maximale de 40 et schémas contrôlés ensuite.

401, 403, 404, 429 et 5xx sont traduits en erreurs françaises sans inclure le corps
amont, les headers ou les exceptions contenant des valeurs sensibles. Les causes
de parsing/réseau sont supprimées des erreurs exposées. Aucun logging HTTP de debug,
secret ou URL contenant une clé. Aucun appel réseau sous transaction SQL ; un
contrôle l'interdit avant le transport.

429 demande de réessayer plus tard, sans boucle de relance ni cache persistant.
Les recherches sont limitées à cinq points pour borner les consultations. Les
plafonds Sendcloud dépendent des méthodes et limites de l'offre ; les deux POST
de consultation comptent dans le quota de méthodes POST, même sans mutation métier.
[Rate limiting](https://sendcloud.dev/docs/rate_limiting/).

## 6. Fonctionnalités livrées et état réel

| Fonctionnalité | État |
| --- | --- |
| Client v3 authentifié, recherche, détail, disponibilité, options | Implémentés et testés avec doubles HTTP ; accès réel au compte non vérifié |
| Résolution IGN et refus des ambiguïtés | Implémentés et testés avec réponses fictives ; aucune adresse réelle envoyée pendant ce ticket |
| Raccordement à l'aperçu admin 21L | Factory branchée sur Sendcloud lorsque les identifiants sont configurés |
| Sélection effective d'un relais réel | **Bloquée** : identifiants et profil de colis manquants ; décision du propriétaire respectée |
| Domicile Mondial Relay Home | **Non vérifié**, refus explicite |
| Corse | **Désactivée**, y compris pour un relais corse proposé depuis le continent |
| Checkout, Stripe, étiquettes, expéditions, remboursements | Aucun raccordement ni opération |

La politique reste relais 390 centimes sous 6000 après remise, gratuit dès 6000,
domicile 890. Le brouillon métropolitain 21L et les calculs 21K ne changent pas.
Les coûts déclarés par le propriétaire (376/527 centimes HT relais et 790/913 HT
domicile pour les tranches annoncées) restent à vérifier sur le compte/factures.
Ils ne sont stockés dans aucun barème client et ne déclenchent aucun supplément.
Une comparaison de marge HT/TTC nécessite les validations fiscales déjà ouvertes.

## 7. Limite spécifique au domicile

Sendcloud documente une couverture postale France/Monaco pour Mondial Relay Home
**avec ses propres tarifs**, et avertit que cette couverture peut différer avec
un contrat direct. Cette annonce n'est pas utilisée comme preuve du service
effectivement accessible à ce compte ou d'une adresse précise.
[Conditions France](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France),
[contrat direct](https://support.sendcloud.com/hc/fr/articles/360037683211-Connecter-et-utiliser-son-contrat-Mondial-Relay-avec-Sendcloud).

L'API shipping-options accepte une adresse de destination pour filtrer les options
et calculer une route ; elle ne fournit pas un booléen indépendant attestant une
couverture contractuelle complète de cette adresse. Il faut identifier l'option
Home, son contrat, ses restrictions et un protocole de vérification adapté au
compte réel. C'est une limite de la preuve disponible ici, pas une affirmation
qu'aucune option domicile n'existe dans Sendcloud. Le provider Home reste donc
UnverifiedHome, sans disponibilité inventée.

## 8. Diagnostic optionnel et vérifications réelles

Commande déclenchée manuellement, jamais par la suite Rails :

```sh
SENDCLOUD_READ_ONLY_CHECK=1 bin/rails runner script/check_sendcloud.rb
```

Sans ce marqueur, le script refuse de démarrer. Sans clés, il s'arrête avant le
réseau. Avec clés : recherche limitée autour de « Paris, France » et lecture des
options Mondial Relay sans devis chiffré. Sortie limitée aux transporteurs retournés,
nombre de résultats, codes d'options, statut/ID éventuel du contrat et présence d'un profil. Si Sendcloud
exige davantage de contexte et renvoie data=null, le diagnostic le signale ; cela
ne vaut jamais validation d'un colis. Aucun nom/adresse client, secret ou payload
HTTP brut n'est imprimé.

**Exécution locale pendant ce ticket :** sortie « Sendcloud : identifiants absents.
Aucun appel externe effectué. », statut 1. Aucun compte ou relais réel vérifié ;
aucun achat, frais, expédition ou étiquette. Les seules lectures réseau effectuées
ont porté sur la documentation officielle publique et les schémas, sans clés.

## 9. Tests et fichiers

25 nouveaux tests HTTP et de résolution couvrent authentification, absence de
secrets dans les sorties/causes, recherche et confirmation 21L, zéros initiaux,
falsification d'ID/token, changement de profil, relais inexistant/fermé/expiré,
transporteur désactivé, contrat/option/poids incompatibles, adresse ambiguë, Corse,
JSON incorrect, taille/profondeur, timeout/TLS, 401/403/404/429/5xx, redirections,
refus d'endpoints d'écriture, transaction SQL et conservation des tables métier.
Les identifiants de test sont aléatoires, synthétiques et uniquement en mémoire.

En environnement test, la factory normale reste non configurée même si un .env
local contient des clés. Les tests HTTP injectent explicitement une configuration
et des transports doubles. Le script de diagnostic réel n'appartient pas à test/.

- `bin/rails test` : **449 tests, 11115 assertions**, aucun échec, erreur ou skip.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **21 tests, 661 assertions**, aucun échec, erreur ou skip.
- RuboCop : **10 fichiers Ruby concernés**, aucune infraction.
- `git diff --check` réussi ; espaces de fin de ligne et newline final vérifiés
  aussi sur les nouveaux fichiers non suivis par Git. Les treize captures
  historiques régénérées par les tests système ont été restaurées à leurs octets
  initiaux, sans modification visuelle conservée.

Nouveaux fichiers : HttpJson, SendcloudConfiguration, IgnAddressResolver,
SendcloudRelay, script/check_sendcloud.rb, trois fichiers de tests et leur support.
Seul fichier métier préexistant modifié : Delivery::Preparation, pour sa factory.
Le présent rapport complète ces ajouts. Aucune migration ni dépendance nouvelle.

## 10. Avant 21O et remplacement éventuel de Sendcloud

Installer les clés par canal local sécurisé, lancer le diagnostic sur le compte,
confirmer les droits du plan et les options/contrats réels, mesurer et valider les
colis, puis recetter des adresses/relais réels en lecture seule. Vérifier téléphone
mobile et autres champs exigés par le service avant ouverture. Les conditions de
Corse, le domicile, les coûts transporteur et la fiscalité restent à valider.

Conserver une garde commerciale distincte, revalider sélection/profil avant la
transaction de commande, persister le contrat 21K et coordonner 21M/21N selon 21O.
Le diagnostic d'accès et le token d'aperçu ne sont jamais des droits à payer.

Un futur adaptateur Mondial Relay direct pourra remplacer SendcloudRelay via les
interfaces resolve/search/verify de Preparation. L'adresse, les frais Rails,
snapshots et paiements restent séparés du fournisseur. La disponibilité et les
identifiants doivent être revérifiés à ce changement ; aucun ID Sendcloud ne sera
réinterprété implicitement comme un ID Mondial Relay. Aucun contrat direct activé
ou protocole SOAP ajouté dans ce ticket.

Arrêt après 21L-bis. Aucun changement de Stripe, checkout réel, commandes anciennes,
produits, activation commerciale ou publication des politiques.

## 11. Correctif — options dont le contrat est nul ou absent

Le propriétaire a signalé une erreur réelle dans le diagnostic :
`option.fetch("contract").fetch("id")` recevait un contrat nul. Cette lecture
supposait à tort que chaque option possédait un contrat personnel.

Documentation officielle revérifiée le 16 octobre 2026 :

- Le schéma `shipping-option.contract` référence un objet `contract` sans
  déclarer explicitement le type null. Aucune liste `required` n'impose ce champ
  ni ses propriétés. L'objet documente un `id` entier, sans variante scalaire.
  Le filtre de requête `contract_id` est optionnel et accepte null.
  [OpenAPI v3 Shipping Options](https://sendcloud.dev/.openapi/v3/shipping-options/openapi.yaml).
- Le guide officiel multicollo montre pourtant une réponse d'options avec
  `contract: null` et indique que `contract_id` peut être ajouté pour un contrat
  personnel. Le schéma ne décrit donc pas toutes les réponses illustrées.
  [Exemple officiel](https://sendcloud.dev/docs/shipping/multicollo).
- L'endpoint actuel accepte un transporteur activé **ou** un contrat personnel.
  Les tarifs Sendcloud existent sans contrat personnel. Le booléen
  `functionalities.direct_contract_only` signale une méthode réservée au contrat
  direct. `quote_source` peut être null lorsque les devis ne sont pas demandés :
  il ne permet pas de prouver ici le mode tarifaire d'une option.
  [Endpoint actuel](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options),
  [schéma des champs](https://sendcloud.dev/.openapi/v3/shipping-options/openapi.yaml).

Le diagnostic conserve les codes valides des options Mondial Relay et renvoie
`contract_status` : `present`, `null`, `missing` ou `invalid`. `contract_id` vaut
null sauf pour un objet avec ID entier positif et transporteur cohérent lorsqu'il
est renseigné. Aucun ID artificiel, contrat brut, nom, client_id ou message HTTP
n'est imprimé. Un contrat malformé n'empêche pas de découvrir les autres codes.
La sortie inclut toujours `eligibility_verified: false` : accès API accepté et
options découvertes ne valent ni validation du colis ni confirmation commerciale.

La vérification opérationnelle distingue désormais deux modes serveur :

- `SENDCLOUD_CONTRACT_MODE=direct`, valeur par défaut : ID personnel requis et
  correspondance exacte avec l'option retournée. Aucun repli sur les tarifs
  Sendcloud lorsque ce contrat manque ou diffère.
- `SENDCLOUD_CONTRACT_MODE=sendcloud`, choix explicite : `SENDCLOUD_CONTRACT_ID`
  doit être absent dans ENV **et** credentials. Aucun filtre `contract_id` n'est
  envoyé. Il faut une option unique portant le code configuré, le transporteur
  Mondial Relay, `contract: null` explicite et `direct_contract_only: false`.
  Un contrat absent, malformé, un booléen absent ou une option réservée au contrat
  direct conserve la sélection bloquée ; leur signification reste à confirmer
  avec Sendcloud. La simple absence d'un contrat personnel n'est plus assimilée
  à une impossibilité d'utiliser le service.

Ce mode exprime le choix des conditions Sendcloud sans certifier un montant.
Poids et dimensions mesurés, expéditeur, validation humaine, plage de poids,
relais requis, disponibilité, ouverture, géographie, Corse, Home, portée actuelle
de l'intégration et consultation hors transaction SQL restent contrôlés. Le mode
contractuel fait partie de l'empreinte signée : le changer invalide une sélection.
La configuration réelle n'a pas été modifiée et le colis reste à configurer.

Huit tests supplémentaires couvrent contrats présents/nuls/absents/malformés,
listes mixtes, absence de fuite de secrets, modes explicites, refus du repli,
unicité, poids, colis incomplet et invalidation des tokens.

- Tests HTTP ciblés : **33 tests, 445 assertions**, aucun échec, erreur ou skip.
- Suite Rails : **457 tests, 11226 assertions**, aucun échec, erreur ou skip.
- RuboCop : **3 fichiers corrigés**, aucune infraction.
- `git diff --check` et contrôle des fichiers non suivis : réussis.

Aucun diagnostic sur le compte réel relancé pendant ce correctif. Les seules
requêtes externes ont consulté la documentation publique ; les tests utilisent
des doubles HTTP et des clés aléatoires fictives. Aucun changement Stripe,
checkout ou commandes, aucune expédition ni étiquette. Arrêt après ce correctif.

## 12. Diagnostic réel — DUO_POTS_250G provisoire

Le 16 octobre 2026, le propriétaire a autorisé la simulation suivante, puis
précisé la route : **84210 Pernes-les-Fontaines → 75007 Paris, France**.

Profil conservé dans [delivery_diagnostic_profiles.yml](../config/delivery_diagnostic_profiles.yml) :

- Enveloppe à bulles E/5 ; deux pots PEHD de 250 g, total 500 g de spiruline.
- Pots côte à côte : contenance confirmée par le propriétaire.
- Dimensions **estimées**, colis fermé : **28 × 24 × 5 cm**.
- Poids total de **simulation** : **700 g** ; aucune pesée définitive attestée.
- Statut `provisional`, `diagnostics_only: true`. Ce fichier n'est jamais chargé
  par SendcloudConfiguration ni par le checkout et ne fournit aucune référence
  de validation opérationnelle.

Le nouveau service SendcloudParcelDiagnostic est appelé uniquement par le script
manuel. Il envoie une consultation `POST /api/v3/shipping-options` avec les villes,
codes postaux, pays FR, poids et dimensions ci-dessus, le transporteur
`mondial_relay` et `calculate_quotes: false`. Aucun contrat ou code d'option n'est
imposé afin de découvrir les offres réellement retournées pour ce compte.
Aucune donnée de destinataire nommée, information de paiement, assurance ou
description du contenu n'est transmise. La présence des pots et l'acceptation
de l'enveloppe ne sont donc pas validées par cet appel.
[Paramètres officiels de la consultation](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options).

**Résultat réel : consultation réussie, cinq options retournées**. Les clés sont
présentes, contrairement à l'état initial. La première tentative dans le bac à
sable a échoué sur le réseau ; l'exécution autorisée hors bac à sable a réussi.
Le résultat conservé est une projection des champs utiles, sans réponse HTTP
brute, clé, client_id, nom de contrat, devis ni message amont :
[diagnostic expurgé](diagnostics/sendcloud_duo_pots_250g_2026-10-16.json).

| Code exact retourné | Poids API, borne haute exclue | Contrôle des dimensions estimées |
| --- | --- | --- |
| `mondial_relay:service_point_qr,dualapi/size=l,c2c` | 0,015 ≤ kg < 30,001 | Limites partielles : 120 × 0 × 0 cm ; contrôle complet impossible |
| `mondial_relay:locker_delivery,dualapi/labelless` | 0,011 ≤ kg < 25,001 | Compatible avec 64 × 40 × 38 cm |
| `mondial_relay:locker_delivery,dualapi` | 0,011 ≤ kg < 25,001 | Compatible avec 64 × 40 × 38 cm |
| `mondial_relay:service_point,dualapi/size=l,c2c` | 0,015 ≤ kg < 30,001 | Limites partielles : 120 × 0 × 0 cm ; contrôle complet impossible |
| `mondial_relay:home_domestic,dualapi/c2c` | 0,015 ≤ kg < 25,001 | Compatible avec 64 × 40 × 38 cm |

Les **700 g sont compatibles avec les cinq intervalles**. Les limites à zéro
ne sont interprétées ni comme une interdiction ni comme une absence de limite :
`dimensions_compatible` reste null pour les deux options Point Relais. Les trois
autres options acceptent les dimensions en comparant les trois axes avec rotation
du colis. Ceci reste un contrôle numérique sur les estimations fournies.

Chaque option renvoie `contract.id: 239536`, `direct_contract_only: false` et
`requirements.fields: ["to_email"]`. L'API exige un point de service pour les
quatre options Point Relais/Locker, pas pour Home. Cet ID réellement renvoyé n'est
pas interprété comme la preuve d'un contrat personnel ou d'un barème précis et
n'est copié dans aucune configuration. Aucun montant n'a été demandé ou confirmé.
L'option Home découverte ne lève pas le refus UnverifiedHome de l'application.

**Portée de l'éligibilité :** ces offres ont été retournées par l'API réelle pour
la route et le colis simulés. Aucun relais/Locker précis n'a été choisi ni contrôlé
pour son ouverture, sa capacité ou sa disponibilité. Les adresses ne comportent
pas de rue. Aucune de ces offres n'est déclarée définitivement éligible pour un
achat ; `eligibility_verified` et `commercial_selection_enabled` restent false.

### Restrictions documentaires et éléments encore nécessaires

Le guide Sendcloud exige notamment un mobile valide. Sa section emballage prescrit
un carton solide ; les champs API seuls ne couvrent pas cette exigence.
[Conditions Mondial Relay via Sendcloud](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France).

Le document Mondial Relay lié par Sendcloud prévoit, pour les aliments non
périssables à longue conservation, une caisse carton double cannelure avec
calage/immobilisation. **L'enveloppe E/5 seule n'est donc pas validée par ces
préconisations.** Si cette catégorie correspond au produit, faire confirmer
l'acceptation de l'emballage précis par Sendcloud/Mondial Relay ou valider un
emballage adapté. Le fait que les deux pots tiennent côte à côte confirme leur
encombrement, sans prouver leur protection ni leur admission par le transporteur.
[Cahier des charges Mondial Relay, catégorie 8, page 13 du PDF](https://www.mondialrelay.fr/media/124249/particulier-offre-start-cahier-des-charges-emballage-fr-m%C3%A0j-25102023.pdf).

Pour poursuivre avant toute ouverture commerciale : peser et mesurer le colis
fermé, confirmer les conditions de transport du contenu et de l'emballage,
renseigner l'adresse expéditeur complète, retenir le service et vérifier les
conditions du contrat renvoyé. Pour Point Relais/Locker, choisir puis revérifier
un point réel et obtenir les coordonnées destinataire requises, notamment e-mail
et mobile. Pour Home, réaliser séparément la vérification de l'adresse complète.
La rue et les coordonnées d'un vrai client ne sont pas nécessaires à ce diagnostic
postal et ne doivent pas être remplacées par des données inventées.

Commande pour reproduire ce diagnostic, sans modifier `.env` :

```sh
SENDCLOUD_READ_ONLY_CHECK=1 \
SENDCLOUD_DIAGNOSTIC_PROFILE=DUO_POTS_250G \
SENDCLOUD_DIAGNOSTIC_FROM_POSTCODE=84210 \
SENDCLOUD_DIAGNOSTIC_FROM_CITY=Pernes-les-Fontaines \
SENDCLOUD_DIAGNOSTIC_TO_POSTCODE=75007 \
SENDCLOUD_DIAGNOSTIC_TO_CITY=Paris \
bin/rails runner script/check_sendcloud.rb
```

Aucune variable opérationnelle de poids, dimension, service, contrat ou validation
n'a été renseignée. La configuration opérationnelle demeure incomplète et bloque
la sélection, indépendamment du diagnostic. Aucun token de sélection, écriture
métier, commande, paiement, expédition, étiquette ou transaction commerciale créé.
Les seuls appels de ce diagnostic ciblent shipping-options, avec devis désactivés.

Validation après ajout de ce profil et du service de diagnostic :

- **39 tests ciblés, 530 assertions**, aucun échec, erreur ou skip.
- **463 tests Rails, 11311 assertions**, aucun échec, erreur ou skip.
- RuboCop : trois fichiers Ruby ajoutés/modifiés, aucune infraction.
- `git diff --check` et contrôle des espaces/newlines des nouveaux fichiers réussis.

Les six nouveaux tests couvrent le profil et la route envoyés, l'absence de
mutation/activation, les restrictions de dimensions/poids, les contrats
présents/nuls/absents/malformés, les réponses vides et les erreurs sans fuite.
