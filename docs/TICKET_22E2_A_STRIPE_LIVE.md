# Ticket 22E2-A — Raccordement applicatif du checkout Stripe live

28 octobre 2026 — branche `preproduction`, base Git `21241ae`.

**Le raccordement applicatif de C01 est réalisé et testé localement. Le checkout
public reste fermé par défaut. Aucune configuration live réelle, session Stripe
distante ou transaction n’a été utilisée.** La qualification du compte et la
recette réelle restent à effectuer sous une autorisation distincte en 22E2-B.

Contexte lu : rapports [22A](TICKET_22A_AUDIT_PREPRODUCTION.md),
[22B](TICKET_22B_NETTOYAGE_CHECKOUT.md), [22C](TICKET_22C_REGLES_COMMERCIALES.md),
[22D1](TICKET_22D1_HEROKU.md), [22D2](TICKET_22D2_EMAILS.md),
[22E1](TICKET_22E1_LIVRAISONS.md),
[22E1-bis](TICKET_22E1_BIS_RECETTE_MONDIAL_RELAY.md) et
[décisions propriétaire](DECISIONS_PROPRIETAIRE_22E1.md), qui prévalent.
Mondial Relay exclusivement, Home obligatoire à l’ouverture, Corse standard,
prix TTC et enveloppes acceptés : aucune de ces décisions n’est modifiée.

## 1. Limitations initiales

| Composant | Barrière temporaire constatée |
| --- | --- |
| `CommercialCheckoutsController` | Factories et autorisation de redirection toujours fermées ; contrôle de retour Stripe limité à `cs_test_` et `livemode: false` |
| `CommercialCheckoutAccess` | `public!` lève systématiquement ; seules les capacités test/sandbox passent |
| `CommercialCheckout` | Construction réservée à `for_test`/`for_sandbox` et aux settings `livemode: false` |
| `PrepareStripeCheckoutSession` | Émission impossible sans client injecté de test ou capacité sandbox ; aucune factory de client commercial |
| `StripeCheckoutRequest::Settings` | Valeurs uniquement injectées ; absence de chargement de la configuration de production |
| `ProcessStripeWebhook` / `CommercialCheckoutPayment` | Une commande commerciale ordinaire ne peut pas entrer dans le traitement HTTP ; événement, session et génération doivent tous être test |
| Panier et vues | Commander désactivé, libellés de préparation/test permanents |

Ces barrières sont adaptées ensemble. Les contrôles de propriété, CSRF,
signature, montant, devise, génération, idempotence et non-payabilité restent
des protections requises ; ils ne sont pas désactivés pour permettre le live.

## 2. Modifications minimales

`CommercialCheckout.for_public` construit l’orchestrateur existant avec la
session propriétaire, le token de tentative et les settings serveur. Le
contrôleur utilise cette factory pour recherche, devis, création et paiement.
La création conserve sa transaction commande/lignes/réservation/notifications,
puis prépare une génération localement, **sans contacter Stripe**.

La recherche réutilise désormais le contexte colis de cet orchestrateur.
Auparavant, les tests d’interface injectaient leur propre préparation et
masquaient l’absence de passage du profil du panier à la factory publique.
Recherche, sélection et revalidation emploient maintenant le même préparateur
`CartParcelProfiles` et les mêmes données produits serveur. Le Duo reste E/5,
620 g, 24 × 28 × 5 cm ; aucun registre ou moteur logistique supplémentaire.

Le client officiel `Stripe::StripeClient` est construit à la demande, après
validation de la commande, de la génération et de la configuration, uniquement
pour paiement ou consultation financière nécessaire à l’annulation. Aucun GET
de suivi navigateur ne consulte Stripe. La redirection exige le mode de la
génération, un identifiant `cs_live_` en live, HTTPS, `checkout.stripe.com`, port
443 et aucune identité utilisateur dans l’URL.

Les vues suivent la garde : Commander devient un lien seulement après
activation ; le suivi présente le paiement lorsqu’il est autorisé. Les libellés
fictifs restent attachés aux données de test. Le parcours public n’offre aucun
sélecteur de fournisseur, configuration Stripe ou capacité de recette.

Aucun nouveau contrôleur, orchestrateur, modèle, service autonome, migration,
webhook, job, tâche périodique, stock, remboursement ou workflow Corse créé.
Les routes d’achat historiques supprimées en 22B restent absentes.

## 3. Fermeture et activation explicite

`CommercialCheckoutAccess.public!` impose simultanément :

1. `Rails.env.production?` ;
2. **`COMMERCIAL_CHECKOUT_ENABLED=true`**, valeur littérale ; absence ou autre
   valeur = fermé, même avec toutes les clés live ;
