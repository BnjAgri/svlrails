# Ticket 22E1 — Livraisons du checkout commercial

27 octobre 2026 — branche `preproduction`.

## Résultat et périmètre

Les paniers ordinaires utilisent les services existants de préparation, sélection,
devis, commande et transmission. Point Relais, Locker et domicile sont raccordés
exclusivement à **Mondial Relay**. La Corse rejoint le parcours standard et les
taux territoriaux alimentent le calculateur existant.

La référence est [la décision propriétaire](DECISIONS_PROPRIETAIRE_22E1.md),
complétée par sa précision du 27 octobre : aucun autre transporteur sans accord
explicite. Aucun transporteur alternatif n’est intégré.

Le catalogue authentifié du compte présente une offre Home réelle. Cela ne vaut
pas qualification réelle d’une adresse et d’un colis via l’API v3 : cette dernière
reste à recetter avec une autorisation distincte. Les tests HTTP fictifs valident
le raccordement et ses refus, sans prouver une disponibilité transporteur réelle.
Le checkout public, la création publique et le paiement live restent fermés.

| Mode | Produits après remise < 60 € | Dès 60 €, seuil inclus |
| --- | ---: | ---: |
| Mondial Relay Point Relais / Locker | 3,90 € TTC | Gratuit |
| Mondial Relay domicile | 8,90 € TTC | 8,90 € TTC |

Ces tarifs clients ne représentent pas le coût d’achat de l’étiquette.

## 1. Obstacles initiaux

- `CartParcelProfiles` imposait une inscription exacte de chaque panier dans un
  registre vide par défaut. Les règles d’emballage et poids préparés existaient
  déjà, mais ne produisaient pas le profil employé par le devis commercial.
- `Preparation.build` employait `UnverifiedHome`. Le formulaire refusait Home,
  son bouton était désactivé et les récapitulatifs supposaient un relais.
- La politique principale et la révision de prévisualisation 21L excluaient 2A/2B.
  La fiscalité injectée ne dépendait pas de la destination vérifiée.
- Les formulaires multi-actions avaient un jeton CSRF attaché à leur action
  initiale, incompatible avec les boutons utilisant `formaction`. Les essais
  navigateur avec protection active ont aussi révélé une origine `null`, causée
  par `Referrer-Policy: no-referrer` sur le checkout.
- Le payload Orders comportait déjà une branche Home ; il fallait renforcer la
  cohérence mode/prestation et réutiliser le colis historisé plutôt que les poids
  ou emballages recalculés depuis le catalogue courant.

## 2. Preuve de catalogue Mondial Relay Home

Des GET authentifiés ont consulté `shipping-products` v2, filtré sur
`carrier=mondial_relay`, FR → FR et 620 g, pour le continent, 2A et 2B.
Dans chacun des trois cas, le compte renvoie :

- produit **`mondial_relay:home_domestic,dualapi`**, nom
  **Mondial Relay Home Domestic** ;
- méthode **27757**, **Mondial Relay Home Domestic 0.5-1kg**,
  bornes renvoyées 501–1001 g ;
- `last_mile: home_delivery`, `direct_contract_only: false`,
  `returns: false`, `first_mile: dropoff` ; dimensions maximales 64 × 40 × 38 cm.

Le GET v3 `contracts`, limité à Mondial Relay, renvoie un contrat broker France
en état **`validating`**. Cet état est conservé comme tel ; il ne constitue pas
une affirmation d’activation définitive. Le contrôle existant n’accepte un broker
que si l’option renvoyée correspond au contrat exact, au transporteur et au pays.

La [synthèse des lectures réelles](diagnostics/sendcloud_mondial_relay_22e1_2026-10-27.json)
conserve uniquement les métadonnées utiles, sans identifiants de compte,
coordonnées ou secrets. La lecture v2 sert au diagnostic ; le raccordement
opérationnel réutilise les adaptateurs v3 existants.

La [documentation Sendcloud Mondial Relay France](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France)
décrit Home Domestic en France, avec couverture des codes postaux français aux
tarifs Sendcloud ; un contrat direct dépend des services activés. Elle impose un
portable valide, exclut les fixes et numéros ultramarins, et indique 0–25 kg,
minimum 15 × 10 × 1 cm, maximum 64 × 40 × 38 cm et somme des dimensions ≤ 150 cm.
Une tentative est prévue, puis remise dans un point proche en cas d’absence.
Le dépôt se fait en Point Service Mondial Relay, pas en Locker ; l’enlèvement
nécessite au moins 350 colis par mois. Le poids facturable peut être ajusté.

**Limite précise :** aucune qualification réelle v3 `shipping-options`, aucun
`check-availability` réel, ni vérification de numéro de téléphone par le
transporteur n’a été exécuté. La [qualification d’option v3](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options)
utilise POST et dépasse les GET autorisés pour ce ticket. Les codes d’option v3 correspondent au diagnostic
Mondial Relay existant ; ils devront être reconfirmés lors de cette recette.
Si Home y est absent ou incompatible avec le compte/colis/adresse, le parcours
refuse la livraison ; aucune substitution de transporteur n’est prévue.

