# Ticket 21P-D2 — Compatibilité des contrats broker Sendcloud

Branche `boutique`, base `bb04dde`, 21 octobre 2026.
Correction de qualification pour l’aperçu existant, sans appel authentifié
distant pendant ce ticket, sans création d’expédition ni achat d’étiquette.
Checkout public fermé ; aucune ENV réelle modifiée.

## 1. Cause et audit

Rapports lus : [21P-D1](TICKET_21P_D1.md), [21L-bis](TICKET_21L_BIS.md),
[21P-C](TICKET_21P_C.md). Inspection de SendcloudRelay, SendcloudConfiguration,
HttpJson, Preparation, CartParcelProfiles et des tests associés.

En mode `sendcloud`, `matching_contract?` imposait `contract: null`, même quand
l’option autorisait les tarifs Sendcloud (`direct_contract_only: false`). Le
diagnostic D1 a pourtant identifié le contrat des options v3 archivées comme
un broker Mondial Relay français. Changer seulement le mode de configuration
n’aurait donc pas suffi.

Les sources locales ont été examinées sans rejouer les diagnostics :

- L’[archive v3 expurgée](diagnostics/sendcloud_duo_pots_250g_2026-10-16.json)
  conserve des codes d’option, le statut présent du contrat et son ID. Elle
  ne conserve pas de preuve de son type ou de son état.
- La réponse privée `GET /api/v3/contracts` de D1 contient un tableau `data` :
  `id` entier, `carrier.code`, `country_code`, `type`, `state`, ainsi que des
  champs administratifs inutiles à la sélection. Le broker français porte
  `state: validating` et `is_default_per_carrier: false`. Aucun identifiant
  réel, nom ou client_id n’est copié dans les tests ou ce rapport.
- Le schéma public v3 Shipping Options archivé décrit un contrat avec
  `id`, `client_id`, `carrier_code`, `name`, sans `type`, `country_code` ou `state`.
  Ces propriétés ne peuvent donc pas être supposées présentes dans une option.
- Les produits v2 de D1 ne sont pas des options v3 : leurs codes de produits
  et listes de fonctionnalités ne remplacent ni un code d’option complet,
  ni le booléen v3, ni une preuve contractuelle.

