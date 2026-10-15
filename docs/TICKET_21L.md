# Ticket 21L — Interface et vérification de la livraison

Branche `boutique`, étude des sources officielles au 15 octobre 2026.
**Interface et architecture de préparation, sans activation commerciale.**
Lecture des décisions 21I–21K, inspection du checkout, de l'administration,
Stimulus/Importmap et des tests. Le brouillon Corse validé `21L-v1-draft` et son
rapport d'ajustement ne sont pas modifiés. Aucun accès contractuel ni service
domicile validé n'a été fourni pour ce ticket ; les fournisseurs livrés sont
explicitement non configurés, indépendamment de la présence éventuelle de secrets
dans un environnement externe non inspecté.

## Résultat effectif et limites

| Élément | État réel |
| --- | --- |
| Formulaire relais/domicile, coordonnées, tarifs communs | Implémenté, aperçu administrateur uniquement |
| Recherche et confirmation avec revérification serveur | Pipeline implémenté et testé avec fournisseurs injectables |
| Liaison choix/session/adresse/mode, expiration, refus des falsifications | Implémentée, tests de service, HTTP et navigateur |
| Fournisseurs d'adresse, Mondial Relay et domicile utilisés par défaut | **Non configurés, refus explicite** ; aucun résultat réel inventé |
| Appel SOAP/REST ou widget Mondial Relay réel | **Non implémenté / non exécuté** ; protocole étudié, adaptateurs à raccorder après accès et validation |
| Relais, Lockers et services affichés dans les tests | **Entièrement fictifs**, libellés comme simulations ; aucun point réel attesté |
| Données préparées pour la livraison | Snapshot immuable en mémoire, pas de persistance sur Order ou CheckoutAttempt |
| Paiement, étiquettes, import ou activation produit | Aucun changement / aucune opération |

La présence du formulaire ne signifie pas que Mondial Relay est connecté. En
configuration livrée, le parcours s'arrête sur : « La vérification des adresses
et des services de livraison n’est pas encore configurée. Aucun choix n’a été
enregistré. » Il n'y a ni identifiant de démonstration opérateur ni relais de secours.

## Étude des solutions actuellement documentées

