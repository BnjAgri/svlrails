# Ticket 22E2-B1 — Prévol de la recette Stripe live

28 octobre 2026 — branche `preproduction`, commit examiné `3586199`.

**Prévol documentaire terminé. Aucune cible distante n’est identifiée avec
preuve suffisante ; aucune activation live n’est autorisée par ce rapport.**
Recommandation : une application Heroku dédiée, un Basic avec Solid Queue dans
Puma, une base Essential-0 neuve et une protection HTTP de recette devant
l’application. Budget nominal : **12 USD/mois**, proratisé selon la durée.
La protection privée reste à réaliser et à vérifier avant tout essai actif.

Rapports lus : [22E2-A](TICKET_22E2_A_STRIPE_LIVE.md),
[22D1](TICKET_22D1_HEROKU.md), [22D2](TICKET_22D2_EMAILS.md),
[décisions propriétaire](DECISIONS_PROPRIETAIRE_22E1.md).
Aucun changement de prix, TVA, livraison, promotion ou décision propriétaire.

## 1. État constaté et limites des lectures

| Élément examiné | Constat réel |
| --- | --- |
| Dépôt | `preproduction`, arbre propre au départ ; seul remote `origin` GitHub, aucun remote Heroku ; aucun nom de cible certifié dans les éléments examinés |
| Heroku local | CLI disponible ; présence d’une configuration d’authentification locale, sans en afficher les valeurs |
| Inventaire Heroku | Premier `heroku apps --json` : délai de 25 s dépassé. Relance autorisée hors sandbox : sortie sans JSON exploitable. Repli sur le GET documenté `/apps` : **HTTP 401**. Aucun inventaire d’applications obtenu |
| Conséquence | Cela ne prouve ni l’absence d’application ni son rattachement au projet. Aucun nom déduit du compte, aucune application choisie, aucune config var distante consultée |
| Stripe local | Configuration effectivement chargée en development : clé secrète et clé publique **de type test** ; secret webhook présent, provenance de ce secret non établie |
| Paramètres live | `APP_HOST`, identité de compte, référence de qualification, version/minimum/moyens Stripe et base commerciale non renseignés dans les ENV examinés |
| Fermeture | `CommercialCheckoutAccess.open? == false`, switch d’ouverture non activé ; aucune activation sandbox chargée |
| Infrastructure préparée | Procfile release/migration + web Puma, plugin Solid Queue en production, PostgreSQL primaire et Gmail obligatoires au runtime |

