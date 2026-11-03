# Ticket 22E2-B8 — Configuration Stripe et webhook Heroku

3 novembre 2026 — branche `preproduction`, base Git `dba9f9d`, application
**`svl-rails`**.

**Réception HTTPS et signature réelle de la destination test principale
validées.** Après un premier essai échoué et le diagnostic B8-bis, une seconde
simulation corrigée a reçu sa propre autorisation : elle produit un événement
reçu deux fois, dont une tentative automatique, avec **HTTP 422 attendu** pour
absence de commande Rails associée. Ce 422 est un refus métier et un statut
HTTP non acquitté, pas une preuve de paiement commercial. Checkout fermé,
données et jobs Rails inchangés ; aucun rejeu volontaire. Arrêt après ce rapport.

Contexte lu : [22E2-A](TICKET_22E2_A_STRIPE_LIVE.md),
[B1](TICKET_22E2_B1_PREVOL.md), [B4](TICKET_22E2_B4_DEPLOIEMENT_PRIVE.md),
[remédiation B5](TICKET_22E2_B5_REMEDIATION_SECRETS.md),
[B6](TICKET_22E2_B6_RECETTE_GMAIL.md),
[B7](TICKET_22E2_B7_SAUVEGARDES.md).

## 1. Comptes et modes effectivement confirmés

Le propriétaire désigne le compte marchand **« spiruline-ventoux-luberon.fr »**,
**`acct_1Ssml1FUfQMMoBoK`**, pour Rails, et choisit finalement son **mode test**.
Il précise que WordPress chez Ionos utilise le Crédit Agricole, et non Stripe.
Aucune modification de WordPress, de cette intégration ou de ses DNS.

Après correction de l'environnement et nouvelle authentification effectuée par
le propriétaire, les contrôles structurés confirment :

| Contrôle, répété immédiatement avant chaque invocation autorisée | Résultat |
| --- | --- |
| Compte actif CLI | `acct_1Ssml1FUfQMMoBoK` |
| Mode effectif | **`test`** |
| Autorisations de la session | Un seul compte, avec modes **`["test"]`** exclusivement |
| `GET /v1/account` | **`acct_1Ssml1FUfQMMoBoK`**, identique à la cible |
| Identité renvoyée par l'API | Nom Dashboard `spiruline-ventoux-luberon.fr`, pays FR ; nom juridique et nom de profil non renseignés |
| Destination | Identifiant, mode test, URL, description, version, état activé et deux événements conformes |
| Inventaire v1 avant simulation | Une seule destination, celle de B8 |

Le libellé « sandbox » de `stripe login list` a été recoupé avec le mode
structuré `test` et l'identifiant API ; il ne justifie pas de choisir un autre
compte. Aucun droit d'encaissement live n'est qualifié par ces lectures.

Un environnement précédemment utilisé, **`acct_1URBra7z2K2NnSCe`**, avait été
explicitement autorisé par le propriétaire avant une première création. Son
rattachement au marchand n'a **jamais été établi indépendamment par l'agent**.
Lorsqu'il n'apparaît pas dans les environnements du Dashboard, le propriétaire
l'exclut de B8 et demande de conserver sa destination sans intervention. Cette
exclusion est respectée : aucune ancienne session restaurée, aucun appel à cet
environnement depuis cette décision. Le sandbox privé visible dans son
Dashboard, `acct_1SsfzKAQKOR0mfsH`, n'est pas la cible finale retenue.

## 2. Destinations réellement créées

Deux créations ont reçu chacune leur autorisation explicite, dans deux
comptes/environnements distincts :

| Rôle | Compte, mode et identifiant |
| --- | --- |
| **Destination B8 actuelle** | `acct_1Ssml1FUfQMMoBoK`, test : **`we_1UXl8oFUfQMMoBoKgdju35Jz`** |
| Historique désormais exclu | `acct_1URBra7z2K2NnSCe`, test : `we_1UXkFO7z2K2NnSCe1psExKwe`, laissé inchangé |

Configuration approuvée, créée et relue pour la destination principale :

| Paramètre | Valeur |
| --- | --- |
| Description | `SVL Rails - B8 - test - Snapshot` |
| URL exacte | `https://svl-rails-5d3ac84e41ee.herokuapp.com/webhooks/stripe` |
| Format | **Snapshot** |
| Version API | **`2026-08-26.dahlia`** |
| Événements exclusivement | `checkout.session.completed`, `checkout.session.async_payment_succeeded` |
| Portée | Compte lui-même, `connect=false` |
| État relu | Activé, `livemode: false` |

