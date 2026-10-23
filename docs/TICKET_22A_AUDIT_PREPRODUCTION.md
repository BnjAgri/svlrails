# Ticket 22A — Audit global de préproduction

23 octobre 2026 — branche **`preproduction`**, commit **`5ae214e`**.
Arbre Git propre au départ. Audit du dépôt et lectures locales ; aucun fichier
applicatif, donnée métier ou réglage distant modifié. Le complément sur les
parcours historiques est intégré à la section correspondante.

## 1. Synthèse exécutive

**NO-GO pour une ouverture commerciale en l’état.** Deux blocages sont établis :
le checkout cible reste volontairement réservé aux tests/sandbox, et l’ancien
parcours `/checkout` → `/orders/:id/payment` permet encore la création puis le
paiement d’une commande historique, sans appliquer les nouvelles règles de
livraison. Le bouton « Commander » désactivé ne ferme pas ces anciennes routes.

Les briques utiles sont déjà solides : catalogue et panier, calcul en centimes,
snapshots commerciaux, promotions et réservations, générations Stripe et
idempotence, contrôle des paiements signés, back-office et import Sendcloud.
L’import Orders a été réellement validé en E4-bis ; il ne valide ni un paiement
Stripe live, ni le rattachement d’un colis préparé manuellement.

La base locale contient les quatre bons SKU/prix, mais quatre produits inactifs
sans photos ni descriptions et aucun article. Ce constat **ne décrit pas une
production distante**. La cible Heroku, ses secrets, son SMTP, ses sauvegardes et
ses DNS ne sont pas certifiés par cet audit. Ils restent **À vérifier**, sans
assimiler une information absente à un dysfonctionnement avéré.

La voie de lancement est courte dans son architecture : supprimer le parcours
historique d’achat, terminer le raccordement existant du checkout et du paiement
live, valider fiscalité/livraison, préparer contenus et documents contractuels,
configurer web/PostgreSQL/worker email, puis recetter et basculer le domaine.
Pour environ 200 commandes/an, achat d’étiquettes, suivi à la demande,
rapprochements et retours restent largement manuels. Aucun moteur logistique,
nouveau webhook Sendcloud ou système d’automatisation n’est nécessaire.

## 2. Périmètre et niveau de preuve

- **Examiné** : routes effectives, contrôleurs, vues, services, modèles,
  contraintes SQL, configuration, CI et tests existants ; rapports 21J à 21P-E4-bis
  pertinents, fiche fiscale et audit technique antérieur.
- **Exécuté sans mutation métier** : inventaire PostgreSQL local sous
  `SET TRANSACTION READ ONLY` puis rollback ; démarrage avec configuration Rails
  production sur cette même base locale ; GET locaux ; contrôle CSRF en mémoire ;
  Brakeman et contrôle des dépendances ; recherche limitée de motifs de clés live
  et de clés privées dans les fichiers versionnés, sans afficher de valeur.
- **Non exécuté** : POST métier, tests chargeant des fixtures, paiement, webhook
  réel, email, import Sendcloud, achat, migration, import WordPress, déploiement,
  modification de DNS ou de fournisseur. Les documentations publiques ont seules
  été consultées sur le Web. L’index WordPress n’a pas servi de source.
- **Distant non certifié** : aucun remote Heroku ni nom d’application associé dans
  la configuration Git. La CLI est présente, mais sa tentative d’inventaire n’a
  pas produit de JSON exploitable ; aucune application n’a été choisie par
  supposition. Aucun config var ni contenu de base distante n’a été extrait.

Le premier essai de connexion locale en environnement Rails production a utilisé
le rôle par défaut `svlrails` et a échoué. Le contrôle a ensuite fixé explicitement
la connexion Unix locale avec le rôle local, dans le script temporaire seulement.
Cela **n’établit aucune erreur de connexion Heroku**.

### Résultats locaux

| Contrôle | Résultat / limite |
| --- | --- |
| Base lue | `svlrails_development`, aucune migration en attente ; deux commandes pending, aucun StripeSandboxRun ; aucune donnée personnelle extraite |
| Configuration locale | Clé Stripe de type test, clé publique et secret webhook présents ; identifiants Sendcloud présents, configuration colis incomplète |
| Email local | Expéditeur et destinataire admin absents ; paramètres SMTP non renseignés ; simulation production locale retombe sur SMTP `localhost` sans authentification |
| Démarrage Rails production local | Réussi avec connexion explicitement locale ; SSL forcé et proxy SSL supposé ; ce n’est pas une recette Heroku |
| GET `/up`, `/commande`, `/admin/orders` | Respectivement 200, 403 avec no-store/noindex, 302 vers connexion |
| GET `/checkout/new`, panier vide | 302 vers panier ; le code ne passe pas par la garde commerciale globale |
| Gardes en mémoire | `public!` refuse ; `historical!(Order.new)` autorise ; une commande portant `commercial_version` est refusée |
| Jetons CSRF | Le jeton de `/commande/search` est valide pour search, invalide pour quote/confirm/create ; même défaut entre aperçu admin et select |
| Brakeman 8.0.6 | Aucune alerte ni erreur ; analyse statique, pas une garantie de conformité |
| bundler-audit 0.9.3 | Aucun résultat avec la base d’avis locale, dernier commit du 7 octobre 2026 ; actualisation à prévoir avant ouverture |
| Secrets versionnés | Aucun motif de clé live longue ou de clé privée trouvé ; contrôle ciblé, non certification exhaustive de tout l’historique |
| Dernière validation applicative connue | E4-bis : 652 tests Rails / 13 978 assertions, 32 système / 955 assertions, RuboCop conforme ; **non relancés pendant 22A** |

Preuves temporaires : `/tmp/svl-ticket22a/`, inventaires sans coordonnées ni secrets.

## 3. Tableau priorisé des constats

Chaque constat n’a qu’une gravité. P0 signifie ouverture impossible ou risque
concret ; P1 doit être traité avant ouverture ; P2 peut attendre. Les inconnues
distantes sont traitées séparément en section 7.