Les lectures de secrets restent en mémoire ; les sorties ne contiennent que
présence, type de clé ou statut. Aucun fichier de secrets modifié. Le GET Heroku
est une lecture de métadonnées, conforme à la
[documentation Platform API](https://devcenter.heroku.com/articles/platform-api-quickstart).
**Zéro appel API Stripe ou Sendcloud** pendant B1, aucun login interactif ou
rafraîchissement volontaire d’identifiants. Le compte Stripe live, ses droits
d’encaissement et son webhook distant restent à qualifier ultérieurement.

Pour retenir une application existante, le propriétaire devra d’abord en
confirmer explicitement nom/identité et usage. Lire ensuite propriétaire/région,
génération/stack, source de déploiement liée à ce dépôt et release/SHA, domaine,
base et formation. Une ressemblance de nom ou une présence dans le compte
Heroku ne suffit pas. Ne pas employer de cible implicite de CLI.

## 2. Infrastructure minimale recommandée

Créer ultérieurement, après accord de coût, une **application dédiée à ce projet**
sur Cedar Common Runtime, dans la région retenue par le propriétaire, avec
buildpack Ruby/stack compatibles avec le runtime fixé en 22D1. Aucun nom
d’application ou domaine réel de recette n’est choisi ici.

| Composant | Choix proposé et contrôle avant essai |
| --- | --- |
| Rails | Environnement production réel, code de `preproduction` explicitement relu ; version 22E2-A et protection privée vérifiées avant activation |
| Web/jobs | Un Basic, Puma sans cluster, plugin Solid Queue actif ; aucun dyno worker supplémentaire. Vérifier superviseur, dispatcher, consommation d’un job sans effet externe et mémoire réelle avant paiement |
| Base | Nouvelle Essential-0 attachée exclusivement à cette app ; migrations du dépôt, sans copie de development, sandbox, ancien site ou autre app |
| État initial | Après schéma : zéro commande, tentative, incident, réservation, recette sandbox et job ; aucun vrai client. Préparer ensuite seulement catalogue aux prix approuvés et accès administrateur nécessaire, sous autorisation |
| HTTPS | Utiliser d’abord le hostname Heroku exact de l’app : certificat `herokuapp.com` fourni, sans achat de domaine ni bascule du domaine commercial |
| Connexions | Réglages 22D1 : pool 4, trois threads web, deux threads jobs, pas de transaction pooling ; budget configuré pouvant atteindre 16 connexions pour les processus existants, à vérifier sous la limite de 20 |
| Fermeture | Switch commercial absent/faux au déploiement et au démarrage ; protection privée indépendante, maintenue même pendant son activation temporaire |

Solid Queue démarre avec Puma : **ne pas démarrer le web sur une base restaurée
avec des jobs**. Avant son premier démarrage, contrôler l’identité de la base et
les comptages en lecture seule, via la phase de préparation autorisée. Les
migrations ne doivent charger ni seeds historiques ni fixtures ; ne jamais
utiliser `db:reset` sur une base ayant reçu un paiement.

Le certificat fourni et les limites des plans sont documentés par
[Heroku SSL](https://devcenter.heroku.com/articles/ssl) et les
[tarifs Heroku](https://www.heroku.com/pricing/). Ce choix prolonge 22D1 ; la
capacité mémoire et les droits du compte ne sont pas certifiés par B1.

### Protection privée : prérequis technique encore absent

Le code actuel ferme les ventes, mais **ne réserve pas l’ensemble du site à un
opérateur lorsque le switch devient vrai**. Un hostname peu connu, `noindex`,
Devise admin ou la simple sélection d’une branche ne constituent pas cette
protection. Common Runtime ne fournit pas les trusted IP ranges des Private
Spaces ; aucun Private Space payant n’est nécessaire pour le choix proposé.
[Runtimes Heroku](https://devcenter.heroku.com/articles/dyno-runtime).

Solution minimale proposée : réutiliser `Rack::Auth::Basic`, déjà présent dans
Rack 3.2.7, dans une petite protection de recette au niveau Rack, avant contenus,
assets et actions Rails ; HTTPS doit précéder le challenge d’authentification.
Identifiants distincts de Devise et de Stripe, saisis hors Git ; comparaison sûre,
aucun identifiant dans une URL, aucun logging d’Authorization. Configuration
privée manquante/invalide : refus ou échec de démarrage, jamais accès libre.
[Implémentation officielle Rack](https://github.com/rack/rack/blob/main/lib/rack/auth/basic.rb).

Cette adaptation **n’est pas implémentée dans B1**. Elle devra être autorisée,
testée et déployée fermée avant la recette ; aucun orchestrateur métier nouveau
n’est requis. Elle doit s’appliquer aussi à l’origine `herokuapp.com`, afin
qu’un proxy ou un domaine personnalisé ne puisse pas être contourné.

Politique d’accès attendue :

| Requête | Résultat attendu sans identifiants de recette |
| --- | --- |
| Toute page, asset ou action d’achat, notamment GET/POST `/commande`, POST `/commande/payment` | 401/403, sans action métier ni appel fournisseur |
| **Uniquement POST au chemin exact `/webhooks/stripe`** | Passe à la vérification de signature Stripe du contrôleur existant ; aucune authentification Basic demandée à Stripe |
| GET sur ce chemin, chemins approchants, autres verbes | Restent protégés ; aucune exception par préfixe `/webhooks` |

Le filtre ne lit ni ne transforme le corps webhook et ne crée aucune preuve de
paiement. Les contrôles de signature, Host, CSRF et propriété restent actifs.
Vérifier dans deux navigateurs sans identifiants tous les accès directs à
l’origine et au domaine retenu, **avant** tout switch vrai. Avec authentification,
vérifier retour Stripe, cookie de session conservé et suivi de la tentative.
La seule entrée exposée sans login est donc le récepteur signé, qui ne crée
pas de nouvelle commande ou session Stripe.

### Coût et réutilisation

Tarifs publics vérifiés le 28/10/2026, USD hors taxes, change et contrat propre
au compte ; aucun achat effectué :

**Coût engagé par B1 : zéro.** Si les deux ressources doivent être créées,
leur coût supplémentaire est celui du tableau ; aucune infrastructure déjà
payée pour un autre projet n’est supposée disponible pour celui-ci.

| Poste | Référence mensuelle / coût supplémentaire proposé |
| --- | ---: |
| Web Basic, jobs dans le même dyno | 7 USD |
| PostgreSQL Essential-0 | 5 USD |
| Worker séparé, Redis, Private Space, nouvel outil de protection payant | Aucun prévu |
| Hostname HTTPS Heroku | Inclus, pas de domaine à acheter pour B1/B2 |
| Total si les deux ressources restent actives un mois | **12 USD** |

Heroku facture au prorata à la seconde : ordre de grandeur avec un mois de
30 jours, **0,40 USD pour 24 h**, environ **1,60 USD pour quatre jours**, plus
les éventuels dynos one-off/release. Le nombre de jours n’est pas une consigne
d’arrêt : conserver la réception tant que des paiements sont à rapprocher.
Une base attachée reste facturée même avec le web arrêté. Ne pas détruire une
base pour économiser après un encaissement ; les sauvegardes et obligations de
conservation restent à organiser.
[Facturation Heroku](https://devcenter.heroku.com/articles/usage-and-billing).

Application, base, build, worker existant et configuration pourront servir au
lancement, sans créer systématiquement une deuxième infrastructure. Une vraie
première commande payée doit alors rester conservée et rapprochée : la base
ne redevient pas vide. Si une séparation finale est décidée, préserver les
données financières et leur réception ; ne pas simplement remplacer la base
derrière le même webhook. Le passage au domaine commercial demandera sa
qualification propre et le rapprochement des sessions portant les anciennes URL.

## 3. Qualification Stripe à préparer avec le propriétaire

Les opérations ci-dessous sont **à faire sous autorisation ultérieure** :

1. Sélectionner dans Stripe le compte marchand explicitement confirmé par le
   propriétaire. Constater mode live, identité de l’entreprise, capacité à
   encaisser par carte, devise de règlement et éventuelles demandes de compte.
2. Dans ce même compte/mode, qualifier la clé secrète et la clé publique ; les
   fournir directement dans les variables sécurisées de la cible. Ne pas copier
   le `.env` local ni les credentials CLI de test. Les préfixes seuls ne prouvent
   pas l’appartenance au même compte. Le code 22E2-A accepte actuellement les
   clés secrètes standard ; ne pas lui substituer une clé restreinte sans vérifier
   sa compatibilité dans un ticket distinct.
3. Qualifier une destination **propre à Rails**, HTTPS, chemin
   `/webhooks/stripe`, événements snapshot du compte lui-même :
   `checkout.session.completed` et `checkout.session.async_payment_succeeded`.
   Relever son secret de signature dans cette destination précise, hors rapport.
   Ne pas reprendre le secret d’un listener CLI, déplacer ou désactiver une
   destination WooCommerce historique. Une destination dédiée ne filtre pas à
   elle seule tous les événements étrangers à ce checkout dans un compte partagé.
4. Aligner version d’émission et version des événements snapshot. Candidat
   documenté localement : **`2026-08-26.dahlia`**, version déclarée par la gem
   Stripe 19.6.2 installée et utilisée en 22E2-A ; disponibilité/configuration
   effective à confirmer dans le compte, sans adopter automatiquement une version
   preview ou « latest ».
5. Retenir **carte uniquement** dans les settings de cette première opération,
   avec le moyen carte actif sur le compte. Choisir une carte réellement autorisée
   pour un achat légitime ; pas de SEPA pour ce premier rapprochement. Ne pas
   changer les paramètres globaux utilisés par une autre boutique sans accord.
6. Confirmer l’EUR et son minimum applicable au compte ; préparer les deux
   retours HTTPS sur le même `APP_HOST`, `/commande/status`, avec token de
   tentative propriétaire et placeholder de session au succès. Tester le retour
   à travers l’authentification privée, sans secret dans l’URL.
7. Renseigner la référence opérateur de qualification seulement après ces
   contrôles. Garder la garde commerciale fermée tant que l’accord d’activation
   et la protection privée ne sont pas acquis.

Références : [clés et séparation test/live](https://docs.stripe.com/keys),
[configuration et signature des webhooks](https://docs.stripe.com/webhooks).
Le chargement 22E2-A effectue des contrôles locaux ; aucune preuve distante
d’appartenance des clés ou de capacité d’encaissement n’est apportée ici.

## 4. Paramètres à renseigner — noms et finalités, sans secrets

| Noms | À préparer sur la cible, hors Git |
| --- | --- |
| Cible opérateur Heroku | Nom/ID, propriétaire, région, stack, source/SHA et budget explicitement confirmés ; référence de cible systématique dans toute future commande CLI |
| `RAILS_ENV`, `RACK_ENV`, `DATABASE_URL` | Runtime production et connexion de la base neuve dédiée |
| `SECRET_KEY_BASE`, `RAILS_MASTER_KEY` si nécessaire | Secrets stables adaptés aux credentials réellement utilisés ; pas de copie globale des secrets du poste |
| `APP_HOST` | Hostname HTTPS exact de recette, sans schéma/port/chemin ; aucun changement des DNS de vente requis pour le premier essai |
| `COMMERCIAL_CHECKOUT_DATABASE` | Nom réel lu dans la base attachée, sans afficher l’URL de connexion |
| `COMMERCIAL_CHECKOUT_ENABLED` | Fermé par défaut ; seul réglage commercial à basculer temporairement après tous les contrôles |
| `STRIPE_SECRET_KEY`, `STRIPE_PUBLISHABLE_KEY` | Clés live du même compte qualifié |
| `STRIPE_WEBHOOK_SECRET` | Secret de la destination Rails dédiée |
| `STRIPE_ACCOUNT_ID`, `STRIPE_LIVE_CONFIGURATION_REFERENCE` | Identité et référence non secrète du contrôle opérateur |
| `STRIPE_API_VERSION`, `STRIPE_PAYMENT_METHOD_TYPES`, `STRIPE_MINIMUM_CENTS` | Version fixée, carte seule et minimum EUR confirmé, en centimes |
| `WEB_CONCURRENCY`, `RAILS_MAX_THREADS`, `DB_POOL`, `SOLID_QUEUE_IN_PUMA` | Dimensionnement et plugin déjà préparés en 22D1 |
| `SMTP_PASSWORD`, `SMTP_DOMAIN` | Mot de passe d’application fourni directement par le propriétaire et domaine EHLO ; autres noms ci-dessous |
| `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_AUTHENTICATION`, `SMTP_USERNAME`, `MAILER_FROM`, `ADMIN_EMAIL` | Paramètres Gmail imposés/contrôlés en 22D2 ; pas de nouvelle identité ou nouveau prestataire supposé |
| `SENDCLOUD_PUBLIC_KEY`, `SENDCLOUD_SECRET_KEY`, `SENDCLOUD_SENDER_STREET`, `SENDCLOUD_SENDER_POSTCODE`, `SENDCLOUD_SENDER_CITY` | Intégration et expéditeur réellement qualifiés pour les consultations nécessaires au choix de livraison |
| `SENDCLOUD_CONTRACT_MODE`, `SENDCLOUD_CONTRACT_ID`, options de service et référence colis existantes | Mode broker/direct cohérent avec le compte ; profils dérivés du panier, sans poids ou contrat inventé |
| Accès HTTP privé proposé | Identifiant et secret propres à la recette ; noms de configuration à fixer dans la petite adaptation technique, **inexistante aujourd’hui** |

Laisser absentes les activations `SVL_STRIPE_SANDBOX` et
`SVL_STRIPE_SANDBOX_ACCOUNT`. `SECRET_KEY_BASE_DUMMY` est réservé au build ;
il ne doit pas contourner les contrôles du runtime. Prévoir aussi la
neutralisation des query strings dans les logs routeur, car les retours portent
un token de tentative ; ne pas compter sur le seul filtrage Rails.
[Option officielle du routeur Heroku](https://devcenter.heroku.com/articles/http-routing#query-string-redaction).

## 5. Notifications : choix des destinataires exclusivement autorisés

**Choix retenu : conserver le transport Gmail de production et n’utiliser que
des destinataires explicitement autorisés.** Le runtime actuel impose Gmail et
les identités propriétaire de 22D2 ; aucun transport neutre de production n’est
configurable aujourd’hui. Ne pas prétendre qu’un mode sandbox Stripe, un faux
email ou une variable `MAILER_*` arbitraire neutraliserait les jobs.

Avant toute création future :

- Base neuve et inventaire zéro des jobs prêts, réclamés, planifiés et échoués
  hérités ; aucune restauration d’une queue clients, aucun rejeu global.
- Le propriétaire confirme l’unique adresse destinataire de l’acheteur autorisé
  à l’achat réel. Aucune coordonnée de client existant n’est utilisée par défaut.
- Confirmer également l’adresse administrateur imposée par 22D2 et le consentement
  à recevoir **deux notifications à la création puis deux au paiement**, plus
  d’éventuels messages d’incident/annulation prévus par le périmètre autorisé.
- Qualifier préalablement le transport et l’autorisation de ces emails selon
  22D2. Inspecter les destinataires des seuls nouveaux jobs ; ne lancer aucun
  ancien job contenant des coordonnées non autorisées.
- Contrôler séparément les éventuels reçus/notifications Stripe activés sur le
  compte : ils ne passent pas par Solid Queue. Toute adresse transmise à Stripe
  doit donc être également autorisée.

Cette stratégie n’autorise **aucun envoi dans B1**. Si l’envoi réel est refusé
pour la future opération, arrêter avant commande et prévoir une adaptation
explicite de transport, avec preuve de neutralisation, avant de poursuivre.
Ne pas contourner 22D2 avec un mot de passe volontairement faux : les jobs
échoués conserveraient des destinataires et pourraient partir lors d’une reprise.

## 6. Montant du premier achat : distinguer simulation et vente réelle

Stripe documente un minimum de **0,50 EUR** lorsque la devise de règlement
applicable est l’EUR ; c’est un seuil fournisseur, pas un nouveau prix produit.
Il faut confirmer la devise du compte avant de renseigner le minimum.
[Minimums Stripe](https://docs.stripe.com/currencies#minimum-and-maximum-charge-amounts).

La documentation Stripe réserve les simulations à la sandbox et interdit les
tests live avec des moyens de paiement réels. La future opération ne doit donc
pas être une charge fictive, un auto-paiement de test ou un aller-retour
paiement/remboursement artificiel. **Préparer le premier véritable achat
contrôlé**, avec acheteur, produit, montant, information de vente et traitement
de la commande approuvés. Si l’intention reste une transaction purement
synthétique, rester en sandbox ou obtenir une clarification explicite de Stripe
avant de définir une opération live.
[Consignes de test Stripe](https://docs.stripe.com/testing#how-to-use-test-cards).

Proposition sans modifier les règles : **un sachet paillettes 100 g à 17,50 €
et Point Relais continental à 3,90 €, soit 21,40 € TTC (2 140 centimes)**,
sans promotion. C’est le plus petit panier nominal du catalogue préparé, pas
une commande déjà créée ou un tarif d’essai. Prix à rapprocher du catalogue
effectivement chargé. Le colis de ce panier devra être qualifié par le parcours
Sendcloud réel autorisé : la recette 22E1-bis portait principalement sur le Duo,
et ne prouve pas à elle seule ce profil. Refus de livraison : arrêt, aucun
transporteur alternatif ni poids de convenance. Ne pas remplacer automatiquement
ce panier par le Duo à 79 € sans nouvelle validation du montant.

Aux tarifs publics standard pour carte standard EEE, la commission indicative
sur 21,40 € est d’environ **0,57 €** (1,5 % + 0,25 €), à confirmer selon le
contrat et la carte réels. Les frais de traitement d’origine ne sont généralement
pas restitués lors d’un remboursement. Aucun remboursement n’est inclus dans
ce protocole ou exécuté.
[Tarifs Stripe France](https://stripe.com/fr/pricing),
[frais des paiements remboursés](https://support.stripe.com/questions/understanding-fees-for-refunded-payments?locale=fr-FR).

## 7. Protocole du premier paiement — à ne pas exécuter dans B1

Préconditions : cible et coût approuvés, accès privé réalisé et testé, base et
queue vérifiées, compte/clé/webhook qualifiés, acheteur et emails autorisés,
achat réel conforme aux conditions du fournisseur, information de vente et
traitement de cette commande approuvés. Aucun secret ou numéro de carte dans
le rapport ; les données bancaires restent saisies par le payeur dans Checkout.

| Étape | Action future autorisée et preuve attendue |
| --- | --- |
| 1. Fermeture | Avec configuration live présente et garde fausse, vérifier refus des POST d’achat/paiement. Sans Basic, vérifier aussi refus sur tous les accès directs ; aucune commande/session créée |
| 2. Activation | Après accord explicite de la fenêtre, passer uniquement la garde à vrai sur la cible protégée ; nouveau contrôle anonyme négatif, accès de l’opérateur positif |
| 3. Commande | Navigateur autorisé : panier approuvé, adresse et service réellement qualifiés, devis confirmé puis création normale ; une commande pending, un CheckoutAttempt propriétaire et une génération préparée, zéro session Stripe à ce stade |
| 4. Session | Un seul POST de paiement par le propriétaire ; relever génération, digest et référence d’idempotence, ID `cs_live_` et montant/devise attendus, sans recopier l’URL complète ou les secrets |
| 5. Paiement | Payeur autorisé règle une seule fois le véritable achat et traite l’éventuel 3-D Secure ; s’arrêter en cas de doute sur le résultat plutôt que créer une autre commande |
| 6. Retour | Même navigateur, même hôte et même tentative à travers Basic. Vérifier que le contrôleur de suivi n’écrit aucun paid ; si le webhook a déjà gagné la course, l’état peut légitimement être déjà payé |
| 7. Webhook | Constater la livraison snapshot signée de cette session à la destination Rails, réponse 2xx et concordance événement/session/génération, `livemode`, montant et devise ; un « Send test event » n’est pas la preuve de cet achat |
| 8. Paid | Rails : état paid, `paid_at`, session et PaymentIntent rapprochés, snapshots conservés, aucune anomalie. Vérifier les jobs destinés aux seuls contacts approuvés et la réservation si applicable |
| 9. Rejeu | Renvoyer uniquement l’événement réel déjà traité par la fonction Stripe prévue ; zéro nouvelle commande, génération, session, paiement ou paire de notifications. Ne pas créer/rejouer un nouveau paiement pour tester la déduplication |
| 10. Fermeture | Remettre immédiatement la garde à faux ; vérifier refus des nouvelles créations/émissions, suivi propriétaire encore accessible et récepteur webhook toujours disponible |
| 11. Rapprochement | Stripe et Rails : un seul paiement réussi du montant approuvé, mêmes commande/métadonnées/session/PaymentIntent, aucune génération incertaine ou incident non résolu. Archiver preuves expurgées et définir la suite réelle de la commande |

Limiter à cet achat : pas de nouvel import Orders, achat d’étiquette, expédition,
changement de domaine commercial ou ouverture aux visiteurs. Une livraison ou
un remboursement ultérieurs réclament leur propre décision ; une vraie vente
payée ne devient pas une commande fictive parce que le site est refermé.

## 8. Fermeture, incident et repli

- **Repli normal :** garde fausse, accès privé conservé, configuration de réception
  et base maintenues. Ne pas changer hôte, compte, version, référence ou moyens
  de paiement tant que des générations restent engagées.
- Fermer la garde **n’expire pas une session Stripe déjà ouverte**. Si la création
  est incertaine, conserver tentative/payload/clé ; faire les consultations de
  rapprochement autorisées, pas une nouvelle génération arbitraire. Si une
  session non payée doit être expirée, obtenir l’accord pour cette opération
  distante et sa preuve ; ne pas forcer un statut Rails. Les POST d’annulation
  publics sont également fermés lorsque la garde est fausse.
- Si Stripe est payé et Rails pending, conserver le serveur et faire rapprocher
  le webhook réel ; ne jamais écrire paid à la main. Si nécessaire, renvoyer
  l’événement précis depuis Stripe sous l’autorisation prévue, sans faire
  repayer le navigateur. Échec d’email après commit : ne pas rejouer le paiement.
- Ne pas employer `maintenance:on` ou `web=0` comme fermeture habituelle : cela
  coupe aussi le récepteur webhook ; `web=0` arrête également les jobs hébergés
  dans Puma. En incident imposant cette coupure, consigner les événements non
  reçus et organiser leur reprise avant d’annoncer le rapprochement terminé.
  [Comportement du mode maintenance](https://devcenter.heroku.com/articles/maintenance-mode).
- Surveiller jusqu’au rapprochement complet ; prévoir initialement au moins
  trois jours de disponibilité pour les retries live. Stripe documente des
  retries automatiques jusqu’à trois jours et un renvoi Dashboard d’événement
  jusqu’à quinze jours. Ces bornes ne permettent pas d’oublier un paiement
  irrésolu. [Livraison et rejouabilité](https://docs.stripe.com/webhooks#event-delivery-behaviors).
- Aucun rollback de base par-dessus une commande engagée/payée, aucune purge
  d’incident, aucune restauration d’un dump antérieur pour « revenir avant ».
  Sauvegarder et conserver les identifiants/preuves ; reprendre au même état.

## 9. Autorisations à obtenir et vérification finale B1

| Accord explicite futur | Périmètre minimal à préciser |
| --- | --- |
| Préparation technique privée | Petite protection Rack, contrôles d’accès et préparation des données autorisées ; code actuel seul insuffisant pour une recette privée active |
| Ressources et déploiement | Cible confirmée, création éventuelle app/base, région/plan/coût/durée, déploiement fermé du SHA relu et maintien de la réception |
| Configuration des comptes | Lectures du compte live confirmé, provisionnement sécurisé des clés, destination webhook dédiée et toute opération Dashboard/Heroku nécessaire |
| Qualification de livraison | Coordonnées autorisées et seuls GET/POST documentés de consultation Sendcloud nécessaires ; aucune création Orders, étiquette ou expédition |
| Notifications | Contacts client/admin explicitement autorisés, messages de commande/paiement et éventuel reçu Stripe ; recette SMTP conforme à 22D2 |
| Premier achat | Payeur et achat légitimes, panier/montant maximum explicites, une session live puis un paiement, fenêtre privée, rejeu du seul événement et fermeture |
| Gestion d’un incident | Consultations, renvoi d’événement et éventuelle expiration non payée ; remboursement/expédition non compris automatiquement |

Le lancement public, les DNS commerciaux et la fusion vers `boutique` sont
des décisions distinctes. Les décisions propriétaire acquises, dont Home et la
Corse, restent requises au lancement ; cette première opération continentale
ne les remplace pas et ne modifie aucune règle.

**Livrable unique : ce rapport.** Aucun fichier applicatif ou secret modifié,
aucune ressource créée, aucun déploiement, commande, session Stripe distante,
paiement, webhook distant créé/modifié, email, job de client réel, ouverture
publique ou fusion. Les suites Rails/système ne sont pas relancées pour ce
document ; liens locaux, espaces et `git diff --check` vérifiés.
**Arrêt après le prévol B1.**