## 3. Services et colis réutilisés

`PackagingSelector`, les mesures existantes de `packaging_profiles.yml`, les
poids confirmés de `product_shipping_weights.yml` et `SendcloudParcelPreparation`
alimentent maintenant les profils des paniers ordinaires. Aucune nouvelle table,
matrice exhaustive de paniers ou grille transporteur n’est créée.

Le poids d’expédition du produit est prioritaire. S’il manque, le poids confirmé
du SKU est utilisable seulement si son poids net correspond à la référence.
Le Duo conserve la référence observée de **620 g**, E/5 **24 × 28 × 5 cm**.
Les autres propositions suivent l’arrondi prudent existant à 50 g.

Les indicateurs de capacité physique et de préparation manuelle restent fidèles
aux mesures connues. Un assemblage mixte proposé n’est pas présenté comme un
essai physique réalisé. Le contrôle d’emballage habituel à la préparation demeure ;
l’acceptation d’exploitation E/5 et G/7 est acquise et n’est pas remise en cause.

`SendcloudConfiguration` dérive le colis depuis ces données serveur. Les champs
de l’expéditeur et les clés Sendcloud restent requis. Les options sont :

| Usage | Option par défaut |
| --- | --- |
| Point Relais | `mondial_relay:service_point,dualapi/size=l,c2c` |
| Locker | `mondial_relay:locker_delivery,dualapi` |
| Home | `mondial_relay:home_domestic,dualapi/c2c` |

`SENDCLOUD_HOME_SHIPPING_OPTION_CODE` et `SENDCLOUD_LOCKER_SHIPPING_OPTION_CODE`
permettent une configuration serveur explicite. Le mode chargé par défaut est
`sendcloud`, correspondant au broker ; un contrat direct reste configurable.
Le profil signé inclut les options, le colis et la configuration expéditeur.

## 4. Sélection, Corse et fiscalité

La recherche des points est filtrée Mondial Relay. À la confirmation, le point
exact est relu, son appartenance à l’intégration et sa disponibilité sont
revérifiées. Identifiant, nom et adresse Sendcloud sont conservés ; IGN fournit
le département administratif sans remplacer l’adresse du point.

Home utilise l’adresse résolue côté serveur et l’option Home exacte. Il n’envoie
aucun `to_service_point`. L’option doit appartenir à Mondial Relay, être Home
sans retour, ne pas exiger de point, correspondre au contrat et accepter le poids,
les dimensions et les champs destinataire pris en charge. La présence du
téléphone est contrôlée ; le formulaire demande un portable. Aucun tarif local
ou drapeau ne remplace la réponse d’éligibilité du fournisseur.

Les signatures, propriétaire de session, empreinte des coordonnées, expiration,
revalidation de sélection et correspondance du profil colis restent exigés.
Changer le mode, l’adresse ou le panier invalide la sélection ou le devis.

La politique active `22E1-v1-draft` inclut 2A et 2B. Les codes postaux `20…` sont
résolus par IGN ; un département librement soumis par le navigateur n’alimente
pas la fiscalité. La destination effective de livraison vérifiée détermine le
taux : **550 points de base** sur le continent, **210** en Corse pour les quatre
SKU alimentaires du catalogue et le port accessoire.

`CommercialPolicy#fiscal_for` fournit ces règles à `CalculateCommercialCheckout`.
Le moteur de répartition des remises et d’arrondi reste commun. Les autres SKU
ne reçoivent pas automatiquement une qualification alimentaire. Le fichier
`commercial_policy_21l_draft.yml` reste un document historique testé séparément ;
il n’alimente plus `Preparation`.

Exemple sans remise, Duo livré en relais :

| Destination | TTC | HT | TVA |
| --- | ---: | ---: | ---: |
| Continent | 79,00 € | 74,88 € | 4,12 € |
| Corse 2A ou 2B | 79,00 € | 77,38 € | 1,62 € |

Home donne 87,90 € TTC dans les trois cas. Les nouvelles commandes figent taux,
références, ventilation, remise, port, destinataire, mode, prestation et colis.
Les snapshots des commandes historiques ne sont pas migrés.

## 5. Formulaires et CSRF

Les deux formulaires conservés (aperçu administrateur et checkout) utilisent un
jeton Rails de session valide pour leurs différentes actions. L’authenticité,
la vérification d’origine et la propriété de session restent actives.
`Referrer-Policy: same-origin` corrige les POST natifs du checkout, sans envoyer
de référent lors d’une navigation vers un autre site.

