# Ticket 21O-B2 — Banc de recette Stripe Checkout sandbox

Branche `boutique`, 19 octobre 2026. **Préparation et tests locaux uniquement.**
Aucune session distante créée, aucun paiement effectué, aucun trigger CLI lancé,
aucune expédition, étiquette, connexion SMTP ou ouverture du checkout commercial.
Le propriétaire doit autoriser séparément la première recette distante.

## 1. Audit préalable et décision d’isolation

Lecture intégrale de [21O-A](TICKET_21O_A.md), [21O-B1](TICKET_21O_B1.md),
[21N](TICKET_21N.md), [21M](TICKET_21M.md), [21C](TICKET_21C.md) et
[21D](TICKET_21D.md), puis inspection des contrôleurs, services, modèles,
contraintes, notifications et tests correspondants.

La garde publique 21O-A reste fermée. `stripe trigger checkout.session.completed`
sans référence locale conserve son **422 attendu**. Ajouter un paramètre HTTP,
une clé de test ou un simple `livemode: false` ne donne aucun accès commercial.

Le dispositif utilise obligatoirement une **base PostgreSQL séparée nommée
`svlrails_stripe_sandbox`**, sous Rails `development`. Ne jamais la remplir avec
une copie des données development, production ou des clients. Cette séparation
empêche de confondre les ventes synthétiques avec les historiques et évite toute
adoption d’une commande existante. Le serveur de recette écoute seulement en local.

## 2. Architecture et garanties d’accès

- [StripeSandboxBench](../app/services/stripe_sandbox_bench.rb) : préparation locale,
  émission explicitement confirmée, statut, annulation prouvée et archivage.
- [StripeSandboxAccess](../app/services/stripe_sandbox_access.rb) : capacité serveur
  liée à une seule recette ; jamais issue de paramètres HTTP.
- [StripeSandboxRun](../app/models/stripe_sandbox_run.rb) : référence aléatoire,
  produit/promotion isolés, commande unique, compte attendu, empreinte SHA-256 de
  la clé et date de confirmation. La provenance est signée avec le vérificateur
  Rails et liée à ces identités, y compris l’ID de commande.
- [StripeSandboxDelivery](../app/services/stripe_sandbox_delivery.rb) : sélection et
  profil intégralement fictifs ; aucun fournisseur réseau ni solution de repli.
- [script/stripe_sandbox.rb](../script/stripe_sandbox.rb) : interface runner locale,
  confirmations saisies au clavier ; aucune route, page ou tâche automatique.

Tous les contrôles sont revérifiés à l’exécution : Rails development, nom réel de
la base via `current_database()`, activation `SVL_STRIPE_SANDBOX=21OB2`, compte
`SVL_STRIPE_SANDBOX_ACCOUNT=acct_…`, clés `sk_test_` et `pk_test_`, secret webhook
configuré. Production, test ordinaire, clés live/restreintes, configuration absente
ou provenance modifiée sont refusés. Les interfaces `for_test` restent absentes
lors d’un démarrage hors test ; la capacité sandbox n’ouvre jamais `public!`.

Le webhook recherche une recette persistée uniquement après authentification du
transport et identification d’une commande commerciale. Il vérifie la signature
serveur de sa provenance, le compte configuré, l’empreinte de clé, le produit,
la promotion, les coordonnées synthétiques, les snapshots et la génération.
Une commande commerciale ordinaire reste refusée, même avec un événement signé.
Aucun accès distant n’est nécessaire pour traiter le webhook.

Migration additive `20261019150000` : deux tables techniques, FK restrictives,
unicité référence/commande et unicité notification par recette/type/identité.
Aucun backfill ou modification de commande historique. Migration exécutée **en
Rails test seulement** pendant ce ticket ; la base development ordinaire n’est
pas migrée. Appliquer la migration avant tout usage du nouveau code ; pour la
recette, charger le schéma dans la base dédiée vide.

## 3. Données synthétiques et calculs commerciaux

Chaque recette reçoit `SVL-SANDBOX-` suivi de 32 caractères hexadécimaux. Aucun ID
client, produit du catalogue ou promotion existante n’est accepté en entrée.

| Donnée | Valeur technique synthétique |
| --- | --- |
| Email | référence en minuscules `@example.invalid` |
| Destinataire | Recette Sandbox |
| Adresse | 1 rue Fictive, 84000 Ville de test, FR |
| Produit | RECETTE SANDBOX — sans marchandise, SKU propre à la recette |
| Quantité et prix catalogue synthétique | 2 × 1750 centimes TTC |
| Promotion isolée | 100 centimes, une utilisation, limitée par email |
| Transport | relais fictif, profil 999 g / 30 × 20 × 10 cm, sans Sendcloud |
| Fiscalité | hypothèse technique 550 points de base, pending_validation |
| Total issu de 21K | 3500 − 100 + 390 = **3790 centimes EUR** |

