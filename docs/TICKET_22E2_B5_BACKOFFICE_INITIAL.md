# Ticket 22E2-B5 — Initialisation minimale du back-office Heroku

29 octobre 2026 — branche `preproduction`.

**Un administrateur propriétaire et les quatre produits de référence ont été
créés sur `svl-rails`, après autorisation explicite du propriétaire dans Codex.**
Les produits restent inactifs et le checkout fermé. Aucun code applicatif,
schéma, rôle, service fournisseur ou interface modifié ; aucun nouveau déploiement.
**Incident de confidentialité en fin de contrôle : secrets affichés par une
commande de détail de release ; renouvellements à traiter avant les recettes
suivantes, voir §4.**

Accès : <https://svl-rails-5d3ac84e41ee.herokuapp.com/admin>.
S’authentifier d’abord avec Basic, puis avec les identifiants administrateur
choisis par le propriétaire. Ces deux authentifications restent indépendantes.

## 1. Sources et méthode retenues

Le [rapport B4](TICKET_22E2_B4_DEPLOIEMENT_PRIVE.md), les modèles, contrôleurs et
vues administrateur, Devise, les seeds et l’importeur existants ont été examinés.
Compte et cible reconfirmés : `benjamin.masson@gmail.com`, application
**`svl-rails`**, région EU, stack `heroku-24`, un web Basic et Essential-0.
Code applicatif inchangé depuis le SHA de B4 :
`1c49ab29dfbb6b822491cc1f03c0b1bb19321340`.

### Administrateur

Le mécanisme normal est **`db:seed`**, documenté dans README et déjà présent
dans `db/seeds.rb`. Il lit `INITIAL_ADMIN_EMAIL` et `INITIAL_ADMIN_PASSWORD`,
crée un `User` avec le booléen `admin` existant et utilise les validations Devise.
Il ne modifie ni mot de passe ni rôle si l’adresse existe déjà, et ne promeut
jamais automatiquement un compte client.

La procédure a été présentée puis autorisée avant toute écriture. Le propriétaire
a fourni les deux variables directement dans les Config Vars de cette seule app.
La tâche `db:seed` a été appelée depuis un Rails runner ponctuel ciblé, sans
identifiant dans la commande. Aucun compte fictif, mot de passe par défaut,
nouveau rôle ou système de comptes ajouté. Devise utilise les modules existants
`database_authenticatable`, `registerable`, `rememberable`, `validatable` ; la
création ne déclenche ni confirmation ni email de récupération.

### Catalogue et règles

La référence est **`db/catalogue_21f.yml`**, rapprochée de
[21E](TICKET_21E.md), du [correctif 21F](CORRECTIF_CATALOGUE_21F.md) et de
[21F-bis](TICKET_21F_BIS.md). Les décisions ultérieures de
[22E1](DECISIONS_PROPRIETAIRE_22E1.md) prévalent pour livraison et fiscalité.

| Produit ajouté | SKU | Poids net | Prix TTC | Statut |
| --- | --- | ---: | ---: | --- |
| Paillettes, sachet souple 100 g | `SVL-PAIL-S100` | 100 g | 17,50 € | Inactif |
| Paillettes, pot rigide PEHD alimentaire 250 g | `SVL-PAIL-P250` | 250 g | 39,50 € | Inactif |
| Comprimés 100 g | `SVL-COMP-100` | 100 g | 22,50 € | Inactif |
| Spirathlon®, sachet 110 g | `SVL-SPIRATHLON-110` | 110 g | 25,00 € | Inactif |

Le Duo reste deux pots de 250 g à **79 € TTC**, sans cinquième produit ni remise
ajoutée. Seuls les champs du YAML ont été importés : aucun stock, poids de colis,
photo, texte commercial ou code promotionnel inventé. Les champs absents restent
à compléter, sans effacement ou migration de données historiques.

Les règles déjà codées restent inchangées : prix en centimes TTC, fiscalité
territoriale fournie par la politique existante, relais/Locker 3,90 € sous 60 €
après remise puis gratuit, domicile 8,90 € sans gratuité. Aucun `PricingRule`
n’est nécessaire pour représenter ces prix ; aucune règle ni promotion créée.
Les poids conditionnés validés restent dans `config/product_shipping_weights.yml`,
sans les confondre avec le poids d’un colis. Aucune qualification fournisseur
ou fiscale nouvelle n’est déclarée par cette initialisation.

## 2. Écritures effectivement réalisées et idempotence

1. Contrôle de la cible, de Basic activé, du switch commercial faux et de la
   vacuité initiale : zéro utilisateur, produit, commande, tentative, expédition,
   promotion, règle tarifaire, article et job.
