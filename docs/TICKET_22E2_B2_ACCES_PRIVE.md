# Ticket 22E2-B2 — Accès privé à la recette Heroku

28 octobre 2026 — branche `preproduction`, base `3586199`.

**Protection privée implémentée, désactivée par défaut et vérifiée localement.**
Elle est indépendante de la garde commerciale : réussir l’authentification
Basic n’autorise aucune vente. Aucun réglage serveur, déploiement ou compte
distant n’a été modifié ; le checkout reste fermé.

Le [prévol B1](TICKET_22E2_B1_PREVOL.md), présent au départ, est conservé comme
historique. B2 réalise sa protection Rack, sans ajouter de proxy, service,
compte, gem, route d’achat ou orchestrateur.

## 1. Documentation officielle et choix

- [Rack::Auth::Basic, dépôt officiel](https://github.com/rack/rack/blob/main/lib/rack/auth/basic.rb) :
  réemploi du middleware de Basic Authentication et de son bloc de validation,
  sans réimplémenter le décodage de l’en-tête ou le challenge.
  Le fichier de la gem Rack **3.2.7** installée a également été lu.
- [Réception des webhooks Stripe](https://docs.stripe.com/webhooks) :
  endpoint POST accessible en HTTPS, corps brut préservé, vérification de
  `Stripe-Signature` avec le secret de la destination. Le contrôleur existant
  assure ces contrôles ; la protection privée ne les remplace pas.
- [Routage Heroku](https://devcenter.heroku.com/articles/http-routing) :
  terminaison TLS au routeur et informations de protocole transmises au dyno.
  La compatibilité du chemin HTTPS a été simulée localement, sans certifier
  un déploiement ou une chaîne de proxies distante.

## 2. Changements réalisés

| Fichier | Rôle |
| --- | --- |
| `lib/private_recipe_access.rb` | Petit wrapper Rack : validation des identifiants, `Rack::Auth::Basic`, comparaison constante de condensats SHA-256, exception Stripe exacte et cache privé |
| `config/initializers/private_recipe_access.rb` | Activation explicite, contrôle du switch et insertion dans la pile avant `AssumeSSL` lorsqu’il existe, sinon avant `Rack::Sendfile` |
| `config/initializers/filter_parameter_logging.rb` | Filtrage d’Authorization, de REMOTE_USER et du nom d’accès de recette ; les mots de passe sont déjà filtrés |
| `test/lib/private_recipe_access_test.rb` | Contrat Rack, HTTPS, corps webhook, configuration et vrais démarrages Rails production en sous-processus |
| `test/integration/private_recipe_access_test.rb` | Pages, fichiers statiques, refus avant effets métier, garde commerciale et contrôleur webhook réel |
| README et ce rapport | Variables et procédure d’exploitation |

Le wrapper utilise également `ActionDispatch::SSL` existant afin de rediriger
HTTP vers HTTPS **avant** le challenge Basic. Cette vérification précède
`AssumeSSL`, qui marque autrement les requêtes comme HTTPS. L’ordre place
l’authentification avant les fichiers statiques, la réécriture de méthode,
les contrôleurs et la journalisation des requêtes. Host Authorization et les
protections Rails restent conservés.

Toutes les réponses traversant le wrapper portent
**`Cache-Control: private, no-store`**, y compris les assets authentifiés :
leurs anciens en-têtes publics ne doivent pas permettre à un cache partagé
de les redistribuer sans authentification. Lorsque la protection est désactivée,
le middleware est absent et le cache normal du site reste celui configuré.

Le middleware ne journalise aucun identifiant. Ses paramètres de construction
dans la pile ne contiennent pas les secrets ; les valeurs attendues sont lues
au démarrage et comparées par leurs condensats. Son `inspect` est expurgé et
les champs sensibles de requête sont filtrés. Les tests vérifient l’absence
des identifiants synthétiques et de leur Authorization encodée dans les logs.
Garder les secrets hors Git, des URL et des commandes affichant leurs valeurs.

## 3. Exception unique et maintien de la fermeture

La condition est strictement la paire entrante :

```text
REQUEST_METHOD == POST
PATH_INFO == /webhooks/stripe
```

Les paramètres de query string ne changent pas ce chemin. Aucun test par préfixe,
normalisation permissive ou en-tête d’override n’accorde l’exception à une autre
méthode entrante. GET, HEAD, PUT, PATCH, DELETE, OPTIONS et chemins voisins
(slash final, suffixe, casse différente ou chemin encodé testé) restent protégés.
`/up`, les pages administrateur et les assets ne bénéficient d’aucune exception.

Sur le POST exact en HTTPS, le corps et l’en-tête Stripe arrivent inchangés à
`StripeWebhooksController`. Signature absente, invalide ou corps altéré après
signature : **HTTP 400**, sans succès financier. Le test signé valide utilise
un événement synthétique sans effet financier et obtient 200 du traitement
existant, sans Basic. L’absence de secret Stripe garde son comportement existant.

Les sessions Devise, CSRF, propriété de CheckoutAttempt, signature Stripe et
autorisations commerciales ne sont pas remplacées par Basic.
Avec authentification correcte mais `COMMERCIAL_CHECKOUT_ENABLED` absent ou
faux, `/commande` et les POST de création/paiement restent **403**. Les refus
anonymes se produisent avant toute création de commande, génération, job ou
client fournisseur.

## 4. Variables et configuration incomplète

| Variable | Contrat |
| --- | --- |
| `RECIPE_ACCESS_ENABLED` | Absente ou valeur littérale `false` : protection désactivée. Seule la valeur littérale `true` l’active. Toute autre valeur, y compris une chaîne vide ou `TRUE`, fait échouer le démarrage avec le nom du paramètre |
| `RECIPE_ACCESS_USERNAME` | Obligatoire seulement si activation demandée ; non vide, sans deux-points ni caractère de contrôle |
| `RECIPE_ACCESS_PASSWORD` | Obligatoire seulement si activation demandée ; non vide, sans caractère de contrôle ; secret distinct et robuste fourni hors Git |

Une activation demandée avec identifiants incomplets empêche le démarrage,
y compris pour l’exception webhook : une configuration incomplète ne se
transforme jamais en accès public. Les erreurs citent les noms des variables,
sans leurs valeurs. Aucun secret par défaut, compte créé ou rôle ajouté.

La production publique ne déclenche pas implicitement cette protection,
même si les variables d’identifiants sont présentes. L’activation est fixée au
démarrage ; toute modification du switch ou des identifiants nécessite un
redémarrage. `COMMERCIAL_CHECKOUT_ENABLED` reste un réglage séparé.

## 5. Vérifications locales

Les tests emploient uniquement des valeurs synthétiques, le transport Stripe
local de vérification de signature et la base de test. Les sous-processus de
production ont des credentials fictifs en mémoire, interdisent toute construction
HTTP fournisseur/SMTP et utilisent un fichier CSS temporaire hors dépôt.
Aucun mot de passe ou clé live réel n’est utilisé.

Sont couverts : anonyme refusé, identifiants valides/erronés, schéma d’authentification
incorrect, champs manquants/inutilisables, flag invalide, mode désactivé par
défaut, HTTPS avant challenge, `X-Forwarded-Proto` simulé, accès aux fichiers
statiques avec cache privé, POST webhook exact, signature invalide/absente,
corps altéré, méthodes et chemins voisins refusés, logs expurgés et absence
d’effets métier avant authentification.

Le sous-processus charge réellement Rails en production et vérifie l’ordre du
middleware, le fichier statique, la fermeture commerciale et l’absence de
protection implicite avec les identifiants présents mais le switch absent/faux.
Il n’ouvre aucune connexion SMTP ou fournisseur et ne démarre aucun dyno/worker.

| Vérification | Résultat |
| --- | --- |
| Tests ciblés protection, webhook et fermeture | **31 tests, 447 assertions**, aucun échec/erreur/skip |
| Suite Rails complète | **659 tests, 14 592 assertions**, aucun échec/erreur/skip |
| Suite système complète | **35 tests, 1 003 assertions**, aucun échec/erreur/skip |
| RuboCop complet | **236 fichiers**, aucune infraction, cache désactivé |
| `git diff --check` | Conforme ; liens locaux et espaces du rapport également vérifiés |

La première passe ciblée a révélé que le wrapper Rack utilisé dans le test
d’intégration n’expose pas les helpers d’URL Rails : le test les inclut maintenant
explicitement. Deux espacements de tests ont été corrigés après RuboCop.
Aucune garde n’a été assouplie pour faire passer les tests.
Preuves des suites complètes dans `/tmp/svl-ticket22e2b2/`.
La première suite système a terminé avec 35 tests, 983 assertions, aucun échec
et une erreur interne Selenium « Node with given id does not belong to the
document » dans le scénario existant sans JavaScript à 320 px. La seconde
exécution complète réussit sans modification de code ou d’attente ; les deux
journaux sont conservés (`system.log`, `system-final.log`). Les autres preuves
sont `rails.log` et `rubocop.log`. Les 15 captures régénérées sont archivées
hors dépôt, puis les 61 images versionnées sauvegardées sont rétablies à leurs
octets initiaux. Un contrôle local après les tests confirme que le middleware
privé est absent de la pile et que la garde commerciale reste fermée.

## 6. Activation/désactivation minimales — aucune exécution distante ici

**Activation future, sur cible explicitement identifiée et autorisée :**

1. Garder `COMMERCIAL_CHECKOUT_ENABLED` absent ou faux. Fournir les deux
   identifiants privés dans les variables sécurisées de la cible, sans les
   copier dans le chat, le dépôt, une URL ou une ligne de commande visible.
2. Demander `RECIPE_ACCESS_ENABLED=true`, puis redémarrer le processus avec
   la configuration complète. Un échec de démarrage n’autorise pas à retirer
   provisoirement la protection pour poursuivre une recette active.
3. Vérifier sur HTTPS, depuis un navigateur vierge, le refus des pages, assets
   et actions, sur le hostname exact d’origine Heroku et tout domaine associé.
   Authentification correcte : pages accessibles, checkout toujours fermé.
4. Vérifier le POST Stripe au chemin exact : il n’obtient pas de challenge
   Basic ; une signature invalide reste refusée. Un futur webhook réel exige
   son autorisation et sa configuration distinctes. `/up` nécessite Basic
   comme les autres pages ; adapter les contrôles de santé authentifiés.

**Désactivation future :** fermer d’abord le commerce avec son propre switch et
vérifier cette fermeture. Passer ensuite `RECIPE_ACCESS_ENABLED=false` ou le
supprimer, puis redémarrer. La protection Basic disparaît ; cela n’ouvre pas
le checkout. Retirer les identifiants privés devenus inutiles dans les secrets
serveur selon la procédure retenue. Ne pas supprimer le secret webhook ni
interrompre les règlements engagés pour désactiver Basic.

## 7. Conditions restantes avant déploiement

- Confirmer explicitement cible Heroku, droits d’accès, base dédiée vide,
  région/plan, coûts, SHA déployé et autorisation de déploiement fermé. Le
  constat d’accès Heroku non qualifié du prévol n’est pas levé par ce code.
- Fournir et tester les secrets privés sur la cible ; contrôler HTTPS, la chaîne
  de proxies et les deux accès domaine/origine. Les tests locaux ne certifient
  pas ces propriétés réseau distantes.
- Conserver les prérequis de B1 pour Stripe, destination snapshot et secret de
  signature dédiés, paramètres de compte/version, notifications autorisées,
  Solid Queue et base. Aucune opération Dashboard ou création de webhook n’est
  incluse dans B2.
- Garder le checkout fermé. Son activation privée temporaire, une session live,
  un premier achat, les emails et toute ouverture publique demandent toujours
  leurs autorisations distinctes. La protection Basic ne les accorde pas.

**Arrêt après B2.** Aucun appel réel Stripe/Sendcloud, session distante,
paiement, email réel, ressource Heroku, déploiement, Dashboard modifié,
ouverture du checkout, fusion vers `boutique` ou donnée financière historique
modifiée. Le rapport B1 déjà présent est préservé.