Le [schéma Contracts v3](https://sendcloud.dev/.openapi/v3/contracts/openapi.yaml),
déjà archivé localement, documente
[GET /contracts/{id}](https://sendcloud.dev/api/v3/contracts/retrieve-a-contract)
avec une réponse `data` objet de contrat. Ce GET précis n’a pas été exécuté
sur le compte réel : son intégration est vérifiée avec des doubles.

## 2. Correction exacte

Le mode direct conserve son comportement : ID personnel configuré, égalité
exacte avec celui de l’option, aucun repli vers un broker ou un contrat nul.

Le mode `sendcloud` conserve l’exigence `direct_contract_only: false` et accepte :

1. `contract: null` explicite, selon les conditions historiques, sans lecture
   de contrat supplémentaire ;
2. un objet avec ID entier positif et transporteur cohérent lorsqu’il est
   renseigné, après lecture authentifiée de **ce même ID** via le HttpJson
   existant. Le détail doit fournir le même ID entier, `type: broker`,
   `carrier.code: mondial_relay`, `country_code: FR`, et un état `active`
   ou `validating`, conservé tel quel.

Sont refusés : contrat absent ou malformé, contrat personnel non autorisé,
`subbroker` non qualifié dans ce ticket, autre transporteur/pays, identité
discordante, type/pays/transporteur/état manquant, état inconnu, `inactive`
ou `validation_failed`. Un objet d’option seul, même enrichi d’un type allégué,
ne remplace pas la réponse authentifiée Contracts. Les erreurs HTTP et JSON
restent explicites, sans repli sur un autre contrat.

La correspondance exacte du code de service, l’unicité de l’option admissible,
les bornes de poids v3, le relais requis, sa disponibilité, son ouverture,
la portée de l’intégration, la géographie et la configuration restent contrôlés.
Deux options admissibles sont ambiguës et refusées, y compris pour deux brokers
différents ou deux occurrences identiques.

## 3. Identité, état et simplicité

Pour un broker, le fournisseur projette uniquement `id`, `type`, `state`,
`country_code`, `carrier_code` dans `sendcloud_contract`. Preparation conserve
ce petit objet dans le choix signé puis dans le snapshot existant. Aucun nom,
client_id, champ d’erreur ou secret de compte n’y entre.

À la confirmation, le fournisseur relit le contrat. Un changement d’ID ou d’état,
ou un passage entre contrat nul et broker, invalide le choix signé. Le service
configuré et `contract_reference` restent liés au profil serveur existant.
Les anciens choix sans preuve broker doivent donc être recherchés à nouveau
s’ils rencontrent désormais un broker.

**`validating` reste `validating`.** L’aperçu peut qualifier l’identité broker ;
il ne prouve pas que l’achat est permis dans cet état. Le drapeau interne
historique `contract_validated` exprime ici la compatibilité de l’aperçu,
pas une transition du contrat vers `active`. Le snapshot conserve
`commercial_checkout_enabled: false` et `CommercialCheckoutAccess.public!`
continue de refuser tout accès commercial public. Aucun chemin d’achat n’est
ajouté, y compris pour un broker `active`.

La lecture ciblée est nécessaire parce que le schéma d’option ne fournit pas
le type contractuel. L’ajout au choix signé est nécessaire pour empêcher une
substitution silencieuse après recherche. Ce sont les seuls compléments :
aucun registre, synchronisation, table, état métier, workflow ou dépendance.
Un hash local à une vérification évite seulement de relire deux fois le même
contrat parmi des options dupliquées ; rien n’est conservé entre recherche et
confirmation.

HttpJson autorise uniquement le GET de détail à ID numérique sur l’origine
HTTPS v3 fixe, en plus de son POST de consultation `shipping-options` existant.
Les POST Contracts, chemins de mutation, redirections et chemins arbitraires
restent interdits. TLS, authentification serveur, délais/taille bornés et refus
d’appel sous transaction SQL sont réutilisés.

## 4. Configuration préparée, pas activée

Le choix serveur reste `contract_mode: "sendcloud"`, avec `contract_id` absent
dans ENV **et** credentials. Ce champ reste réservé au contrat personnel du
mode direct. Aucun filtre `contract_id` n’est ajouté aux consultations d’options
en mode Sendcloud : l’ID broker vient de la réponse et est ensuite qualifié.

La configuration existante sait déjà charger ce mode. Aucun nouveau champ de
configuration n’est nécessaire et le défaut historique `direct` est conservé.
La configuration locale réelle reste intacte. Aucun code d’option v3, ID broker
ou ID expéditeur réel n’est inventé ou injecté.

## 5. Limites avant achat

Il reste à confirmer l’effet opérationnel de `validating` avec Sendcloud,
à recetter le GET de détail et les droits associés sur le compte, et à retenir
l’option v3 exacte et l’expéditeur réel dans une configuration autorisée.
La visibilité du catalogue ne garantit ni tarif définitif ni disponibilité.

La future création d’étiquette doit encore réunir les informations d’expédition
décrites en 21P-C : destinataire et coordonnées requis, adresse ou relais/Locker
revalidé, poids proposé/corrigé et dimensions, admission de l’emballage et du
contenu par le transporteur, gestion d’erreurs et protection contre les achats
dupliqués. Les conditions E/5 et G/7 restent à clarifier. Home conserve son
refus de vérification existant. Une nouvelle pesée systématique n’est pas exigée.

Aucune modification du calculateur, des montants client, de la TVA, de Stripe,
des réservations, des poids physiques ou de l’interface de préparation 21P-C.

## 6. Fichiers et tests

Fichiers applicatifs :

- `app/services/delivery/sendcloud_relay.rb` : qualification et preuve broker ;
- `app/services/delivery/http_json.rb` : GET Contracts de détail uniquement ;
- `app/services/delivery/preparation.rb` : preuve broker incluse au choix signé ;
- `app/services/delivery/sendcloud_configuration.rb` : commentaire sur le mode.

Tests : nouveau `test/services/sendcloud_broker_contract_test.rb`, adaptation
de `test/services/sendcloud_delivery_test.rb`, extension de
`test/services/delivery_http_json_test.rb` et du support HTTP synthétique.

Couverture : contrat nul historique ; brokers français `validating` et `active` ;
contrats personnels/subbrokers/étrangers/incomplets ; identité incohérente ;
absence de preuve authentifiée ; types JSON invalides ; fonctionnalités et
poids incompatibles ; ambiguïté ; substitutions d’identité/état/nul ; erreurs
HTTP ; garde publique ; aucune mutation métier ni connexion HTTP réelle.
L’authentification, les endpoints, TLS, délais et transactions sont aussi testés.

- Tests ciblés initiaux (broker, livraison, HTTP, checkout Sendcloud et
  préparation) : **56 tests, 672 assertions**, aucun échec, erreur ou skip.
- `bin/rails test` après les derniers cas limites : **619 tests,
  13 628 assertions**, aucun échec, erreur ou skip. Treize tests ajoutés au total.
- `bin/rubocop` sur les huit fichiers Ruby concernés : **aucune infraction**.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **31 tests, 944 assertions**, aucun échec, erreur ou skip.
- `git diff --check` : réussi ; espaces et newline final des nouveaux fichiers
  également contrôlés. Les quinze captures historiques régénérées par les tests
  système sont restaurées à leurs octets initiaux depuis la sauvegarde préalable.

Les premiers lancements complets ont été bloqués par l’accès PostgreSQL du bac
à sable ; les suites sont relancées avec accès local autorisé. RuboCop a aussi
nécessité l’accès à son cache utilisateur. Les doubles HTTP utilisent uniquement
des identifiants synthétiques ; aucun diagnostic réel n’a été exécuté.

Arrêt après 21P-D2. Aucun appel authentifié distant, achat, expédition,
déploiement ou ouverture commerciale.