2. Prévisualisation **sans écriture** avec `CatalogueImport.new.preview`,
   mécanisme de `catalogue:plan` : quatre créations, aucune mise à jour, aucun
   conflit. Le plan porte l’environnement et la base réellement ciblés ; aucun
   ancien mapping ou plan de développement réutilisé. Les empreintes des seeds,
   du YAML, de l’importeur et de la politique déployés correspondent au dépôt.
3. Dans une transaction primaire : tâche existante `db:seed`, puis
   **`CatalogueImport.new.apply!(plan_revu)`**, méthode utilisée par
   `catalogue:apply`. Les contrôles de contexte, SKU/slug, valeurs antérieures,
   catalogue courant, validations et verrouillage de l’importeur sont conservés.
4. Rejeu du seed et du même plan : **aucun doublon ni changement des données,
   mots de passe, rôles ou horodatages**. Les autres tables contrôlées sont
   restées vides, puis la transaction a été validée.
5. Après vérification de la connexion réelle, retrait des **deux** variables
   temporaires `INITIAL_ADMIN_EMAIL` et `INITIAL_ADMIN_PASSWORD`. Ce retrait
   ne supprime ni le compte ni son mot de passe enregistré par Devise.

Une réinitialisation future doit reprendre ce prévol sur la cible explicitement
nommée et relire un plan adapté à son état courant. Un changement ultérieur des
produits peut faire refuser l’ancien plan : ne pas forcer son application.
Pas de `db:reset`, `db:setup`, import de commandes ou restauration d’une autre base.

## 3. Contrôles effectués sur Heroku

La connexion a utilisé le vrai formulaire HTTPS `/users/sign_in`, son jeton CSRF,
les cookies de session et les identifiants fournis par le propriétaire, sans les
imprimer. Les paramètres email/mot de passe et Authorization sont filtrés par
la configuration existante. Les fichiers de résultats des sondes contiennent uniquement
statuts, booléens, prix/SKU approuvés et comptages ; aucun cookie, jeton ou secret.

| Contrôle | Résultat |
| --- | --- |
| `/admin` sans Basic | **401** |
| Basic valide, sans session Devise | **302** vers `/users/sign_in` |
| Connexion administrateur avec CSRF valide | **303**, puis tableau de bord **200** ; rôle administrateur confirmé |
| Produits, commandes, articles, codes promotionnels, aperçu livraison | Pages administrateur **200** ; aucun POST fournisseur ou métier exécuté |
| Catalogue back-office | Les quatre références, leurs prix TTC et le statut **Inactif** sont visibles |
| Formulaires produits et quatre aperçus | **200**, noms conformes ; bouton d’achat désactivé dans chaque aperçu |
| Boutique sous Basic | **200**, sans publication des quatre références inactives, conformément à l’accord |
| Checkout, même authentifié administrateur | `/commande` **403** ; switch faux et `CommercialCheckoutAccess.open?` faux |
| Cache des réponses contrôlées | `private, no-store` |
| Données finales | **1 utilisateur administrateur, 4 produits**, zéro commande/ligne, tentative checkout/Stripe, incident, expédition, réservation, promotion, règle tarifaire, article ou job |
| Effets de la recette HTTP | Comptages avant/après identiques ; aucun job inattendu |

L’initialisation et la recette finale terminent avec un code de sortie **0**.
Une première garde de la sonde imposait une longueur supplémentaire au mot de
passe : arrêt avant écriture, puis retrait de cette contrainte pour conserver
les validations Devise existantes. Le parseur de la sonde HTML a aussi été fixé
explicitement en UTF-8 ; aucun correctif applicatif nécessaire.

Les preuves expurgées sont dans `/tmp/svl-ticket22e2b5/` : plan, initialisation,
recette et contrôle après retrait des variables. Les suites Rails locales n’ont
pas été relancées, aucun code n’ayant changé. Aucun mot de passe ou hachage de
mot de passe n’a été enregistré dans ces fichiers.

Après retrait des variables, la release de configuration **v13** a redémarré
`web.1` en Basic. La sonde finale confirme leur absence, le compte et le catalogue
conservés, `/admin` anonyme 401, connexion et `/up` sous Basic 200, `/commande`
403 et les autres tables toujours vides ; code de sortie 0.

## 4. Incident de confidentialité et renouvellements nécessaires

Lors du contrôle final, l’appel **non filtré** à
`heroku releases:info v13 --app svl-rails` a affiché les Config Vars de la
release dans la sortie d’outil de cette conversation. Cet appel était une erreur
de l’agent. Les valeurs ne sont pas reproduites dans ce rapport ni dans les
fichiers de sondes ; leur présence dans la sortie d’outil ne peut pas être annulée
par une correction du rapport.

