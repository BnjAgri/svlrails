# Ticket 22E2-B9 — Préparation Stripe live : audit préalable

4 novembre 2026 — branche `preproduction`, HEAD
`05aac08541e4bb8be7da2c9dcd0e24d5be2ccf4f`, application **`svl-rails`**.

**Option A validée définitivement par le propriétaire : bascule contrôlée avec
un seul secret webhook actif dans Rails. Aucun mécanisme de coexistence ni
architecture supplémentaire. La qualification du compte live est achevée sur
la base des constats Dashboard et API déclarés par le propriétaire au §8.
L'agent n'a pas interrogé lui-même ces statuts live. Aucune bascule,
ouverture commerciale ou opération Stripe d'écriture n'est autorisée ici.**

Précisions du propriétaire après validation du rapport : désactiver la seule
destination test principale B8 **avant** le remplacement de son secret, après
vérification des livraisons restantes et autorisation explicite ; ne pas toucher
à l'ancien sandbox exclu. Privilégier `rk_live_` si un correctif minimal et des
permissions adaptées suffisent, sans modifier le code à ce stade. Tout recours
à `sk_live_` devra être justifié précisément. Ces décisions prévalent sur les
possibilités théoriques étudiées ci-dessous.

**Suite autorisée et réalisée : correctif local minimal sur les trois fichiers
annoncés, sans déploiement. Résultats définitifs au §10 : 93 tests ciblés,
1 025 assertions, aucun échec/erreur/skip ; RuboCop conforme sur trois fichiers.**
Les vérifications initiales et propositions des §1 à §9 décrivent leur étape
respective ; le §10 donne l'état final du code local. Aucune qualification
distante des permissions d'une clé restreinte n'est effectuée.

Après validation de ces résultats, le propriétaire autorise un **commit local
limité aux trois fichiers Ruby et à B9**, sans push ni déploiement. Le §11
prépare la suite : création manuelle d'une clé test par le propriétaire et
scénario de qualification, sans opération Stripe exécutée par l'agent.

**Résultat de l'exécution ultérieure autorisée (§13) : arrêt au précontrôle des
destinations, avant tout appel SDK de création ou modification. Zéro appel
du scénario sur cinq ; permissions de la clé candidate non qualifiées.**

**Diagnostic complémentaire autorisé (§14) : les inventaires v1 et v2 exposent
le même ID B8, avec configuration concordante. Une seule destination active
distincte est observée. L'exigence d'un inventaire v2 vide provoque donc un
blocage inutile dans ce cas. Correction proposée, non appliquée ; aucune
relance du scénario et permissions toujours non qualifiées.**

**Suite autorisée au §15 : correction locale du seul précontrôle du script
éphémère, testée avec 16 tests et 226 assertions sans échec. Aucune nouvelle
exécution réelle ; les preuves du premier arrêt sont préservées.**

**Résultat final au §16 : les cinq appels test du script corrigé ont réussi
le 04/11/2026, même Session de 26,40 EUR, état final `expired` / `unpaid`.
Les permissions Checkout Sessions sont qualifiées pour ce payload existant,
sans droit supplémentaire. Payment Intents Read n'est pas exercé. Aucun
paiement, changement Heroku, déploiement ou ouverture du checkout.**

**Lot 1 autorisé puis réalisé au §17 : `svl-rails` en release v22, SHA exact
`3803eb9d8a281b43393815164e1e36d140526686`, web démarré, checkout fermé et Basic
actif. Aucune erreur de démarrage détectée dans la fenêtre contrôlée. Arrêt
avant création de destination live et configuration du lot suivant.**

**Lot 2 autorisé, mais non exécuté au §18 : la lecture du contexte opérateur
confirme le bon compte avec des droits exclusivement test. Aucun accès live
qualifié, aucun POST tenté et aucune destination créée.**

**Reprise du lot 2 réussie au §19 : une seule destination live créée et
vérifiée, `we_1UY6y0FUfQMMoBoKh2Mvm2ha`, Snapshot, version
`2026-08-26.dahlia`, URL et deux événements conformes. Secret non extrait,
affiché ou enregistré par l'agent. Arrêt avant le lot 3.**

**Lot 3 achevé au §20 : B8 désactivée après contrôle métier et autorisation,
configuration live saisie par le propriétaire dans Heroku, puis contrôles
filtrés conformes. Release v31 réussie, web actif, même commit applicatif,
checkout toujours fermé, Basic actif et `APP_HOST` inchangé. Aucun paiement
ni webhook live artificiel ; l'ouverture commerciale reste un ticket distinct.**

## 1. État actuel et vérifications réalisées

### Sources et méthode

Rapports lus intégralement : [22E2-A](TICKET_22E2_A_STRIPE_LIVE.md),
[B1](TICKET_22E2_B1_PREVOL.md), [B5](TICKET_22E2_B5_BACKOFFICE_INITIAL.md),
[remédiation B5](TICKET_22E2_B5_REMEDIATION_SECRETS.md) et
[B8](TICKET_22E2_B8_STRIPE_WEBHOOK.md).
L'incident B5 impose notamment de capturer les réponses avant sélection des
seuls résultats non sensibles. Aucun détail brut de release, Config Var,
credential, signature ou log n'a été affiché.

Contrôles B9 : lecture des sources et des tests existants, comparaison Git
ciblée, GET Platform API Heroku et lectures Stripe dans le contexte test déjà
autorisé. Réponses distantes capturées en mémoire ; seuls présences, booléens,
identifiants techniques et métadonnées sélectionnées sont émis. Les premières
lectures réseau ont été bloquées par le sandbox, puis relancées avec permission.
Aucun login, changement de contexte Stripe, runner Heroku, accès SQL, appel
Sendcloud ou consultation de logs. Aucun nouveau test de paiement ni rejeu.

Les scripts de lecture sont hors dépôt, dans `/tmp/svl-b9-readonly.py` ; ils
ne sauvegardent aucune réponse brute ni valeur de configuration. Les anciens
fichiers de preuve `/tmp` mentionnés par B5/B8 ne sont pas présents dans cette
session : les résultats historiques ci-dessous proviennent de leurs rapports.

### Résultats distants B9

Lectures effectuées le **04/11/2026 vers 10 h 48–10 h 49, Paris**.

| Contrôle réellement effectué | Résultat |
| --- | --- |
| Cible Heroku | `svl-rails`, ID `74fbc2f7-0c7c-4d8f-a2c9-575954c99f88`, EU, `heroku-24` |
| Release réussie la plus récente | **v21**, créée le 03/11/2026 à 17:19:04 UTC ; slug `08597ac1-3991-40ec-8caf-0f1d87b5cb96` |
| SHA du slug | **`27123d0446326c76f654ad90cafcad08a02e12bd`** |
| Formation observée | `web.1` en état `up` ; aucun dyno ponctuel créé |
| `RAILS_ENV`, `RACK_ENV` | `production` |
| `COMMERCIAL_CHECKOUT_ENABLED` | Valeur littérale **`false`** |
| `RECIPE_ACCESS_ENABLED` | Valeur littérale **`true`** |
| `SVL_STRIPE_SANDBOX`, `SVL_STRIPE_SANDBOX_ACCOUNT` | Absents |
| `STRIPE_SECRET_KEY`, `STRIPE_PUBLISHABLE_KEY` | Absents des Config Vars |
| `STRIPE_WEBHOOK_SECRET` | Présent, format `whsec_` conforme ; aucune valeur affichée |
| `STRIPE_ACCOUNT_ID`, `STRIPE_LIVE_CONFIGURATION_REFERENCE` | Absents |
| `STRIPE_API_VERSION`, `STRIPE_MINIMUM_CENTS`, `STRIPE_PAYMENT_METHOD_TYPES` | Absents |
| `COMMERCIAL_CHECKOUT_DATABASE` | Absent |
| `APP_HOST` | Correspond au hostname B8 : `svl-rails-5d3ac84e41ee.herokuapp.com` |
| `stripe whoami --format json` | Compte `acct_1Ssml1FUfQMMoBoK`, mode actif `test`, un seul compte autorisé et modes **`["test"]` exclusivement** |
| GET Stripe `/v1/account` | Identité identique à la cible, dans ce contexte **test** |
| GET de la destination B8 `we_1UXl8oFUfQMMoBoKgdju35Jz` | Test (`livemode: false`), activée, URL B8 exacte, version `2026-08-26.dahlia`, exactement les deux événements retenus |

La lecture Heroku porte sur les Config Vars, sans déchiffrer les credentials
Rails ni lancer l'application. Leur absence ne certifie donc pas à elle seule
l'absence d'un fallback chiffré. B8 avait vérifié l'absence effective des deux
clés API et le secret effectivement chargé. **Ce contrôle runtime n'est pas
répété dans B9.** Avec le switch littéralement faux et le code comparé ci-dessous,
la garde interdit l'ouverture, indépendamment des credentials éventuels.

La correspondance cryptographique du secret avec la destination test a été
prouvée **dans B8**, par une réception réellement signée atteignant le refus
métier 422. B9 ne réémet rien et ne prétend pas renouveler cette preuve. Les
deux réceptions B8 étaient non acquittées en 2xx, sans commande Rails associée.
Leur état actuel de livraison/retry n'a pas été relu.

### Différence entre branche et version déployée — état initial de l'audit

Le SHA déployé est présent dans Git local. Comparaison
`27123d0446326c76f654ad90cafcad08a02e12bd..preproduction` : **aucune différence**
sur les 20 fichiers ciblés : contrôleurs webhook/checkout, traitement webhook,
garde commerciale, règlement, settings/builder Stripe, préparation/annulation,
accès sandbox, initialiseur Stripe, routes, environnement production, filtre
des paramètres, Basic, configuration de production, Gemfile/lock et trois
fichiers de tests d'intégration paiement/webhook. `git diff --quiet` réussit.

Il s'agit d'une comparaison avec le commit déclaré par le slug, pas d'une
nouvelle mesure d'empreinte des fichiers dans le dyno. Les comparaisons
d'empreintes runtime de B8 restent des preuves historiques. Aucun déploiement
nécessaire n'est établi pour la seule stratégie de secret unique.

### Fonctionnement applicatif constaté dans les sources

- [Initialiseur](../config/initializers/stripe.rb) : chaque clé lit l'ENV en
  priorité, puis `credentials.stripe`. Le secret webhook est **une seule
  chaîne**, chargée au démarrage ; une liste de secrets dans cette variable
  n'est pas prise en charge.
- [Contrôleur webhook](../app/controllers/stripe_webhooks_controller.rb) :
  signature sur `request.raw_post`, en-tête Stripe et tolérance de la gem
  (300 secondes documentées en B8), avant parsing métier. Secret absent : 503 ;
  signature/JSON invalide : 400 ; événement métier invalide : 422 ; commande
  introuvable : 404 ; traitement sans exception : 200. Aucune clé API requise
  pour vérifier la signature.
- [Traitement](../app/services/process_stripe_webhook.rb) : seuls
  `checkout.session.completed` et `checkout.session.async_payment_succeeded`
  sont traités. Une complétion `unpaid` ne règle rien. Aucun paiement n'est
  établi par le retour navigateur.
- [Règlement commercial](../app/services/commercial_checkout_payment.rb) :
  génération persistée live, événement **et** session avec `livemode: true`,
  session `cs_live_`, métadonnées exactes, génération/digest, première émission,
  montant et devise contrôlés. Verrous, déduplication et incidents conservés.
  Un événement test ne règle pas une génération commerciale live.
- [Garde](../app/services/commercial_checkout_access.rb) : production réelle,
  switch exactement `true`, aucune activation sandbox, nom de base commerciale
  explicite correspondant à PostgreSQL et configuration live qualifiée.
  **Clés live seules = ventes fermées.** Le rapprochement webhook des paiements
  déjà émis ne dépend pas du switch d'ouverture.
- [Basic](../lib/private_recipe_access.rb) : seul le **POST exact**
  `/webhooks/stripe` est exempté ; les autres accès restent protégés. Le corps
  du webhook n'est pas transformé. Les statuts HTTP B8 ne sont pas resondés ici.

**Limite importante : le refus test/live n'est pas global à tout l'historique.**
La branche de commandes sans `commercial_version` dans `ProcessStripeWebhook`
ne vérifie pas les deux `livemode` comme le parcours commercial. Elle exige
notamment une session déjà rattachée et un montant/devise conformes, mais ce
n'est pas une barrière générale aux événements test signés. B8 comptait zéro
commande, donc aucune commande historique à cet instant ; ce comptage n'est
pas renouvelé dans B9. Ne pas importer de commandes de recette dans la base
commerciale. L'option B devrait traiter explicitement cette limite.

## 2. Configuration live strictement nécessaire

### Qualification du compte marchand — achevée par le propriétaire