Les tests navigateur activent réellement la protection CSRF : recherche,
sélection, promotion, confirmation et création sur le parcours relais ; recherche,
sélection et confirmation Home en Corse ; boutons de l’aperçu administrateur.
Les parcours au clavier et sans JavaScript restent couverts. Les tests de refus
d’un POST sans jeton restent conservés.

## 6. Stripe et Sendcloud

Stripe reçoit les montants TTC historisés, avec taxes incluses et
`automatic_tax.enabled: false`. Aucune remise ou taxe supplémentaire n’est
calculée par Stripe. Les contrôles de total, devise, génération, concurrence,
idempotence et confirmation par webhook signé restent inchangés.

`SendcloudOrders` exige une commande payée et un mode/prestation Mondial Relay
cohérent. Pour une commande commerciale, il contrôle l’égalité entre les
coordonnées de commande et la sélection figée. Il utilise les mesures du colis
historisé ; une correction administrateur ne peut pas abaisser son poids.
Les commandes historiques sans ce colis conservent la préparation antérieure.

- Relais/Locker : identité et adresse destinataire, téléphone, identifiant exact
  du point dans `service_point_details`, mode dans `delivery_indicator`.
- Home : adresse de domicile, identité, e-mail et téléphone,
  `Mondial Relay Domicile`, aucune donnée `service_point_details`.
- Articles, remises, port et total proviennent des snapshots commerciaux.

L’import Orders API v3 conserve ses contrôles de rôle, verrou et idempotence.
Le propriétaire achète et prépare l’étiquette dans Sendcloud. Le suivi reste
consulté uniquement à la demande. Aucun achat d’étiquette, webhook ou mécanisme
de synchronisation Sendcloud supplémentaire n’est ajouté.

## 7. Vérifications

Les doubles HTTP couvrent : panier simple, Duo, paniers souples et mixtes,
remise rétablissant le port, bornes 59,99/60/60,01 € après remise pour les trois
territoires et deux modes, Home 2A, Locker 2B, HT/TVA/TTC, requête Stripe et import
Orders après paiement fictif. Ils couvrent aussi sélection expirée, point expiré,
Home absent, poids/dimensions incompatibles, mauvais transporteur, mauvais mode,
adresse invalide et champ fournisseur non pris en charge.

Les tests de reprise, propriété, doubles soumissions et refus du checkout public
sont conservés. L’horloge des fixtures commerciales est figée pour stabiliser les
bornes temporelles des preuves, sans modifier les délais du code métier.

| Vérification | Résultat |
| --- | --- |
| Tests ciblés livraison, fiscalité, import et interface | 99 tests, 1 472 assertions, aucun échec/erreur |
| `bin/rails test` | 638 tests, 14 118 assertions, aucun échec/erreur/skip |
| Suite système complète | 33 tests, 969 assertions, aucun échec/erreur/skip |
| RuboCop | 229 fichiers, aucune infraction |
| `git diff --check` | Conforme |

La suite navigateur utilise Chrome local, avec
`SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system`.

Les premières exécutions ont permis de corriger les assertions historiques de
refus Home/Corse, les libellés, une préparation de panier manquante dans le nouveau
test navigateur et le défaut réel d’origine CSRF décrit plus haut. Une exécution
a ensuite terminé avec 33 tests, aucune assertion en échec et une erreur Selenium
de nœud détaché pendant un clic sur le tableau de bord administrateur ; la suite
complète a été relancée pour vérifier ce point et termine sans erreur. Les
captures historiques régénérées par les tests ont été restaurées ; les nouvelles
captures de recette restent dans `/tmp/svl-ticket22e1/screenshots-after`.

## 8. Limites et suite avant 22E2

1. Recetter sur le compte réel, après autorisation distincte des POST nécessaires,
   les options v3 exactes et leur contrat pour un relais, un Locker et Home,
   notamment une adresse 2A et une adresse 2B. Confirmer le numéro mobile accepté,
   les mesures et la disponibilité ; traiter tout refus Home comme un blocage,
   sans autre transporteur automatique.
2. Vérifier les paramètres expéditeur et l’état définitif du contrat broker.
   Le catalogue GET ne démontre ni un prix d’achat d’étiquette ni une qualification
   effective de chaque adresse. Les tarifs clients restent ceux du propriétaire.
3. Toute recette d’import réel, d’étiquette ou de paiement réclame sa propre
   autorisation. Aucune de ces opérations n’est exécutée dans ce ticket.
4. L’ouverture commerciale nécessite encore le raccordement public et les
   validations de lancement conservées, dont la configuration d’exploitation,
   les informations contractuelles et la recette des e-mails de 22D2. Les
   paramètres territoriaux de 22E1 ne valent pas ouverture par configuration.

Aucun appel Sendcloud réel autre que GET, aucune commande fournisseur, étiquette,
transaction Stripe, notification réelle, modification de boutique ou déploiement
n’a été effectué. Aucun prix TTC catalogue n’est changé. Arrêt après 22E1 ;
22E2 n’est pas lancé.