SessionCart et CheckoutAttempt construisent une nouvelle identité serveur.
CommercialCheckout utilise son devis accepté, le calculateur 21K, ses snapshots,
le registre de colis, la réservation 21M et la validation intertables 21N. Aucun
`Order paid` ou montant de commande arbitraire n’est écrit. Le profil porte la
référence de recette et `test_data: true` ; sa validation technique ne valide
aucun vrai colis, tarif, taux fiscal ou contrat de transport.

L’association `order.stripe_sandbox_run` marque explicitement les commandes.
`Order.commercial_sales` exclut ces IDs pour de futurs exports/indicateurs ; aucun
export comptable n’existe actuellement dans le dépôt. **Ne pas exporter la base
technique ni copier ses lignes vers une base commerciale.** Une requête SQL brute
sur Order ne filtre pas implicitement les recettes. Les produits techniques sont
actifs uniquement dans la base dédiée, puis désactivés lors de l’archivage.

## 4. Contrat SDK Stripe réel et requête persistée

Gem installée inspectée : **stripe 19.6.2**, version générée
**2026-08-26.dahlia** (`Stripe::ApiVersion::CURRENT`). La recette fixe cette version
explicitement sur le client et chaque appel ; elle ne modifie pas la version
globale du parcours historique. La version `api_version` d’un événement décrit
son rendu et peut différer de celle de création de la session.
[Versionnement](https://docs.stripe.com/api/versioning),
[objet Event](https://docs.stripe.com/api/events/object).

Interfaces contrôlées dans les sources installées du SDK officiel :
`StripeClient.new(key, stripe_version:, api_base:)`,
`v1.accounts.retrieve_current(params, opts)`, `v1.balance.retrieve(params, opts)`,
`v1.checkout.sessions.create(params, opts)`, `retrieve(id, params, opts)`,
`expire(id, params, opts)` et `v1.payment_intents.retrieve(id, params, opts)`.
`SessionCreateParams`, ses structures imbriquées et sa coercition des clés chaînes
ont aussi été inspectés. Un test traverse le vrai client, la coercition,
l’encodage formulaire et les headers jusqu’au transport remplacé localement.
Il vérifie quantité, prix net, transport, métadonnées, version et idempotence.

Le client réel n’est construit que pour `emit`/`cancel` après confirmation.
Avant toute mutation, il consulte `/v1/account` et `/v1/balance` : ID identique au
compte autorisé et `balance.livemode == false` requis. L’API est fixée à
`https://api.stripe.com`, sans Connect ni base alternative.
[Balance du compte authentifié](https://docs.stripe.com/api/balance/balance_retrieve).

La requête 21N demeure inchangée : prix TTC nets de remise, une option de port
fixe, EUR, `order_id`, `payment_generation` et `quote_digest` sur Session et
PaymentIntent. Stripe Tax, codes/coupons distants, Adaptive Pricing et recovery
sont désactivés. Le total vient exclusivement de Rails.
[Paramètres Checkout](https://docs.stripe.com/api/checkout/sessions/create).

Chaque génération fige ses paramètres, version et clé avant le réseau. Pour le
banc, la clé est `sandbox-REFERENCE-order-ID-generation-N` : la référence aléatoire
évite aussi les collisions après recréation d’une base locale. Timeout : même
clé et même requête, fenêtre conservatrice de 23 h ; au-delà, rapprochement.
Aucun contournement par une nouvelle clé.
[Idempotence Stripe](https://docs.stripe.com/api/idempotent_requests).

**Limite de vérification documentaire :** les pages officielles générales ont
été consultées ; leur variante demandée avec `api-version=2026-08-26.dahlia`
n’était pas accessible par l’outil de consultation. La correspondance locale
repose sur les sources générées du SDK installé pour cette version. L’acceptation
serveur exacte, les droits et les réglages de ce compte ne sont pas encore prouvés :
ils doivent être vérifiés avant/pendant la recette autorisée, sans présumer qu’un
transport simulé vaut acceptation Stripe.

## 5. Webhook signé, garanties financières et notifications

Le véritable `/webhooks/stripe` conserve la vérification du corps brut et de
`Stripe-Signature` avant tout traitement. La recette distante doit recevoir le
véritable événement snapshot transféré et signé par **Stripe CLI**. Aucun événement
signé localement n’a été utilisé pour prétendre valider cette étape distante.
Les signatures synthétiques des tests automatiques sont uniquement des tests
locaux du contrôleur, clairement distincts de la future recette.
[Forwarding Stripe CLI](https://docs.stripe.com/cli/listen).

Les règles financières 21O-A restent communes : mode, statut, EUR/montant entier,
référence locale, métadonnées exactes, génération émise, `livemode: false` sur
événement/session/configuration, session et PaymentIntent. paid/paid_at,
confirmation promotionnelle, génération et notifications sont atomiques sous
verrou Order. Un événement répété ou un autre événement du même encaissement
n’ajoute ni notification ni consommation. Aucun remboursement automatique.

Pour une recette, CommercialCheckoutNotifications écrit dans
`stripe_sandbox_notifications` **dans la transaction métier**, sans Solid Queue,
ActionMailer ou SMTP. Les créations, paiements, annulations et incidents sont
simulés et consultables avec `status`. Une panne de cette insertion annule aussi
paid, promotion et première notification. OrderMailer refuse en plus toute
commande marquée sandbox, même appelée directement. Les commandes ordinaires
conservent leurs jobs existants et leurs tests de rollback.

Les données imbriquées des événements (`data`, `_json`) sont filtrées des logs
Rails ; les exceptions SDK ne sont pas imprimées intégralement par le runner.
Le banc refuse un logger Stripe ou un niveau Stripe configuré pour éviter le
journal de corps SDK. Aucun secret ni payload brut dans les sorties du script.
Ne pas activer `STRIPE_LOG`, `stripe listen --print-json` ou enregistrer le secret
que la CLI annonce au démarrage. Aucun fichier `.env` n’a été modifié.

## 6. Reprises et incidents

| Situation | Conduite préparée / testée localement |
| --- | --- |
| Rejeu du même webhook | Même confirmation et même simulation, sans doublon |
| Webhook avant réponse de création | Liaison depuis génération émise et requête figée ; paiement conservé ; retour de création signale review si Order a changé |
| Création concurrente | Même verrou consultatif PostgreSQL ; seconde demande Busy ; une génération |
| Timeout réseau | creating durable, reprise de la même requête/clé ; aucun nouveau paiement forcé |
| Session incohérente | review ; aucune confirmation ni génération de remplacement |
| Paiement distinct | Incident durable et une alerte simulée ; consommation initiale conservée |
| Annulation | Lecture/expiration/relecture distante hors transaction, toutes générations et éventuel PaymentIntent canceled requis |
| Paiement tardif | Order reste cancelled, paid_at absent, incident et promotion review ; aucune réouverture |
| État incertain / panne notification | Refus ou rollback et reprise ; aucune libération de quota à l’aveugle |

Le test de course utilise deux connexions PostgreSQL distinctes et Queue, sans
verrou simulé. Les suites de concurrence 21C/21M/21N/21O-A restent exécutées.
Les connexions doivent conserver leur session PostgreSQL ; pas de transaction
pooling ni transaction SQL englobant les appels Stripe. Les scénarios distants
d’incident sont à organiser séparément après autorisation ; aucun second paiement
fictif forcé, événement forgé, remboursement ou mutation distante automatique.

## 7. Procédure opérateur — à exécuter après autorisation distincte

1. Dans le Dashboard Stripe, choisir le compte dédié **et son sandbox précis**,
   relever son ID `acct_…`, vérifier les clés du même environnement et les droits.
   L’accès sandbox exige les permissions de ce sandbox ; le poste doit pouvoir
   créer/lire/expirer Checkout, lire Account/Balance et lire PaymentIntent.
   [Sélection et accès sandbox](https://docs.stripe.com/sandboxes).
   Une clé `sk_test_` seule ne prouve pas le choix du bon sandbox plutôt que du
   mode test ordinaire : la sélection Dashboard et l’ID attendu sont obligatoires.

2. Dans un terminal local protégé, exporter uniquement la configuration non
   secrète suivante, en remplaçant le compte. Conserver les secrets dans leur
   configuration locale déjà provisionnée, sans les afficher ni modifier `.env` :

   ```sh
   export RAILS_ENV=development
   export DATABASE_URL=postgresql:///svlrails_stripe_sandbox
   export SVL_STRIPE_SANDBOX=21OB2
   export SVL_STRIPE_SANDBOX_ACCOUNT=acct_REMPLACER
   ```

   Vérifier ce nom de base avant les commandes suivantes. Créer une base **vide**,
   sans seeds, dumps de clients ou données de production :

   ```sh
   bin/rails db:create
   bin/rails db:schema:load
   ```

   `db:schema:load` est réservé à cette base neuve ; ne jamais le lancer sur une
   base contenant des données à conserver. Ces commandes n’ont pas été exécutées
   contre une base de recette ou development pendant ce ticket.

3. Vérifier le profil CLI déjà authentifié dans le même sandbox. Si plusieurs
   profils existent, employer le bon `--project-name` sur toutes ses commandes.
   Sans afficher de clé, vérifier uniquement l’ID et le mode :

   ```sh
   stripe get /v1/account | ruby -rjson -e 'puts JSON.parse(STDIN.read).fetch("id")'
   stripe get /v1/balance | ruby -rjson -e 'puts JSON.parse(STDIN.read).fetch("livemode")'
   ```

   L’ID doit correspondre à `SVL_STRIPE_SANDBOX_ACCOUNT`, et le mode être `false`.
   Ne jamais employer `--live`. Le précontrôle SDK refait ces deux vérifications
   avec la clé Rails avant toute mutation. Ne pas coller les sorties secrètes CLI.

4. Démarrer le forwarding sans sortie JSON complète :

   ```sh
   stripe listen --events checkout.session.completed,checkout.session.async_payment_succeeded --forward-to http://127.0.0.1:3102/webhooks/stripe
   ```

   Le secret local déjà configuré doit être celui annoncé par ce listener/profil.
   En cas d’écart, arrêter et faire corriger la configuration sécurisée avant la
   recette, sans afficher/copier le secret dans les rapports. Garder ce terminal.

5. Avec les mêmes exports et le secret webhook correct, lancer le serveur :

   ```sh
   bin/rails server -b 127.0.0.1 -p 3102
   ```

   Aucun worker mail n’est nécessaire aux notifications simulées. Ne pas exposer
   ce serveur sur Internet ni visiter/ouvrir un checkout commercial public.

6. Dans un autre terminal avec la même configuration, préparer les seules données
   locales, en saisissant exactement `SANDBOX acct_…` à l’invite :

   ```sh
   bin/rails runner script/stripe_sandbox.rb prepare
   ```

   Conserver la référence `SVL-SANDBOX-…`, l’ID local, la génération, la clé persistée,
   l’empreinte et le total EUR. Vérifier pending, promotion held et deux
   notifications simulées. Aucun appel Stripe n’a encore lieu. Remplacer
   `REFERENCE` ci-dessous par cette référence, sans utiliser un ancien ID client.

7. **Seulement après validation explicite du propriétaire pour la session distante** :

   ```sh
   bin/rails runner script/stripe_sandbox.rb emit REFERENCE
   ```

   Saisir exactement `CREATE REFERENCE`. Les lectures de compte/mode précèdent
   l’émission. Le runner présente uniquement l’URL HTTPS `checkout.stripe.com`
   d’une session `cs_test_…`. La garder privée et l’ouvrir manuellement.
   Les URLs de retour sont volontairement `https://example.invalid/REFERENCE/…` :
   elles ne créent aucune route ni preuve de paiement, et ne sont pas navigables.

8. Sur cette page **sandbox**, vérifier 2 unités nettes à 17 EUR, port 3,90 EUR et
   total **37,90 EUR**. Effectuer soi-même le paiement avec un moyen de test de la
   [documentation Stripe officielle](https://docs.stripe.com/testing).
   Aucune saisie de carte n’est automatisée, aucune carte réelle ne doit être utilisée.

9. Observer le retour HTTP 200 dans le listener pour le vrai événement signé,
   puis consulter le statut local :

   ```sh
   bin/rails runner script/stripe_sandbox.rb status REFERENCE
   ```

   Vérifier paid, paid_at non nul, session et PaymentIntent correspondant au
   Dashboard, génération completed, promotion confirmed, quatre notifications
   simulées et aucun incident. Conserver ces références et le résultat HTTP,
   jamais le payload, l’URL complète, une clé ou le secret webhook.
   La suite locale ne constitue pas une preuve que cette étape a été réalisée.

10. Pour une commande encore pending, une annulation distante demande son propre
    choix explicite et la saisie `EXPIRE REFERENCE` :

    ```sh
    bin/rails runner script/stripe_sandbox.rb cancel REFERENCE
    ```

    Cela peut expirer une vraie session **sandbox** ; ne pas lancer cette commande
    sans autorisation de cette action. En cas de timeout/review, conserver les
    traces et rapprocher dans Stripe ; ne pas réécrire les identifiants, marquer
    paid manuellement ou effacer les marqueurs pour forcer une reprise.

11. Après paiement ou annulation prouvée, sans incident/review ouvert, archiver en
    saisissant `ARCHIVE REFERENCE` :

    ```sh
    bin/rails runner script/stripe_sandbox.rb archive REFERENCE
    ```

    L’archive conserve commande, provenance, générations, preuve et notifications ;
    elle désactive produit/promotion et empêche une nouvelle émission par le banc.
    Les webhooks tardifs restent traitables avec la configuration de recette active.
    Résoudre les review avant archivage ; aucun nettoyage automatique ne supprime
    un état financier incertain. En cas d’échec de préparation locale, retrouver
    les recettes dans la console de la **base dédiée**, reprendre la préparation
    seulement si aucune Order n’est associée, ou faire un rapprochement si elle
    existe. Ne pas réutiliser une commande extérieure au banc.
    Après rapprochement final, arrêter serveur/listener et retirer les exports
    d’activation des terminaux. Conserver une archive technique à accès restreint.

## 8. Validation locale

Résultats sur le code définitif :

- `bin/rails test` : **523 tests, 12 002 assertions**, aucun échec, erreur ou skip.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **21 tests, 661 assertions**, aucun échec, erreur ou skip.
- Sélection explicite banc + concurrence commerciale/annulation/promotion/générations :
  **40 tests, 377 assertions**, aucun échec, erreur ou skip.
- RuboCop : **18 fichiers Ruby**, aucune infraction.
- `git diff --check`, liens locaux et espaces/newlines des nouveaux fichiers : réussis.
- Démarrage development ordinaire : garde publique fermée, banc refusé,
  interfaces `for_test` absentes.
- Empreintes et nombres de lignes des **25 tables development inchangés**.
  Les 13 captures système régénérées ont été restaurées à leurs octets initiaux.

Un premier passage de la sélection concurrente a rencontré la contrainte
`stripe_checkout_attempts_dates` dans un test 21N existant : l’horodatage relevé
après le réseau était antérieur au premier envoi. La sélection complète relancée
passe sans assouplir les contraintes. Conserver une horloge machine stable ; une
anomalie de date doit rester bloquante. Le log de ce passage est conservé dans
`concurrency-first.log`. Le chargement des factories de test précède explicitement
la substitution development des nouveaux tests, pour préserver les workers
parallèles et les interfaces réservées au démarrage Rails test.

Les tests automatiques remplacent uniquement les fences development/base pour
exercer le banc dans les bases de test, et le transport SDK pour empêcher toute
socket. Ils utilisent de vrais commits/rollbacks PostgreSQL, le contrôleur,
les signatures synthétiques locales, le SDK et les services métier réels.

Logs de validation non sensibles : `/tmp/svl-ticket21ob2/`.

## 9. Limites et conditions avant première recette distante

- Obtenir l’autorisation explicite du propriétaire pour la création de session,
  puis le paiement manuel fictif ; aucune autorisation distante n’est déduite de
  ce ticket de préparation ou des clés présentes.
- Confirmer compte/sandbox/profil CLI, droits, version API exacte disponible,
  minimum applicable au compte, moyens de test et secret du bon listener.
  Le seuil technique EUR de 50 centimes ne vaut pas validation commerciale.
- Créer uniquement la base dédiée vide et vérifier le serveur local, les filtres
  de logs, l’absence de logger Stripe et les secrets locaux sans les afficher.
- Le rapprochement Stripe réel, les envois CLI et la carte manuelle restent **à
  réaliser**. Le SDK local et les doubles ne prouvent pas l’acceptation serveur.
- Les signatures de provenance protègent le chemin applicatif normal ; un opérateur
  avec accès Ruby/SQL et aux secrets Rails reste privilégié. Ne jamais retirer
  une association sandbox ou copier ces données dans une base de ventes.
- Si un webhook gagne pendant la création, paid est conservé et la génération
  peut passer en review lors du retour réseau ; rapprochement manuel avant archive.
  Une perte de clé Rails/fingerprint ou un changement de compte ferme la capacité :
  restaurer la configuration autorisée, sans adopter ni payer à nouveau la commande.
- Aucun validation fiscale/logistique commerciale, déploiement, activation publique,
  email réel, facture comptable, expédition, remboursement ou purge distante n’est
  inclus. La validation commerciale et l’ouverture requièrent un travail séparé.

**Arrêt après préparation et tests locaux.**