Les éléments exposés comprennent `DATABASE_URL`, `RECIPE_ACCESS_USERNAME`,
`RECIPE_ACCESS_PASSWORD`, `SECRET_KEY_BASE` et `SMTP_PASSWORD`.
`INITIAL_ADMIN_EMAIL` et `INITIAL_ADMIN_PASSWORD` avaient déjà été retirées
et n’étaient pas dans cette sortie. Aucun accès tiers effectif n’a été constaté ;
la confidentialité de ces valeurs dans la session n’a toutefois pas été respectée.

Avant les recettes suivantes, organiser avec le propriétaire, hors conversation :

- Le remplacement des identifiants Basic et du secret Rails dans les Config Vars
  sécurisées de `svl-rails`. Une rotation du secret Rails invalide les sessions ;
  elle ne supprime pas le compte administrateur ou les quatre produits.
- Le renouvellement du mot de passe d’application Gmail depuis le compte du
  propriétaire, sa mise à jour directe dans Heroku et la révocation de l’ancien.
  Aucun email nécessaire pour préparer ce renouvellement.
- La rotation officielle des identifiants PostgreSQL de la seule base dédiée,
  puis le contrôle de son attachement, de l’application et de ses données,
  sans afficher les nouvelles valeurs.

Références : [secrets et sessions Rails](https://guides.rubyonrails.org/v8.1/security.html#session-storage),
[rotation PostgreSQL](https://devcenter.heroku.com/articles/heroku-postgresql-credentials#rotate-credentials),
[mots de passe d’application Google](https://support.google.com/accounts/answer/185833?hl=fr).
Ces rotations n’ont pas été exécutées : elles dépassent les écritures limitées
autorisées dans B5, notamment la restriction sur le compte Gmail. Ne plus appeler
de détail de release ou de configuration sans capture en mémoire et sélection
explicite des seuls champs non sensibles. Aucun retrait des protections Basic ou
commerciales n’est nécessaire pour cette remise en sécurité.

Suivi du 29 octobre 2026 : les remplacements déclarés par le propriétaire et la
rotation PostgreSQL autorisée ultérieurement sont consignés dans le
[rapport de remédiation](TICKET_22E2_B5_REMEDIATION_SECRETS.md).

## 5. Ergonomie et prérequis suivants

Constats à traiter dans un futur ticket back-office, sans refonte ici :

- Tableau de bord, commandes et articles conservent plusieurs libellés anglais.
- Le layout administrateur n’affiche pas de navigation globale ni de commande
  de déconnexion ; les retours vers le tableau de bord varient selon les pages.
- Le formulaire produit demande le prix en centimes et expose beaucoup de champs
  techniques ; conserver l’aide actuelle et étudier leur présentation ultérieure.
- Le texte des codes promotionnels reste orienté « préparation ». Harmoniser les
  explications de préparation, publication des produits et fermeture commerciale.
- Récupération de mot de passe et confirmation email ne sont pas activées ;
  conserver les identifiants dans le gestionnaire du propriétaire. Aucun envoi
  Gmail ni nouveau parcours de récupération ajouté.

Avant les recettes fournisseur : compléter les contenus et médias approuvés,
organiser sauvegarde/restauration, puis décider séparément de la publication des
produits. Les aperçus permettent déjà de relire les fiches sans les activer.
Qualifier Gmail sous autorisation d’email réel ; Stripe et sa destination dédiée
restent non raccordés selon B4 ; qualifier Sendcloud, l’expéditeur et les services
réels nécessaires avec les autorisations correspondantes. Cette initialisation
n’autorise aucun de ces appels ni l’ouverture commerciale.

Références officielles :
[Rails 8.1 — seeds](https://guides.rubyonrails.org/v8.1/active_record_migrations.html#seeding-data),
[Heroku — dynos ponctuels](https://devcenter.heroku.com/articles/one-off-dynos),
[Heroku — Config Vars sécurisées](https://devcenter.heroku.com/articles/config-vars).
Infrastructure conservée ; aucun nouvel abonnement ou service. Les dynos
ponctuels existants relèvent de la facturation habituelle au prorata.

Aucun paiement, session Stripe, commande commerciale, stock, étiquette, email
réel ou expédition créé. Aucun service Stripe/Sendcloud/Gmail modifié, aucun
changement Ionos/DNS, import WordPress, autre app Heroku ou fusion dans `boutique`.
`git diff --check` et contrôle d’espacement du rapport effectués.
**Arrêt après le rapport B5.**