| ID / gravité | Preuve examinée | Conséquence pratique | Correction minimale ultérieure | Effort | Dépendances |
| --- | --- | --- | --- | --- | --- |
| **H01 — P0** Ancien achat encore accessible | `routes.rb`, `CheckoutsController#create`, `CheckoutOrder#create_order!`, `OrderPaymentsController#create`, `CreateStripeCheckoutSession#call` ; tests `CheckoutTest` et `OrderPaymentsTest` ; garde vérifiée en mémoire | Avec un produit achetable, sa session et un CSRF valide, un visiteur peut créer une commande hors du nouveau contrat et initier Stripe malgré `/commande` fermé ; port historique toujours nul, pas de relais ni nouvelle fiscalité | Supprimer les entrées de création/paiement historiques et leurs composants dédiés ; conserver les consultations et paiements déjà engagés à rapprocher, selon section 5 | Moyen | Inventaire des sessions historiques encore ouvertes, sans perdre les webhooks utiles |
| **C01 — P0** Checkout commercial live non raccordé | `CommercialCheckoutsController` : factories et autorisations fermées ; `CommercialCheckoutAccess.public!` ; `PrepareStripeCheckoutSession#call` ; `CommercialCheckoutPayment#verified_attempt!` exige livemode false | Remplacer des clés ne suffit pas : pas de parcours public permettant de créer, payer puis confirmer une commande commerciale live ; les événements commerciaux ordinaires sont rejetés hors sandbox | Raccorder l’orchestrateur existant à une configuration de production vérifiée ; adapter ensemble émission, retour, webhook et actions légitimes, sans ouvrir les interfaces de test | Élevé, à fractionner | H01, validation fiscale, livraison et paramètres Stripe certifiés |
| **C02 — P1** CSRF des formulaires multi-actions | `commercial_checkouts/show.html.erb` et `admin/delivery_previews/show.html.erb`, `form_with` + `formaction`, Turbo désactivé ; contrôle en mémoire sur les chemins réels | Search peut fonctionner puis sélection/quote/confirmation échouer en 422 ; la correction E4-bis n’a concerné que le formulaire colis admin | Corriger ces formulaires conservés avec une stratégie de jeton appropriée, sans désactiver CSRF ; vérifier les vrais boutons avec CSRF actif | Faible | Raccordement du parcours cible ; aperçu admin seulement si conservé |
| **F01 — P1** Fiscalité encore hypothétique | `commercial_policy.yml`, `commercial_policy_21l_draft.yml`, `VALIDATION_FISCALE_21J.md` : pending_validation | 5,5 % ne constitue pas une décision fiscale validée pour les quatre références, le vendeur, le port et les justificatifs | Faire valider la fiche par le comptable et versionner la décision retenue ; aucun changement automatique de prix TTC | Faible côté code, décision externe | Propriétaire/comptable ; régime du vendeur |
| **L01 — P1** Sélection logistique non prête pour tout le catalogue | `CartParcelProfiles` vide par défaut et correspondance exacte ; `Preparation.build` ; `SendcloudRelay::UnverifiedHome` ; Corse désactivée | La préparation indicative E/5 ne peuple pas le registre du checkout ; Home est toujours refusé et les paniers ordinaires n’ont pas de raccordement opérationnel | Choisir explicitement le périmètre de lancement et raccorder les services existants pour les paniers vendus ; vérifier Home si annoncé ; préserver la fermeture Corse tant que non validée, sans registre d’agrément par combinaison | Moyen | F01, choix propriétaire, option et conditions transport vérifiées |
| **L02 — P1** Admission E/5 non établie pour le contrat | `packaging_profiles.yml`, rapports 21P-B/D3 ; sources transport en section 6 | Le fait que deux pots tiennent dans l’enveloppe ne prouve pas la prise en charge ni l’indemnisation | Obtenir confirmation écrite applicable au compte/contenu, ou choisir un emballage admis et mettre à jour seulement les mesures concernées dans un ticket dédié | Faible | Sendcloud/Mondial Relay ; ne pas acheter pour ce contrôle |
| **E01 — P1** Confirmation client insuffisante pour la vente cible | `OrderMailer`, `notification.text.erb` : anglais, lignes avant remise, total ; pas de détail port/remise, mode/relais, conditions ni délai | Messages peu compréhensibles, récapitulatif incomplet en présence d’une remise/du port ; support durable du contrat non qualifié | Adapter les modèles existants en français aux snapshots, joindre ou fournir les conditions durables applicables et les informations de livraison ; recetter expéditeur/client/admin et échecs de distribution | Moyen | F01, textes du propriétaire, SMTP/worker vérifiés |
| **D01 — P1** Exploitation Heroku non explicitée dans le dépôt | Pas de Procfile ; `bin/jobs`, Solid Queue primaire ; CI déclenchée sur PR et push master seulement | Le web peut avoir un démarrage par défaut, mais aucun worker n’est déclaré dans un Procfile ; les pushes boutique/preproduction ne déclenchent pas cette CI | Déclarer les processus existants web et worker, une procédure de migration et les branches/PR à vérifier ; qualifier une vraie cible fermée avant ouverture | Faible à moyen | Application Heroku identifiée, base et SMTP ; pas de nouveau système de jobs |
| **D02 — P1** Runtime non aligné sur une version de lancement explicite | `.ruby-version` et Dockerfile : 3.3.5 ; pas de déclaration Ruby dans Gemfile/Gemfile.lock ; documentation Heroku | Le buildpack peut choisir un runtime différent du poste/Docker ; patch ancien | Fixer et vérifier une version Ruby supportée avec son correctif courant, aligner les fichiers existants et refaire les vérifications dans ce ticket ultérieur | Faible | Stack/buildpack cible ; aucune migration majeure imposée par cet audit |
| **V01 — P1** Catalogue de lancement non préparé localement | Inventaire SQL : quatre produits inactifs, quatre images/descriptions absentes ; `catalogue_21f.yml` | Le jeu local ne permet pas une boutique complète ; cela ne prouve pas que la base distante est identique | Compléter/recetter les quatre fiches, images, ingrédients/conservation et publication dans l’environnement cible ; conserver SKU et prix approuvés | Moyen | Contenus/images du propriétaire, F01 |
| **J01 — P1** Informations contractuelles/confidentialité absentes des pages prévues | `routes.rb`, footer, formulaire de commande, modèles email | Pas de pages/routes CGV, mentions légales, confidentialité ni parcours d’information contractuelle complet ; libellés encore préparatoires | Fournir des textes validés, les rendre accessibles et adapter la confirmation finale à l’obligation de paiement ; définir conservation et traitement des demandes | Moyen | Propriétaire/conseil compétent, F01, E01 |
| **W01 — P1** Migration éditoriale et continuité des URL non démontrées | Aucun export WXR ni importeur WordPress dans le périmètre du dépôt ; zéro article local ; pas de 301 historiques dans les routes | Le remplacement ne garantit pas encore reprise des articles/médias/liens ; les archives de commandes WooCommerce restent à sécuriser | Inventorier depuis export/sauvegardes, rapprocher les contenus et URL, conserver une archive exploitable des commandes ; migration et redirections ciblées, sans moteur générique | Moyen | Export et sauvegarde fournis par le propriétaire ; inventaire des paiements en cours |
| **O01 — P1** Actions admin de statut encore liées à l’ancien contrat | `Admin::OrdersController#transition_order` → `OrderWorkflow` → `historical!` | Les boutons sent/done/cancel refusent les nouvelles commandes commerciales ; pour les anciennes, sent/done ne contrôlent pas les incidents comme le fait l’import Sendcloud | Décider quelles transitions manuelles sont encore utiles avec le suivi Sendcloud ; retirer les actions inutiles ou raccorder les seules actions légitimes au contrat existant ; traiter les incidents avant expédition | Faible à moyen | C01 et décision d’exploitation ; aucun automatisme de statut |
| **S01 — P2** Défenses et présentation secondaires | CSP commentée ; fallback email auteur dans vues articles ; robots.txt vide de règles ; SEO blog incomplet | Défense supplémentaire absente, email affichable si prénom vide, indexation éditoriale perfectible ; aucune fuite d’auteur observée avec le blog local vide | CSP vérifiée progressivement, nom public d’auteur sans fallback email, sitemap simple et métadonnées utiles ; pas de framework SEO | Faible à moyen | Publication des contenus ; éviter une CSP qui casse Stripe/images |
| **N01 — P2** Vestiges sans appelant applicatif identifié | `ValidatePromotionCode` seulement appelé par ses tests et un test admin ; `PricingRule` seulement modèle/association | Duplication ou code dormant, pas un blocage d’achat démontré | Examiner leur retrait dans le nettoyage après préservation des promotions et vérification des données ; conserver les tables si leur vacuité n’est pas établie | Faible | H01, audit des données avant toute migration destructive |