3. absence des activations `SVL_STRIPE_SANDBOX` et `SVL_STRIPE_SANDBOX_ACCOUNT` ;
4. `COMMERCIAL_CHECKOUT_DATABASE` renseigné et identique au nom de base
   effectivement lu dans PostgreSQL ; les bases de recette connues
   `svlrails_stripe_sandbox` et `svlrails_sendcloud_e4bis` sont refusées ;
5. configuration live complète et cohérente selon le §4.

La même décision s’applique à tous les POST du checkout : recherche, devis,
confirmation, création, préparation, paiement et annulation. Les services
revérifient l’autorisation ; aucun paramètre HTTP, rôle administrateur ou
bouton affiché n’autorise à lui seul une émission. La garde historique reste
explicitement fermée aux commandes commerciales, même lorsque le nouveau
parcours est activé ; `OrderWorkflow` ne devient pas un second chemin de paiement.

**Aucun de ces réglages d’ouverture n’est activé par ce ticket.** Les valeurs
d’activation des tests existent seulement dans leurs processus et sont restaurées.
Aucun `.env`, credential ou environnement distant n’a été modifié.

Après fermeture, `GET /commande/status` reste accessible au navigateur
propriétaire : token, empreinte de session et association à une commande invitée
commerciale restent exigés. Une référence inconnue ou un autre navigateur reçoit
404 ; les commandes du banc sandbox sont refusées. Les contrôles d’émission sont
masqués et les POST restent fermés. **Le webhook reste actif** pour rapprocher les
paiements déjà émis, y compris tardifs ; fermer les ventes n’efface ni tentative,
réservation, événement ni preuve financière.

## 4. Configuration live et séparation des recettes

Le chargeur est ajouté à la classe `StripeCheckoutRequest::Settings` existante.
Il conserve des snapshots immuables, sans secrets.

| Paramètre | Contrôle / finalité |
| --- | --- |
| `STRIPE_SECRET_KEY`, `STRIPE_PUBLISHABLE_KEY` | Chargement ENV/credentials existant ; préfixes respectifs `sk_live_` / `pk_live_` requis, valeurs vides/mélangées/test refusées pour le public |
| `STRIPE_WEBHOOK_SECRET` | Secret de signature existant, `whsec_` requis pour la qualification ; secret propre à la destination à vérifier par l’opérateur |
| `STRIPE_ACCOUNT_ID` | Identité `acct_…` explicitement qualifiée, historisée dans la configuration de la génération |
| `STRIPE_LIVE_CONFIGURATION_REFERENCE` | Référence non vide de la vérification opérateur du compte, des clés, du webhook, du domaine et des moyens de paiement ; distincte du switch d’ouverture |
| `STRIPE_API_VERSION` | Version API explicite et syntaxiquement valide, figée pour les appels de la génération ; aucune version live supposée à partir des secrets |
| `STRIPE_MINIMUM_CENTS` | Entier positif explicite, sans minimum live implicite ; utilisé par le devis, la préparation et la vérification |
| `STRIPE_PAYMENT_METHOD_TYPES` | Liste explicite séparée par virgules, sans doublons ; capacités raccordées : `card`, `sepa_debit`, ou les deux ; absence/autre valeur refusée |
| `APP_HOST` | Hostname seul, sans protocole, chemin, port ou injection ; source canonique des retours HTTPS, en accord avec la configuration Host de production existante |

Les deux retours pointent sur `/commande/status` avec **le token de la tentative
propriétaire**, pas un ID de commande libre. Le succès contient aussi
`{CHECKOUT_SESSION_ID}` ; aucun de ces paramètres ne constitue une preuve de
paiement. Au lancement, `APP_HOST` doit correspondre au domaine canonique prévu
`www.spiruline-ventoux-luberon.fr`. Une cible de recette doit utiliser son propre
hôte qualifié et ses propres paramètres cohérents.

La correspondance entre settings courants et snapshot de la génération est
contrôlée avant émission/reprise. Un changement de compte, référence, domaine,
minimum, version ou moyens de paiement ne réécrit pas une génération existante :
sa reprise discordante est bloquée pour rapprochement. Une incertitude ne reçoit
jamais une nouvelle clé d’idempotence pour contourner cette situation.

