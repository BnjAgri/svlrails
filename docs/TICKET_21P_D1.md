# Ticket 21P-D1 — Diagnostic authentifié Sendcloud en GET uniquement

Branche `boutique`, base `bb04dde`, 21 octobre 2026. **Diagnostic technique,
sans modification applicative ou commerciale, sans achat, annonce, réservation,
étiquette ni modification du compte.** Aucun POST, PUT, PATCH ou DELETE.

## 1. Résultat

Le compte expose des contrats **`broker`**, dont un pour Mondial Relay France,
et **aucun contrat `direct`** dans la liste complète reçue. Le catalogue est
accessible sans identifiant de contrat personnel : pour le Duo de 620 g,
24 × 28 × 5 cm, France → France, le GET retourne Point Relais, Locker et Home
Domestic, ainsi que des variantes QR. Un expéditeur français actif, complet et
doté d’un identifiant réutilisable est disponible dans le compte.

Cela étaye l’utilisation des conditions négociées Sendcloud sans contrat direct
personnel. **L’achat effectif n’est pas vérifié.** Les contrats Mondial Relay
portent l’état `validating`, pas `active` : ce point reste à éclaircir avant toute
activation. La visibilité d’un produit n’atteste ni sa disponibilité définitive,
ni l’acceptation de l’enveloppe, ni l’ouverture d’un relais particulier.

Le mode Rails reste `direct`, son ID de contrat absent, son option absente et son
expéditeur incomplet. Aucun réglage n’a été corrigé pendant le diagnostic.

## 2. Audit et choix des outils

Rapports examinés : [21L-bis](TICKET_21L_BIS.md), [21P-A](TICKET_21P_A.md),
[21P-B](TICKET_21P_B.md), [21P-B-bis](TICKET_21P_B_BIS.md),
[21P-C](TICKET_21P_C.md). Inspection de SendcloudConfiguration, SendcloudRelay,
HttpJson, SendcloudParcelDiagnostic et `script/check_sendcloud.rb`.

Les diagnostics permanents appellent `POST /shipping-options`, y compris leur
mode de découverte sans profil. Ils **n’ont pas été exécutés**. Le fichier Duo
historique de 21L-bis utilise aussi un poids simulé différent : il n’a pas servi
de profil de requête pour ce ticket.

Réemploi de `SendcloudConfiguration.load` et de son authentification existante.
HttpJson ne permet pas les GET contrats/expéditeurs/catalogue ; son allowlist et
les services métier sont restés inchangés. Un script local temporaire a donc
utilisé Net::HTTP, la même bibliothèque que le transport existant, avec une
allowlist fixe de quatre chemins de consultation et uniquement Net::HTTP::Get.
Ce choix évite une modification applicative pour un diagnostic ponctuel.

## 3. Catégories d’endpoints vérifiées avant consultation

Chaque catégorie a été vérifiée dans la documentation officielle avant son
utilisation authentifiée. Ce sont des lectures de listes/catalogues, sans
annonce, achat, impression ou opération de facturation d’étiquette :