## 4. Composants déjà opérationnels et limites

### Catalogue, calcul et paiements

| SKU | Présentation | Prix TTC | Poids net / conditionné local |
| --- | --- | ---: | ---: |
| `SVL-PAIL-S100` | Paillettes, sachet 100 g | 17,50 € | 100 / 110 g |
| `SVL-COMP-100` | Comprimés 100 g | 22,50 € | 100 / 110 g |
| `SVL-SPIRATHLON-110` | Spirathlon, sachet 110 g | 25,00 € | 110 / 120 g |
| `SVL-PAIL-P250` | Paillettes, pot PEHD 250 g | 39,50 € | 250 / 300 g |

Le Duo est deux unités du dernier SKU, **79 €**, sans SKU ni remise automatique
supplémentaire. `SessionCart` ajoute deux pots. Les snapshots isolent le prix et
le nom de la ligne des changements ultérieurs du catalogue.

Le calculateur commercial applique une promotion unique, montant fixe **ou**
pourcentage, uniquement aux produits ; seuil relais évalué après remise.
Port relais **3,90 € sous 60 €**, gratuit dès 60 € ; domicile **8,90 € sans
gratuité**, sous réserve de disponibilité du service. Le Duo sans promotion
donne donc 79 € avec port relais gratuit. La restriction technique actuelle est
France continentale : FR ne signifie pas que Corse/DROM/étranger sont ouverts.
Les politiques 21J et 21L sont encore draft, la Corse et Home restent fermés dans
la chaîne de livraison réelle. Aucun taux de transport aperçu ne remplace ces prix client.

`CalculateCommercialCheckout`, `CommercialMoney`, `CommercialQuote`, les modèles
et les contraintes SQL conservent les totaux TTC/HT/TVA et remises en centimes.
`StripeCheckoutRequest` relit les lignes historisées, répartit les centimes sans
changer le total, désactive les remises/taxes/recovery autonomes Stripe et valide
la somme des lignes et du port. La TVA 5,5 % reste une hypothèse à valider,
notamment pour Spirathlon et le régime du vendeur ; aucune taxe ne doit être
ajoutée une seconde fois au prix TTC annoncé.

Le checkout cible reste invité. `CheckoutAttempt` coordonne propriété et
idempotence ; `StripeCheckoutAttempt` fige paramètres, clé et génération ; les
verrous et index empêchent les créations concurrentes incompatibles. Une création
incertaine ne doit pas repartir avec une clé neuve ; la limite de reprise de
23 heures et les preuves de non-payabilité doivent être conservées.

Paiement confirmé par webhook signé, jamais par retour navigateur ; incidents
sur montant/devise, paiement tardif ou distinct conservés, quota promotionnel
retenu si nécessaire. Les événements d’expiration et d’échec asynchrone ne
déclenchent pas ici de remise à zéro automatique : rapprochement manuel des
pending et libération uniquement avec preuve. Ce choix est acceptable à ce volume.
Aucun remboursement n’est implémenté : opération contrôlée dans Stripe et trace
comptable/incident, pas de nouveau moteur Rails à prévoir par défaut.

### Sendcloud

Architecture conforme à la décision : import manuel Orders, achat/impression
dans Sendcloud, suivi lu sur demande ; aucun client d’achat d’étiquette Rails ni
route create_label/PDF. `SendcloudOrders.importable?` exige paid/sent/done,
`paid_at`, aucun incident non résolu ni génération review. Les contrôles admin
sont relus ; le montant, les produits, le relais et l’intégration ne viennent
pas de paramètres libres du navigateur.

L’import fixe l’intégration avant émission, recherche la référence stable et
conserve l’ID ; un nouvel import d’une commande déjà transmise ne réécrit pas
les corrections manuelles du propriétaire. Un échec incertain commence par un
rapprochement GET. Le suivi confirme l’identité de la commande et du colis et
retourne un état prudent si vide/ambigu, sans modifier le statut commercial.
Le lien est le portail générique `https://app.sendcloud.com` ; le chemin direct
des commandes entrantes reste à confirmer, sans construire de fiche depuis un ID.

La [recette E4-bis](TICKET_21P_E4_BIS.md) a validé un POST 201, référence exacte,
deux pots, total 79 €, E/5 620 g et 24 × 28 × 5 cm, puis suivi « Importée ».
C’est une commande fictive explicitement autorisée, **pas une preuve Stripe**.
Le mobile doit être collecté et conservé ; les coordonnées historiques absentes
ne sont pas déduites. Les limitations actuelles de recherche IGN doivent être
recettées sur des adresses usuelles au raccordement, sans remplacer silencieusement
une adresse ou un relais. Le détail d’un colis réel créé manuellement reste à vérifier.

### Email, hébergement, contenu et sécurité

Les événements order_created, new_order, order_paid, admin_order_paid,
order_cancelled et payment_review_required existent. Sent/done existent aussi,
mais ne sont pas à ajouter au nouveau parcours si Sendcloud couvre ces messages.
`OrderMailDeliveryJob` et Solid Queue sur la **base primaire** assurent l’atomicité
commande/notification ; un worker existant est indispensable à leur émission.
Pas de garantie SMTP exactement une fois ni retry métier automatique : inspecter
les jobs en échec et réessayer manuellement après diagnostic. Aucun mail de
remboursement ni formulaire contact Rails ; le contact `mailto:` existant peut
suffire, sous réserve que la boîte soit réellement suivie.

Puma lit `PORT`, PostgreSQL/pg est utilisé, migrations et schéma sont versionnés,
SSL est forcé, cookies de session bénéficient des protections Rails de production,
logs sont envoyés sur stdout. Aucun Active Storage ni upload Cloudinary dans
l’application : des URLs HTTPS publiques et les assets Propshaft suffisent pour
les photos, sans ajouter de SDK ou de secret d’upload. Le disque d’un dyno ne doit
pas devenir une archive d’images ou de documents métier.

Pages publiques principales et catalogue sont présents. Les canonical des pages
et produits pointent vers le domaine www prévu ; le blog manque de canonical et
de description dédiée. Le contenu Article est échappé : un import WXR HTML brut
ne reconstituera pas sa mise en forme automatiquement. Ne pas activer du HTML
non filtré pour contourner ce point. Sitemap, 301 historiques et pages juridiques
ne sont pas implémentés. La source XML et les archives WooCommerce restent à fournir.

Devise sépare les rôles ; admin n’est pas accepté par les formulaires de profil.
Les commandes publiques ont un contrôle de propriété et les parcours commerciaux
un jeton de tentative lié au navigateur. Aucun endpoint HTTP de banc sandbox.
Les paramètres sensibles et snapshots sont filtrés dans les logs. Garder le
niveau info en production ; l’absence de motifs de clés live dans Git ne prouve
pas l’absence de secret dans chaque ancienne révision. README signale d’anciens
seeds à mot de passe fixe : changement à confirmer s’ils ont été utilisés, sans
reproduire cette valeur ni supposer une compromission actuelle.