**Limite de preuve :** les préfixes ne démontrent pas l’appartenance des deux
clés au même compte ; `whsec_` ne distingue pas à lui seul un secret CLI d’un
secret de destination live. `STRIPE_LIVE_CONFIGURATION_REFERENCE` représente
l’attestation opérateur, pas une certification distante automatique. Ces points
doivent être constatés sur le compte autorisé en 22E2-B ; aucun compte n’a été
interrogé ici. Le Checkout hébergé n’utilise pas Stripe.js ni la clé publique
dans un formulaire collectant des données bancaires.
[Clés Stripe](https://docs.stripe.com/keys).

Les factories `for_test` et `ProcessStripeWebhook.for_test` restent des interfaces
de test ; `test_only!` refuse toujours hors test, même si le commerce est activé.
Le banc sandbox conserve sa base dédiée, son activation et sa provenance scellée.
Le public refuse les commandes de ce banc, les sélections marquées fictives ou
sans marqueur explicite réel, ainsi que les générations `livemode: false`.
Le webhook HTTP ordinaire ne peut pas sélectionner l’interface de test avec des
paramètres. Les snapshots financiers historiques ne sont pas migrés ou réécrits.

## 5. Cohérence Checkout, webhook et annulation

Le builder conserve le TTC historisé : articles après remise, port figé,
`tax_behavior: inclusive`, `automatic_tax.enabled: false`, aucune seconde remise
Stripe, tarification adaptative et récupération autonome désactivées. La liste
des moyens explicitement retenus est ajoutée à la requête live puis figée.
[Paramètres Checkout officiels](https://docs.stripe.com/api/checkout/sessions/create).

Le webhook existant conserve signature sur corps brut et tolérance temporelle,
sans session navigateur/CSRF. Pour une commande commerciale ordinaire, il exige
une génération live réellement persistée. Le règlement compare **les deux
`livemode` de l’événement et de la session** au mode enregistré, puis contrôle
identité de commande, métadonnées exactes, génération, digest, marqueur de première
émission, session connue, montant et devise. Les événements test sont refusés
pour une génération live. Un montant/devise discordant est conservé en incident,
sans confirmer la commande, et bloque l’import Sendcloud.

`checkout.session.completed` encore `unpaid` ne confirme rien ; le succès
asynchrone signé peut confirmer ensuite. Rejeux et notifications restent
dédupliqués par les verrous/états existants. Paiements distincts, ancienne
génération, paiement après annulation et état review gardent leurs incidents.
Le traitement historique des commandes sans contrat commercial est conservé.
[Signature et livraison des webhooks](https://docs.stripe.com/webhooks).

Les verrous PostgreSQL de session, transactions courtes et index existants
restent en place. Une création incertaine conserve payload, génération, clé et
première émission ; la limite de reprise de 23 heures est maintenue. Une
génération suivante nécessite toujours une preuve de non-payabilité.

L’annulation commerciale réutilise le client live seulement si nécessaire :
identité de session, consultation, expiration d’une session ouverte non payée,
nouvelle consultation et éventuel PaymentIntent annulé. Aucune absence de webhook
ou retour navigateur ne libère une réservation. Les notifications restent dans
les transactions existantes ; une erreur d’enqueue annule la transition, une
erreur de distribution après commit conserve le paiement et le job à reprendre.

## 6. Tests et résultats

Nouveaux tests HTTP et navigateur : factories applicatives normales et transports
Stripe/Sendcloud/IGN simulés, clés explicitement synthétiques en mémoire. Pour
exercer la branche de production, `Rails.env` est simulé dans les tests ; le
runtime de test et sa base restent utilisés. Ce n’est pas un boot Heroku ni une
recette distante. Aucune factory métier ou méthode du contrôleur n’est remplacée
dans ces nouveaux parcours. Les jobs sont inspectés sans livraison réelle.

Couverture : garde avec clés live présentes mais sans activation, paramètres
forgés, configuration absente/mélangée, base sandbox, ancien parcours absent,
panier simple, Duo 79 €, promotion avec port offert, Locker, Home 8,90 €,
Home 2A/2B à 2,10 %, profil colis identique de recherche à création, propriété
entre navigateurs, retour forgé, signature valide/invalide, rejeu, paiement
retardé après fermeture, mode/génération/montant/devise incorrects, création
incertaine, concurrence sur deux connexions, annulation prouvée puis paiement
tardif, livraison devenue indisponible et incident bloquant Sendcloud.
Les suites existantes conservent les régressions financières complémentaires.

| Vérification | Résultat |
| --- | --- |
| Tests ciblés paiement/checkout/webhook | **99 tests, 1 249 assertions**, aucun échec/erreur/skip |
| Suite Rails complète | **649 tests, 14 385 assertions**, aucun échec/erreur/skip |
| Suite système complète, Chrome local offline | **35 tests, 1 003 assertions**, aucun échec/erreur/skip |
| RuboCop complet | **232 fichiers, aucune infraction**, cache désactivé |
| `git diff --check` | Conforme ; espaces et liens locaux du rapport vérifiés également |

Les premières exécutions intégrales sans accès autorisé aux sockets PostgreSQL
ont échoué avant les tests et ont été relancées avec les permissions locales.
La première recette navigateur des nouveaux tests cherchait le téléphone avant
la demande du transporteur : pilotage corrigé pour suivre le formulaire existant,
puis deux scénarios ciblés réussis, **2 tests / 34 assertions**. Aucune règle
applicative de téléphone ou livraison n’a été assouplie.

Preuves sous `/tmp/svl-ticket22e2a/` : `rails.log`, `system-final.log`,
`system-targeted-final.log`, `rubocop-final.log` ; les tests ciblés finaux sont
également vérifiés dans la sortie de commande. Les 15 images régénérées par la
suite système sont archivées dans `screenshots-after` puis rétablies ; les
**61 images versionnées sauvegardées** sont identiques aux octets initiaux.
Le rapport 22E1-bis déjà présent est conservé. Un contrôle du processus local
après les tests confirme `CommercialCheckoutAccess.open? == false` et le switch
d’ouverture non activé ; cela ne décrit pas un déploiement distant.

## 7. Conditions précises de 22E2-B et risques restants

22E2-B nécessite une **autorisation distincte**, précisant au minimum la cible,
le compte, la création d’une session live, l’éventuel paiement/montant et les
destinataires autorisés. Le présent ticket n’autorise aucune de ces opérations.

Avant cette recette :

1. Identifier une cible isolée et fermée aux visiteurs, sa base PostgreSQL et son
   hôte HTTPS. Ne pas réutiliser les bases de recettes antérieures ni importer
   leurs commandes fictives. Vérifier sauvegarde, restauration et budget de
   connexions ; un passage du switch à true sur un hôte publiquement accessible
   ne constitue pas une recette privée. Aucun mécanisme réseau de restriction
   n’a été créé dans ce ticket.
2. Vérifier sur le compte autorisé l’identité du compte et le mode des deux clés,
   le secret de **la destination HTTPS `/webhooks/stripe` concernée**, son format
   snapshot, sa version API et les événements completion/async success requis.
   Les opérations Dashboard/webhook distantes restent soumises au périmètre de
   l’autorisation future. Aucun secret ne doit être envoyé dans un rapport/Git.
3. Confirmer minimum EUR, moyens réellement activés et retenus, domaine/retours
   et référence de qualification. Renseigner les paramètres sans ouvrir les
   ventes, puis constater la fermeture avec ces clés présentes.
4. Préparer les destinataires de recette et qualifier le transport email :
   autorisation explicite des messages réels du scénario, ou transport réellement
   neutralisé sur cette cible isolée. La création/paiement en production
   insère les jobs existants ; arrêter de regarder le navigateur n’arrête pas
   leur distribution. Aucun ancien job destiné à un client ne doit être rejoué.
5. Sous l’autorisation future seulement, activer temporairement le même parcours
   sur la cible restreinte, constater commande/génération/session, retour sans
   confirmation autonome, webhook signé puis total/devise, réservation,
   notifications et rejeu. Rapprocher les identifiants dans Stripe et Rails,
   fermer l’émission puis vérifier le règlement d’un paiement engagé.
6. Vérifier l’exploitation de l’expéditeur Sendcloud et du service retenu à
   partir des résultats 22E1-bis. Achat d’étiquette, import Sendcloud réel et
   expédition ne sont pas autorisés par cette préparation Stripe.

Risques restant à lever : appartenance réelle des clés et secret webhook,
compte live autorisé à encaisser, configuration/moyens de paiement réellement
disponibles, DNS/certificat/routage de retour, réception/retry des webhooks,
délivrabilité Gmail et reprise des jobs, infrastructure/sauvegardes effectives.
Une modification de configuration avec des générations engagées demande un
rapprochement ; conserver les secrets de réception nécessaires et les données.
L’achat d’étiquette et l’acceptation d’un mobile réel restent hors preuve 22E1-bis.

## 8. Avant toute ouverture commerciale

Il reste à obtenir la décision explicite du propriétaire après recette live
autorisée, qualification de l’infrastructure et de l’email, finalisation des
contenus et documents contractuels durables, conditions/version effectivement
acceptées, informations vendeur/délais, catalogue/médias et continuité des URL,
archives et paiements historiques rapprochés. Les limites contractuelles de
22D2 et les actions administrateur commerciales encore classées O01 dans 22A
ne sont pas réglées en ouvrant le paiement. Les décisions fiscales/livraison
du propriétaire ne sont pas remises en question par cette liste.

**Arrêt après 22E2-A.** Aucun appel réel Stripe/Sendcloud, session live distante,
transaction, email réel, Dashboard ou webhook distant modifié, achat d’étiquette,
expédition, déploiement Heroku, ouverture publique ou fusion dans `boutique`.
Aucun prix TTC, règle fiscale ou donnée financière historique modifié.