| Méthode et chemin | Documentation et finalité | Résultat |
| --- | --- | --- |
| `GET /api/v3/contracts` | [Liste des contrats](https://sendcloud.dev/api/v3/contracts/retrieve-a-list-of-contracts) | 200, 21 entrées, aucune page suivante |
| `GET /api/v3/addresses/sender-addresses` | [Liste des expéditeurs](https://sendcloud.dev/api/v3/sender-addresses/retrieve-a-list-of-sender-addresses) | 200, 1 entrée, aucune page suivante |
| `GET /api/v2/shipping_methods` | [Méthodes disponibles](https://sendcloud.dev/api/v2/shipping-methods/retrieve-a-list-of-shipping-methods), filtrées par l’expéditeur réel | Délai de lecture dépassé ; aucun résultat exploité |
| `GET /api/v2/shipping-products` | [Catalogue filtrable](https://sendcloud.dev/api/v2/shipping-products/retrieve-a-list-of-shipping-products) | 200, 4 produits et 5 méthodes |

L’API v2 de catalogue est utilisée uniquement pour ce diagnostic GET autorisé ;
le code applicatif demeure en v3. Aucun retour à la v2 n’est ajouté à Rails.

La [consultation Shipping Options v3](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options)
est un POST : elle est exclue par le périmètre du ticket, même avec
`calculate_quotes: false`. Aucun GET non documenté n’a été inventé pour la remplacer.
Le catalogue GET permet de relever des **codes de produits**, sans prétendre
obtenir de nouveaux codes d’option v3 complets et définitivement utilisables.

## 4. Requête du Duo et résultats techniques

Origine : pays et code postal de l’unique expéditeur français lu dans le compte,
utilisés en mémoire. Aucun nom, email, téléphone ou adresse de commande client
n’est transmis. Destination synthétique : France, code postal **75007**.

Filtres documentés du catalogue :

- transporteur `mondial_relay`, origine/destination `FR` ;
- `weight: 620`, `weight_unit: gram` ;
- `length: 24`, `width: 28`, `height: 5`, unités `centimeter` ;
- `returns: false`, `contract_pricing: false` ;
- aucun paramètre `contract` ou `contract_id`.

| Service retourné | Code produit technique | Variantes | Bornes brutes de poids | Dimensions maximales renvoyées |
| --- | --- | --- | --- | --- |
| Home Domestic | `mondial_relay:home_domestic,dualapi` | 1 méthode 0.5–1kg | 501 / 1 001 g | 64 × 40 × 38 cm |
| Locker Delivery | `mondial_relay:locker_delivery,dualapi` | Standard et QR, 0.5–1kg | 501 / 1 001 g | 64 × 40 × 38 cm |
| Point Relais | `mondial_relay:service_point,dualapi` | 1 méthode 0.5–1kg | 501 / 1 001 g | 120 × 0 × 0 cm |
| Point Relais QR | `mondial_relay:service_point_qr,dualapi` | 1 méthode 0.5–1kg | 501 / 1 001 g | 120 × 0 × 0 cm |

Les quatre produits déclarent `direct_contract_only: [false]`. Les **620 g sont
strictement à l’intérieur des bornes renvoyées**. Les valeurs brutes et les libellés
sont conservés tels quels ; aucune règle de frontière v3 ou grille contractuelle
n’est déduite de ces résultats v2.

Les trois dimensions du Duo respectent les limites numériques complètes de
Locker/Home. Pour Point Relais, les deux zéros sont des limites incomplètes :
ils ne sont interprétés ni comme interdiction ni comme absence de limite.
Aucune compatibilité dimensionnelle complète n’est donc affirmée pour ces lignes.

Ces réponses ont été reçues avec le filtre exact du Duo ; elles ne prouvent pas
que chaque paramètre est un contrôle matériel exhaustif du transporteur. Aucun
point précis n’a été choisi ni sa disponibilité vérifiée. L’admission physique
des enveloppes E/5 et G/7 reste indépendante.

Les codes ci-dessus sont les `code` / `shipping_product_code` effectivement lus.
Ils ne sont pas assimilés sans recette aux `shipping_option_code` complets d’une
réponse v3, notamment lorsque des fonctionnalités ajoutent des qualificatifs.
Aucun prix n’a été demandé ou validé par cette consultation de produits.

## 5. Nature des contrats

Liste complète : **21 contrats, tous `type: broker`, zéro `direct`**.
Pour Mondial Relay : quatre entrées, pays FR/NL/ES/BE, toutes `broker`,
`state: validating`, `is_default_per_carrier: false`, sans client ID personnel
renseigné. Les identifiants numériques et les noms de contrat restent privés.

Le [schéma public Contracts v3](https://sendcloud.dev/.openapi/v3/contracts/openapi.yaml)
distingue `direct`, `broker` et `subbroker`. Il précise que le drapeau de défaut
par transporteur est toujours faux pour broker/subbroker : ce faux ne prouve donc
pas une désactivation. Le schéma énumère les états active/inactive/validating/
validation_failed ; aucune entrée Mondial Relay n’est annoncée active dans la
réponse reçue. L’effet opérationnel exact de `validating` sur ces contrats broker
doit être confirmé, sans le masquer ni déclencher une validation de compte.

Comparaison locale avec le diagnostic archivé du 16 octobre 2026, sans le rejouer :
l’identifiant de contrat alors retourné avec les options v3 correspond à l’entrée
broker française observée aujourd’hui. Aucun identifiant sensible supplémentaire
n’est recopié ici. Cela explique pourquoi **un objet contract non nul ne constitue
pas, à lui seul, la preuve d’un contrat direct personnel**.

Constat du compte et inférence sont distincts : l’accès au catalogue sans contrat
personnel est vérifié ; la possibilité d’acheter sous ces conditions n’est pas
testée, et l’état `validating` interdit d’affirmer une éligibilité finale.

## 6. Expéditeur

Un seul expéditeur est retourné : pays **FR**, `is_active: true`, identifiant
réutilisable présent. Nom, société, rue, numéro, code postal, ville, email et
téléphone sont renseignés. Ce constat de complétude ne remplace pas une validation
des formats par l’option de livraison.

Le `sender_address_id` et les coordonnées complètes restent exclusivement dans
les réponses privées. Pour une création v3 ultérieure, réutiliser cet ID dans
`from_address.sender_address_id` évitera de ressaisir toute l’adresse dans Rails.
La configuration postale Rails vide n’implique donc pas l’absence d’expéditeur
dans le compte.

Pour créer plus tard une expédition, il faudra encore : code d’option v3 confirmé,
choix contractuel clarifié, expéditeur réel, destinataire et mobile approprié,
Point Relais/Locker choisi et disponible lorsque requis, poids/dimensions du
préparateur et acceptation de l’emballage. Ces structures sont documentées dans
[21P-C](TICKET_21P_C.md). Aucun de ces points n’est renseigné par invention.

## 7. Correction minimale proposée, non appliquée

1. Clarifier auprès de Sendcloud l’état `validating` des entrées broker, puis
   retenir explicitement les conditions Sendcloud si leur usage est confirmé.
   Aucun contrat direct personnel ne doit être inventé pour remplir le champ
   actuellement manquant dans Rails.
2. Préparer le choix explicite `contract_mode: sendcloud` et réutiliser l’expéditeur
   réel du compte. Laisser le compte, les ENV et la configuration actuelle intacts
   pendant ce diagnostic.
3. Corriger dans un prochain ticket la qualification des contrats dans
   `SendcloudRelay#matching_contract?` : le mode Sendcloud exige aujourd’hui
   **`contract_status == "null"`**. Un contrat broker non nul renvoyé par l’API serait
   donc refusé malgré `direct_contract_only: false`. Changer seulement le mode
   Rails ne suffirait pas. La règle devra reconnaître un broker correctement
   identifié pour le transporteur/pays, sans accepter indistinctement tout objet
   contract et sans basculer silencieusement d’un contrat direct vers un autre.
4. Confirmer les codes d’option v3 lors d’une consultation séparément autorisée
   acceptant son POST non créateur. Les codes de produits GET ne sont pas copiés
   automatiquement dans la configuration. L’achat d’étiquette restera une autre
   autorisation, avec les garde-fous et la reprise prévus en 21P-C.

Aucune modification de service, poids, tarifs client, fiscalité, politique,
Stripe, Home ou Corse. Aucun résultat de catalogue ne lève la garde commerciale.

## 8. Sécurité, trace et vérifications proportionnées

Réponses détaillées et synthèse expurgée conservées dans
`/tmp/svl-ticket21pd1/`, hors dépôt : dossier **0700**, réponses privées **0600**.
Le journal local ne contient que méthode, chemin sans paramètres, statut et
classe d’erreur éventuelle. Aucun en-tête Authorization, clé, URL authentifiée,
adresse complète ou contenu d’erreur amont n’a été affiché ou placé dans Git.

Transport temporaire : hôte HTTPS fixe `panel.sendcloud.sc`, TLS vérifié, proxy
implicite désactivé, aucune redirection ni retry automatique, taille JSON limitée
à 2 Mio, profondeur et délais bornés. Les credentials sont lus par la configuration
existante et restent dans les en-têtes en mémoire. Aucune variable ENV n’est
écrite. Le script temporaire est supprimé après usage ; aucune dépendance ajoutée.

Contrôles effectués :

- syntaxe du script temporaire : conforme ;
- journal : six tentatives, toutes GET et chemins autorisés ; deux échecs DNS
  locaux avant accès réseau, trois réponses 200, un GET méthodes expiré ;
- aucun endpoint d’écriture, de devis engageant ou d’impression appelé ;
- permissions des fichiers privés et projection expurgée vérifiées ;
- garde commerciale toujours fermée après diagnostic ;
- Rails reste en mode `direct`, sans ID personnel, option ou expéditeur complets ;
- aucun changement des fichiers applicatifs/configuration/tests ;
- `git diff --check` et contrôle des espaces/newline du rapport : conformes.

Les premiers accès ont été bloqués par le DNS du sandbox ; les GET authentifiés
ont ensuite été exécutés avec l’autorisation réseau demandée. Le GET méthodes
expiré n’a pas été répété : le catalogue filtrable a fourni les informations
utiles sans multiplier les requêtes.

Les suites Rails et système ne sont pas relancées : aucun code applicatif n’a
changé, conformément à la consigne de proportionnalité. Seul ce rapport est ajouté
au dépôt. Aucun achat, annonce, expédition réelle ou ouverture commerciale.