## 5. Audit des routes et contrôleurs commerciaux historiques

Inventaire extrait du routeur Rails actuel, puis rapproché des appelants.
**C** : CSRF HTML actif ; **A** : session Devise + rôle admin ; **O** : propriété
commande/tentative/session ; **Q** : garde commerciale toujours fermée ;
**F** : signature/preuves financières ; **S** : valeurs relues côté serveur.
Une protection C ou O protège une requête légitime, elle ne ferme pas une vente.

### Routes publiques

| Verbe et route | Contrôleur#action | Services / effet | Protections effectives | Classement |
| --- | --- | --- | --- | --- |
| GET `/cart` | Carts#show | SessionCart, consultation du panier | Session propre au navigateur, S | Partagé, conserver |
| DELETE `/cart` | Carts#destroy | SessionCart#clear, cookie panier | C, session | Partagé, conserver |
| POST `/cart/items` | CartItems#create | SessionCart#add, produit achetable | C, S, quantités bornées | Partagé, conserver |
| PATCH/PUT `/cart/items/:product_id` | CartItems#update | SessionCart#update | C, session, S | Partagé, conserver |
| DELETE `/cart/items/:product_id` | CartItems#destroy | SessionCart#remove | C, session | Partagé, conserver |
| GET `/checkout/new` | Checkouts#new | Ancien formulaire, CheckoutAttempt.for_session ; peut créer une tentative si panier non vide | Panier/session ; **pas Q**, pas de rôle requis | Historique, candidat au retrait |
| POST `/checkout` | Checkouts#create | CheckoutOrder, Order/OrderItems, emails, session checkout_order_id | C, CheckoutAttempt/O, prix S ; historical! autorise un nouvel Order sans commercial_version ; **pas Q** | Historique, **H01 P0** |
| GET `/orders/:id` | Orders#show | Consultation de commande/lignes | O : compte propriétaire ou session invitée ; pas de changement de statut | Consultation légitime à conserver |
| GET `/orders/:id/cancel_payment` | Orders#cancel_payment | Retour Stripe historique, session et redirection panier | O ; **ne confirme ni annulation ni paiement** | Retour à conserver tant que des URLs émises le nécessitent ; retrait conditionnel ensuite |
| POST `/orders/:order_id/payment` | OrderPayments#create | CreateStripeCheckoutSession, ExpireOrderCheckout, SDK Stripe | C, O, pending, montants/locks/idempotence ; garde historical! seulement ; **pas Q** | Historique, **H01 P0** |
| GET `/commande` | CommercialCheckouts#show | Formulaire cible | Q avant chargement métier, no-store/noindex | Cible, conserver fermée |
| POST `/commande/search` | CommercialCheckouts#search | Preparation.search, coordonnées/relais | C, Q ; validation formulaire, choix signé lié au navigateur | Cible |
| POST `/commande/quote` | CommercialCheckouts#quote | CommercialCheckout#quote!, calcul/promotion et snapshot de devis | C, Q, O, S, livraison revérifiée ; jeton formulaire à corriger | Cible |
| POST `/commande/confirm` | CommercialCheckouts#confirm | Recalcul, digest/échéance et confirmation en session | C, Q, O, S ; jeton formulaire à corriger | Cible |
| POST `/commande` | CommercialCheckouts#create | CommercialCheckout#create! puis prepare!, réservation et notifications atomiques | C, Q, O, confirmation/digest, locks/S ; jeton formulaire à corriger | Cible |
| GET `/commande/status` | CommercialCheckouts#status | Lecture génération/commande | Q, O, refus sandbox, no-store/noindex | Consultation cible à conserver et raccorder |
| POST `/commande/prepare_payment` | CommercialCheckouts#prepare_payment | Préparation locale/reprise génération | C, Q, O ; capacités de test/sandbox | Cible |
| POST `/commande/payment` | CommercialCheckouts#payment | Orchestrateur → PrepareStripeCheckoutSession | C, Q, O ; deuxième garde, redirect seulement cs_test/livemode false | Cible, live non raccordé |
| POST `/commande/cancel` | CommercialCheckouts#cancel | CommercialCheckoutCancellation, preuves Stripe, réservations | C, Q, O, F, verrou ; aucune annulation financière par retour GET | Cible |
| POST `/webhooks/stripe` | StripeWebhooks#create | Vérification raw body/signature puis ProcessStripeWebhook | **F**, pas de session/CSRF intentionnellement ; 503 sans secret, 400 signature/JSON, 422 contrat invalide | **Partagé indispensable**, conserver |

### Routes administrateur

Tous les contrôleurs ci-dessous héritent d’Admin::BaseController : A est exigé
sur GET et mutations ; C s’ajoute aux mutations. Les routes GET new/edit restent
des formulaires sans pouvoir d’envoi financier. PUT et PATCH sont des alias de la
même action quand les deux sont indiqués.

| Verbe et route | Contrôleur#action | Services / effet et protections complémentaires | Classement |
| --- | --- | --- | --- |
| GET `/admin/orders` | Admin::Orders#index | Lecture, filtre statut autorisé | Conserver |
| GET `/admin/orders/:id` | Admin::Orders#show | Lecture commande/lignes, calcul indicatif PackagingSelector ; aucun GET Sendcloud | Conserver |
| POST `/admin/orders/:id/prepare_parcel` | Admin::Orders#prepare_parcel | PackagingSelector + SendcloudParcelPreparation ; seul poids accepté, aucun achat/persistance métier | Conserver |
| POST `/admin/orders/:id/transmit_to_sendcloud` | Admin::Orders#transmit_to_sendcloud | SendcloudOrders#import!, rôle relu, F/éligibilité, lock, références persistées, no-store/noindex | Conserver |
| POST `/admin/orders/:id/refresh_sendcloud_status` | Admin::Orders#refresh_sendcloud_status | SendcloudOrders#status, uniquement GET distants, aucune transition locale | Conserver |
| PATCH `/admin/orders/:id/mark_sent` | Admin::Orders#mark_sent | OrderWorkflow#mark_sent!, paid → sent ; historical! refuse contrat commercial | Action métier à décider, **pas supprimer aveuglément** |
| PATCH `/admin/orders/:id/mark_done` | Admin::Orders#mark_done | OrderWorkflow#mark_done!, sent → done ; même limite | Action métier à décider |
| PATCH `/admin/orders/:id/cancel` | Admin::Orders#cancel | OrderWorkflow#cancel!, ExpireOrderCheckout ; pending + preuves non-paiement, historique seulement | Annulation légitime à raccorder ou conserver pour rapprochements, pas un simple bouton à déprotéger |
| GET `/admin/delivery_preview` | Admin::DeliveryPreviews#show | Preparation.build, formulaire consultatif, no-store/noindex | Outil admin facultatif, pas un ancien paiement |
| POST `/admin/delivery_preview` | Admin::DeliveryPreviews#create | Preparation.search, session preview_owner | Conserver si utile au diagnostic |
| POST `/admin/delivery_preview/select` | Admin::DeliveryPreviews#select | Preparation.select, signature et relecture du relais ; CSRF multi-action à corriger | Même choix ; ne pas supprimer les services de sélection partagés |
| GET `/admin/promotion_codes` | Admin::PromotionCodes#index | Lecture codes et compteurs confirmés | Conserver |
| GET `/admin/promotion_codes/new` | Admin::PromotionCodes#new | Formulaire | Conserver |
| POST `/admin/promotion_codes` | Admin::PromotionCodes#create | PromotionCode, paramètres autorisés et validations | Conserver |
| GET `/admin/promotion_codes/:id/edit` | Admin::PromotionCodes#edit | Lecture/formulaire | Conserver |
| PATCH/PUT `/admin/promotion_codes/:id` | Admin::PromotionCodes#update | PromotionCode, règles cohérentes, pas de réécriture des anciens snapshots | Conserver |
| GET `/admin/products` | Admin::Products#index | Catalogue | Conserver |
| GET `/admin/products/new` | Admin::Products#new | Formulaire, inactif par défaut | Conserver |
| POST `/admin/products` | Admin::Products#create | Product, whitelist/validations | Conserver |
| GET `/admin/products/:id/edit` | Admin::Products#edit | Lecture/formulaire | Conserver |
| PATCH/PUT `/admin/products/:id` | Admin::Products#update | Product ; les lignes historiques gardent nom/prix | Conserver |
| GET `/admin/products/:id/preview` | Admin::Products#preview | Vue produit privée, no-store/noindex, achat désactivé | Conserver |