| Solution officielle | Compatibilité et décision |
| --- | --- |
| Widget de sélection | La présentation actuelle le décrit comme fondé sur jQuery. Utilisable avec une couche d'intégration dédiée, mais pas un module Stimulus/ESM natif. Pas ajouté ici. [Présentation officielle](https://www.mondialrelay.fr/solutions-professionnels/nos-services-ecommercants/integrations-techniques?tab=widget). |
| Démonstration du widget | Documente jQuery et Leaflet, ou Google Maps. Son callback alimente des champs de formulaire : cela ne remplace pas le contrôle serveur demandé. Initialisation/nettoyage compatibles Turbo et dépendances supportées à confirmer avant adoption. [Démonstration officielle](https://widget.mondialrelay.com/parcelshop-picker/v4_0/codesamples/Sample-LightImplementation.aspx). |
| Guide widget V4.1 | Daté de décembre 2019 ; ses exemples de versions JavaScript ne sont pas une recommandation d'installation actuelle. Pas de copie aveugle des anciens CDN. [Guide officiel](https://www.mondialrelay.fr/media/123679/widget-v-411.pdf). |
| Web service de recherche | L'opération SOAP `WSI4_PointRelais_Recherche` et ses paramètres sont publiquement décrits sur l'hôte API HTTPS ; pays, numéro du point et paramètres de recherche permettent de préparer une recherche puis une relecture ciblée. Cela ne prouve pas l'accès du compte ni l'éligibilité contractuelle. [Schéma officiel accessible](https://api.mondialrelay.com/Web_Services.asmx?op=WSI4_PointRelais_Recherche). |
| Guide Web Service V5.8 | Daté de juin 2022 ; décrit codes enseigne, paramètres contractuels, filtres et calcul du champ Security. À confronter aux spécifications et droits remis avec le contrat actuel. Ce ticket n'implémente ni signature opérateur ni parser SOAP supposé validé. [Guide officiel](https://www.mondialrelay.fr/media/123681/solution-web-service-v58.pdf). |
| Connect | Extranet pour préparer les expéditions et suivre les colis ; peut rester le support opérationnel manuel après paiement. Pas une preuve serveur de sélection client. [Connect officiel](https://www.mondialrelay.fr/solutions-professionnels/nos-services-ecommercants/integrations-techniques?tab=connect). |
| Exemples API et modules CMS | Les ressources distinguent recherche/détail des points et création d'étiquettes API v1/v2 ; cette liste ne démontre pas une API de recherche REST v2 adaptée au contrat. Les modules CMS ne constituent pas un adaptateur Rails. [Ressources officielles](https://www.mondialrelay.fr/solutions-professionnels/nos-services-ecommercants/boite-a-outils), [modules officiels](https://www.mondialrelay.fr/solutions-professionnels/nos-services-ecommercants/documentation-technique-modules). |

**Choix retenu : liste Rails rendue côté serveur, avec amélioration Stimulus.**
Pas de dépendance, de jQuery, de carte, de CDN ou de clé dans le HTML. Cette
architecture est compatible avec Importmap, les modules ES existants et la charte
Bootstrap du projet. Un widget pourra ultérieurement proposer un identifiant,
mais il devra passer par la même revérification serveur avant tout contrat payable.

Le formulaire d'aperçu utilise des POST Rails classiques (`data-turbo=false`) :
une réponse de recherche HTTP 200 peut être affichée sans contrat de redirection
Turbo. Stimulus invalide l'affichage et désactive les anciens boutons après une
modification. Aucun changement du comportement Turbo global.

## Interface et accès

Entrée « Aperçu livraison » depuis l'administration. Routes :

- `GET /admin/delivery_preview` : formulaire, sans vérification externe.
- `POST /admin/delivery_preview` : résolution de destination et recherche.
- `POST /admin/delivery_preview/select` : confirmation après nouvelle vérification.

Authentification Devise et rôle admin sur **chaque** action, protection CSRF Rails,
réponses privées `no-store`, robots `noindex, nofollow`. Aucun endpoint public,
formulaire de création de commande ou bouton de paiement ajouté. Les achats invités
et le checkout historique ne sont pas modifiés.

Deux modes, une grille client métropolitaine : relais 3,90 € sous 60 € de produits
après remise, gratuit dès 60 € ; domicile 8,90 € sans gratuité. Les textes lisent le
brouillon validé, sans nouvelle formule financière. Aucun supplément Corse ni
parcours distinct. La distinction technique sert à l'adresse, au service et à la TVA.

Formulaire avec prénom, nom, adresse, code postal, ville, pays et téléphone selon
les exigences du service ; labels, groupes de modes, clavier, régions de statut et
mise en page mobile. Une adresse de recherche ne remplace pas celle du relais.
Une modification de coordonnées ou de mode demande une nouvelle recherche ; même
sans JavaScript, les boutons renvoient les coordonnées courantes dans le formulaire
unique, et le serveur refuse un jeton attaché aux anciennes valeurs.

## Architecture et contrats des fournisseurs

[Delivery::Request](../app/models/delivery/request.rb) est un modèle de formulaire
sans table : champs autorisés, nettoyage des chaînes, présence/longueurs et format
de saisie. **FR et cinq chiffres ne prouvent jamais une destination admissible.**

[Delivery::Preparation](../app/services/delivery/preparation.rb) orchestre trois
dépendances serveur. Sa factory normale utilise uniquement UnconfiguredProvider :

| Dépendance | API du futur adaptateur | Garantie requise |
| --- | --- | --- |
| Résolveur d'adresse | `resolve(address:)` | Adresse non ambiguë vérifiée par une référence fiable ; pays et département administratifs résolus côté serveur |
| Recherche relais | `search(address:)` | Liste limitée à 20 choix normalisés, service/contrat et disponibilité vérifiés pour cette destination et le contexte réel du colis |
| Relais choisi | `verify(address:, country_code:, reference:)` | Nouvelle lecture du pays + identifiant opaque, disponibilité et éligibilité au service du contrat ; pas seulement présence dans un cache |
| Domicile | `verify(address:, ...)` | Service choisi réellement disponible à l'adresse canonique, selon son contrat et ses contraintes |

Preuve normalisée d'adresse : chaînes `country_code`, `department_code`, `street`,
`postcode`, `city`, `reference`, `source`, plus `verified: true` et `simulated`.
Le résolveur doit refuser les adresses ambiguës ; une première suggestion de
géocodage n'est pas automatiquement une preuve suffisante.

Preuve de service : mêmes données de localisation, `reference`, `name`, `kind`
(`relay`, `locker`, `home`), `service_code`, `contract_reference`, `source`,
`destination_reference` correspondant à l'adresse résolue ; `verified: true`,
`available: true`, `contract_validated: true`, booléen `phone_required` et état
`simulated`. Ces données viennent de l'adaptateur serveur, **jamais des paramètres
du navigateur**. Le format et les filtres contractuels devront être validés lors
de son raccordement ; ces booléens ne sont pas une API publique d'auto-certification.

Le pays/département de la recherche **et du relais effectif** sont contrôlés : un
relais corse ne peut pas contourner le blocage en partant d'une adresse continentale.
La Corse reste refusée par `21L-v1-draft`, de même que DROM-COM, pays étrangers et
département non résolu. Aucun taux de TVA n'est inféré du tarif client commun.

## Sécurité du choix et données préparées

La recherche produit des jetons signés Rails, dédiés à cet aperçu, expirant après
**10 minutes**. Chaque jeton couvre propriétaire de session aléatoire, empreinte des
coordonnées/mode, adresse canonique, identifiant et caractéristiques du choix,
version de politique. Les chaînes opaques conservent leurs zéros initiaux.

À la confirmation : vérifier signature, délai, session, mode et saisie ; résoudre
à nouveau l'adresse ; relire le service/point auprès du fournisseur ; vérifier
adresse, pays, disponibilité, contrat et concordance du choix. Si l'adresse, le
nom, le point ou le service changent, demander une nouvelle recherche. Pas de
remplacement silencieux. Service fermé/incompatible, timeout ou preuve incomplète :
refus explicite, sans ancien choix restauré.

L'adresse et le nom de point transmis librement par un client sont ignorés ; les
textes des fournisseurs sont échappés par ERB. Aucun HTML opérateur, URL arbitraire,
script de widget ou secret n'est rendu. Les nouveaux paramètres street/phone sont
filtrés des logs, comme les autres coordonnées déjà protégées.

La sortie immuable de `select` comprend : version `21L-selection-v1`, politique,
zone client commune et zone technique, mode, destinataire, adresse de recherche
séparée du service choisi, référence/coordonnées/service/contrat/source,
horodatage de revérification, marqueur `test_data` et checkout désactivé.
**Aucune sauvegarde dans Order, CheckoutAttempt ou la session de choix** : seul le
propriétaire aléatoire de cet aperçu figure en session. Aucun jeton n'est un droit
d'accès à une commande, une preuve de paiement ou une réservation de disponibilité.

Lors de la future intégration, relire les disponibilités avant création puis mapper
ce snapshot vers les données de livraison et `delivery_snapshot` déjà préparées.
Fournir au calculateur 21K la destination effective du service, le mode et la
référence relais ; conserver les coordonnées du destinataire séparément et les
garanties de propriété/idempotence 21D. Cela n'est pas branché ici.

## Informations à fournir pour raccorder les services réels

| Information attendue | Usage / conséquence si absente |
| --- | --- |
| Contrat Mondial Relay actuel, offre Start confirmée, périmètre France, droits d'accès recherche/détail | Pas de fournisseur réel ; ne pas déduire les droits d'une démonstration publique |
| Code enseigne et clé privée Web Service, environnement de test et production séparés, documentation du compte et endpoint supporté | À installer dans les credentials Rails par canal sécurisé, jamais dans Git ou le HTML ; pas besoin de communiquer les secrets dans le rapport |
| Codes de service et filtres autorisés pour Points Relais/Lockers, conditions d'ouverture/fermeture et de dépôt | Normalisation de recherche/relecture, preuve d'éligibilité au contrat ; pas de code de service supposé par défaut |
| Poids **réels des colis**, dimensions/emballages et délai de dépôt à appliquer aux filtres | Le poids net des produits ne suffit pas ; Duo < 1 kg confirmé n'est pas une pesée exacte ; aucune disponibilité tous colis présumée |
| Transporteur et service domicile retenus, contrat et moyen fiable de vérifier leur couverture par adresse | Le contrat relais ne prouve pas un service domicile disponible en France ; mode domicile reste non vérifiable tant que manquant |
| Référentiel/moyen autorisé de résolution d'adresse, avec pays, commune/département et gestion des ambiguïtés | Raccorder le résolveur ; aucune adresse résolue depuis le seul préfixe postal |
| Coordonnées destinataire obligatoires, notamment téléphone, et formats selon service | Le formulaire prépare ces données ; présence téléphone conditionnée à l'indication serveur, format contractuel à recetter |
| Conditions Corse et validation fiscale du propriétaire/comptable | Ne pas activer Corse ; révision validée ultérieure et sélection explicite, sans retoucher le brouillon approuvé |
| Cas de recette fournis/acceptés par l'opérateur : relais et Locker actifs, fermeture, adresse continentale/Corse, erreur/indisponibilité | Vérifier les réponses et la normalisation réelles, et distinguer environnement opérateur de test et données fictives locales |

Avant raccordement HTTP : endpoint HTTPS fixe approuvé, secrets côté serveur,
timeouts bornés, taille des réponses limitée, parsing XML sans entités externes,
validation des statuts et des filtres effectifs. Ne pas suivre une URL donnée par
le navigateur ; journaliser des erreurs non sensibles. Ces protections de transport
devront accompagner l'adaptateur, pas être présumées acquises par la seule interface.
Tout endpoint public ultérieur demandera aussi un contrôle de débit adapté.

## Simulations, tests et non-régression

Les fournisseurs fictifs sont définis uniquement dans
[test/support/delivery_fakes.rb](../test/support/delivery_fakes.rb). L'option
simulation est refusée hors environnement test ; la factory normale n'installe
aucun faux fournisseur. Les sorties fictives sont marquées `test_data: true`,
avec bandeau visible dans le navigateur. Une instance normale refuse ces preuves.

Tests : accès admin/visiteur/client, cache/robots/CSRF, formulaire et charte,
revérification relais/domicile/Locker, identifiant opaque, autre navigateur,
token falsifié/périmé, changement d'adresse/mode, fermeture, pays ou contrat
incorrects, absence de référence fiable, Corse/DROM-COM, relais corse depuis le
continent, téléphone requis, timeout, liste vide, injection HTML et conservation
des commandes/jobs. Parcours mobile, clavier et invalidation Stimulus testés.

Résultats finaux :

- `bin/rails test` : **347 tests, 10234 assertions**, aucun échec, erreur ou skip.
- `bin/rails test:system`, Chrome local offline : **21 tests, 661 assertions**,
  aucun échec, erreur ou skip.
- Tests ciblés du service et des routes d'aperçu : **20 tests, 157 assertions**,
  aucun échec, erreur ou skip ; le test CSRF prouve aussi qu'aucun fournisseur
  n'est atteint par un POST sans jeton.
- RuboCop : **9 fichiers Ruby concernés**, aucune infraction.
- `git diff --check` : aucune erreur ; espaces de fin de ligne et newline final
  vérifiés également sur les dix nouveaux fichiers non encore suivis par Git.
- Inspection de la capture mobile temporaire ; aucun débordement horizontal à
  390 px. La capture est une simulation de test, pas une sélection opérateur réelle.
- Conservation des fichiers préexistants vérifiée par empreintes : seuls routes,
  lien admin, quatre règles CSS et filtrage street/phone changent. Les treize
  captures historiques régénérées par la suite système ont été restaurées à leur
  contenu initial. Aucun changement d'image du site conservé.

Fichiers ajoutés : modèle de formulaire, service de préparation, contrôleur/vue
d'aperçu admin, contrôleur Stimulus, fournisseurs/tests et ce rapport. Fichiers
adaptés : routes admin, lien du tableau de bord, quatre règles CSS et filtrage
des deux nouveaux champs de coordonnées.

Aucune migration ni donnée development modifiée. Aucun changement du panier,
CheckoutOrder, CheckoutAttempt, calculateur 21K, remises, Stripe, webhooks,
annulations ou historique. `21J-v1`, `21L-v1-draft`, leurs rapports et la fiche
fiscale restent inchangés. Aucun produit activé, aucune commande commerciale,
étiquette, expédition ou API métier opérateur réellement exécutée.

La création manuelle d'étiquettes dans l'outil professionnel après paiement reste
une possibilité opérationnelle future ; aucune API d'étiquette n'est nécessaire
pour cette préparation de sélection. Arrêt après 21L, sans commencer 21M–21O.