Avant chaque création autorisée, inventaires v1 et v2 vides dans la cible
concernée. Chaque création est un seul POST `/v1/webhook_endpoints`, avec une
clé d'idempotence spécifique ; après la création principale, la relecture et
la liste v1 confirment un seul endpoint dans ce mode test. Aucune destination
existante modifiée, supprimée ou désactivée ; aucun abonnement supplémentaire.
Les réponses susceptibles de contenir le secret sont capturées en mémoire,
sans extraction, affichage ou sauvegarde de sa valeur.

La gem **Stripe 19.6.2**, locale et déployée, déclare
`Stripe::ApiVersion::CURRENT == "2026-08-26.dahlia"`, recoupé avec son
[code officiel](https://github.com/stripe/stripe-ruby/blob/v19.6.2/lib/stripe/api_version.rb).
La version choisie a été acceptée et relue sur la destination. Aucune montée
vers une version récente/preview, aucun changement du défaut global du compte
et aucun choix du format Thin. Le contrôleur utilise le corps brut et attend
`data.object` ; il ne valide pas lui-même le champ d'enveloppe `api_version`.

## 3. Paramètres configurés et confidentialité

Le propriétaire confirme la saisie du secret de la **destination principale**
directement dans les Config Vars Heroku. Le contrôle distant confirme sa
présence dans l'ENV, son chargement Rails et le format attendu, sans valeur.
Aucun secret copié dans la conversation, Git, un fichier de preuve ou le poste.
Aucun `.env` local recopié. Aucun paramètre Heroku modifié par l'agent.

| Paramètre | Dernier contrôle de présence sur Heroku |
| --- | --- |
| `STRIPE_SECRET_KEY` | Absent de l'ENV et de la configuration effective Rails |
| `STRIPE_PUBLISHABLE_KEY` | Absent de l'ENV et de la configuration effective Rails |
| `STRIPE_WEBHOOK_SECRET` | **Présent et chargé**, saisi par le propriétaire |
| `STRIPE_ACCOUNT_ID` | Absent |
| `STRIPE_LIVE_CONFIGURATION_REFERENCE` | Absent |
| `STRIPE_API_VERSION` | Absent côté application ; version de destination fixée séparément |
| `STRIPE_PAYMENT_METHOD_TYPES` | Absent |
| `STRIPE_MINIMUM_CENTS` | Absent |
| `APP_HOST` | Présent, hostname Heroku exact de `svl-rails` |

`RECIPE_ACCESS_ENABLED=true`, **`COMMERCIAL_CHECKOUT_ENABLED=false`** et
`CommercialCheckoutAccess.open? == false` sont vérifiés avant/après la recette.
Les deux activations sandbox applicatives sont absentes. Le webhook peut
vérifier une signature sans clé API Stripe côté Rails ; cela ne rend pas le
checkout commercial de production utilisable en test.

La saisie initiale du secret est déclarée par le propriétaire ; sa présence et
son préfixe ne prouvaient pas seuls sa provenance. La réception réelle décrite
au §5 confirme ensuite son fonctionnement cryptographique avec la destination
principale, sans afficher le secret ni l'en-tête de signature.

Après l'incident B5, aucune Config Var brute, détail complet de release, URL de
credentials, échange SMTP ou payload financier n'est affiché. Les logs Heroku
sont capturés uniquement en mémoire puis réduits aux identifiants techniques,
horodatages, chemins et codes HTTP autorisés. Le filtrage existant de `data`,
`_json`, secrets, Authorization et arguments des jobs est conservé.

Le contrôle des permissions locales, sans lecture du contenu des credentials,
trouve `~/.config/stripe/` en **0700** et `credentials.json` en **0600**, appartenant
à l'utilisateur courant, sans lien symbolique : aucune correction ni chmod.
L'avertissement de stockage en clair hors trousseau est déclaré par le
propriétaire ; les permissions ne constituent pas un chiffrement.

## 4. Vérifications HTTPS et tests réellement exécutés

Requêtes sur le hostname public, certificat TLS vérifié ; Basic reste en mémoire.
Les POST négatifs utilisent `{}`, sans données de paiement.

| Requête | Résultat observé |
| --- | --- |
| HTTP `GET /` | **301** vers HTTPS, avant challenge Basic |
| HTTPS `GET /`, `/admin`, `/commande`, anonymes | **401**, Basic |
| `GET`, `HEAD`, `PUT /webhooks/stripe`, anonymes | **401**, Basic |
| `POST /webhooks/stripe/`, `/webhooks/stripe/extra`, `/webhooks/stripe-other`, anonymes | **401**, Basic |
| POST exact `/webhooks/stripe`, sans signature | Avant secret **503** ; après secret **400**, sans Basic |
| POST exact `/webhooks/stripe`, signature invalide | Avant secret **503** ; après secret **400**, sans Basic |
| `GET /up`, Basic valide | **200** |
| `GET /commande`, Basic valide | **403**, checkout fermé |

Les deux séries de quatorze contrôles ont les codes attendus et
`Cache-Control: private, no-store`. Une requête HTTPS anonyme indépendante
retourne également 401. Avant/après chacun des deux essais autorisés, les quatre contrôles
`/up`, checkout authentifié, signature absente et signature invalide sont
répétés : **200 / 403 / 400 / 400**.

Les six fichiers déployés contrôlés — contrôleur webhook, traitement Stripe,
Basic, garde commerciale, settings Stripe et filtre de paramètres — ont des
empreintes identiques localement et sur Heroku avant/après l'essai. Aucun
contrôleur modifié pour transformer un 422 en 200.

Réutilisation des tests existants :

```sh
PARALLEL_WORKERS=1 bin/rails test \
  test/lib/private_recipe_access_test.rb \
  test/integration/private_recipe_access_test.rb \
  test/integration/stripe_webhooks_test.rb \
  test/integration/stripe_webhook_diagnostics_test.rb \
  test/integration/commercial_checkout_webhook_test.rb \
  test/integration/commercial_checkout_live_test.rb
```

**50 tests, 821 assertions, zéro échec, erreur ou skip.** Ces tests locaux
utilisent signatures synthétiques et transports simulés. Ils couvrent corps
brut, signatures absentes/invalides/périmées, corps modifié, Basic exact,
événement inconnu, commande absente, démo sans métadonnées et refus d'un événement
test pour une génération live. Les tests nommés « live » simulent la production
localement ; aucune session distante n'y est créée. Les suites intégrale et
système ne sont pas relancées : aucun code applicatif changé. Les restrictions
PostgreSQL/réseau du sandbox ont nécessité des relances autorisées des seuls
contrôles concernés.

## 5. Essais autorisés, diagnostic B8-bis et réception réelle

Il y a **deux invocations au total, chacune autorisée séparément et limitée à
une invocation**, dans le même mode test principal. Aucun rejeu d'événement,
aucune troisième simulation, session live, transaction réelle ou ouverture.

### Premier essai : échec expliqué par B8-bis

Le 03/11/2026, **18:36:31–18:36:35, Paris**, la première invocation utilise
`--remove payment_method:billing_details.email`. La CLI sort en **1** à
`payment_page_confirm`. Une session de test reste `open` / `unpaid`, sans
PaymentIntent ; seuls `product.created` et `price.created` sont présents dans
la fenêtre. Aucun `checkout.session.completed`, aucune livraison de cet événement
ni 422 observé jusqu'à **18:43:15**, soit 6 min 44 s après le début.

Session initiale conservée, sans confirmation, expiration ou suppression :
`cs_test_a1GK8HwdLlSszJtEa3jUm7Vevq60xWFUcxHPi9JQmVXI9rKAdJwL8eE7PA`.

Le propriétaire fournit ensuite l'extrait expurgé des logs Stripe pour la
requête de confirmation :

| Diagnostic B8-bis | Valeur |
| --- | --- |
| Statut HTTP, confirmé par le propriétaire | **400** |
| `error.type` | `invalid_request_error` |
| `error.code` | `checkout_confirm_error` |
| Raison technique | **`billing_details_name_blank`** |
| Paramètre | `payment_method[billing_details][name]` |

La [fixture officielle 1.54.0](https://github.com/stripe/stripe-cli/blob/v1.54.0/pkg/fixtures/triggers/checkout.session.completed.json)
fournit bien les champs de facturation nécessaires. Mais le
[code `Remove` de cette version](https://github.com/stripe/stripe-cli/blob/v1.54.0/pkg/fixtures/fixtures.go#L239-L252)
supprime la clé supérieure construite par
[`buildRewrites`](https://github.com/stripe/stripe-cli/blob/v1.54.0/pkg/fixtures/fixtures.go#L480-L532).
L'option imbriquée efface donc **tout `billing_details`**, y compris le nom et
l'adresse, et non uniquement l'email. Cette adaptation proposée par l'agent
était inadaptée à cette version ; elle explique le refus Stripe. Aucune
correction Rails ou Heroku n'est requise pour cette cause. L'extrait historique
provient du propriétaire, pas d'une consultation directe du Dashboard par l'agent.

Les lectures B8-bis confirment le compte principal exclusivement en test,
la capacité carte active et la session non payée sans PaymentIntent. Aucun
nouvel essai ou changement de ressource n'est exécuté pendant ce diagnostic.
La documentation indique que les paiements de test n'envoient pas de reçus
email automatiques ; retirer cet email n'était pas nécessaire à cette fin.
[Reçus Stripe](https://docs.stripe.com/receipts#before-you-begin).

### Second essai corrigé : une invocation sous nouvelle autorisation

Après validation du diagnostic, le propriétaire autorise explicitement une
seconde simulation unique, ses seuls objets de test, leur confirmation simulée
et les livraisons automatiques associées. Avant émission, le script contrôle :

- Compte local, contexte CLI et identité API : `acct_1Ssml1FUfQMMoBoK`.
- Une seule autorisation, mode **`test`** exclusivement ; aucune ancienne session.
- Destination **`we_1UXl8oFUfQMMoBoKgdju35Jz`**, test, activée, URL et description
  exactes, version **`2026-08-26.dahlia`**, exactement les deux événements prévus.
- **`COMMERCIAL_CHECKOUT_ENABLED=false`**, Basic actif, secret chargé, sources
  déployées conformes et photographie SQL READ ONLY des dix-huit tables.

Commande officielle exécutée **une seule fois pour cette autorisation** :

```sh
stripe trigger checkout.session.completed --api-version 2026-08-26.dahlia
```

**Aucun `--remove`, override ou changement de fixture.** Le marqueur de la
seconde invocation est distinct de celui du premier essai et écrit avant son
lancement ; aucune reprise automatique de la commande après erreur ou timeout.
La preuve de la première tentative est préservée. Les six étapes de la fixture
sont exécutées ; **code de sortie 0 et message de succès confirmé**.

| Résultat réel du second essai | Valeur |
| --- | --- |
| Début / fin, heure de Paris | **03/11/2026, 19:02:18 / 19:02:20** |
| Nombre d'invocations corrigées | **1** |
| Événement produit | **`evt_1UXm2KFUfQMMoBoKfdxyxxXe`** |
| Type | `checkout.session.completed` |
| Événement et session | Tous deux **`livemode: false`** |
| Session | `cs_test_a1DrqcvVXpcnNsDztzgwgYZItKd6akzVnjh4UKtPQFwj4EynJ1AxNzN6Rm` |
| Statut de paiement du scénario Stripe | `paid`, exclusivement simulé en test |
| Métadonnée `order_id` | **Absente** ; aucune commande Rails ciblée |
| `pending_webhooks` à la dernière lecture | **1**, réponse non acquittée en 2xx |

La fixture crée les seuls objets Stripe de test nécessaires et les événements
techniques associés. Son email de démonstration est conservé sans en afficher
la valeur. Aucun envoi manuel de reçu Stripe ou email Rails effectué. Les
objets des deux essais sont conservés ; aucune ressource préexistante modifiée.

### Livraison HTTPS, signature et refus métier

Le même identifiant d'événement est corrélé dans les paramètres Rails filtrés,
la réponse applicative et le routeur Heroku, via le même identifiant de requête.
Le routeur confirme l'hôte exact de B8 et **TLS actif**.

| Réception observée, Paris | Identifiant de requête | Rails / routeur |
| --- | --- | --- |
| **19:02:21.166528** | `6b3a3c86-2ac5-f8fe-2f0d-d380478fa155` | **422 / 422** |
| **19:02:38.547501** | `dfb73936-155c-b2f1-71dc-cb84f16abf5c` | **422 / 422** |

Les deux réceptions portent **`evt_1UXm2KFUfQMMoBoKfdxyxxXe`**, livrent la
version **`2026-08-26.dahlia`**, avec `data` masqué dans les logs. Le second
appel arrive environ **17,381 secondes** après le premier, sans action de renvoi
par l'agent : **une tentative automatique supplémentaire observée**. Aucun
`events resend`, autre trigger, ping ou signature fabriquée n'a été exécuté.

**Signature validée :** le code déployé inchangé vérifie la signature Stripe
sur `request.raw_post`, avec tolérance de 300 secondes, avant parsing et
traitement. Une signature absente/invalide donne 400. Ici le même événement
atteint le traitement puis **422** : le vérificateur de signature a été franchi
avec succès. Aucune signature ni valeur du secret n'est affichée pour établir
cette preuve ; la corrélation événement/requête, le statut et les empreintes du
code suffisent à constater l'exécution de cette branche.

**Refus métier attendu :** le snapshot de démonstration ne porte aucun
`metadata.order_id`. Le traitement existant le refuse avant recherche ou
création de commande. Il n'autorise donc ni paiement Rails, ni notification,
ni expédition. Aucun contrôleur n'est modifié pour fabriquer un succès 200.

**Résultat HTTP distinct :** Stripe reçoit 422, et non 2xx. La réception HTTPS
et la signature sont validées, mais la livraison n'est pas acquittée comme un
succès HTTP. `pending_webhooks: 1` demeure ; d'autres tentatives automatiques
peuvent suivre. Aucun statut Workbench n'est prétendu consulté directement :
les codes sont ceux effectivement observés côté Rails/routeur.

L'objet Event consulté par l'API porte `api_version: 2025-12-15.clover`, tandis
que l'enveloppe effectivement livrée à la destination porte
**`2026-08-26.dahlia`**. Les deux lectures sont conservées séparément : le
contrat livré à Rails est bien la version figée pour cette destination. Aucun
changement global de version du compte n'est effectué.
[Version des événements et destinations](https://docs.stripe.com/webhooks#api-versioning).

### Fenêtre d'observation et limites des retries

Dernière observation : **03/11/2026 à 19:05:35, Paris**, soit **3 min 17 s**
après le début de l'invocation corrigée. **Deux réceptions au total, dont une
nouvelle tentative automatique**, sont corrélées au même événement dans cette
fenêtre, toutes deux en 422. Les autres POST webhook de la fenêtre sont les
deux sondes négatives finales, en **400**, distinctes de ces réceptions.

Cette fenêtre bornée ne constitue pas une surveillance future. Les retries
ultérieurs de Stripe restent possibles et autorisés par le périmètre validé ;
aucun rejeu volontaire ni nouveau scénario n'est engagé. Les événements de
produit/prix et autres événements techniques ne justifient aucun abonnement
supplémentaire. Aucun événement artificiel n'est présenté comme preuve d'un
paiement réel.

## 6. Invariants Rails et limites de preuve

Photographies SQL **READ ONLY**, avant/après chacun des deux essais : mêmes
comptages et mêmes empreintes des champs sélectionnés sur les dix-huit tables.
Pour le second essai, la photographie finale est prise à **19:03:17, Paris**,
donc **après les deux réceptions signées observées**. Elle confirme leur absence
d'effet sur les commandes, notifications, jobs et expéditions. Les six fichiers
sources déployés contrôlés restent identiques avant/après.

| Données contrôlées | Après essai, identique à avant |
| --- | --- |
| Commandes, lignes, tentatives checkout/Stripe, incidents | **0** |
| Runs et notifications sandbox applicatives | **0** |
| Expéditions Sendcloud, réservations et consommations promotionnelles | **0** |
| Utilisateurs / produits | **1 / 4**, conservés |
| Jobs Solid Queue | **1**, ancien job B6 terminé, empreinte inchangée ; aucun rejeu |
| Exécutions prêtes, planifiées, réclamées, bloquées ou échouées | **0** |
| Checkout / Basic | **Fermé / actif** |

Aucune notification commerciale ou expédition créée, aucun email réel ni appel
Sendcloud effectué par les outils de B8. Les états et la queue Rails confirment
l'absence de nouvel effet applicatif ; ce n'est pas un audit des prestataires
externes. Aucun worker supplémentaire démarré par les runners.

| Niveau de preuve | Bilan final |
| --- | --- |
| HTTPS et protection Basic, exception du seul POST exact | **Vérifiés** |
| Secret présent et chargé sur Heroku | **Vérifié**, sans sa valeur |
| Rejet public des signatures absentes/invalides | **400 vérifiés** |
| Contrats de signature et traitement logique local | **50 tests locaux réussis**, données synthétiques |
| Livraison HTTPS du scénario réellement signé par Stripe | **Deux réceptions TLS corrélées**, une génération corrigée |
| Correspondance cryptographique du secret à la destination | **Validée : vérificateur franchi avant le traitement en 422** |
| Refus applicatif 422 de cette livraison | **Observé deux fois**, événement sans commande Rails |
| Acquittement HTTP 2xx côté Stripe | **Non**, réponses 422 ; retries possibles |
| Commandes, notifications et expéditions Rails inchangées | **Vérifiées** |
| Preuve d'un paiement réel | **Hors périmètre, aucune transaction réelle** |

Les preuves expurgées et scripts sont dans `/tmp/svl-ticket22e2b8/` : états de
création, précontrôles Heroku, résultats des tests, `simulation-state.json`,
`simulation-before-runtime.json`, `simulation-after-runtime.json` et
`simulation-diagnostic.json`. Aucun payload ou log brut conservé dans ces
preuves. Pour l'essai corrigé : `corrected-simulation-state.json`,
`corrected-simulation-before-runtime.json`, `corrected-simulation-after-runtime.json`
et `corrected-simulation-summary.json`. Les sorties contiennent seulement
identifiants techniques, types/version d'événements, états et indicateurs
sélectionnés. Aucun secret, en-tête de signature, email ou payload financier.

Limites : une seule génération corrigée `checkout.session.completed` exercée
réellement ; le succès asynchrone et les événements inconnus sont couverts par
les tests locaux existants, sans nouvelle émission distante. Aucun rapprochement
financier d'une commande commerciale, retour navigateur d'achat, paiement live
ou envoi client réel testé.

## 7. Opérations restant avant un premier paiement

1. Conserver la distinction établie : réception signée valide, refus logique
   422 attendu pour cet événement de test sans commande et absence d'acquittement
   2xx. Les éventuelles lectures futures de retries ne doivent pas entraîner un
   renvoi volontaire ou un nouveau scénario sans autorisation distincte.
2. Qualifier séparément le compte live, ses droits et les clés du même compte,
   puis créer la destination live dédiée seulement après accord. Préserver ses
   secrets de réception si des paiements sont engagés ; ne pas substituer un
   secret test à un secret live. Aucun préfixe de clé ne prouve l'appartenance.
3. Renseigner la configuration live manquante : identité, référence opérateur,
   version API, minimum EUR, moyens de paiement et host. La recette test ne
   qualifie pas `STRIPE_LIVE_CONFIGURATION_REFERENCE`. Garder le switch fermé
   même avec des clés live et ne pas recopier le `.env` local.
4. Avant le premier achat légitime, terminer retours HTTPS, catalogue/livraison,
   contenus contractuels, contacts et notifications autorisés, ainsi que la
   sauvegarde/restauration et le suivi des jobs selon A/B1/B6/B7. Session live,
   montant, paiement et emails exigent leurs autorisations propres. Le webhook
   d'une véritable commande devra alors être rapproché et acquitté normalement
   selon son traitement, contrairement à cette démonstration non associée.

## 8. Références et arrêt B8

Documentation officielle consultée :
[webhooks et signatures](https://docs.stripe.com/webhooks),
[destinations et livraisons Workbench](https://docs.stripe.com/workbench/event-destinations),
[clés](https://docs.stripe.com/keys), [tests Stripe](https://docs.stripe.com/testing),
[création de webhook](https://docs.stripe.com/api/webhook_endpoints/create),
[inventaire v1](https://docs.stripe.com/api/webhook_endpoints/list),
[inventaire v2](https://docs.stripe.com/api/v2/core/event-destinations/list),
[connexion CLI](https://docs.stripe.com/cli/login),
[sélection CLI](https://docs.stripe.com/cli/switch),
[trigger](https://docs.stripe.com/cli/trigger),
[fixture CLI 1.54.0](https://github.com/stripe/stripe-cli/blob/v1.54.0/pkg/fixtures/triggers/checkout.session.completed.json),
[journaux Heroku](https://devcenter.heroku.com/articles/logging).

Seul ce rapport est ajouté au dépôt. Aucun service, contrôleur, modèle, job,
mécanisme de paiement, déploiement ou infrastructure permanente ajouté. Aucun
changement du contrôleur, ouverture commerciale, session live, transaction réelle,
commande fictive Rails en production, email réel, appel Sendcloud, modification
WordPress/Crédit Agricole, DNS Ionos ou fusion vers `boutique`.

**B8 s'arrête après validation de la réception réellement signée en mode test,
refus métier 422 attendu et absence d'effet Rails.** Deux invocations au total,
chacune sous son accord propre : première échouée, seconde corrigée réussie.
Une tentative automatique supplémentaire observée ; aucun rejeu volontaire ni
simulation supplémentaire. Aucun règlement commercial revendiqué.
`git diff --check`, contrôle d'espacement du fichier ajouté et liens locaux
vérifiés sur la version finale. Le checkout demeure fermé.