Il n’existe **aucune route de réservation** autonome : `PromotionReservations`
réserve dans la création commerciale, confirme avec le paiement, libère/review
avec les preuves financières. Pas de webhook Sendcloud ni de route publique de
banc sandbox. Les routes Devise de connexion/compte restent partagées ; leur
whitelist n’autorise pas admin. Le catalogue public reste Products#index/show.

### Contournement de fermeture : preuve et portée

Chaîne démontrable sans effectuer de vente pendant l’audit :

1. `config/routes.rb` expose encore new/create checkout et payment historique.
2. `CheckoutsController` n’appelle pas `public!` ; il construit un `Order.new`
   sans version commerciale. `historical!` le laisse passer : ce résultat a été
   vérifié en mémoire, y compris avec la configuration Rails production locale.
3. `CheckoutOrder#create_order!` accepte le panier serveur, écrit pending, port
   et remise nuls et des lignes sans le nouveau contrat de livraison/fiscalité.
4. Son propriétaire peut soumettre le bouton de `orders/show` ; le service
   historique utilise la clé Stripe configurée, sans barrière public! ni restriction
   à une clé test. Un CSRF valide et une vraie session restent nécessaires.
5. `test/integration/checkout_test.rb`, test « guest checkout stores snapshots… »,
   attend explicitement cette création tout en constatant Commander désactivé.
   `order_payments_test.rb`, « guest can pay their order… », attend ensuite
   l’appel Stripe et sa redirection. Ces tests appartiennent à la suite 652 réussie
   d’E4-bis, sur le code fusionné audité ; ils ne sont pas relancés ici.

**H01 est donc P0**, indépendamment d’un accès direct par ID ou d’une attaque CSRF.
Les quatre produits locaux sont aujourd’hui inactifs : cela limite l’exercice
immédiat local, mais ne ferme pas les routes et ne protège pas leur activation
future. L’état de produits/clés d’une vraie production n’est pas supposé.
Aucun POST de création/paiement n’a été exécuté pendant 22A.

`Orders#cancel_payment` ne modifie pas le statut financier. Un webhook signé peut
encore payer une vraie commande historique et les actions admin peuvent changer
ses statuts selon leurs contrôles : ce sont des fonctions de règlement/exploitation
légitimes, **pas à qualifier automatiquement de contournements**. Préserver les
paiements engagés et les consultations avant de retirer ces branches.

### Candidats précis au retrait ou à l’adaptation

| Cible ultérieure | Fichiers/actions/routes | Condition ou élément à conserver |
| --- | --- | --- |
| Retrait du formulaire historique | GET `/checkout/new`, POST `/checkout` ; `app/controllers/checkouts_controller.rb` ; `app/views/checkouts/new.html.erb` ; `app/services/checkout_order.rb` | Pas de remplacement par une deuxième garde ni de nouvelle factory concurrente |
| Retrait de l’initiation Stripe historique | POST `/orders/:order_id/payment` ; `app/controllers/order_payments_controller.rb` ; `app/services/create_stripe_checkout_session.rb` | Conserver le moteur de générations **PrepareStripeCheckoutSession**, ce sont deux services différents |
| Adaptation des consultations | `OrdersController#show`, `app/views/orders/show.html.erb`, `app/views/carts/show.html.erb` | Garder route, propriété et historique ; supprimer Pay with Stripe et le libellé de reprise d’ancien paiement |
| Retour Stripe ancien, conditionnel | GET `/orders/:id/cancel_payment`, action `Orders#cancel_payment` | Ne retirer qu’après rapprochement des sessions dont cancel_url le référence ; ne transformer aucun retour en preuve de paiement/annulation |
| Extinction de branches financières anciennes | `ExpireOrderCheckout` ; `OrderWorkflow#mark_paid!/#cancel!` ; branche non commerciale de `ProcessStripeWebhook#call` | D’abord traiter les sessions/événements historiques encore possibles. **Conserver le contrôleur webhook, sa signature et le traitement commercial**. Ne supprimer OrderWorkflow entier que si ses transitions admin restantes sont réellement retirées/remplacées |
| Dépendance cachée à corriger avant suppression | `CheckoutAttempt.for_session` lève actuellement `CheckoutOrder::InvalidCart` sur panier vide | CheckoutAttempt est partagé : réutiliser son exception appropriée et son traitement existant, sans casser le nouveau checkout quand CheckoutOrder disparaît |
| Petits vestiges facultatifs | `app/services/validate_promotion_code.rb`, son test dédié ; `app/models/pricing_rule.rb`, association Product#pricing_rules | Aucun appelant métier actuel trouvé ; retirer seulement après analyse des données et des tests de promotions, sans supprimer aveuglément une table |

**Tests de services dédiés candidats** : `test/services/checkout_order_test.rb`,
`test/services/checkout_concurrency_test.rb`,
`test/services/create_stripe_checkout_session_test.rb`,
`test/services/validate_promotion_code_test.rb`. Les cas purement liés au
paiement historique de `test/integration/order_payments_test.rb` et de
`test/services/stripe_cancellation_test.rb` /
`test/services/stripe_cancellation_concurrency_test.rb`
deviennent retirables après extinction de cette couche.

**Tests mixtes à adapter, pas à effacer en bloc** :
`test/integration/checkout_test.rb` (transférer les assertions utiles sur les
snapshots, la propriété et les replays vers les tests du parcours conservé),
`test/integration/order_payments_test.rb` (conserver les contrôles de consultation
propriétaire), `test/integration/stripe_webhooks_test.rb`,
`test/integration/stripe_webhook_diagnostics_test.rb`,
`test/services/order_workflow_test.rb`,
`test/services/order_mail_transaction_test.rb`,
`test/services/stripe_checkout_preparation_concurrency_test.rb`,
`test/models/commercial_snapshots_test.rb`, `test/models/checkout_attempt_test.rb`,
`test/integration/admin_order_transitions_test.rb`,
`test/integration/admin_orders_test.rb`,
`test/system/order_product_history_test.rb` et `test/mailers/order_mailer_test.rb`.
Le helper `test/support/stripe_stub.rb` n’est retirable qu’après disparition de
ses derniers appelants historiques ; le helper de préparation commerciale reste.