Le propriétaire a confirmé **`acct_1Ssml1FUfQMMoBoK` en live**, son identité
juridique d'exploitation individuelle, son site et sa banque professionnelle.
Il a ensuite relevé les statuts API dans Workbench ; résultats déclarés et
qualification achevée au §8. Le seul nom Dashboard de B8 n'avait pas suffi à
qualifier l'identité juridique ; les contrôles supplémentaires sont désormais
consignés. La présentation des contacts et du libellé bancaire reste un contrôle
de préparation de la boutique, sans remettre en attente l'aptitude du compte.
[Activation du compte](https://docs.stripe.com/get-started/account/set-up).

Lors de la qualification ultérieure d'une **clé live nouvellement créée**, un
GET `/v1/account`, si sa permission le permet, ou le contrôle de sa provenance
dans le Dashboard permettra de recouper son rattachement à ce compte ; ne pas ajouter de
`Stripe-Account` ni créer d'intégration Connect. Contrôler `charges_enabled`,
`capabilities.card_payments`, `details_submitted`, `requirements.disabled_reason`,
échéances, demandes en retard et vérifications en attente. `charges_enabled=true`
concerne l'encaissement ; `payouts_enabled=true` concerne le reversement bancaire.
Le second ne remplace pas le premier. Une demande future n'est pas forcément
un blocage immédiat : son délai et son effet doivent être lus dans le Dashboard.
Confirmer aussi la devise de règlement et le compte bancaire sans en recopier
les coordonnées. Si des champs ne sont pas accessibles à l'API, compléter le
contrôle dans le Dashboard, sans en déduire un état favorable.
[Objet Account](https://docs.stripe.com/api/accounts/object).

**Les statuts live sont qualifiés sur déclaration du propriétaire, et non par
une lecture de l'agent.** La CLI de l'agent n'a pas reçu de nouveaux droits ;
aucun `--live`, changement de session ou essai de clé live n'a été tenté.
La clé utilisée par Rails n'a pas besoin de droits d'administration du compte
pour le checkout ; la qualification du compte reste distincte de celle des
permissions et de la provenance d'une future clé.

### Paramètres attendus par Rails

| Paramètre | Valeur ou exigence à qualifier avant bascule |
| --- | --- |
| `STRIPE_SECRET_KEY` | Cible privilégiée : `rk_live_` du compte qualifié, après validation des permissions ; le code local accepte désormais `rk_live_` et `sk_live_` (§10), le code déployé examiné accepte uniquement `sk_live_` |
| `STRIPE_PUBLISHABLE_KEY` | `pk_live_` du même compte, exigée par le validateur actuel ; aucun usage Stripe.js dans ce Checkout hébergé |
| `STRIPE_WEBHOOK_SECRET` | Secret de la **nouvelle destination live Rails**, saisi directement dans Heroku ; un seul secret actif |
| `STRIPE_ACCOUNT_ID` | `acct_1Ssml1FUfQMMoBoK`, compte live désormais qualifié selon les constats déclarés au §8 |
| `STRIPE_LIVE_CONFIGURATION_REFERENCE` | Référence opérateur datée des contrôles compte/clés/destination/hôte/moyens ; aucune valeur inventée avant qualification |
| `STRIPE_API_VERSION` | Cible **`2026-08-26.dahlia`**, cohérente avec Stripe 19.6.2 et B8 ; disponibilité live à confirmer, sans choisir automatiquement « latest » |
| `STRIPE_PAYMENT_METHOD_TYPES` | **`card`** pour le premier lancement ; carte réellement active sur le compte |
| `STRIPE_MINIMUM_CENTS` | **`50`** préparé : paiements EUR et règlement par défaut EUR déclaré par le propriétaire, cohérents avec le minimum Stripe de 0,50 EUR |
| `APP_HOST` | Hôte HTTPS réellement retenu, hostname seul ; conserver celui de recette tant qu'aucune bascule de domaine n'est autorisée |
| `COMMERCIAL_CHECKOUT_DATABASE` | Nom réel de la base dédiée, lu et comparé sans afficher `DATABASE_URL` |
| `COMMERCIAL_CHECKOUT_ENABLED` | **Rester à `false` pendant toute la préparation et la bascule technique** |
| Protection de recette / sandbox | Basic maintenu ; `SVL_STRIPE_SANDBOX` et `SVL_STRIPE_SANDBOX_ACCOUNT` absents |

Les préfixes ne prouvent ni l'appartenance des deux clés au même compte ni la
provenance live du secret `whsec_`. `STRIPE_ACCOUNT_ID` est historisé, mais
aucun GET de qualification automatique du compte n'est fait par le checkout.
Les confirmations opérateur restent nécessaires.
[Clés et séparation des environnements](https://docs.stripe.com/keys),
[minimums par devise](https://docs.stripe.com/currencies#minimum-and-maximum-charge-amounts).

### Appels API et permissions nécessaires

Inventaire tiré des appels réels de `PrepareStripeCheckoutSession` et
`CommercialCheckoutCancellation`, recoupé avec la référence Stripe :

| Ressource | Besoin réel du checkout Rails |
| --- | --- |
| Checkout Sessions | **Write**, incluant création et expiration ; lecture pour reprise/rapprochement |
| Payment Intents | **Read** pour constater l'état après expiration ; aucun appel direct de création, confirmation, capture ou annulation de PaymentIntent dans ces services |
| Webhook Endpoints / destinations | **Aucun droit pour la clé runtime** ; création administrée séparément par l'opérateur |
| Accounts / Balance | Aucun appel de qualification dans le parcours public ; les appels du banc sandbox ne justifient pas ces permissions pour le checkout live |
| Refunds, Payouts, Transfers, Connect, Billing | Aucun droit requis par les appels de ce parcours |

Références : [création de Session](https://docs.stripe.com/api/checkout/sessions/create),
[expiration](https://docs.stripe.com/api/checkout/sessions/expire),
[lecture du PaymentIntent](https://docs.stripe.com/api/payment_intents/retrieve).
L'expiration de Session et la vérification d'un PaymentIntent déjà `canceled`
ne doivent pas être confondues avec un appel Rails à `payment_intents.cancel`.

La requête emploie aussi `price_data.product_data` et `shipping_rate_data`
inline. **L'inventaire des appels ne certifie pas à lui seul toutes les
dépendances de permissions d'une clé restreinte sur ces créations indirectes.**
Une matrice restreinte devra être qualifiée en test sur cette requête exacte,
avec lecture des éventuelles permissions dépendantes indiquées par Stripe,
avant de prétendre qu'elle est minimale et fonctionnelle. Aucune permission
Products/Prices/Shipping Rates supplémentaire n'est déclarée validée ici.

Stripe recommande les **clés restreintes `rk_live_`**, configurées par ressource
en None/Read/Write. Le validateur actuel les refuse avant tout appel réseau.
Une clé standard `sk_live_` est compatible sans changement de code, mais donne
des droits bien plus larges que ceux nécessaires : **elle ne satisfait pas le
principe du moindre privilège**. Une clé restreinte nécessiterait un petit
correctif autorisé du validateur et une qualification des permissions en test ;
aucune architecture nouvelle n'est requise. Ce choix doit être tranché avant
la mise en service, sans fournir une clé live à l'agent dans la conversation.
[Clés restreintes](https://docs.stripe.com/keys/restricted-api-keys).

**Décision propriétaire : privilégier `rk_live_`.** La lecture du code situe
l'obstacle explicite dans le contrôle de préfixe de `Settings.load` ; le client
Stripe reçoit ensuite la clé configurée. Cela laisse envisager un correctif
localisé, sans nouveau service, mais ne prouve pas encore le fonctionnement
avec les permissions minimales et les ressources inline. Aucun correctif,
aucune création de clé et aucun essai API de création n'est exécuté ici.
L'incompatibilité de préfixe seule ne justifie donc pas de retenir `sk_live_`.
Si la qualification ultérieure révèle un obstacle, présenter l'appel exact,
l'erreur expurgée, les permissions requises et le coût du correctif avant de
proposer une clé standard. Le nombre de secrets webhook reste indépendant de
ce choix.

## 3. Obstacles et points restant à vérifier

| Point | État / conséquence |
| --- | --- |
| Aptitude du compte live | **Qualification achevée sur déclaration du propriétaire** : encaissement et virements actifs, carte active, EUR, exigences vides et absence de restriction ; voir §8 |
| Accès opérateur live | **Non disponible dans la session CLI actuelle** ; ne pas extrapoler depuis test |
| Configuration Rails live | Clés, identité, référence, version, moyens, minimum et nom de base manquants dans les Config Vars ; aucune ouverture possible avec cet état |
| Moindre privilège | Priorité à `rk_live_` ; correctif minimal du préfixe et permissions à qualifier sous autorisation ultérieure ; aucune justification établie pour `sk_live_` |
| Destination live | **Ni créée ni inventoriée en live par B9** ; aucune absence de destination live affirmée |
| Secret live et livraison | Non qualifiés ; la preuve test B8 ne prouve pas une signature ou un règlement live |
| Données Rails actuelles | Pas de nouvelle lecture SQL ; confirmer absence de générations test/historiques à régler avant bascule, à partir de l'état courant |
| Recette et exploitation | Reprendre les prérequis A/B1/B5/B6/B7 : catalogue et contenus validés, livraison, notifications autorisées, sauvegarde/restauration, jobs et retours HTTPS ; leur qualification complète n'est pas répétée ici |
| Domaine commercial | Hôte Heroku actuel confirmé ; aucun DNS, certificat ou `APP_HOST` commercial modifié/qualifié par B9 |

Le stockage du secret test dans Rails n'empêche pas la création future d'une
destination live. En revanche, **mettre seulement des clés API live sans
remplacer le secret test laisserait les vrais webhooks live en échec de
signature**. Une configuration apparemment complète n'est donc pas une preuve
de cohérence. Le contrôleur ne contrôle pas non plus l'enveloppe `api_version` :
l'alignement de la destination est une opération de qualification explicite.

## 4. Comparaison et stratégie recommandée

| Critère | Option A : bascule simple | Option B : deux secrets temporairement |
| --- | --- | --- |
| Code et maintenance | Initialiseur, route et contrôleur existants ; une variable secrète active | Deux secrets, résultat de vérification lié au mode, tests croisés et procédure de retrait |
| Signature / séparation | Une fois le secret live chargé, les signatures de la destination test échouent avant traitement | Ne jamais choisir le secret sur le seul `livemode` non authentifié ; vérifier puis imposer le mode correspondant au secret validé |
| Traitement métier | Contrôles commerciaux live existants conservés | Distinguer réception test et règlement live, y compris la branche historique ; aucune ouverture automatique du banc test en production |
| Risques | Mauvais secret ou mauvais moment de bascule ; interruption volontaire de réception test | Erreur de correspondance secret/mode, élargissement de l'entrée authentifiée, secret test oublié et code transitoire durable |
| Intérêt | Tests terminés avant émission live, sans obligation de rapprocher simultanément des commandes test Rails | Utile seulement si deux flux doivent réellement être traités simultanément sur cette même application |
| Coût réel ici | Une bascule de configuration coordonnée, aucun nouveau service | Correctif, tests, déploiement puis retrait, sans besoin métier démontré |

**Retenir uniquement l'option A.** Les rapports ne montrent aucune commande
Rails test à solder ; les objets Stripe de démonstration B8 ne sont pas des
commandes commerciales. Reconfirmer cet état avant bascule suffit ; si l'état
a changé, arrêter et réexaminer les obligations de rapprochement.

Il est techniquement possible de conserver une destination test à la même URL
avec son secret distinct ; après chargement du seul secret live, ses livraisons
test échoueraient en signature. **Ce maintien activé n'est pas le scénario
retenu par le propriétaire.** La destination test principale doit être désactivée
avant remplacement du secret, après examen des livraisons restantes et accord
explicite. Elle peut être conservée désactivée, sans suppression des objets et
sans intervention sur la destination historique exclue par B8.
Les secrets sont distincts par destination et par mode, même pour une URL
identique. [Signatures Stripe](https://docs.stripe.com/webhooks#verify-events-are-sent-from-stripe).

Après émission d'une première session live, **ne jamais remettre le secret test
comme retour arrière** : fermer les nouvelles ventes avec le switch, mais
conserver destination, secret live, données et réception pour les règlements
retardés. Une indisponibilité de réception doit être traitée et rapprochée,
sans nouvelle session ni paiement artificiel. Stripe prévoit des retries live
jusqu'à trois jours ; cela ne dispense pas du contrôle des livraisons.
[Comportement des retries](https://docs.stripe.com/webhooks#automatic-retries).

La rotation d'un secret sur une destination Stripe existante peut offrir un
chevauchement de signatures. Ce mécanisme concerne la rotation de **cette
destination** ; il ne fusionne pas les secrets de deux destinations test/live
et n'est pas nécessaire pour la bascule proposée.
[Gestion des secrets de destination](https://docs.stripe.com/events/manage-webhook-endpoints#roll-endpoint-signing-secrets-periodically).

## 5. Opérations manuelles ultérieures dans Stripe et Heroku

**Procédure proposée seulement ; aucune étape d'écriture exécutée dans B9.**

1. Rapport et stratégie A **validés**. Terminer les tests autorisés,
   relever l'état courant des commandes/générations et des livraisons test,
   maintenir `COMMERCIAL_CHECKOUT_ENABLED=false` et Basic actif. Ne pas lancer
   de nouveau `trigger`, resend ou session de test par simple prolongement de B8.
2. Qualification du compte live **achevée sur déclaration du propriétaire** au
   §8 ; avant une future écriture, reconfirmer le bon compte et son contexte.
   Toute collecte de pièces,
   activation de moyen ou modification du compte demande un accord propre.
3. Préparer prioritairement la clé restreinte selon le §2 et son éventuel
   correctif minimal, sans exécution à ce stade. Toute création de clé exige un accord
   préalable ; elle reste directement entre Stripe, le gestionnaire sécurisé du
   propriétaire et Heroku. Aucun secret dans Git, chat, fichier de rapport,
   argument de commande ou sortie standard. Ne pas copier les credentials CLI.
4. Après autorisation de création, dans **Workbench > Webhooks**, sur le compte
   live confirmé, créer une destination **distincte** nommée par exemple
   `SVL Rails - live - Snapshot`, portée **Your account**, format **Snapshot**,
   version **`2026-08-26.dahlia`** confirmée disponible, URL exacte
   `https://svl-rails-5d3ac84e41ee.herokuapp.com/webhooks/stripe`, avec exclusivement
   `checkout.session.completed` et `checkout.session.async_payment_succeeded`.
   La création peut commencer les livraisons correspondantes du compte même
   lorsque Rails ferme les ventes : prévoir immédiatement la configuration.
   Relire ID, mode live, URL, version et deux événements. Ne pas modifier le
   défaut API global du compte ni choisir Thin, qui demanderait une adaptation
   du traitement `data.object` existant.
   [Création Workbench](https://docs.stripe.com/workbench/event-destinations),
   [formats d'événements](https://docs.stripe.com/events/set-up-events).
5. Avant remplacement du secret, relire les livraisons de la seule destination
   **test principale B8 `we_1UXl8oFUfQMMoBoKgdju35Jz`** : états Delivered,
   Pending ou Failed, éventuelles prochaines tentatives et absence d'obligation
   de rapprochement Rails. Un Event `pending_webhooks` seul ne constitue pas
   l'inventaire des livraisons de cette destination. Relever un résumé expurgé,
   sans resend ni nouvelle émission. Demander ensuite l'autorisation explicite
   de désactiver cet ID test ; seulement après accord, le désactiver et relire
   son état. En cas de livraison métier non rapprochée, arrêter et résoudre
   son traitement avant de poursuivre. Ne pas toucher à l'ancien sandbox exclu.
   [Gestion des destinations](https://docs.stripe.com/workbench/event-destinations#configure-an-existing-event-destination).
6. Après confirmation de cette désactivation et autorisation Heroku distincte,
   le propriétaire relève le secret de **cette destination live** et saisit dans
   **Heroku > svl-rails > Settings > Config Vars** la configuration cohérente du
   §2. Grouper les changements si possible ; garder le switch faux et Basic
   vrai. Remplacer `STRIPE_WEBHOOK_SECRET` par le seul secret live, sans liste,
   variable doublée ou secret issu de `stripe listen`. Tout changement de Config
   Vars provoque une nouvelle release et un redémarrage ; prévoir ce moment
   même sans déploiement de code.
   [Config Vars Heroku](https://devcenter.heroku.com/articles/config-vars).
7. Contrôler ensuite uniquement les présences/types et la configuration effective,
   le compte de la clé, la base, la fermeture des ventes, Basic, l'état web/jobs
   et la destination live. Une livraison live signée ne doit pas être déclarée
   vérifiée sans preuve ; aucune création de Session live, émission synthétique
   ou transaction ne découle de ce contrôle. Les éventuels tests HTTP négatifs
   ou runners de contrôle devront être bornés et autorisés séparément.
8. L'ouverture du checkout, un premier achat légitime, ses emails et sa livraison
   restent un **ticket et une autorisation séparés**. Stripe réserve les
   simulations aux environnements de test ; ne pas utiliser un paiement réel
   synthétique pour « tester » cette préparation.
   [Consignes Stripe](https://docs.stripe.com/testing#how-to-use-test-cards).

## 6. Autorisations explicites à obtenir et arrêt

| Avant chaque création ou modification | Accord explicite à demander |
| --- | --- |
| Toute modification d'identité, pièces, compte bancaire ou moyens de paiement Stripe | Compte `acct_1Ssml1FUfQMMoBoK`, champs/opération précis et propriétaire responsable ; aucune modification globale implicite |
| Création, restriction ou rotation d'une clé | Compte et mode live, usage serveur Rails, type/permissions retenus, conséquences et saisie sécurisée ; aucune révocation d'une clé utilisée ailleurs |
| Correctif éventuel pour `rk_live_` | Périmètre minimal du validateur et qualification test des permissions ; déploiement à approuver séparément |
| Création de destination live | Compte, mode, URL, format Snapshot, version et exactement les deux événements du §5 ; accord limité à cette destination |
| Toute modification de destination existante | ID exact, mode et modification précise ; aucun accord de création ne vaut modification d'une autre destination |
| Saisie/remplacement de Config Vars | **`svl-rails` seulement**, liste de variables du §2, secret live unique, redémarrage accepté, switch faux et Basic vrai |
| Désactivation de la destination test, avant remplacement du secret | **`we_1UXl8oFUfQMMoBoKgdju35Jz` seulement**, tests terminés, livraisons restantes examinées et conséquences acceptées ; pas de suppression implicite ni intervention sur l'ancien sandbox exclu |
| Tout déploiement | SHA relu, cible `svl-rails`, objet et vérifications après déploiement ; aucun déploiement autorisé par B9 |
| Ouverture, Session live, paiement, emails ou traitement de commande | Accords distincts précisant accès, acheteur, produit, montant et destinataires ; hors de cette préparation |

Les opérations de lecture live pourront être autorisées sans droit d'écriture ;
ne pas demander de clé live en conversation. Une validation du présent rapport
**n'autorise pas automatiquement** les actions du tableau : obtenir l'accord
correspondant avant chacune d'elles.

**Seul ce rapport est ajouté au dépôt.** Aucun code applicatif, secret, Config
Var, destination Stripe, déploiement, paiement, checkout ou service tiers
modifié. Aucun commit ni push. Suites Rails non relancées pour cet audit sans
changement de code ; les tests lus sont des preuves de couverture existante,
pas une nouvelle exécution B9. Contrôles documentaires : diff sans espaces
invalides, liens locaux et périmètre du fichier ajouté.

**Rapport et option A validés. La suite autorisée porte uniquement sur la
qualification du compte live en lecture seule et la préparation documentaire.
Obtenir l'accord propre à chaque opération avant toute écriture distante ou
modification applicative.**

## 7. Qualification Dashboard après validation

### Accès et niveau de preuve

Aucun outil de navigateur authentifié au Dashboard Stripe n'est disponible dans
cette session. La recherche d'intégration trouve un plugin Stripe disponible,
mais **non installé et non connecté** ; ses capacités d'accès aux états requis
ne sont donc pas établies. Aucune installation ni nouvelle authentification
n'est effectuée. Les droits CLI test constatés en B9 ne sont pas étendus.

La documentation officielle a été relue pour préparer le contrôle. **Aucune
lecture du Dashboard live n'a été réalisée par l'agent.** Les réponses du
propriétaire ci-dessous sont des constats déclarés par l'opérateur, distincts
des lectures API test précédentes. Elles sont consignées sans refaire les
contrôles déjà réalisés par le propriétaire. Aucune référence de qualification
complète n'est produite par anticipation.

### Relevé fourni par le propriétaire, sans action de modification

Dans le Dashboard, sélectionner le compte `acct_1Ssml1FUfQMMoBoK` et confirmer
le contexte live. Consulter les états et réglages existants ; ne pas soumettre
de pièce, activer de moyen de paiement ou sauvegarder de formulaire.

| Point à relever | État de cette préparation |
| --- | --- |
| Compte exact, contexte live et identité juridique correspondant à SVL | Compte live désigné et informations juridiques visibles conformes à l'exploitation individuelle, selon le propriétaire |
| Paiements réels activés, absence de suspension d'encaissement | `charges_enabled: true` et aucune restriction visible, déclarés par le propriétaire |
| Moyen de paiement Cartes disponible/actif | Activé, vérifié dans le Dashboard par le propriétaire |
| Virements activés et devise de règlement | Banque professionnelle et virements automatiques confirmés ; `payouts_enabled: true`, règlement EUR, selon le propriétaire |
| Informations requises, vérification en cours, restrictions et échéances | `disabled_reason: null` ; tableaux `requirements` fournis vides, dont vérifications en attente et erreurs ; aucune alerte visible déclarée |
| Identité publique, site, contact et libellé bancaire cohérents | Site professionnel correct déclaré ; contacts et libellé bancaire non précisés, à conserver dans les contrôles de présentation avant ouverture |

L'activation des paiements et celle des virements sont deux états distincts.
Si le Dashboard ne donne pas un état ou un champ API, marquer « non visible »
au lieu de supposer sa valeur. Aucun paiement n'est nécessaire pour ce relevé.
[Qualification du compte](https://docs.stripe.com/get-started/account/set-up),
[signification des états Account](https://docs.stripe.com/api/accounts/object).

### Configuration préparée, non appliquée

Le tableau du §2 reste le dossier de configuration. Compte cible connu ;
`card`, version `2026-08-26.dahlia` et hôte Heroku sont les cibles à confirmer.
Minimum préparé à **50 centimes** après déclaration du règlement EUR ; nom réel
de base à vérifier séparément. Les clés et le secret live n'existent pas comme valeurs préparées
dans ce rapport. `STRIPE_LIVE_CONFIGURATION_REFERENCE` reste à établir une
fois les contrôles complets, sans confondre qualification du compte et
qualification de la destination encore non créée.

Matrice de départ pour la future qualification d'une clé restreinte : Checkout
Sessions Write, Payment Intents Read, autres ressources None sauf dépendances
de création inline démontrées nécessaires. Cette matrice est **candidate**,
pas une preuve de permissions suffisantes. Les tests de créations/expirations
en test, la création de clé test et le correctif éventuel demanderont leur
autorisation ; aucune Session live ne sera utilisée pour les qualifier.
[Permissions restreintes](https://docs.stripe.com/keys/restricted-api-keys).

La lecture statique ne révèle à ce stade aucune incompatibilité structurelle
justifiant de renoncer à `rk_live_`. Elle ne certifie pas son fonctionnement.
Aucune création de clé ou destination, désactivation test, modification Heroku,
modification de code, exécution de tests métier ou ouverture supplémentaire
n'est réalisée dans cette suite documentaire.

## 8. Complément — statuts techniques et opérations à autoriser

### Résultat de la qualification manuelle communiquée par le propriétaire

Le propriétaire confirme dans la conversation les sept constats Dashboard du
§7, sur `acct_1Ssml1FUfQMMoBoK` live : informations juridiques de son exploitation
individuelle, site correct, Cartes activées, banque professionnelle, EUR,
virements automatiques et aucune alerte/restriction visible. **Ces constats sont
retenus ; aucune coordonnée bancaire ni information juridique privée n'est
recopiée.** Ils ne constituent pas une lecture indépendante des champs API.

La poursuite autorisée reste la vérification en lecture seule des prérequis
non qualifiés et la préparation minimale. La création de clés ou de destination,
les modifications Heroku, le déploiement et le checkout restent interdits sans
nouvel accord. Le correctif ci-dessous n'est pas implémenté.

### Lecture API effectuée par le propriétaire — qualification achevée

Le propriétaire déclare avoir interrogé en lecture seule **Workbench > Shell >
Accounts > Retrieve**, sur le compte principal `acct_1Ssml1FUfQMMoBoK` en live.
Les résultats suivants sont **ceux qu'il a communiqués**, sans réponse JSON
brute, nouvelle clé ou nouvelle ressource. L'agent ne prétend pas avoir effectué
cette interrogation ou observé directement le Dashboard.

| Champ ou constat | Résultat déclaré par le propriétaire |
| --- | --- |
| Compte interrogé | `acct_1Ssml1FUfQMMoBoK`, principal, live |
| `charges_enabled` | **`true`** |
| `payouts_enabled` | **`true`** |
| `capabilities.card_payments` | **`active`** |
| `capabilities.transfers` | `active` |
| `default_currency` | `eur` |
| `details_submitted` | `true` |
| `requirements.disabled_reason` | `null` |
| `requirements.currently_due` | `[]` |
| `requirements.past_due` | `[]` |
| `requirements.eventually_due` | `[]` |
| `requirements.pending_verification` | `[]` |
| `requirements.errors` | `[]` |
| Dashboard | Aucune restriction visible ; identité juridique et banque professionnelle confirmées |

**La qualification du compte Stripe live est considérée achevée**, conformément
à la décision explicite du propriétaire et à ces constats déclarés. Il n'est
plus demandé de relever à nouveau les statuts d'encaissement ou de virement.
La capacité `transfers` constatée n'ajoute aucun besoin de droit Transfers à la
future clé Rails : le checkout n'appelle pas cette API. La disponibilité du
compte ne qualifie pas automatiquement les permissions d'une clé encore non
créée, une destination encore inexistante, ni une livraison live.
[Shell Stripe](https://docs.stripe.com/workbench/shell),
[champs Account](https://docs.stripe.com/api/accounts/object).

### Faisabilité de la clé restreinte — vérifications statiques nouvelles

Lecture ciblée du code applicatif et du code **installé** de Stripe 19.6.2 :

- Dans `StripeCheckoutRequest::Settings.load`, le seul contrôle de type de clé
  serveur impose actuellement le préfixe `sk_live_`. La modification envisagée
  consiste à accepter également `rk_live_`, avec le même contrôle strict du
  suffixe et aucun élargissement aux clés test. Conserver le nom
  `STRIPE_SECRET_KEY` ; aucune seconde variable de clé n'est nécessaire.
- `Settings.client` passe directement cette valeur à `Stripe::StripeClient`.
  Dans le client installé, la présence de clé est contrôlée, sans exclusion de
  préfixe `rk_` ; `StripeConfiguration` expose la clé comme attribut. La version
  déclarée reste `2026-08-26.dahlia`. Aucun besoin de montée de gem établi.
- Les services de préparation et d'annulation utilisent toujours création,
  lecture et expiration de Checkout Session, puis lecture éventuelle de
  PaymentIntent. Aucun appel direct à `payment_intents.cancel`, aucun besoin
  identifié de gérer les clés, virements ou destinations depuis Rails.

**Conclusion limitée : le correctif applicatif semble localisé au validateur,
avec extension de tests existants. Aucun obstacle structurel ni coût démontré
ne justifie `sk_live_` à ce stade.** Les permissions effectives restent à
qualifier sur la requête exacte, notamment les produits/prix et tarifs de port
inline. Ne pas transformer cette lecture statique en preuve de fonctionnement
d'une clé restreinte.

Plan de validation du futur correctif, **à autoriser avant modification** :

1. Tests locaux avec clés synthétiques : accepter `rk_live_` et `sk_live_`
   valides ; refuser `rk_test_`, `sk_test_`, clés publiques utilisées comme clé
   serveur, valeurs vides ou mal formées. Vérifier switch faux = checkout fermé
   et aucune construction du client pour une configuration refusée.
2. Dans les tests d'intégration existants, vérifier qu'une clé restreinte
   synthétique traverse la factory jusqu'au client simulé et conserve le
   parcours de préparation/paiement/annulation, les snapshots et les contrôles
   webhook live/test. Les transports restent simulés ; aucun fournisseur réel.
3. Qualification séparée des **permissions Stripe réelles en test** : seulement
   sous nouvel accord, utiliser une clé restreinte de test, sur le compte test
   principal explicitement nommé. Exercer le payload exact avec prix/produits
   et port inline, reprise identique/idempotence, lecture et expiration de
   Session, lecture de PaymentIntent si applicable. Garder un compte rendu
   expurgé des seules permissions accordées et erreurs utiles. Aucun trigger,
   rejeu webhook, paiement réel ou mise en route du banc Rails production n'est
   implicitement autorisé. Les effets d'une éventuelle émission de webhook test
   devront être bornés dans cet accord.

Les tests locaux ne prouvent pas les permissions Stripe réelles. Inversement,
un refus sur une création inline ne justifie pas automatiquement une clé
standard : identifier d'abord la permission précise, puis son coût de mise en
œuvre. La matrice candidate reste Checkout Sessions Write, Payment Intents
Read, autres ressources None sauf dépendance démontrée.
[Clés restreintes Stripe](https://docs.stripe.com/keys/restricted-api-keys).

### Configuration minimale prête à renseigner ultérieurement

| Paramètre | Cible préparée / état |
| --- | --- |
| `STRIPE_SECRET_KEY` | Future `rk_live_`, après correctif local et qualification des permissions ; aucune clé créée |
| `STRIPE_PUBLISHABLE_KEY` | `pk_live_` du même compte, requise par le validateur existant ; à fournir directement hors rapport |
| `STRIPE_WEBHOOK_SECRET` | Futur secret de l'unique destination live Rails ; un seul secret actif ; destination test désactivée avant son remplacement |
| `STRIPE_ACCOUNT_ID` | `acct_1Ssml1FUfQMMoBoK` |
| `STRIPE_API_VERSION` | `2026-08-26.dahlia`, cohérente avec la gem et B8 ; choix live à relire lors de création de destination |
| `STRIPE_PAYMENT_METHOD_TYPES` | `card` |
| `STRIPE_MINIMUM_CENTS` | `50`, pour ce parcours EUR réglé par défaut en EUR |
| `APP_HOST` | `svl-rails-5d3ac84e41ee.herokuapp.com`, conservé pour la préparation privée ; aucun changement de domaine |
| `STRIPE_LIVE_CONFIGURATION_REFERENCE` | À attribuer après vérification complète du compte, de la clé et de la destination ; pas de validation anticipée |
| `COMMERCIAL_CHECKOUT_DATABASE` | Nom réel de la base dédiée à vérifier en lecture seule ; aucune URL de connexion à afficher |
| Gardes | `COMMERCIAL_CHECKOUT_ENABLED=false`, `RECIPE_ACCESS_ENABLED=true`, activations sandbox absentes |

Le minimum EUR de 0,50 EUR est documenté par Stripe et cohérent avec la devise
de règlement confirmée par le propriétaire. Aucun prix commercial modifié.
[Minimum Stripe](https://docs.stripe.com/currencies#minimum-and-maximum-charge-amounts).

### Opérations précises à présenter à autorisation, sans exécution

| Étape | Périmètre exact à autoriser avant l'écriture |
| --- | --- |
| 1. Correctif local minimal | Dans `app/services/stripe_checkout_request.rb`, accepter `rk_live_` en plus de `sk_live_`, en gardant le refus test ; adapter les tests d'intégration/support existants et exécuter les contrôles locaux pertinents avec transports simulés. Pas de déploiement ni d'appel Stripe réel |
| 2. Qualification des permissions en test | Après accord distinct sur compte/mode/objets/effets webhook : création ou utilisation d'une clé restreinte **test**, permissions limitées et scénarios exacts décrits ci-dessus ; toute modification de permissions et tout nettoyage d'objet explicités dans cet accord |
| 3. Clé restreinte live | Après réussite de la qualification : création par le propriétaire sur `acct_1Ssml1FUfQMMoBoK` live, permissions exactement retenues et transfert sécurisé ; aucune autre clé modifiée/révoquée |
| 4. Déploiement du correctif | Autorisation distincte du SHA relu sur `svl-rails`, avec checkout fermé et Basic actif ; migrations ou autres changements exclus du périmètre du correctif |
| 5. Destination live | Autoriser uniquement une nouvelle destination Snapshot, compte lui-même, version `2026-08-26.dahlia`, URL et deux événements du §5 ; aucun réglage global Stripe ni destination existante modifié |
| 6. Désactivation test avant secret live | Après inventaire des livraisons restantes : autoriser uniquement la désactivation de `we_1UXl8oFUfQMMoBoKgdju35Jz`, puis relire son état ; ancien sandbox exclu intact |
| 7. Configuration Heroku | Autoriser uniquement les paramètres du tableau sur `svl-rails`, nouveau secret live unique et redémarrage associé ; switch faux, Basic vrai. Cette étape exige la désactivation test confirmée et le correctif compatible déployé |

La qualification du compte est achevée sur déclaration du propriétaire ; les
étapes 3 à 7 restent conditionnées à la qualification des permissions de la
clé et aux autres prérequis correspondants. La prochaine écriture
proposée est donc **le correctif local et ses tests simulés seulement** ; aucun
accord sur cette étape ne vaudra accord sur les autres lignes. L'ouverture du
checkout, la création d'une Session live et le paiement restent hors périmètre.

Seul le présent rapport est complété. Pas de code modifié, clé ou destination
créée, destination test désactivée, configuration Heroku modifiée, déploiement,
session live, paiement ou ouverture. Les suites de tests ne sont pas exécutées
pendant cette préparation en lecture seule ; le plan de test n'est pas un
résultat de test.

## 9. Proposition exacte du correctif pour clé restreinte — autorisée, résultats au §10

### Périmètre de modification proposé

**Trois fichiers existants**, puis mise à jour des résultats dans ce rapport :

| Fichier | Changement prévu |
| --- | --- |
| `app/services/stripe_checkout_request.rb` | Une seule condition de `Settings.load` : accepter les deux préfixes serveur live `sk_live_` et `rk_live_`, en conservant les ancres et le suffixe alphanumérique obligatoire |
| `test/support/commercial_checkout_live.rb` | Utiliser une clé `rk_live_` **synthétique** dans le support existant pour exercer les scénarios commerciaux déjà couverts avec le client simulé |
| `test/integration/commercial_checkout_live_test.rb` | Ajouter les cas de validation et de refus décrits ci-dessous, dont la compatibilité explicite avec `sk_live_` ; conserver les scénarios existants |

Changement applicatif proposé puis autorisé, **appliqué localement au §10** :

```diff
-config.secret_key.to_s.match?(/\Ask_live_[A-Za-z0-9]+\z/)
+config.secret_key.to_s.match?(/\A(?:sk|rk)_live_[A-Za-z0-9]+\z/)
```

Le nom `STRIPE_SECRET_KEY` reste le point de configuration serveur. L'initialiseur,
le client officiel, les paramètres Checkout et les snapshots restent ceux du
parcours existant. Aucun fichier de configuration secret, migration, nouveau
service, route, moyen de paiement, variable de coexistence ou changement de gem
n'est requis par cette proposition. L'acceptation du préfixe ne constitue ni
une preuve d'appartenance de clé ni une validation de ses permissions.

### Tests locaux nécessaires pour accepter le correctif

| Vérification | Résultat attendu avec clés synthétiques et transports simulés |
| --- | --- |
| Configuration complète avec `rk_live_` | Qualification locale acceptée ; mode et compte historisés comme pour `sk_live_` ; clé transmise intacte au client simulé lors du paiement demandé dans le test |
| Compatibilité `sk_live_` | Toujours acceptée avec configuration complète, sans en faire le choix recommandé |
| Clés interdites ou mal formées | Refus de `rk_test_`, `sk_test_`, clés publiques, chaîne vide, préfixe sans suffixe, mauvais préfixe, espaces ou caractères de contrôle ; aucun client Stripe construit |
| Garde commerciale | Switch absent, faux ou différent de `true` : création et paiement refusés même avec `rk_live_` ; configuration incomplète et bases sandbox toujours refusées |
| Parcours existant avec `rk_live_` synthétique | Préparation, émission simulée, reprise avec même clé d'idempotence, expiration/annulation simulée et traitement webhook conservent leurs garanties |
| Webhooks et fermeture | Signature requise, événement ou session test refusés pour une génération live ; paiement tardif live toujours rapproché après fermeture ; rejeu sans doublon |
| Confidentialité | Clé synthétique absente des payloads, snapshots persistés et réponses HTTP contrôlés ; aucune erreur ne révèle la valeur |

Réutiliser les tests existants pour les scénarios complets plutôt que les
dupliquer. Le support continue de restaurer les ENV et la configuration Rails
après chaque test ; le mode production est simulé uniquement dans le runtime
de test, avec PostgreSQL de test et interdiction réseau fournisseur existante.
Les seules écritures autorisées par cette future phase seraient les fichiers
annoncés, les données locales de test et leurs résultats expurgés.

Exécution ciblée proposée après accord :

```sh
PARALLEL_WORKERS=1 bin/rails test \
  test/integration/commercial_checkout_live_test.rb \
  test/integration/commercial_checkout_webhook_test.rb \
  test/integration/stripe_webhooks_test.rb \
  test/services/stripe_checkout_request_test.rb \
  test/services/prepare_stripe_checkout_session_test.rb \
  test/services/commercial_checkout_test.rb
```

Compléter par RuboCop sur les trois fichiers Ruby modifiés et `git diff --check`.
Les résultats et le diff seront présentés avant toute proposition de déploiement.
Ces contrôles étaient non exécutés lors de la proposition ; leur exécution
autorisée et leurs résultats sont désormais consignés au §10.

### Qualification future des permissions du Checkout hébergé

Cette phase nécessite une **autorisation séparée**, après le correctif local :

1. Le propriétaire choisit le **mode test du compte principal**
   `acct_1Ssml1FUfQMMoBoK`, crée ou désigne une clé `rk_test_` exclusivement
   dédiée à la qualification et la fournit hors conversation. L'ancien sandbox
   exclu reste hors périmètre. Définir avant exécution les objets autorisés et
   les effets éventuels sur les destinations test existantes.
2. Point de départ : **Checkout Sessions Write**, **Payment Intents Read**,
   autres ressources **None**. La portée reste le compte lui-même, sans
   permissions Connect. Ce sont des permissions candidates, pas encore certifiées.
3. Depuis un processus local de qualification isolé, employer la gem 19.6.2 et
   le payload exact du builder existant avec données synthétiques autorisées :
   mode `payment`, carte seule, EUR, `price_data.product_data`,
   `shipping_rate_data`, métadonnées, retours HTTPS et version
   `2026-08-26.dahlia`. Utiliser directement le SDK avec `rk_test_` pour cette
   qualification : **le validateur public Rails continue de refuser les clés
   test**, sans contournement en production ni activation Heroku.
4. Sous cet accord test uniquement, vérifier création d'une Session non payée,
   reprise identique avec même clé d'idempotence, récupération, expiration et
   récupération de contrôle. Qualifier également la lecture d'un PaymentIntent
   de test explicitement désigné si disponible ; sinon noter cette permission
   comme non encore exercée. Cette séquence ne nécessite ni confirmation de
   paiement ni accès au checkout live. Tout scénario de paiement simulé resterait
   soumis à un accord test supplémentaire explicite.
5. Si Stripe refuse un appel, conserver seulement type/code d'erreur, permission
   demandée et opération concernée. Examiner les dépendances des créations inline
   (Products, Prices, Shipping Rates, notamment) et n'ajouter que le droit
   démontré nécessaire, après accord si ce droit dépasse le périmètre autorisé.
   Ne pas remplacer les prix inline par un catalogue Stripe ni élargir toutes
   les permissions pour faire passer le test.
6. Relever la matrice finale et sa preuve par opération ; vérifier que les
   droits de gestion des destinations, clés, compte, virements, transferts,
   remboursements et Billing restent absents. Aucun appel sensible interdit
   n'est nécessaire pour vérifier son absence dans la matrice Dashboard.
   Toute suppression/nettoyage d'objet de test exige également son périmètre
   d'autorisation ; un échec ou timeout de création ne doit pas provoquer une
   nouvelle création non rapprochée avec une nouvelle clé d'idempotence.

Cette méthode teste les contraintes du serveur Stripe, que les doubles locaux
ne peuvent pas prouver. Les références officielles décrivent les permissions
restreintes et les opérations utilisées, sans certifier à elles seules la
matrice de ce payload particulier :
[clés restreintes](https://docs.stripe.com/keys/restricted-api-keys),
[création Checkout](https://docs.stripe.com/api/checkout/sessions/create),
[expiration](https://docs.stripe.com/api/checkout/sessions/expire),
[lecture PaymentIntent](https://docs.stripe.com/api/payment_intents/retrieve).

**Demande d'autorisation à présenter : réaliser seulement le correctif local
sur les trois fichiers annoncés et ses tests simulés, puis documenter les
résultats.** Aucun accord pour créer une clé, une Session de test ou une autre
ressource Stripe n'en découle. Clé live, destination live, désactivation test,
Heroku, déploiement et ouverture restent des accords ultérieurs distincts.

À la remise de cette proposition, seul B9 a été complété. La qualification du
compte est clôturée sur déclaration du propriétaire ; le correctif et les deux
niveaux de tests proposés restent non exécutés. Aucun paiement déclenché,
aucune configuration distante changée et aucun checkout ouvert par l'agent.

## 10. Correctif local autorisé — réalisation et résultats

Le propriétaire autorise explicitement le correctif sur les **trois fichiers
nommés au §9**, les tests ciblés, RuboCop et la mise à jour de B9. Aucun accord
de création de ressource Stripe, modification Heroku, déploiement, paiement,
ouverture ou commit n'est donné. Ce périmètre est respecté.

### Diff synthétique constaté

| Fichier | Modification réalisée |
| --- | --- |
| `app/services/stripe_checkout_request.rb` | Une ligne : le contrôle serveur passe de `\Ask_live_[A-Za-z0-9]+\z` à `\A(?:sk\|rk)_live_[A-Za-z0-9]+\z` ; ancres, suffixe obligatoire et tous les autres contrôles restent identiques |
| `test/support/commercial_checkout_live.rb` | Une ligne : le préfixe de la clé serveur synthétique devient `rk_live_` ; client simulé et interdiction réseau fournisseur conservés |
| `test/integration/commercial_checkout_live_test.rb` | Un nouveau test d'acceptation `rk_live_`/`sk_live_` et d'égalité des settings sans construction du client ; extension de deux tests existants pour les gardes et clés interdites |

Diff Ruby total : **3 fichiers, 31 insertions et 12 suppressions**. La seule
modification applicative est le contrôle de préfixe ci-dessus ; aucune nouvelle
abstraction, migration, gem ou configuration. L'initialiseur conserve le nom
`STRIPE_SECRET_KEY`. Les services de paiement/annulation, le contrôleur webhook,
le traitement des événements et la garde commerciale ne sont pas modifiés.

### Vérifications réalisées et limites

| Vérification exécutée | Résultat constaté |
| --- | --- |
| Suite ciblée des six fichiers exactement prévus au §9 | **93 tests, 1 025 assertions, 0 échec, 0 erreur, 0 skip** ; seed `44713`, durée environ 13 s, code de sortie 0 |
| RuboCop sur les trois fichiers autorisés, cache désactivé | **3 fichiers inspectés, aucune infraction**, code de sortie 0 |
| `git diff --check` | Conforme |
| Périmètre du diff | Uniquement les trois fichiers Ruby autorisés et le présent rapport ; aucun autre fichier suivi modifié |

La suite ciblée est exécutée avec `RAILS_ENV=test`,
`DATABASE_URL=postgresql:///svlrails_test` et `PARALLEL_WORKERS=1` pour cibler
explicitement la base **locale de test**. Première tentative bloquée avant les
tests par les sockets PostgreSQL interdites dans le sandbox ; relance avec
permission locale, sans modification de code intermédiaire, puis réussite.
Les logs de vérification sont sous `/tmp/svl-ticket22e2b9/targeted.log` et
`rubocop.log` ; seuls résultats et diagnostics nécessaires ont été présentés.
Ce ne sont pas des logs d'application Heroku ou des preuves de droits API live.

Garanties particulièrement exercées :

- Avec clé `rk_live_` synthétique et reste de configuration valide, switch
  **absent, `false`, `TRUE` ou `1`** : bouton Commander désactivé ; GET checkout
  et POST de recherche, devis, confirmation, création, préparation, paiement
  et annulation refusés en **403**. Comptages commande/tentatives/jobs inchangés,
  aucun client Stripe construit. Seul le littéral `true` reste admissible dans
  le runtime production simulé du test.
- `rk_live_` et `sk_live_` synthétiques valides donnent les mêmes settings,
  sans construction de client à leur seule qualification. Les scénarios
  existants utilisent désormais la clé restreinte synthétique ; la factory
  vérifie qu'elle reçoit exactement cette valeur, avec transports simulés.
- Refus des clés test et publiques, préfixes sans suffixe, mauvais préfixe,
  ponctuation, espaces et fin de ligne ; aucun client construit. Les autres
  validations de host, compte, référence, version, moyens, minimum, secret
  webhook et base restent exercées par les tests existants.
- Préparation, émission simulée, reprise/idempotence, annulation et paiement
  tardif restent couverts. Signature webhook exigée, modes événement/session
  test refusés pour génération live, contrôles génération/montant/devise,
  incidents et déduplication conservés. Fermeture des ventes sans interruption
  du rapprochement d'un paiement live déjà émis simulé : test réussi.
- Les clés synthétiques restent absentes du payload et du snapshot persistés
  dans le scénario existant. Les valeurs d'environnement et de configuration
  modifiées par le support de test sont restaurées à son teardown.

Les termes « live », « paiement » ou « session » des scénarios désignent ici
des données synthétiques et des doubles de transport. **Aucun appel réel à
Stripe ni création de Session distante, clé, destination ou autre ressource.**
Les statuts du compte live restent les constats déclarés par le propriétaire.
La suite intégrale et les tests système ne sont pas relancés : les contrôles
ciblés demandés sont réussis et aucun problème nouveau ne justifie leur extension.

### État final et arrêt

Le correctif local permet l'utilisation d'une clé restreinte live au niveau du
validateur Rails. **Il ne prouve pas les permissions d'une future clé réelle.**
La qualification test distincte des permissions décrite au §9 reste à autoriser,
notamment pour les produits/prix et tarifs de port inline. Aucun recours à une
clé standard n'est justifié par le résultat local.

Aucune modification de Heroku, destination test, ancien sandbox exclu, secret,
autre application, configuration de développement ou code hors périmètre.
Aucun déploiement, paiement réel, ouverture commerciale, commit ou push.
La dernière fermeture distante constatée reste celle du prévol ; elle n'a pas
été modifiée ni resondée pendant ce correctif local. **Arrêt après les
vérifications et la mise à jour du présent rapport, conformément à l'accord.**

## 11. Commit local et préparation de la qualification réelle en test

### Périmètre du commit autorisé

Uniquement `app/services/stripe_checkout_request.rb`,
`test/support/commercial_checkout_live.rb`,
`test/integration/commercial_checkout_live_test.rb` et le présent rapport.
Message prévu : `Accept restricted live Stripe keys and document B9 preflight`.
Les 93 tests et RuboCop ont été validés par le propriétaire ; aucune nouvelle
modification Ruby depuis ces vérifications. SHA du commit à fournir dans la
remise, sans push ni déploiement. Les interdictions de commit des étapes
précédentes sont levées uniquement pour ce périmètre explicitement autorisé.

### Création manuelle guidée — aucune création par l'agent

1. Dans le Dashboard Stripe, sélectionner **`acct_1Ssml1FUfQMMoBoK`**, puis son
   **mode test**. Ne pas sélectionner le sandbox exclu ni un autre compte.
2. Ouvrir **Développeurs / Workbench > Clés API**, puis **Créer une clé
   restreinte**. Partir de zéro permission et nommer la clé, par exemple
   `SVL Rails - B9 - permissions test`.
3. Pour le **compte lui-même**, choisir **Checkout Sessions : Write** et
   **Payment Intents : Read**. Laisser les autres ressources à **None** et
   les droits de comptes connectés désactivés. Write inclut Read sur la même
   ressource. Si Stripe impose une dépendance ou un choix supplémentaire,
   relever son libellé avant d'élargir les droits.
4. Vérifier une dernière fois compte, mode et matrice, puis créer soi-même la
   clé et terminer la vérification Stripe demandée. Vérifier son préfixe
   **`rk_test_`**. Si le Dashboard propose une clé live ou un autre préfixe,
   arrêter cette création et vérifier le contexte.
5. Conserver la valeur dans le gestionnaire de secrets personnel. Ne transmettre
   dans la conversation que **« clé créée sur le bon compte en test, avec les
   deux permissions candidates »**, et les éventuelles dépendances affichées.
   Aucune valeur de clé, capture contenant la clé ou sortie JSON brute.

La saisie masquée initialement proposée est **remplacée sur instruction du
propriétaire** par la variable dédiée `STRIPE_B9_TEST_KEY` dans son `.env` local
existant. Le §12 décrit le script préparé et les contrôles Git du fichier.
Aucun raccordement de cette clé aux variables Stripe habituelles ni à Heroku.
[Procédure Stripe pour clés restreintes](https://docs.stripe.com/keys/restricted-api-keys).

**Les instructions ci-dessus guident une action future du propriétaire. Aucune
clé n'a été créée par l'agent et la création manuelle n'est pas présumée faite.**

### Réutilisation et données prévues

Le banc `script/stripe_sandbox.rb` n'est pas adapté tel quel : sa garde exige
`sk_test_`, et `StripeSandboxBench#verified_client!` lit Account et Balance.
Ces droits ne sont pas nécessaires à la clé runtime Checkout. **Ne pas modifier
ce banc ni élargir la clé pour le satisfaire.**

Réutiliser `StripeCheckoutRequest.build`, les fixtures de construction de
`test/support/stripe_checkout_preparation_helpers.rb` et la gem Stripe 19.6.2.
Un script de qualification **ponctuel, local et hors code applicatif**, à
préparer avant l'autorisation d'exécution, produira le payload du builder sur
la seule base `svlrails_test`. Les données locales synthétiques seront créées
et le payload détaché dans une transaction ensuite annulée, **avant tout appel
réseau**. Aucun contrôleur public, worker, email ou service de livraison réel
ne sera sollicité.

Scénario minimal proposé : une ligne, quantité **1**, prix **1 750 centimes**,
port Home **890 centimes**, sans promotion, total **2 640 centimes EUR**. Il
s'agit de paramètres synthétiques de recette déjà supportés par le helper,
pas d'une modification de catalogue. Moyens explicitement `card`, version API
**`2026-08-26.dahlia`**, prix/produit et tarif de port **inline**, options fiscales
et de récupération du builder conservées. Les données de contact restent
synthétiques ; les URL de retour ne sont pas visitées.

Les settings injectés du builder serviront à produire la forme du payload
commercial avec `payment_method_types: ["card"]`. Ils ne qualifient pas une
configuration live et ne sont pas persistés comme une génération de production.
Le **mode distant reste exclusivement test**, imposé par `rk_test_`, puis vérifié
sur chaque Session retournée (`livemode: false`, ID `cs_test_`). La provenance
du compte est vérifiée dans le Dashboard par le propriétaire ; aucun droit
Account/Balance supplémentaire n'est demandé à cette clé.

### Objets Stripe et appels à autoriser ultérieurement

Objets attendus après une création réussie : **une Checkout Session test**,
avec **un Product, un Price et un Shipping Rate** produits par les paramètres
inline. Aucune création explicite de Customer, PaymentMethod, PaymentIntent,
destination, promotion, abonnement ou moyen de paiement. Stripe peut créer
des objets internes selon le cycle Checkout ; relever notamment la présence
ou l'absence de PaymentIntent, sans supposer qu'une création de Session suffit
à le produire. Aucun paiement ni confirmation prévu.

| Ordre | Appel API, sous future autorisation uniquement | Effet / preuve attendue |
| --- | --- | --- |
| 1 | `POST /v1/checkout/sessions` | Une Session test et ses objets inline, non payée ; clé d'idempotence dédiée, corps exact du builder |
| 2 | Même POST, même corps et **même clé d'idempotence** | Même ID Session ; aucune deuxième création intentionnelle |
| 3 | `GET /v1/checkout/sessions/{id}` | Vérifier ID, `livemode: false`, montant 2640, EUR, mode payment, statut `open` / `unpaid` et métadonnées attendues |
| 4 | `POST /v1/checkout/sessions/{id}/expire` | Rendre cette seule Session non payable, sans confirmation ; clé d'idempotence dédiée à l'expiration |
| 5 | `GET /v1/checkout/sessions/{id}` | Constater `expired` et `unpaid`, identité et montant inchangés |
| 6, si objet disponible | `GET /v1/payment_intents/{id}` | Tester Payment Intents Read sur un objet **test explicitement désigné**, par exemple issu d'un essai B8 antérieur dans le même compte ; aucune modification |

**Périmètre ultérieurement resserré par le propriétaire au §12 : cinq appels
seulement. La lecture facultative de PaymentIntent ci-dessus n'est pas retenue.**

Soit **cinq requêtes planifiées** pour une création complète, plus au maximum
une lecture de PaymentIntent existant. Si la nouvelle Session référence un
PaymentIntent, cette référence test peut servir à la sixième requête. Sinon
le propriétaire désigne un ancien objet test dans le Dashboard, sans partager
de données financières. Si aucun objet n'est disponible, marquer **Payment
Intents Read non exercé**, sans créer ou confirmer un paiement pour compléter
le contrôle. Ne pas prendre un 404 sur un ID inventé pour une preuve de lecture.

Les appels utiliseront la gem, `stripe_version: "2026-08-26.dahlia"`, sans
en-tête Connect, sans listener ou trigger CLI et sans retries automatiques.
En cas de timeout, conserver corps et clé d'idempotence pour rapprochement ;
pas de nouvelle clé de création ou tentative supplémentaire non autorisée.
En cas de refus de permission, arrêter et présenter le droit précis demandé
avant tout élargissement ou nouvel essai. La matrice reste **candidate** tant
que les appels correspondants ne réussissent pas.
[Idempotence](https://docs.stripe.com/api/idempotent_requests),
[création](https://docs.stripe.com/api/checkout/sessions/create),
[lecture Session](https://docs.stripe.com/api/checkout/sessions/retrieve),
[expiration](https://docs.stripe.com/api/checkout/sessions/expire),
[lecture PaymentIntent](https://docs.stripe.com/api/payment_intents/retrieve).

### Effets éventuels et bornes de la future autorisation

- Les objets de test persistent dans Stripe ; la transaction SQL locale ne les
  efface pas. Aucune suppression, archivage de produit, révocation de clé ou
  autre nettoyage implicite. La Session sera expirée par l'étape prévue.
- Création inline et expiration peuvent générer des événements techniques
  (`product.created`, `price.created`, `checkout.session.expired`, etc.). La
  destination principale B8 ne souscrit qu'à completion et async success lors
  de sa dernière lecture ; **ces deux événements ne sont pas attendus sans
  paiement/confirmation**. D'autres destinations pourraient recevoir des
  événements si leurs abonnements les couvrent : relire l'inventaire test avec
  l'accès opérateur existant ou dans le Dashboard avant émission, sans ajouter
  de permissions de gestion de webhooks à la clé candidate.
- Aucun navigateur Checkout ouvert, aucune carte saisie, aucun POST de
  confirmation ou de paiement, aucun email manuel/reçu demandé, aucun
  rapprochement de commande Heroku, aucune action sur les livraisons B8 déjà
  en attente. Ne pas toucher à l'ancien sandbox exclu.
- Seuls ID techniques, modes, montants synthétiques, états et résultats de
  permission seront conservés ; pas de clé, URL de session complète, en-tête
  de signature, payload brut ou erreur SDK brute dans les preuves.

**Accord futur à demander après création manuelle et confirmation de la clé :**
autoriser une seule qualification sur ce compte en test, les cinq appels et
objets ci-dessus, plus la lecture facultative d'un PaymentIntent test désigné,
les seuls effets automatiques listés et les données locales de test annulées.
Toute permission supplémentaire, reprise après échec ou autre objet sort de
ce périmètre et doit être présenté avant exécution. Aucun de ces appels n'est
exécuté pendant la préparation du commit et de cette procédure.

## 12. Script éphémère préparé — clé dédiée dans le `.env` existant

### Instructions définitives et contrôles réalisés

Le propriétaire déclare avoir créé lui-même la clé restreinte test nommée
`SVL Rails - B9 - permissions test`, sur `acct_1Ssml1FUfQMMoBoK`, avec uniquement
Checkout Sessions Write, Payment Intents Read et aucun accès Connect. La valeur
reste dans son gestionnaire de secrets ; l'agent ne l'a pas consultée.

Sa dernière instruction remplace la saisie masquée par **`STRIPE_B9_TEST_KEY`
dans le `.env` local existant**, exclusivement pour le script ponctuel. Le
contenu de `.env` n'a pas été lu ou affiché pendant la préparation, et le fichier
n'a pas été modifié par l'agent. Vérifications réelles :

- `git check-ignore -v -- .env` : ignoré par **`.gitignore:11:/.env*`**.
- `git ls-files --error-unmatch -- .env` : aucun fichier suivi sous ce nom.
- Le script répète ces contrôles avant son démarrage ; si le fichier n'est
  plus ignoré ou devient suivi, il s'arrête avant lecture de configuration.

Le propriétaire pourra renseigner lui-même cette variable dans son fichier
ignoré. Aucun secret en argument, dans la conversation, un rapport, une sortie,
un fichier de preuve ou une Config Var. Le script ne fait jamais d'affectation
de la clé à `STRIPE_SECRET_KEY`, `Stripe.api_key` ou à la configuration Stripe
Rails. Après chargement, la variable dédiée est retirée de l'environnement du
processus avant les sous-commandes ; la clé reste dans une variable Ruby locale
et dans le client SDK dédié. Les sous-commandes excluent également cette
variable de leur environnement.

### Fichiers locaux, sans mécanisme permanent

Script : **`/tmp/svl-ticket22e2b9/qualify_restricted_key.rb`**.
Tests éphémères : `/tmp/svl-ticket22e2b9/qualify_restricted_key_test.rb`.
Empreinte SHA-256 du script préparé :
`4a07784e299166fc7246d9e4190296654cba7567b50e23fbc2cf9e6c80085b55`.

Il réutilise `StripeCheckoutRequest.build`, le helper de construction existant
et Stripe Ruby **19.6.2**, sans modification applicative. La construction
s'effectue dans `svlrails_test`, dans une transaction annulée avant le réseau.
Les comptages Product/Order/OrderItem sont comparés avant/après ; aucune ligne
de recette n'est conservée. Les séquences PostgreSQL peuvent avancer lors de
ces insertions annulées. Aucun serveur web, worker ou expéditeur d'email n'est
démarré. Le switch commercial du processus local est imposé à `false` ; aucune
configuration distante n'est changée.

Deux modes seulement :

- Sans argument ou **`--check`** : contrôle local, **sans chargement du vrai
  `.env` et sans appel Stripe ou Heroku**. Le builder donne 1 750 + 890 =
  **2 640 centimes EUR**, carte seule, une ligne, produit/prix et port inline.
- **`--execute`**, uniquement après nouvel accord explicite : charge le `.env`
  existant dans ce processus de test, exige une clé `rk_test_` dans la variable
  dédiée, exécute les précontrôles ci-dessous puis les cinq appels. Ce mode
  n'a pas été exécuté pendant la préparation.

Le client dédié utilise `https://api.stripe.com`, TLS vérifié, version
`2026-08-26.dahlia`, sans compte connecté, avec **zéro retry SDK et Net::HTTP** et sans
télémétrie. Les changements de timeout/retry sont limités à cette instance,
sans modification de `Stripe.config` ni des clés habituelles Rails.

### Précontrôles futurs, tous soumis à l'accord avant appel réel

Avec l'authentification opérateur CLI déjà existante, sans utiliser la clé
candidate pour lui ajouter des droits d'administration :

1. `stripe whoami --format json` : compte principal exact, mode test et unique
   autorisation limitée à test.
2. GET `/v1/account` : identité `acct_1Ssml1FUfQMMoBoK` identique.
3. GET `/v1/webhook_endpoints?limit=100` et
   `/v2/core/event_destinations?limit=100` : inventaires complets, sans page
   restante ; seule la destination B8 attendue activée, mode test, URL/version
   connues et les deux seuls événements completion/async success. Tout autre
   contexte, abonnement actif ou inventaire incomplet arrête le script pour
   réexamen, sans modification de destination ni renvoi.
4. Lire uniquement les deux Config Vars **non secrètes** de `svl-rails` :
   `COMMERCIAL_CHECKOUT_ENABLED=false` et `RECIPE_ACCESS_ENABLED=true`.
   Toute discordance arrête le script ; aucun correctif Heroku automatique.

Toutes les sorties des sous-commandes sont capturées avant filtrage. Elles
n'émettent que le résultat des contrôles et les identifiants techniques retenus.
La provenance de la **clé candidate** reste la déclaration du propriétaire
dans son Dashboard ; le contexte de l'autre accès CLI ne démontre pas à lui
seul l'appartenance d'une clé collée depuis un autre compte. Le préfixe test
est contrôlé et chaque Session devra ensuite être `livemode: false` / `cs_test_`.

### Les cinq appels du scénario à autoriser

1. **POST `/v1/checkout/sessions`**, payload du builder, produit synthétique à
   17,50 €, Home à 8,90 €, total 26,40 €, carte seule. Une clé d'idempotence
   dédiée est enregistrée avant cet appel.
2. **Même POST**, avec paramètres et clé d'idempotence strictement identiques ;
   exigence du même ID Session.
3. **GET de cette Session** : test, EUR, total 2640, métadonnées et référence
   conformes, état `open` / `unpaid`.
4. **POST d'expiration de cette seule Session**, avec sa propre clé
   d'idempotence ; aucune confirmation de paiement.
5. **GET final de la même Session** : `expired` / `unpaid`, identité et montant
   inchangés.

Le nombre de requêtes SDK est borné à cinq en cas de réussite complète. Aucun
GET PaymentIntent, création de PaymentIntent explicite, confirmation, carte,
ouverture d'URL Checkout, trigger ou resend. **Payment Intents Read restera
non exercé par ce scénario resserré**, même si le droit est configuré.

Objets Stripe de test attendus : une Checkout Session, et les objets
Product/Price/Shipping Rate issus des paramètres inline. Ils persistent dans
Stripe après expiration ; aucun nettoyage implicite. Des événements techniques
de création/expiration peuvent être générés automatiquement. Les deux événements
de paiement abonnés par B8 ne sont pas attendus sans confirmation ; le contrôle
des destinations précède donc toute émission. Aucun changement de l'ancien
sandbox exclu ou d'autres applications.

Un refus ou timeout ne prouve pas l'absence d'objet créé, notamment inline.
Tout rapprochement supplémentaire après l'arrêt sera présenté avant nouvel
appel ; aucune nouvelle tentative de création n'est lancée automatiquement.

Les réponses SDK sont réduites à ID Session test, mode, statuts, montant et
devise. Au premier refus, arrêt immédiat : HTTP/code Stripe et nom de permission
`rak_…` extrait s'il est fourni, sans message SDK brut susceptible d'inclure la
clé. Si Stripe ne précise pas le droit sous cette forme, aucune permission
n'est devinée ou élargie ; diagnostic complémentaire et accord nécessaires.
Aucune expiration de nettoyage automatique après un échec antérieur : la
Session éventuelle reste à rapprocher et son ID connu est conservé.

Un petit état non secret, **hors dépôt et mode 0600**, est créé exclusivement
avant le premier POST : `/tmp/svl-ticket22e2b9/restricted-qualification-state.json`.
Il conserve étape, clés d'idempotence, digest et états/ID filtrés, sans clé API,
payload ni URL Checkout. Sa présence bloque tout second lancement, y compris
après erreur ou timeout. Aucun marqueur d'exécution réelle n'existe à la remise.

### Validation locale réalisée et demande d'accord

- Syntaxe Ruby : conforme.
- Mode `--check` : **réussi**, builder réel, montant 2640 et rollback vérifié.
- Tests éphémères : **10 tests, 102 assertions, 0 échec, 0 erreur, 0 skip**.
  HTTP bloqué pour construction et scénario, sous-commandes CLI simulées pour
  les précontrôles. Vérifiés : cinq appels, répétition identique, arrêt à chaque
  étape en erreur, secret/URL synthétiques exclus des preuves, réponse live ou
  mauvais montant refusés, marqueur empêchant un second lancement, client isolé,
  contexte CLI live et pagination restante refusés ; retries SDK et Net::HTTP
  désactivés sur le seul client dédié.
- Accès PostgreSQL local : relances avec permission nécessaires à cause des
  sockets bloquées dans le sandbox. Les premiers tests ont révélé une conversion
  superficielle des objets Stripe imbriqués ; passage à `to_hash` récursif dans
  le script éphémère, puis validation finale réussie. Aucun correctif applicatif.

Logs des seuls tests locaux : `/tmp/svl-ticket22e2b9/script-offline-tests.log`.
Le `.env` réel et la clé dédiée n'ont pas été chargés par ces tests. Aucun
appel Stripe ou Heroku réel n'est effectué dans cette préparation. Seul B9
est complété dans le dépôt ; le commit local `3803eb9` reste inchangé, sans
nouveau commit, push ni déploiement.

**Autorisation à demander :** les précontrôles réels en lecture seule ci-dessus,
puis, s'ils sont conformes, une seule exécution des cinq appels avec la clé
test dédiée, les seuls objets inline et effets automatiques décrits. Aucun
élargissement de permission, reprise après erreur, nettoyage ou autre appel
n'en découle. Après réponse du propriétaire et disponibilité de la variable
locale, le lancement serait `bundle exec ruby
/tmp/svl-ticket22e2b9/qualify_restricted_key.rb --execute` ; **ne pas lancer ce
mode avant cet accord**.

## 13. Exécution réelle autorisée — arrêt au précontrôle des destinations

### Autorisation et lancement unique

Le propriétaire autorise explicitement les précontrôles réels en lecture seule
puis les cinq appels test du §12 **uniquement si tous les précontrôles sont
conformes**. Il confirme avoir renseigné lui-même `STRIPE_B9_TEST_KEY` dans le
`.env` local ignoré. Il exige l'arrêt sans nouvelle tentative en cas de refus,
discordance, timeout ou résultat inattendu.

Contrôles locaux immédiatement avant lancement :

- `.env` toujours ignoré par `/.env*` et non suivi par Git ; son contenu n'est
  pas consulté par l'agent. Le script charge les valeurs en mémoire comme
  autorisé, sans les afficher.
- SHA-256 identique au script préparé au §12 :
  `4a07784e299166fc7246d9e4190296654cba7567b50e23fbc2cf9e6c80085b55`.
- Syntaxe Ruby conforme ; absence du marqueur d'exécution du scénario.
- Aucun changement applicatif depuis le commit local `3803eb9`.

Un marqueur de **lancement unique** supplémentaire, non secret et mode 0600,
est écrit avant l'invocation pour tracer aussi un arrêt préalable au premier
POST. Une seule invocation de `--execute` a lieu :
**04/11/2026, 12:46:20.770–12:46:26.107, Paris**. Réponses capturées avant
affichage ; aucune sortie non filtrée ou erreur brute n'est transmise.

### Résultat constaté et contrôles franchis

| Élément | Résultat réel |
| --- | --- |
| Nombre d'invocations de `--execute` | **1** |
| Code de sortie du script | **1** |
| État filtré | `stopped` |
| Code d'arrêt | **`other_active_destinations_review_required`** |
| Type de contrôle | `B9Stop`, garde locale de prévol ; pas une erreur de permission de la clé candidate |
| `network_scenario_started` | **`false`** |
| Marqueur `restricted-qualification-state.json` | **Absent** après l'arrêt |
| Appels du scénario de qualification | **0 sur 5** |

L'intégrité inchangée et l'ordre des gardes du script établissent que les
contrôles suivants ont été franchis avant ce code d'arrêt : contexte CLI du
compte `acct_1Ssml1FUfQMMoBoK` en test, une seule autorisation limitée au test,
identité du GET `/v1/account` identique et inventaires v1/v2 sans pagination
restante. Ces constats sont déduits de la branche atteinte du script vérifié,
pas d'une réponse brute reproduite dans le rapport.

La garde qui échoue exige simultanément :

```text
nombre de destinations v1 enabled == 1
ET aucune destination v2 enabled
```

Le résultat signifie donc **un nombre de destinations v1 activées différent
de un et/ou au moins une destination v2 activée**. Il ne permet pas de trancher
entre ces causes. Il ne prouve ni une destination indésirable ni un défaut
Stripe : une correspondance éventuelle entre les inventaires v1/v2 n'a pas
été analysée. **Aucun identifiant de destination rencontré à cet arrêt n'a été
conservé par le filtre préparé** ; les réponses brutes sont restées en mémoire
du processus puis ont été abandonnées. Aucun identifiant ou diagnostic précis
n'est inventé.

La vérification détaillée suivante de l'URL, des événements et de la version
de la destination B8, ainsi que les deux lectures Heroku prévues, **ne sont
pas atteintes**. La fermeture commerciale et Basic n'ont donc pas été
recontrôlés à distance lors de cette invocation. Aucun code du script ne les
modifie ; leurs derniers états distants connus restent ceux consignés avant
cette tentative.

### Objets, événements et preuves conservées

L'arrêt se produit avant construction du client utilisant la clé candidate et
avant entrée dans `b9_run`. **Aucun POST de création, répétition idempotente,
GET de Session ou POST d'expiration n'est effectué.** Aucune clé d'idempotence
de ce scénario et aucun ID de Session ne sont donc générés ou reçus.

**Aucun objet Stripe créé par cette invocation** : ni Checkout Session, ni
Product/Price/Shipping Rate inline, ni paiement, clé ou destination. Les seules
commandes Stripe atteintes sont les lectures de prévol prévues. Aucune action
génératrice des événements techniques envisagés au §12 n'est exécutée. Cela ne
constitue pas un inventaire des événements éventuellement produits par d'autres
activités du compte ; aucun appel supplémentaire de liste d'événements ou
inspection de logs Stripe n'a lieu après l'arrêt.

Preuves locales filtrées, hors dépôt et en **0600** :

- `/tmp/svl-ticket22e2b9/restricted-qualification-launch.json` : date de début,
  empreinte du script et marqueur d'invocation.
- `/tmp/svl-ticket22e2b9/restricted-qualification-result.json` : date de fin,
  code de sortie et unique résultat filtré ci-dessus ; aucune valeur secrète.

Ces preuves sont préservées. Aucun second lancement, rafraîchissement de
l'inventaire Stripe, diagnostic réseau supplémentaire, modification de
permission ou de script n'est effectué après le résultat inattendu. Les tests
locaux précédents ne sont pas relancés ; aucun code n'a changé.

### Conclusion et arrêt demandé

**La qualification réelle des permissions reste non réalisée** : la clé dédiée
n'a envoyé aucun appel API du scénario. Aucune conclusion sur la suffisance de
Checkout Sessions Write ou Payment Intents Read ne découle de cet arrêt.

Une éventuelle suite doit d'abord présenter un diagnostic **en lecture seule**
des destinations du compte test, avec conservation des seuls IDs/modes/statuts
et analyse d'un éventuel recouvrement v1/v2, sous nouvel accord. Ne pas supprimer
ou désactiver une destination sur la seule base de cette garde, ne pas modifier
les permissions de la clé et ne pas relancer la création pour contourner l'arrêt.

Seul B9 est complété. Aucun changement Rails, Heroku, protection Basic,
destination, ancien sandbox exclu ou autre application. Aucun paiement,
confirmation, trigger, resend, accès live, ouverture, déploiement, commit ou
push. **Arrêt après le résultat et le présent rapport, conformément à
l'autorisation du propriétaire.**

## 14. Diagnostic complémentaire autorisé — recouvrement des destinations v1/v2

### Périmètre et lectures réellement effectuées

Le propriétaire autorise uniquement la lecture des destinations sur
`acct_1Ssml1FUfQMMoBoK` en test, leur rapprochement et l'évaluation du risque,
sans modification du script ni nouvelle exécution de B9.

Le **04/11/2026 vers 12 h 52, Paris**, l'accès opérateur existant confirme à
nouveau le compte principal, son mode test et son unique autorisation limitée
à test. GET `/v1/account` conforme, puis inventaires complets :

- GET `/v1/webhook_endpoints?limit=100`.
- GET `/v2/core/event_destinations?limit=100&include[0]=webhook_endpoint.url`.

La pagination est traitée jusqu'à épuisement ; ici, une page suffit pour chaque
inventaire. Aucune lecture de `.env`, utilisation de `STRIPE_B9_TEST_KEY`,
lecture Heroku, consultation de payload de paiement, log brut, autre compte ou
environnement exclu. Seuls les champs demandés des destinations **activées**
sont conservés : ID, mode, statut, types, URL et événements. Les identifiants
utilisateur, query strings et fragments éventuels sont retirés des URL avant
conservation ; aucune valeur secrète extraite.

### Inventaire filtré constaté

| Champ | Inventaire v1 | Inventaire v2 |
| --- | --- | --- |
| ID | **`we_1UXl8oFUfQMMoBoKgdju35Jz`** | **`we_1UXl8oFUfQMMoBoKgdju35Jz`** |
| Mode | Test, `livemode: false` | Test, `livemode: false` |
| Statut | `enabled` | `enabled` |
| Type d'objet API | `webhook_endpoint` | `v2.core.event_destination` |
| Type de destination | Webhook HTTPS | `webhook_endpoint` |
| Format des événements | Snapshot, type de destination v1 | **`snapshot`**, explicitement retourné |
| URL | `https://svl-rails-5d3ac84e41ee.herokuapp.com/webhooks/stripe` | Identique |
| Événements abonnés | `checkout.session.completed`, `checkout.session.async_payment_succeeded` | Exactement les mêmes |

Comptage : **1 enregistrement actif v1 + 1 enregistrement actif v2 = 1 seule
destination active distincte**, et non deux destinations. L'ID, le mode, le
statut, le type webhook, le format, l'URL et la liste des événements concordent.
Le type d'enveloppe API diffère parce qu'il s'agit de deux représentations.

**B8 est identifiée précisément par son ID, pas seulement par l'URL. Aucune
destination active supplémentaire n'est observée sur ce compte test.** Ce
constat ne décrit ni d'autres comptes ni des ressources désactivées, et ne
constitue pas une observation de livraisons. Les inventaires v1/v2 ne doivent
pas être additionnés sans rapprochement de l'identité.

Le rapprochement est établi ici par **même ID et même mode**, puis vérification
de la configuration. Deux IDs différents ayant une URL identique ne seraient
pas fusionnés sans preuve supplémentaire. La documentation v2 prévoit
explicitement le format Snapshot et l'inclusion de l'URL ; le recouvrement de
**cet ID réel** est une observation directe des réponses filtrées.
[Liste des destinations v2](https://docs.stripe.com/api/v2/core/event-destinations/list),
[objet destination](https://docs.stripe.com/api/v2/core/event-destinations/object).

Preuve filtrée :
`/tmp/svl-ticket22e2b9/destinations-readonly-diagnostic.json`, **mode 0600**.
Aucune réponse brute ni signature secrète conservée. L'analyse locale de cette
preuve confirme un seul ID distinct et aucune destination supplémentaire.

### Cause précise de l'arrêt précédent

La garde du script préparé impose :

```text
une destination v1 activée ET aucune destination v2 activée
```

Le premier terme est satisfait. **Le second échoue parce que B8 figure aussi
dans l'inventaire v2**, avec le même ID. La garde assimile sa représentation
v2 à une destination supplémentaire ; elle ne détecte pas ici un second
destinataire, une destination Thin ou un abonnement plus large. L'arrêt était
conforme à la garde écrite, mais cette exigence de vacuité v2 n'est pas
nécessaire pour le test ponctuel considéré.

### Effets possibles du scénario et risque métier identifié

Analyse de la création d'une Session de **26,40 EUR**, carte seule, puis de son
expiration, **sans ouvrir l'URL, fournir de carte ou confirmer un paiement** :

| Événement / effet possible | Abonné par la destination active observée ? | Conséquence attendue |
| --- | --- | --- |
| `product.created`, `price.created` issus des créations inline | **Non** | Pas de livraison à B8 pour ces types |
| `checkout.session.expired` lors de l'expiration | **Non** | Pas de livraison à B8 pour ce type |
| Autres événements techniques éventuels de création d'objet | **Non**, hors les deux types de paiement explicitement abonnés | Aucun abonnement global `*` ou autre type observé |
| `checkout.session.completed` | **Oui** | Non attendu sans complétion ; aucune complétion n'est prévue et le montant n'est pas nul |
| `checkout.session.async_payment_succeeded` | **Oui** | Non attendu sans paiement différé réussi ; ni paiement ni moyen différé prévu |

Le catalogue officiel rattache `checkout.session.expired` à l'expiration,
`checkout.session.completed` à la complétion et le succès asynchrone au succès
effectif d'un paiement différé. Cette analyse porte sur les événements
susceptibles du scénario, **pas sur des événements nouvellement émis ou des
livraisons observées**, car aucune Session n'est créée pendant ce diagnostic.
[Types d'événements Stripe](https://docs.stripe.com/api/events/types),
[expiration de Session](https://docs.stripe.com/api/checkout/sessions/expire).

La lecture du code existant `ProcessStripeWebhook` confirme que son traitement
métier ne sélectionne que ces deux événements de paiement et attend `paid`
avant recherche de commande. Cette protection applicative reste complémentaire
au filtrage Stripe ; elle ne justifie pas d'élargir les abonnements ou de
fabriquer des événements.

**Aucun risque métier supplémentaire identifié par les destinations observées
pour ce scénario strictement non payé.** Les objets Stripe de test persisteront
comme prévu ; leur création nécessite toujours l'autorisation propre au test.
Les anciennes tentatives automatiques B8 ou d'autres activités simultanées
restent distinctes : elles ne sont ni auditées ni relancées ici. Les protections
Basic et commerciale ne sont pas resondées pendant ce diagnostic sans accès
Heroku ; leurs précontrôles prévus restent requis avant une éventuelle reprise.

### Correction minimale proposée — non appliquée

Recommandation : **assouplir uniquement le précontrôle du script éphémère** :

1. Chercher B8 dans l'inventaire v1 par **ID exact**, plutôt que prendre le
   premier élément ou exiger une cardinalité égale à un. Conserver intégralement
   ses contrôles de mode test, activation, URL, version API et deux événements.
2. Inclure l'URL dans la lecture v2, comme dans le diagnostic, puis rapprocher
   les entrées activées par **`(id, livemode)`**. Une entrée v2 Snapshot de même
   ID/mode et configuration concordante est une représentation déjà comptée ;
   elle ne doit pas faire échouer le prévol. Une discordance reste bloquante.
3. Présenter séparément toute destination réellement distincte et examiner ses
   abonnements par rapport aux effets de création/expiration. Ne pas refuser
   sa seule existence ou le nombre d'entrées. Un abonnement susceptible de
   recevoir ces événements, notamment `*`, avec traitement métier non qualifié
   impose un réexamen avant émission ; une destination sans intersection
   identifiée avec les effets prévus ne justifie pas une exigence d'unicité.

**Dans l'état effectivement relevé, la liste des destinations supplémentaires
est vide.** La correction concrète nécessaire consiste donc à accepter la
représentation v2 concordante de B8 et à abandonner le test `v2 vide`, avec
recherche de B8 par ID. Pas de modification de Rails, des destinations, des
secrets ou des permissions ; aucun registre permanent, nouveau service ou
mécanisme de coexistence test/live. Le traitement d'hypothétiques destinations
supplémentaires pourra rester une revue ponctuelle de leurs abonnements, sans
concevoir un moteur général de risques.

Les seuls tests locaux à adapter après autorisation devront vérifier : B8
identique présente dans les deux inventaires acceptée sans double comptage,
B8 absente ou discordante refusée, entrée distincte clairement identifiée et
abonnement potentiellement pertinent soumis à revue, contexte live et
pagination incomplète toujours refusés. La suite simulée des cinq appels doit
rester inchangée.

### État final et validation à demander

**Script de qualification non modifié**, SHA-256 toujours
`4a07784e299166fc7246d9e4190296654cba7567b50e23fbc2cf9e6c80085b55`.
Le marqueur de l'unique invocation précédente et ses preuves sont conservés ;
aucun nouveau lancement ni marqueur de scénario créé. Les permissions de la
clé candidate restent non qualifiées.

Seul B9 est complété. Aucun appel créant ou modifiant un objet, aucune Session
créée/expirée, destination désactivée/modifiée, permission changée, action
Heroku/live, paiement, trigger, resend, déploiement, commit ou push. Les tests
ne sont pas relancés pour ce diagnostic sans changement de code.

**S'arrêter pour validation du diagnostic et du seul assouplissement proposé.**
Une éventuelle modification du script et ses tests locaux nécessitent cet
accord ; une nouvelle exécution réelle restera à autoriser séparément après
présentation du script corrigé et de son intégrité.

## 15. Correction locale autorisée du précontrôle des destinations

### Périmètre et diff synthétique

Le propriétaire autorise uniquement la correction du script éphémère B9 et ses
tests locaux, conformément au §14. Aucun nouvel appel Stripe, accès Heroku,
changement applicatif, déploiement ou commit n'est autorisé ou effectué.

Fichiers hors dépôt modifiés :

| Fichier | Diff et contenu de la modification |
| --- | --- |
| `/tmp/svl-ticket22e2b9/qualify_restricted_key.rb` | **29 insertions, 5 suppressions**, exclusivement dans `b9_preflight!` ; identification de B8, comparaison des représentations et contrôle des abonnements supplémentaires |
| `/tmp/svl-ticket22e2b9/qualify_restricted_key_test.rb` | **131 insertions, 25 suppressions** ; fixtures v1/v2 concordantes, réutilisation du faux transport de prévol et cas complémentaires |

Modifications précises du précontrôle :

1. Lecture v2 avec `include[0]=webhook_endpoint.url`, pour comparer l'URL sans
   demander de secret de signature.
2. Recherche de B8 par son ID exact `we_1UXl8oFUfQMMoBoKgdju35Jz` parmi les
   destinations v1 activées, sans dépendre de l'ordre ni d'une cardinalité.
   Compte opérateur, mode test, état actif, URL, version API v1 et deux
   événements attendus restent contrôlés.
3. Normalisation ponctuelle des champs communs v1/v2 : ID, mode, état, type,
   format, URL et abonnements. Toutes les représentations de B8 doivent être
   activées, en test, webhook Snapshot, avec URL et événements conformes.
4. Regroupement des destinations activées par **`(id, livemode)`**. Les
   représentations d'une même identité doivent concorder ; une discordance
   arrête le prévol avec `destination_representations_disagree`. L'ID concerné
   est présenté dans un résultat filtré. Une URL identique seule ne fusionne
   jamais deux IDs distincts.
5. Pour chaque destination réellement supplémentaire, examen explicite des
   abonnements et présentation de son ID, mode, événements et résultat filtré.
   La compatibilité est considérée établie uniquement pour une liste non vide
   composée des événements de complétion/succès déjà analysés comme non produits
   par ce scénario sans paiement. Aucun nouvel événement n'est autorisé par
   supposition : événement technique, `*`, liste absente/vide ou autre abonnement
   non qualifié arrête avec **`additional_destination_review_required`**.
6. Le résultat final du prévol indique le nombre de destinations **distinctes**,
   sans exiger qu'il soit égal à un. Une destination supplémentaire compatible
   n'est ni ignorée silencieusement ni bloquée par sa seule existence.

Ce contrôle conservateur des abonnements est propre au scénario ponctuel de
Session non payée à 26,40 EUR. Il ne constitue ni une qualification générale
des traitements des destinataires ni une autorisation pour un autre scénario.
Une destination arrêtée comme « compatibilité non établie » pourra être
réexaminée sous accord, sans être automatiquement supprimée ou désactivée.

Comparaison textuelle automatisée : **le préambule avant `b9_preflight!` et
tout le code depuis `b9_client` jusqu'à la fin sont strictement identiques** à
la version précédente. Sont donc conservés : contrôle Git de `.env`, source
de clé dédiée, construction/rollback local, précontrôles de compte et de
pagination, lectures des deux gardes Heroku, absence de retry, cinq appels,
idempotence, filtrage, validation des réponses, arrêt au premier problème et
marqueur interdisant un second scénario.

### Tests simulés exécutés

Commande exécutée uniquement en mode local :

```sh
bundle exec ruby /tmp/svl-ticket22e2b9/qualify_restricted_key_test.rb
```

**16 tests, 226 assertions, 0 échec, 0 erreur, 0 skip**, code de sortie 0.
Le test utilise uniquement `svlrails_test` et le builder existant dans des
transactions annulées. `.env` n'est pas chargé ; HTTP est interdit pendant
boot/construction/scénario et les sous-commandes Stripe/Heroku sont simulées
pour le prévol. L'accès aux sockets PostgreSQL locales a nécessité la
permission habituelle hors sandbox ; aucun accès réseau fournisseur réel.

Cas particulièrement vérifiés :

- B8 présente simultanément dans les inventaires v1/v2 : acceptée, comptée
  **une seule fois** ; les lectures simulées des gardes Heroku sont atteintes.
- B8 placée après une destination supplémentaire compatible : trouvée par ID ;
  deux IDs, chacun présent dans les deux inventaires, comptés comme **deux**
  destinations et non quatre. L'entrée supplémentaire est signalée compatible.
- Deux IDs différents à la même URL : non fusionnés.
- Destination supplémentaire abonnée à `product.created`, `price.created`,
  `checkout.session.expired`, `*`, `invoice.created`, ou sans liste exploitable :
  arrêt avant les lectures Heroku suivantes, aucun scénario lancé.
- B8 absente, désactivée, live, mauvaise version API v1, URL ou événements
  discordants ; représentation v2 désactivée, live, autre type, Thin, autre URL
  ou autres événements : refus.
- Représentations discordantes d'une destination supplémentaire : refus avec
  conservation de l'ID technique concerné dans le résultat filtré.
- Mauvais contexte de compte/mode et pagination incomplète : toujours refusés.
- Scénario simulé des cinq appels, répétition strictement identique, expiration
  finale, arrêt à chaque étape en erreur, filtrage et marqueur anti-relance :
  tests existants conservés et réussis.

Syntaxe Ruby conforme sur les deux fichiers éphémères ; contrôles d'espacement
des deux diffs et `git diff --check` conformes. La suite Rails de 93 tests n'est
pas relancée : aucun fichier Rails n'est modifié. Preuve des tests locaux :
`/tmp/svl-ticket22e2b9/script-destination-fix-tests.log`.

### Intégrité et état de remise

Nouvelle empreinte SHA-256 du script corrigé :
**`2926f709216e4d10c1b6d4cbf58c10257a06ef437e8dc3d354a59eb7b208a926`**.
Les empreintes précédentes restent celles des étapes historiques et de la
première invocation, et ne sont pas remplacées dans leurs preuves.

Copies avant correction conservées hors dépôt :
`qualify_restricted_key.before-destination-fix.rb` et
`qualify_restricted_key_test.before-destination-fix.rb`, dans le même répertoire
`/tmp/svl-ticket22e2b9/`. Les preuves `restricted-qualification-launch.json`,
`restricted-qualification-result.json` et l'inventaire filtré du §14 sont
préservés. Le marqueur `restricted-qualification-state.json` reste **absent**.

Seul B9 est complété dans le dépôt ; **aucun fichier applicatif Rails modifié**.
Aucune lecture réelle Stripe ou Heroku, création/expiration de Session,
modification de destination, permission ou configuration distante, paiement,
déploiement, commit ou push. La variable dédiée et le `.env` réel ne sont pas
consultés pendant ces tests. Les permissions de la clé candidate restent
**non qualifiées**.

**Arrêt après diff synthétique, vérifications locales et rapport.** Une
nouvelle exécution réelle exige une nouvelle autorisation portant sur ce
script corrigé et son empreinte ; la présente validation locale ne l'autorise
pas.

## 16. Exécution du script corrigé — qualification Checkout Sessions réussie

### Autorisation et intégrité

Le propriétaire valide le §15 et autorise explicitement une nouvelle invocation
du script corrigé, exclusivement en test sur `acct_1Ssml1FUfQMMoBoK` :
précontrôles existants, puis une seule série des cinq appels s'ils sont conformes,
arrêt immédiat au premier problème, aucun autre audit ou changement distant.

Avant lancement : empreinte conforme à celle expressément autorisée,
`2926f709216e4d10c1b6d4cbf58c10257a06ef437e8dc3d354a59eb7b208a926`,
`.env` ignoré et non suivi par Git, aucun marqueur de scénario de Session
préexistant et aucun changement applicatif. La valeur de la clé n'est ni
consultée par l'agent ni affichée ; le script utilise exclusivement la variable
dédiée fournie par le propriétaire, comme préparé.

**Une seule invocation du script corrigé**, du **04/11/2026 à 13:08:03.570 au
13:08:12.531, Paris**. C'est la deuxième invocation réelle de B9 au total : la
première s'était arrêtée au prévol, sans aucun appel du scénario de Session.
Un nouveau fichier de preuve de lancement est utilisé pour conserver intactes
les preuves précédentes ; aucun garde-fou n'est effacé ou réinitialisé.

### Précontrôles réels réussis

| Contrôle | Résultat filtré observé |
| --- | --- |
| Identité et mode opérateur | `acct_1Ssml1FUfQMMoBoK`, exclusivement test selon les contrôles CLI et API du script |
| Destination B8 | `we_1UXl8oFUfQMMoBoKgdju35Jz`, activée en test, représentations concordantes, URL/version/événements conformes |
| Destinations actives distinctes | **1**, sans double comptage v1/v2 |
| Événements abonnés | Completion et async success uniquement |
| `COMMERCIAL_CHECKOUT_ENABLED` sur `svl-rails` | **`false`**, lecture réussie |
| `RECIPE_ACCESS_ENABLED` sur `svl-rails` | **`true`**, lecture réussie |
| Clé candidate | Préfixe `rk_test_` contrôlé ; provenance du compte confirmée par le propriétaire, distincte de l'accès opérateur utilisé pour les lectures de prévol |

Aucune nouvelle qualification générale du compte marchand : les contrôles du
script prévu sont seuls exécutés. Basic est confirmé par sa Config Var, sans
nouvelle recette HTTP, et aucun paramètre Heroku n'est modifié.

### Les cinq appels réalisés et leurs résultats

ID unique retourné à chacune des cinq étapes :
**`cs_test_a1CTW89KsXdIPSjG8nlwbi24k20p7jPx1ucpoG0RPyHHi7vM81JPx6je2I`**.

| Étape | Appel réalisé | Mode / montant | État retourné |
| --- | --- | --- | --- |
| 1 | POST de création avec le payload du builder | Test, **2640 centimes EUR** | `open` / `unpaid` |
| 2 | Même POST, mêmes paramètres et **même clé d'idempotence** | Test, **2640 centimes EUR**, **même ID** | `open` / `unpaid` |
| 3 | GET de cette Session | Test, **2640 centimes EUR**, même ID | `open` / `unpaid` |
| 4 | POST d'expiration de cette seule Session | Test, **2640 centimes EUR**, même ID | `expired` / `unpaid` |
| 5 | GET final de cette Session | Test, **2640 centimes EUR**, même ID | **`expired` / `unpaid`** |

Le script sort en **0**. Le marqueur de scénario enregistre **`complete`**,
étape **5**. La vérification locale des résultats filtrés confirme cinq étapes
consécutives, un seul ID, `livemode: false`, EUR et 2640 à chaque étape, toujours
`unpaid`, et les états attendus ci-dessus. Les métadonnées et la référence
client sont également validées par le script avant chaque résultat filtré.

Le payload figé du builder contient une ligne synthétique à **1 750 centimes**
et Home à **890 centimes**, carte seule, produit/prix et tarif de port inline.
Son digest vérifié avant chaque appel est :
`ef22a317001ad3c2737dd84b7bd78679ee095c35d2bf633df4c12446fb0c088d`.
La répétition emploie les mêmes paramètres et options de création et retourne
le même ID : **idempotence validée**. Aucun retry SDK ou Net::HTTP et aucun
appel de création supplémentaire.

### Conclusion sur les permissions

**Les permissions Checkout Sessions sont qualifiées en mode test pour le
Checkout hébergé existant** : création avec produits/prix et port inline,
répétition idempotente, lecture et expiration réussies avec la clé restreinte
candidate. **Aucune permission supplémentaire demandée et aucun élargissement
réalisé.** Il n'y a donc pas de nécessité démontrée de donner des droits séparés
Products, Prices ou Shipping Rates pour ce payload précis.

La matrice déclarée par le propriétaire demeure **Checkout Sessions Write**
et **Payment Intents Read**, autres droits None, sans Connect. Cette conclusion
qualifie les opérations réellement exercées ; elle ne prouve pas que le droit
Payment Intents Read est nécessaire à la création de Session. **La lecture
PaymentIntent n'est pas exercée**, conformément à la limite des cinq appels.
Ce droit reste prévu pour le rapprochement/annulation du parcours Rails, sans
nouvelle opération ajoutée pour le tester.

Il s'agit d'une qualification réelle de la clé restreinte test et du payload,
pas d'une preuve de paiement commercial, de signature live, de destination
live ou d'une clé live encore non créée. Aucun paiement ou confirmation de
carte n'a lieu et l'URL Checkout n'est pas ouverte.

### Objets et effets — portée des preuves

**Une seule Checkout Session test** est créée puis expirée ; le deuxième POST
ne crée pas de Session distincte. Les paramètres de produit/prix et port inline
sont acceptés par Stripe dans cette création. Aucun appel séparé de création
de Product, Price, Shipping Rate, PaymentIntent, clé ou destination n'est fait.
Les IDs des objets inline ne sont pas présents dans les preuves filtrées
prévues ; aucun inventaire supplémentaire n'est lancé pour les obtenir.

Les événements techniques de création/expiration envisagés aux §12 et §14
peuvent être produits par Stripe ; **ils ne sont pas inventoriés ou revendiqués
comme observés ici**. Aucun trigger, resend ou appel supplémentaire de lecture
d'événement. Les abonnements de la seule destination active sont vérifiés au
prévol et ne couvrent pas ces types techniques. Aucune notification commerciale
Rails, email réel, traitement de livraison ou commande Heroku n'est sollicité
par le scénario local non payé.

### Preuves filtrées conservées et arrêt

Hors dépôt, en **0600**, sans clé API, payload brut ou URL Checkout :

- `/tmp/svl-ticket22e2b9/restricted-qualification-second-launch.json` : date de
  lancement et empreinte du script corrigé.
- `/tmp/svl-ticket22e2b9/restricted-qualification-second-result.json` : code de
  sortie, précontrôles et les cinq réponses filtrées.
- `/tmp/svl-ticket22e2b9/restricted-qualification-state.json` : étape 5 complète,
  ID Session, digest, états, clé d'idempotence de création et clé distincte
  d'expiration, conservées sans les recopier inutilement dans le rapport.

Les preuves du premier arrêt et du diagnostic v1/v2 sont préservées. Le
marqueur de scénario est désormais présent et empêche un nouveau lancement.
Aucun test ajouté ou relancé, aucun mécanisme ou script modifié après cette
réussite. Seul B9 est complété dans le dépôt ; aucun commit ni push.

### Prochaine étape opérationnelle

**Passer à la préparation de la clé restreinte live**, sous autorisation
distincte : création manuelle par le propriétaire sur le compte live qualifié,
avec la matrice **Checkout Sessions Write / Payment Intents Read**, autres
droits None et sans Connect. Sa valeur restera hors conversation et hors Git.
Cette réussite ne nécessite ni nouvel audit général ni nouvelle Session test.

Les étapes suivantes restent celles de l'option A, chacune sous son accord :
déploiement du correctif Rails relu, destination live Snapshot dédiée,
vérification des livraisons test puis désactivation B8 **avant** remplacement
du secret webhook, configuration live cohérente sur `svl-rails`. Maintenir le
checkout fermé et Basic actif pendant cette préparation. Aucune de ces
opérations, ni l'ouverture commerciale ou un paiement, n'est exécutée ici.

**Qualification Checkout Sessions terminée avec succès. Arrêt après résultats
et rapport**, sans modification de permissions, Heroku, destination, ancien
sandbox exclu ou application Rails ; aucun paiement, déploiement ou ouverture.

## 17. Lot 1 — déploiement autorisé du correctif sur `svl-rails`

Le propriétaire autorise uniquement le déploiement du commit exact
**`3803eb9d8a281b43393815164e1e36d140526686`** sur **`svl-rails`**, après
vérification des deux gardes, puis le contrôle du démarrage. Aucun accord pour
le lot 2, les Config Vars ou une intervention Stripe.

### Avant déploiement

Lectures Platform API limitées à `svl-rails`, avec réponses capturées en mémoire
et sélection des seules métadonnées nécessaires ; aucune valeur secrète émise.

| Contrôle | Constat avant envoi |
| --- | --- |
| Application | `svl-rails`, ID `74fbc2f7-0c7c-4d8f-a2c9-575954c99f88`, hostname Heroku attendu |
| `COMMERCIAL_CHECKOUT_ENABLED` | Valeur littérale **`false`** |
| `RECIPE_ACCESS_ENABLED` | Valeur littérale **`true`** |
| Commit local à déployer | SHA complet autorisé présent ; code applicatif local identique à ce commit |
| Version distante initiale | Release **v21**, SHA `27123d0446326c76f654ad90cafcad08a02e12bd`, `web.1` up |
| Migrations / Procfile | Aucun fichier de migration, schéma ou Procfile différent entre le SHA déployé initial et le SHA cible ; aucune migration manuelle prévue |

Ces conditions sont annoncées au propriétaire puis répétées immédiatement
avant l'envoi. Aucun audit général ni test supplémentaire.

### Déploiement réalisé

Envoi Git du **SHA exact** vers
`https://git.heroku.com/svl-rails.git`, branche distante `main`, sans force,
sans push GitHub et sans inclure les modifications documentaires non commitées.
**Code de sortie 0, release v22**.

Lancement de l'envoi le **04/11/2026 à 16:49:03.713, Paris** ; retour réussi
à **16:50:01.790**. Le Procfile existant conserve sa phase native
`release: bin/rails db:migrate`, exécutée automatiquement par Heroku. **Aucune
commande de migration manuelle**, modification de configuration ou migration
ajoutée. Les logs filtrés confirment la sortie 0 du processus release.

### Contrôles après déploiement

| Vérification | Résultat réel |
| --- | --- |
| Release active | **v22, `succeeded`** |
| SHA du slug effectivement déployé | **`3803eb9d8a281b43393815164e1e36d140526686`**, exactement celui autorisé |
| Dyno web | **`web.1` up**, rattaché à v22 ; créé le 04/11/2026 à 15:50:15 UTC |
| `COMMERCIAL_CHECKOUT_ENABLED` | Toujours **`false`** |
| `RECIPE_ACCESS_ENABLED` | Toujours **`true`** |
| HTTPS `/up` sans Basic | **401** |
| HTTPS `/up` avec Basic en mémoire | **200**, sans afficher les identifiants ni suivre une redirection |
| Démarrage Puma | Signaux de lancement, écoute et transition `starting` → `up` observés |
| Erreurs de démarrage | **Aucune détectée** dans les lignes web/release de la fenêtre contrôlée |

Lecture des métadonnées après déploiement vers **16:51:43.971, Paris** ; résumé
des logs à **16:51:48.966**. Les logs Heroku sont capturés uniquement en mémoire,
puis réduits à des signaux et codes : **43 lignes web/release sélectionnées**
depuis le début de l'envoi, signal de sortie release 0, Puma démarré/en écoute
et aucune erreur identifiée. Aucun log brut, Config Var complète, token ou
credential enregistré. Il s'agit d'un contrôle de démarrage borné, pas d'une
surveillance future ni d'une nouvelle recette commerciale.

Preuves expurgées, mode **0600**, hors dépôt :
`/tmp/svl-ticket22e2b9/lot1-deployment.json` et
`/tmp/svl-ticket22e2b9/lot1-after-deployment.json`.

**Lot 1 terminé avec succès.** Seul ce rapport est complété localement ; aucun
nouveau commit. Aucune Config Var, clé Stripe, destination webhook, autre
application Heroku modifiée. Aucun code applicatif local édité ; seul le SHA
autorisé est déployé sur `svl-rails`. Aucun
paiement, Session Stripe, ouverture du checkout ou opération du lot 2.
**Arrêt avant le lot 2**, dont la création de destination live nécessite
l'autorisation propre prévue au déroulement opérationnel.

## 18. Lot 2 — accès opérateur live non disponible

Le propriétaire autorise une seule destination live via l'API v1, avec URL
Heroku, version `2026-08-26.dahlia`, les deux événements retenus, `connect: false`
et description `SVL Rails - live - Snapshot`. La condition préalable impose
de confirmer un accès opérateur au compte principal **en live**, disposant des
droits nécessaires, sans utiliser la clé runtime restreinte.

Le **04/11/2026 à 17:03:36, Paris**, une seule lecture réelle de
`stripe whoami --format json`, capturée puis filtrée, donne :

| Champ retenu | Résultat réel |
| --- | --- |
| Compte actif | `acct_1Ssml1FUfQMMoBoK` |
| Mode actif | **`test`** |
| Comptes autorisés | Un seul, `acct_1Ssml1FUfQMMoBoK` |
| Modes autorisés | **`["test"]` exclusivement** |

Les éventuelles variables de clé API prioritaires sont exclues de
l'environnement de cette commande. Aucun `.env`, credential contenant la
clé runtime ou secret webhook n'est consulté par l'agent. Aucun corps brut
de réponse n'est conservé ou affiché.

**Le prérequis live n'est pas satisfait.** Ni le droit de lecture live ni le
droit de création de destination live ne sont déduits de cet accès test.
Aucun `switch --live`, appel API live, POST, essai de permission par écriture,
nouvelle tentative ou autre création n'est effectué. La présence éventuelle
d'autres destinations live n'est pas inventoriée ou supposée.

L'aide de la CLI installée indique que `stripe login`, lorsqu'une session
valide existe déjà, permet sa réautorisation dans le navigateur pour modifier
les accès. Le propriétaire devra y autoriser **le seul compte principal en
live**, avec le droit de gérer/créer la destination webhook, puis sélectionner
ce contexte avec `stripe switch acct_1Ssml1FUfQMMoBoK --live`. Aucun besoin
d'élargir les permissions de la clé runtime. L'agent n'a lancé aucune
réauthentification ni modifié les permissions lui-même.
[Authentification Stripe CLI](https://docs.stripe.com/cli/login),
[sélection d'un contexte déjà autorisé](https://docs.stripe.com/cli/switch).

Après confirmation de cet accès par le propriétaire, reprendre les contrôles
du lot 2 avant l'unique création déjà autorisée. L'autorisation de création
reste acquise dans son périmètre ; aucun nouveau consentement identique ne
sera demandé. Le secret sera récupéré directement par le propriétaire dans
le Dashboard de la destination créée et conservé dans son gestionnaire, sans
être affiché ou enregistré par l'agent.

Seul B9 est complété localement. Aucun webhook créé/modifié, secret récupéré,
clé runtime utilisée, paiement, Session live, changement global de version,
intervention sur B8, Rails ou Heroku, déploiement, ouverture ou commit.
**Lot 2 en attente de l'accès opérateur live ; aucune opération du lot 3.**

## 19. Reprise du lot 2 — destination live créée et vérifiée

### Accès opérateur et absence de doublon

Après réautorisation manuelle de Stripe CLI par le propriétaire, les lectures
réelles confirment **`acct_1Ssml1FUfQMMoBoK` en mode actif live**, avec les
modes live et test autorisés pour ce compte. Le contexte était déjà sélectionné
en live : aucun changement de contexte nécessaire. GET `/v1/account --live`
confirme la même identité.

Les commandes n'utilisent ni la clé runtime `rk_live_`, ni la clé B9 test, ni
le `.env` ; les variables de clé API prioritaires sont exclues de leur
environnement. L'accès opérateur est celui réautorisé par le propriétaire.
Les sorties de commandes sont capturées en mémoire puis filtrées, jamais
imprimées ou sauvegardées brutes.

Inventaires live complets v1/v2 en lecture seule, avec inclusion de l'URL en
v2 et rapprochement des IDs : **aucune destination existante à l'URL Rails
demandée**. Ce contrôle est répété immédiatement avant création, après
revérification du contexte et de l'identité du compte. Aucun POST n'est envoyé
si une destination correspondante apparaît. Les autres destinations éventuelles
ne sont pas modifiées.

La CLI ne fournit pas de détail granulaire de permissions dans `whoami`.
L'accès de lecture live est constaté par ces GET ; le **droit effectif de
création** est ensuite démontré par la réussite de l'opération autorisée,
sans essai d'écriture distinct ni élargissement de permission.

### Une seule création autorisée

Le **04/11/2026, de 17:23:15.850 à 17:23:19.450, Paris**, une seule invocation
de création via l'API officielle **POST `/v1/webhook_endpoints`**, portée par
Stripe CLI 1.54.0, est effectuée avec clé d'idempotence dédiée. Le marqueur de
création est écrit avant cet appel et exclut une relance par l'orchestrateur.
Aucune réponse incertaine ni nouvelle tentative n'a lieu.

Paramètres envoyés :

| Paramètre | Configuration |
| --- | --- |
| Compte / mode | `acct_1Ssml1FUfQMMoBoK`, **live** |
| `url` | `https://svl-rails-5d3ac84e41ee.herokuapp.com/webhooks/stripe` |
| **`api_version` du webhook** | **`2026-08-26.dahlia`**, explicitement fixée à la création |
| `enabled_events` | Exclusivement `checkout.session.completed` et `checkout.session.async_payment_succeeded` |
| `connect` | **`false`** |
| `description` | `SVL Rails - live - Snapshot` |

La version est fixée par le paramètre documenté `api_version`, malgré son
absence dans le sélecteur du Dashboard montré par le propriétaire. L'en-tête
de version de la requête est également explicite et ne modifie pas le défaut
global du compte. Aucune modification Rails ou adaptation de format Thin.
[Paramètres officiels de création](https://docs.stripe.com/api/webhook_endpoints/create).

### Résultats filtrés et relectures

| Contrôle | Résultat réel |
| --- | --- |
| ID créé et relu | **`we_1UY6y0FUfQMMoBoKh2Mvm2ha`** |
| Type v1 | `webhook_endpoint` |
| `livemode` | **`true`** |
| État | **`enabled`** |
| URL | Exactement celle demandée ci-dessus |
| Version API | **`2026-08-26.dahlia`** |
| Abonnements | Exactement les deux événements demandés, aucun `*` ni événement supplémentaire |
| Description | Exactement `SVL Rails - live - Snapshot` |
| Représentation v2 | Même ID, live, activée, type `webhook_endpoint`, **`event_payload: snapshot`** |
| Version v2 Snapshot | `snapshot_api_version: 2026-08-26.dahlia` |
| Portée v2 | **`events_from: ["@self"]`**, cohérente avec `connect: false` |
| Inventaire après création | **Une seule destination live distincte à cette URL**, même ID dans les vues v1/v2 |

La réponse de création et un GET v1 de l'ID concordent. Les listes v1/v2 après
création vérifient l'absence de doublon et la représentation Snapshot du compte
lui-même. État final de l'orchestrateur : **`created_and_verified`**.

### Confidentialité et récupération par le propriétaire

La réponse de création, susceptible de contenir le secret de signature, est
capturée **uniquement en mémoire**. Seuls les champs techniques du tableau
ci-dessus sont extraits. La valeur `whsec_` n'est pas extraite, affichée,
enregistrée, transmise à Heroku ou recopiée dans un rapport. Aucun log brut
ni valeur de clé API conservé.

Le propriétaire doit maintenant sélectionner cette destination précise dans
le **Dashboard live > Workbench > Webhooks**, y révéler lui-même le secret de
signature et le conserver directement dans son gestionnaire sécurisé. Ne pas
le transmettre dans la conversation. Sa récupération ou son enregistrement
effectif par le propriétaire n'est pas encore confirmé.

Preuves filtrées, hors dépôt, en **0600** :

- `/tmp/svl-ticket22e2b9/lot2-live-inventory-before.json` : inventaire préalable
  sans destination correspondante, compte et mode.
- `/tmp/svl-ticket22e2b9/lot2-live-create-state.json` : paramètres non secrets,
  clé d'idempotence, dates, unique invocation, ID créé et relectures v1/v2.

Un contrôle local confirme l'absence de valeur secrète dans cette preuve.
Aucun appel de paiement, création de Session live, trigger ou resend. Aucune
modification de permission, version globale, destination test B8, autre
destination, application Rails ou configuration Heroku. La création ne raccorde
pas à elle seule le nouveau secret au récepteur Rails ; cette bascule relève
du lot 3. Le checkout n'est pas ouvert par cette opération.

### Bilan et passage au lot 3

**Lot 2 terminé avec succès : destination live unique, conforme et activée.**
Seul B9 est complété localement ; aucun commit, push ou déploiement.

Après récupération sécurisée du secret par le propriétaire, préparer le lot 3
sous son autorisation propre : vérifier les livraisons restantes de B8, décider
sa désactivation, puis remplacer le secret webhook **unique** et renseigner
la configuration live sur `svl-rails`, avec checkout fermé et Basic actif.
**Aucune de ces opérations du lot 3 n'est effectuée ici.**

## 20. Lot 3 — désactivation B8 et raccordement live achevés

Le propriétaire confirme avoir récupéré et conservé lui-même le secret de
signature de la destination live, ainsi que sa clé restreinte live. Aucune
valeur de clé n'est communiquée dans la conversation ou enregistrée ici.

### Livraisons B8 et absence de rapprochement métier

Contrôles en lecture seule du **04/11/2026, vers 17:46 CET** : B8
`we_1UXl8oFUfQMMoBoKgdju35Jz` est active en test et conserve ses deux abonnements.
La liste paginée complète des événements des types abonnés, depuis sa création,
avec `delivery_success=false`, retourne uniquement
`evt_1UXm2KFUfQMMoBoKfdxyxxXe`. Il s'agit de la simulation B8
`checkout.session.completed`, sans `metadata.order_id`, et non d'une commande
commerciale Rails. `pending_webhooks=1` est un compteur agrégé ; il ne permet
pas de conclure à une prochaine tentative programmée pour cette destination.

Lecture SQL directe de la base attachée, sous TLS et transaction **READ ONLY** :
**zéro commande**, zéro tentative de checkout, zéro tentative Stripe et zéro
incident Stripe. Aucun rapprochement métier n'est nécessaire.

**Constat Dashboard déclaré ensuite par le propriétaire**, et non interrogé
par l'agent : environnement test, destination B8, filtre « En échec/attente » ;
trois tentatives de livraison du type `checkout.session.completed`, toutes en
HTTP 422. Dernière tentative visible : **03/11/2026 à 20:01:40 CET**.
Stripe indique « En échec — Toutes les tentatives d'envoi ont échoué » ; aucune
livraison distincte en attente n'apparaît dans la liste filtrée. Le propriétaire
valide le GO métier et autorise la désactivation de cette seule destination.

Un seul appel de modification B8 est exécuté le **04/11/2026**. La relecture
API à **17:54:36 CET** confirme le compte principal
`acct_1Ssml1FUfQMMoBoK`, l'ID B8 exact, **`livemode=false`, `status=disabled`**,
sans changement d'URL, de version ni d'abonnements. Aucune intervention sur
l'ancien sandbox exclu ou la destination live. Aucun changement Heroku à
cette étape ; l'ordre prévu par l'option A est respecté.

### Précontrôles Heroku et saisie par le propriétaire

Précontrôles du **04/11/2026 à 17:58:48 CET** :

- Application **`svl-rails`**, ID `74fbc2f7-0c7c-4d8f-a2c9-575954c99f88`.
- Attachement principal **`DATABASE`**, ressource PostgreSQL
  **`postgresql-slippery-30349`** ; nom réel confirmé par
  `SELECT current_database()` : **`d2cuahjo0ujkvg`**.
- `COMMERCIAL_CHECKOUT_ENABLED=false`, `RECIPE_ACCESS_ENABLED=true`.
- `/up` : HTTP **401** sans authentification et **200** avec Basic.
- Empreinte du seul `APP_HOST` conservée pour vérifier son maintien ; aucune
  URL de connexion à la base enregistrée ou affichée.

Le `Procfile` existant exécute `bin/rails db:migrate` en phase de release ;
[Heroku déclenche cette phase lors d'un changement de Config Vars](https://devcenter.heroku.com/articles/release-phase#when-does-the-release-command-run).
Ce comportement est signalé au propriétaire avant sa saisie. La comparaison
en lecture seule de `schema_migrations` aux migrations du commit déployé
`3803eb9d8a281b43393815164e1e36d140526686` constate **zéro migration en attente**.
Aucune migration manuelle n'est lancée par l'agent.

Sous son autorisation de raccordement, le propriétaire saisit lui-même les
valeurs dans **Heroku → svl-rails → Settings → Config Vars**, puis confirme
« saisie terminée ». L'agent n'effectue aucun PATCH de configuration et ne
tente pas de récupérer les valeurs Stripe via la CLI ou les logs.

### Vérifications après saisie — résultats observés

Lectures du **04/11/2026, de 18:14 à 18:15 CET**. La réponse de configuration
de la Platform API est traitée uniquement en mémoire ; pour les trois clés,
seuls les booléens de présence et de conformité de format sont émis ou conservés.

| Paramètre | Résultat vérifié |
|---|---|
| `STRIPE_SECRET_KEY` | Présente ; format serveur restreint `rk_live_` conforme au validateur existant |
| `STRIPE_PUBLISHABLE_KEY` | Présente ; format `pk_live_` conforme |
| `STRIPE_WEBHOOK_SECRET` | Présent ; format `whsec_` conforme |
| `STRIPE_ACCOUNT_ID` | `acct_1Ssml1FUfQMMoBoK` |
| `STRIPE_API_VERSION` | `2026-08-26.dahlia` |
| `STRIPE_PAYMENT_METHOD_TYPES` | `card` |
| `STRIPE_MINIMUM_CENTS` | `50` |
| `STRIPE_LIVE_CONFIGURATION_REFERENCE` | `B9-2026-11-04-compte-qualifie-CS-test-valide-lot2-verifie-B8-desactivee` |
| `COMMERCIAL_CHECKOUT_DATABASE` | `d2cuahjo0ujkvg`, cohérent avec la connexion à la base vérifiée avant saisie |
| `COMMERCIAL_CHECKOUT_ENABLED` | **`false`** |
| `RECIPE_ACCESS_ENABLED` | **`true`** |
| `APP_HOST` | **Inchangé**, comparaison d'empreinte conforme |

La **release v31**, créée le **04/11/2026 à 18:11:42 CET**, est **`succeeded`**.
**`web.1` est `up` sur v31**, créé à **18:12:05 CET**. Le SHA applicatif reste
**`3803eb9d8a281b43393815164e1e36d140526686`** : aucun nouveau déploiement de code.
Le contrôle HTTP après redémarrage confirme à nouveau **401 sans Basic** et
**200 avec Basic** sur `/up`. Ces observations établissent le démarrage de
l'application ; aucun log brut ou sensible n'est consulté pour ce contrôle.

Une première lecture Stripe complémentaire s'arrête sur une erreur opérateur
sans résultat exploitable. Le contrôle ciblé suivant réussit : identité du
compte principal avec accès opérateur **live**, puis relecture officielle **v1**
de la destination. Aucun appel de modification Stripe n'est exécuté dans cette
vérification et la clé runtime n'est pas utilisée.

| Destination live | Résultat relu par l'API v1 |
|---|---|
| ID | `we_1UY6y0FUfQMMoBoKh2Mvm2ha` |
| Compte | `acct_1Ssml1FUfQMMoBoK` |
| Mode / état | **`livemode=true`, `status=enabled`** |
| URL | `https://svl-rails-5d3ac84e41ee.herokuapp.com/webhooks/stripe` |
| Version API | **`2026-08-26.dahlia`** |
| Abonnements exacts | `checkout.session.completed`, `checkout.session.async_payment_succeeded` |

Le format **Snapshot** et le périmètre compte propre ont été établis par les
relectures v1/v2 à la création (§19) ; le contrôle final réussi de cette étape
porte sur la représentation v1. Aucun changement de la destination live n'est
effectué depuis sa création.

### Portée, preuves filtrées et clôture technique

La présence et le format des clés ne prouvent pas leur validité cryptographique
ni leur appartenance au compte. Leur provenance et le choix du secret de la
destination live reposent sur la saisie directe et les déclarations du
propriétaire. Aucun appel Stripe avec la clé runtime live, aucune Session live,
aucun paiement ni webhook live signé n'est testé. La qualification Checkout
Sessions **test** du §16 est conservée ; Payment Intents Read n'a toujours pas
fait l'objet d'une lecture qualifiante.

Preuves hors dépôt en **0600**, sans valeur de clé, URL de base ou log brut :

- `/tmp/svl-ticket22e2b9/lot3-live-before.json` : attachement, base, gardes,
  empreinte `APP_HOST` et date des précontrôles.
- `/tmp/svl-ticket22e2b9/lot3-live-heroku-verified.json` : booléens des paramètres,
  release, SHA, dyno et statuts HTTP.
- `/tmp/svl-ticket22e2b9/lot3-live-webhook-v1-verified.json` : identité et
  configuration publique filtrée de la destination live.

**Raccordement technique B9 achevé ; aucun obstacle de configuration constaté
dans les contrôles autorisés.** Un seul secret webhook actif reste configuré
dans Rails, B8 est désactivée, le checkout demeure fermé et Basic actif.
L'ouverture commerciale et ses critères de validation restent un **ticket
distinct**, sous autorisation explicite. Aucun test déjà validé n'est relancé,
aucune Session ou paiement créé, aucun trigger, resend, changement de code,
permission, nouvelle destination, migration manuelle ou déploiement applicatif.
Seul le rapport est complété localement ; **aucun commit ni push**.