**Conservation impérative** : SessionCart, CheckoutAttempt, Order/OrderItem,
CommercialQuote/CommercialMoney/CalculateCommercialCheckout, CommercialCheckout,
StripeCheckoutRequest, PrepareStripeCheckoutSession, CommercialCheckoutPayment,
CommercialCheckoutCancellation, ProcessStripeWebhook et StripeWebhooksController,
StripeOrderLock, StripeCheckoutAttempt/StripePaymentIncident, réservations et
redemptions promotionnelles, notifications atomiques, contrôles de rôle/propriété,
consultations légitimes, sélection du relais et SendcloudOrders.
Les colonnes/références de paiement et migrations historiques ne sont pas à
effacer au passage. La table Sendcloud D4 conservée par E3 reste soumise à sa
vérification des données, distincte du nettoyage des parcours d’achat.

### Proposition de ticket ciblé : 22B — Un seul parcours commercial

Objectif : supprimer les seules entrées et implémentations d’achat historiques,
garder le checkout cible fermé pendant ce retrait et obtenir une réduction nette
du code. Précondition : inventaire et rapprochement des éventuelles sessions
historiques réelles, sans modification arbitraire de leurs marqueurs financiers.
Pas de nouvelle garde pour maintenir du code devenu inutile.

Acceptation : les anciennes routes de création/paiement ne sont plus routables,
aucun bouton/lien ne peut les appeler, le panier et les consultations autorisées
fonctionnent, les tentatives d’un autre navigateur sont refusées, le webhook
vérifie toujours signature/raw body/devise/montants/génération et déduplique,
les réservations/transactions/verrous restent valides, l’import et le suivi
Sendcloud sont inchangés, et le checkout cible reste fermé. Tester également
panier vide après découplage de CheckoutOrder et conservation des noms/prix
historiques. Réutiliser les tests existants, retirer ceux de fonctions supprimées,
ajouter seulement les assertions de non-routage et régressions nécessaires.
Suites complètes, RuboCop et diff dans ce **ticket futur**, pas dans 22A.

## 6. Vérifications métier et documentaires nécessaires

**Emballage.** La FAQ officielle Mondial Relay admet des enveloppes à bulles dans
son cadre général ; le guide Sendcloud France décrit des prescriptions de carton
protecteur plus exigeantes. Ces sources ne suffisent pas à certifier l’E/5 pour
les pots et le contrat du compte : demander la confirmation applicable, sans
essayer d’en déduire une interdiction universelle. Dimensions, poids et conservation
de la preuve de dépôt restent des opérations simples du propriétaire.
[FAQ Mondial Relay](https://www.mondialrelay.fr/faq/envoyer-un-colis/y-a-t-il-une-taille-minimale-a-respecter/),
[conditions Sendcloud France](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France).
Le dépôt en Locker ou le QR dépend du service disponible dans Sendcloud : aucune
fonction Rails ni promesse d’éligibilité supplémentaire n’est nécessaire.

**Information de vente.** Les informations précontractuelles, caractéristiques,
prix/frais, identité du vendeur, délais, conditions et confirmation sans ambiguïté
d’obligation de paiement doivent être qualifiées avant ouverture. Les CGV et
conditions applicables doivent être conservables ; une confirmation durable est
à prévoir avec les modèles existants. Faire valider l’application des règles de
rétractation/garanties aux produits réels, sans supposer une exemption alimentaire
générale. Le justificatif comptable peut venir d’un outil existant ou d’une
procédure manuelle conforme, sans moteur de facture PDF dans Rails.
[Règles de vente en ligne](https://entreprendre.service-public.gouv.fr/vosdroits/F23455),
[confirmation du contrat](https://www.service-public.fr/particuliers/vosdroits/F10488).

**Données et cookies.** Définir durées et accès selon les finalités : commandes,
comptabilité, panier/tentatives abandonnés, logs et comptes. Distinguer base active
et archivage réglementaire ; ne pas purger les références de paiements/incidents
pour « nettoyer » l’application. Informer sur les destinataires Stripe, Sendcloud,
hébergeur et prestataire email et vérifier leurs contrats/transferts. Les cookies
strictement nécessaires au panier et à l’authentification peuvent relever de
l’exemption de consentement ; cela ne justifie pas d’ajouter une bannière ou un
outil de tracking. Revoir le besoin si des traceurs non nécessaires sont ajoutés.
[Conservation, CNIL](https://www.cnil.fr/fr/passer-laction/les-durees-de-conservation-des-donnees),
[cookies nécessaires, CNIL](https://www.cnil.fr/fr/cookies-et-autres-traceurs/regles/cookies/lignes-directrices-modificatives-et-recommandation).

## 7. Paramètres de production : À vérifier, sans valeur secrète

| Domaine | Paramètres ou décisions attendus | Ce qui est effectivement connu |
| --- | --- | --- |
| Cible Heroku | Application, région/stack/buildpack, domaine, base et plan ; environnement distinct pour les recettes | Aucune cible distante certifiée ; branche preproduction n’est pas une infrastructure |
| Rails/PostgreSQL | DATABASE_URL dédiée, RAILS_MASTER_KEY correspondante ou configuration de secrets appropriée, SECRET_KEY_BASE stable, connexions web + worker dans le budget du plan | Fichier chiffré partagé présent, clé locale ignorée par Git ; existence de secrets de production séparés non établie |
| Stripe | STRIPE_SECRET_KEY / STRIPE_PUBLISHABLE_KEY du même compte et mode attendus ; STRIPE_WEBHOOK_SECRET propre à la destination live | Configuration locale de type test seulement ; ne pas recopier le secret CLI comme secret endpoint live |
| Retour Stripe | URLs HTTPS canoniques accessibles au propriétaire du CheckoutAttempt, version API et minimum vérifiés, moyens de paiement activés et explicitement retenus | Settings est injecté ; pas de chargeur production opérationnel. Pas de payment_method_types fixé dans les requêtes : ne pas annoncer « carte seulement » sans vérifier le compte |
| Webhook | Destination HTTPS `/webhooks/stripe`, événements completion/async success selon moyens acceptés, signature, tentatives et rejouabilité | Endpoint existant ; branche commerciale live non raccordée ; pas de consultation du Dashboard Stripe pendant 22A |
| Sendcloud | SENDCLOUD_PUBLIC_KEY / SENDCLOUD_SECRET_KEY ; unique intégration API de la boutique ; disponibilité relais/Locker et téléphone ; coordonnées expéditeur pour sélection | Recette E4-bis prouve l’intégration du compte utilisé à cette date ; ce n’est pas une lecture des config vars Heroku |
| Sélection du relais | Code d’option exact, mode/contrat justifié, profil poids/dimensions et adresse expéditeur ; configuration serveur via SendcloudConfiguration | Paramètres SENDCLOUD_* prévus dans PARCEL_FIELDS ; configuration locale incomplète. L’import Orders lui-même ne nécessite pas un contrat d’achat d’étiquette Rails |
| Email | ADMIN_EMAIL, MAILER_FROM, SMTP_ADDRESS/PORT/USERNAME/PASSWORD, domaine et authentification du fournisseur | Aucun fournisseur réel identifié dans la configuration examinée ; Gmail de contact du footer n’est pas une configuration SMTP |
| SPF/DKIM/DMARC | Domaine expéditeur et enregistrements fournis par le prestataire ; réception et alignement vérifiés lors d’une recette autorisée | DNS non modifiés ni certifiés ; aucun sélecteur DKIM inventé, aucun email envoyé |
| Médias | URLs HTTPS pérennes, droits et compte Cloudinary éventuel, quotas | Aucun upload serveur à configurer pour simplement afficher les URLs ; photos produit locales absentes |
| Exploitation | Worker bin/jobs, jobs en échec, logs non sensibles, contrôle /up, alertes fournisseur, sauvegarde/restauration | Mécanisme existant ; processus, sauvegardes et supervision distants inconnus |
| Historique | Sessions Stripe/WooCommerce en cours, commandes à conserver, archive et source XML, URL anciennes | Deux pending locaux ne sont pas un inventaire des ventes WooCommerce ou de la production |

Stripe documente les retries et l’absence de garantie d’ordre des webhooks : ne
pas transformer un retour navigateur ou l’absence d’un événement immédiat en
preuve de non-paiement. Les cas tardifs doivent conserver leur rapprochement et
les événements utiles doivent pouvoir être rejoués sans seconde commande.
[Documentation Stripe](https://docs.stripe.com/webhooks).

Heroku prend en charge Rails 8 ; sans Procfile, un démarrage web par défaut est
possible, mais cela ne déclare pas le worker email. Ne pas ajouter Redis : Solid
Queue utilise déjà la base primaire. Les verrous consultatifs Stripe nécessitent
des connexions persistantes par session, pas un proxy en transaction pooling.
Choisir les connexions/processus en conséquence.
[Rails 8 sur Heroku](https://devcenter.heroku.com/articles/getting-started-with-rails8).
La version Ruby du build doit être explicite et alignée ; Heroku recommande le
correctif courant d’une série supportée.
[Support Ruby Heroku](https://devcenter.heroku.com/articles/ruby-support-reference).

Les sauvegardes doivent être planifiées, vérifiées et restaurées en base isolée
avant lancement. Leur mécanisme, rétention et région dépendent du plan ; une
sauvegarde « configurée » n’est pas un test de restauration. Ne pas supposer que
la région du dyno détermine celle de tous les exports logiques ; vérifier ce point
dans les engagements de données. Aucun backup/restore distant n’a été lancé ici.
[PGBackups](https://devcenter.heroku.com/articles/heroku-postgres-backups).

## 8. Workflow quotidien et risques résiduels acceptables

| Étape | Procédure simple retenue / limite |
| --- | --- |
| Recevoir une commande | Notification client et propriétaire via le worker ; vérifier les éventuels jobs en échec |
| Vérifier le paiement | Order payé par preuve serveur ; si pending, incident ou réponse incertaine, rapprocher dans Stripe et ne pas expédier |
| Préparer | Emballage proposé, corriger le poids directement si utile ; pas d’agrément logiciel pour chaque composition |
| Transmettre | Bouton admin Orders unique ; reprendre la même commande après recherche si résultat incertain |
| Acheter/imprimer | Sendcloud uniquement ; vérifier destinataire, mobile et relais exact ; gérer QR/dépôt dans les outils transporteur |
| Déposer | Choisir un dépôt autorisé pour le service et conserver sa preuve, sans nouveau statut automatique Rails |
| Suivre | Bouton à la demande ; « Importée » ne signifie pas étiquette, et étiquette ne signifie pas dépôt |
| Annuler/retourner | Distinguer pending non payable, paiement encaissé à rembourser et colis/étiquette ; actions manuelles contrôlées avec traces, sans effacer l’incident |

Acceptables après traitement des P0/P1 : suivi éphémère, aucune synchronisation
permanente, rapprochement manuel des exceptions rares, poids indicatif corrigible,
absence de stock automatique et d’espace client complet, contact par email,
pas de suivi événementiel ni de PDF de facture construit dans Rails. Les envois
sent/done de Rails ne doivent pas dupliquer inutilement les emails de Sendcloud.

Ne pas masquer une discordance du relais en le remplaçant ; une absence de colis
rapproché demande vérification dans Sendcloud. L’abandon de panier ne libère pas
une capacité financière incertaine à l’aveugle. Ne pas livrer une commande en
review même si son statut affiché est historiquement paid.

## 9. Actions manuelles du propriétaire

1. Valider avec le comptable régime, taux par produit/port, arrondis et justificatif.
2. Identifier la cible Heroku et montrer uniquement la présence/type des réglages,
   pas leurs secrets ; confirmer le domaine et le budget choisi.
3. Faire confirmer l’E/5 et le service de dépôt/QR ; décider du périmètre Home/Corse
   réellement proposé au lancement, sans changer une politique dans cet audit.
4. Fournir textes produits, photos, documents de vente/confidentialité et règles
   de conservation ; confirmer l’accès effectif à la boîte de contact.
5. Choisir le prestataire transactionnel, valider le domaine expéditeur puis la
   réception client/admin et les échecs lors d’une recette explicitement autorisée.
6. Fournir export WXR, inventaire URL, sauvegarde WordPress/base/uploads et archive
   exploitable WooCommerce ; confirmer les commandes/paiements encore en cours.
   Ne pas confondre WXR éditorial avec une sauvegarde complète des ventes.
7. Confirmer le mot de passe admin changé si l’ancien seed fixe a été utilisé,
   et l’absence de données de recettes dans la future base de ventes.
8. Dans Sendcloud, contrôler visuellement la préparation importée ; rattachement
   d’une expédition manuelle à vérifier au premier envoi opérationnel, sans achat
   supplémentaire pour le présent audit.

## 10. Plan de lancement en tickets courts, non exécutés

| Ordre proposé | Ticket et résultat attendu | Effort / dépendances |
| --- | --- | --- |
| 1 | **22B — Nettoyage des achats historiques**, périmètre et acceptation section 5 ; nette suppression de code, aucune ancienne route d’initiation de paiement | Moyen ; inventaire des paiements historiques avant extinction des branches de règlement |
| 2 | **22C — Décisions fiscales et contractuelles** : fiche validée, périmètre livraison et textes approuvés | Effort technique faible, délai externe variable ; propriétaire/comptable |
| 3 | **22D1 — Cible technique fermée** : runtime Ruby aligné, web + worker existant, PostgreSQL dédié, CI/PR, procédure de migrations et restauration | Moyen ; identité Heroku et budget, sans ouvrir la vente |
| 4 | **22D2 — Emails et confirmations** : fournisseur, SPF/DKIM/DMARC, modèles français complets et recette d’envoi séparément autorisée | Moyen ; 22C, 22D1 ; aucun email d’expédition supplémentaire par défaut |
| 5 | **22E1 — Livraison et formulaires conservés** : raccordement des services existants au panier vendu, CSRF des vrais boutons, essais relais/Locker/adresses/panier mixte ; Home uniquement selon décision | Moyen ; 22C, conditions transport ; pas de registre exhaustif ni nouvelle architecture |
| 6 | **22E2 — Checkout et paiement live** : factories serveur, settings vérifiés, émission et webhook du même contrat live, consultation et annulation légitimes ; anciennes gardes non contournées, interfaces de test toujours isolées | Élevé, scindable en raccordement local puis recette ; 22B/C/D/E1 |
| 7 | **22F1 — Archives et migration éditoriale** : sauvegardes vérifiées, articles/images/fiches rapprochés depuis sources, archives de ventes consultables | Moyen ; sources propriétaire ; peut avancer en parallèle des raccordements |
| 8 | **22F2 — Continuité des URL** : 301 de l’inventaire réel, canonical www, liens internes, sitemap/robots adaptés et préproduction non indexable | Faible à moyen ; 22F1, domaine décidé |
| 9 | **22G — Recette finale et bascule supervisée** : checklist ci-dessous, preuve bout en bout, autorisation explicite de la première transaction réelle et de la bascule | Moyen ; tous les P0/P1 clos et inconnues essentielles levées |

Ce sont des propositions de périmètres, pas des tickets créés ou commencés.
Le travail le plus important restant est le raccordement commercial live, pas
l’ajout d’une intégration logistique. Les petits vestiges P2 et les améliorations
de confort peuvent être traités après ouverture.

## 11. Checklist de mise en production future

- [ ] H01 supprimé : aucune route/bouton historique ne peut créer ou payer ; les
  consultations et paiements déjà engagés restent traitables jusqu’à rapprochement.
- [ ] C01 raccordé et C02 résolu ; vrais boutons avec CSRF actif, invité et rôles
  vérifiés ; pas d’accès HTTP aux capacités de test/sandbox.
- [ ] Montants/promotion/port/TVA conformes à la décision approuvée ; quartet de
  produits et Duo revus, paniers autorisés réellement sélectionnables.
- [ ] Compte/mode Stripe cohérents, secret de destination live distinct de la CLI,
  URLs HTTPS et moyens de paiement qualifiés ; webhook valide, rejoué et retardé
  traité sans seconde commande ; aucune carte de test utilisée en live.
- [ ] Email client/admin et gestion des jobs en échec recettés avec autorisation ;
  documents durables et coordonnées vendeur validés, contact réellement suivi.
- [ ] Base de ventes distincte des deux bases de recettes Stripe/Sendcloud ; aucun
  import de leurs commandes fictives, snapshots ou identifiants dans les ventes.
- [ ] Migrations appliquées dans la cible correcte ; web et worker opérationnels,
  limites de connexion/RAM vérifiées, /up et logs contrôlés, secrets non exposés.
- [ ] Sauvegarde et restauration isolée prouvées ; conservation des commandes,
  incidents et archives WordPress/WooCommerce vérifiée avant coupure.
- [ ] Données client relues dans Sendcloud sans substitution de point ; aucune
  action d’achat d’étiquette Rails ; procédure manuelle de poids/dépôt/retour connue.
- [ ] Pages/fiches/blog/médias essentiels et documents juridiques validés ;
  inventaire de 301 testé, canonical/robots/sitemap et domaine HTTPS cohérents.
- [ ] Fenêtre de bascule définie : arrêter les nouvelles ventes WooCommerce,
  rapprocher les paiements en cours et préserver les callbacks nécessaires ;
  éviter deux boutiques encaissant simultanément ou des webhooks Woo vers Rails.
- [ ] Plan de repli : geler les nouvelles ventes si incident, conserver les bases
  et régler les paiements engagés ; ne pas restaurer un ancien dump par-dessus
  de nouvelles commandes ni faire un rollback DNS aveugle pendant des paiements.
- [ ] Revue finale propriétaire, première transaction réelle supervisée
  **séparément autorisée**, montant et commande réellement rapprochés ; ouverture
  publique uniquement après décision explicite.

## 12. Coûts récurrents identifiables

Tarifs publics consultés le 23 octobre 2026 ; prix de référence, **pas une lecture
de la facture ni une sélection de plan**. Conversion USD/EUR, taxes, options et
contrats particuliers ne sont pas inventés.

| Poste | Repère vérifié ou information manquante |
| --- | --- |
| Web Heroku | Basic Cedar affiché **7 USD/mois** par dyno, sans veille ; mesurer la mémoire requise avant choix. [Tarifs Heroku](https://www.heroku.com/pricing/) |
| Worker email existant | Exemple d’un second Basic : **7 USD/mois** ; il sert aux jobs déjà nécessaires, pas à une nouvelle automatisation. [Tarifs Heroku](https://www.heroku.com/pricing/) |
| PostgreSQL | Essential 0 affiché **5 USD/mois**, 1 Go ; limites et garanties à examiner, pas de haute disponibilité supposée. [Plans PostgreSQL](https://elements.heroku.com/addons/heroku-postgresql) |
| Illustration infrastructure | Deux Basic + cette base : **19 USD/mois** avant taxes/change/options, si ce dimensionnement est retenu et suffisant ; coût réel de la cible inconnu |
| Stripe | Offre standard France affichée **1,5 % + 0,25 €** pour cartes standard EEE ; autres cartes/moyens et contrat peuvent différer. Aucun budget annuel sans panier moyen et répartition des moyens. [Tarifs Stripe](https://stripe.com/fr/pricing) |
| Sendcloud / transport | Abonnement effectif, étiquettes, suppléments et éventuels retours selon compte/contrat : **À vérifier**. Ne pas convertir un ancien prix aperçu en grille client permanente |
| Email | Forfait/quotas du prestataire encore non identifié ; volume inclut plusieurs messages par commande, pas seulement 200 mails/an |
| Images Cloudinary | Offre Free affichée à **0 USD**, sous quotas ; adéquation au compte et à la bande passante à vérifier. Les URLs seules n’imposent pas un SDK payant. [Tarifs Cloudinary](https://cloudinary.com/pricing) |
| Domaine, sauvegardes externes, surveillance | Renouvellement/stockage/options selon contrats existants, montants **À vérifier** ; aucune nouvelle offre souscrite |

Pas de Redis, moteur de recherche, plateforme de tracking ou abonnement à un
outil d’automatisation requis par les constats de cet audit. Inclure aussi le
temps humain d’emballage, dépôt, assistance et rapprochement dans l’exploitation.

## 13. Recommandation finale

**NO-GO aujourd’hui pour remplacer WooCommerce et ouvrir la vente.** Le dépôt
contient deux générations de parcours commerciaux, la cible live est encore
fermée/non raccordée, et les réglages et archives distants essentiels ne sont
pas qualifiés. Le succès réel de l’import Sendcloud et les suites existantes
réussies ne couvrent pas ces lacunes.

Le GO devra reposer sur la suppression du parcours d’achat obsolète, un seul
contrat commercial/live de bout en bout, les P1 traités, les inconnues essentielles
confirmées et une bascule garantissant la conservation des commandes. Le modèle
d’exploitation retenu reste simple et adapté à 200 commandes/an.

**Fin de 22A : seul ce rapport est ajouté. Aucun nettoyage, ticket supplémentaire,
commit, déploiement, transaction, email réel ou modification distante lancé.**
