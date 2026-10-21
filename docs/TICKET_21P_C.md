# Ticket 21P-C — Préparation opérationnelle Mondial Relay / Sendcloud

Branche `boutique`, 21 octobre 2026, base `4a973bc` propre. La fiche commande
administrateur permet de préparer les informations d’étiquette et de corriger
directement le poids en grammes. L’action est un calcul local sans persistance.
**Aucune étiquette créée ou achetée, aucune annonce de transport, aucun appel
métier distant, aucun déploiement. Checkout public fermé.**

## 1. Audit et composants réutilisés

Lecture des rapports [21L](TICKET_21L.md), [21L-bis](TICKET_21L_BIS.md),
[21O-B4](TICKET_21O_B4.md), [21P-A](TICKET_21P_A.md),
[21P-B](TICKET_21P_B.md), [21P-B-bis](TICKET_21P_B_BIS.md).
Inspection des modèles Order/OrderItem/Product, de CommercialCheckout et de ses
snapshots, du registre CartParcelProfiles, de PackagingSelector,
SendcloudParcelPreparation, SendcloudConfiguration, SendcloudRelay, HttpJson,
Preparation, des routes et de la fiche administrateur.

Réemploi : même sélecteur, mêmes mesures et poids conditionnés, même correction
facultative `weight_grams:`, mêmes contrôles d’accès admin et CSRF. L’adaptation
OrderItems → lignes serveur, auparavant dans le helper, est déplacée dans
`PackagingSelector#for_order_items` afin que l’affichage et le POST réutilisent
exactement le même code. Le helper délègue ; aucune règle de choix n’est dupliquée.

SendcloudRelay fournit déjà les vérifications d’adresse, relais et option v3.
HttpJson n’autorise que les endpoints de consultation prévus. Aucun endpoint
Shipments/étiquette n’est ajouté à sa liste. Pas de client d’envoi ni de second
transport HTTP. Stripe, les règles financières/fiscales, les prix client, les
réservations et la garde commerciale restent inchangés.

## 2. Compte et références observées

Le propriétaire confirme un abonnement **Lite** et une simulation France → France
avec le Duo, E/5 24 × 28 × 5 cm, 620 g :

| Service affiché dans le compte | Tranche affichée | Montant observé |
| --- | --- | ---: |
| Mondial Relay Locker | 0,5–1 kg | 3,76 € |
| Mondial Relay Point Relais | 0,5–1 kg | 3,76 € |
| Mondial Relay Home Domestic | 0,5–1 kg | 7,90 € |

Ces montants proviennent de l’observation communiquée par le propriétaire. Ils
ne sont pas reconsultés par ce ticket, ne définissent aucune grille permanente,
ne valident aucun traitement fiscal et ne sont stockés dans aucun code de calcul,
configuration tarifaire ou frais client. Lite n’est pas utilisé comme preuve
automatique de droits API ou de couverture de tous les services.

Audit local de la configuration, sans afficher les clés :

- paire d’identifiants API présente selon `SendcloudConfiguration#configured?` ;
- mode contractuel serveur actuel `direct`, mais ID de contrat absent ;
- code d’option absent ;
- rue, code postal et ville expéditeur absents ;
- profil d’aperçu complet absent.

Il s’agit d’un constat de présence/configuration, pas d’un test d’authentification
distante. Aucun compte ou paramètre Sendcloud n’est modifié. Les noms, adresses
et secrets réels ne sont pas consignés. L’absence de contrat direct n’est pas
interprétée comme une impossibilité d’utiliser les conditions Sendcloud : le
choix du mode applicable doit être explicite, comme prévu en 21L-bis.

## 3. Interface et fonctionnement local

Le bloc « Préparation du colis » affiche :

- emballage conseillé, dimensions mesurées, poids proposé, calcul et référence
  constatée déjà disponibles ;
- mode enregistré : Point Relais, Locker ou Domicile ;
- destination du service enregistré, nom et référence opaque du relais/Locker ;
- code de l’option enregistré avec la commande ;
- destinataire, email et téléphone disponibles côté serveur ;
- adresse expéditeur et option présentes dans la configuration serveur, ou leur
  absence explicite.

Les informations de service viennent de `Order.delivery_snapshot.selection`.
Le téléphone vient de `selection.recipient.phone` ; identité et email viennent
de l’Order. L’adresse du relais affichée vient de `selection.service`, séparément
de l’adresse client conservée par Order. Les zéros initiaux de la référence sont
préservés. Les anciens snapshots et montants ne sont jamais réécrits.

Les commandes historiques sans sélection enregistrée affichent le mode manquant.
Aucun mode n’est déduit de 3,90/8,90 €, d’un code postal ou d’un statut. Les
données marquées `test_data` sont signalées comme simulations. Une référence
enregistrée n’est pas présentée comme une preuve de disponibilité actuelle.

Le champ **« Poids d’expédition (g) »** est prérempli avec le poids proposé :
620 g pour le Duo. Il est directement modifiable, sans preuve de pesée ni étape
d’approbation. Le bouton **« Actualiser la préparation »** soumet le véritable
POST local `prepare_parcel_admin_order_path`, soit
`POST /admin/orders/:id/prepare_parcel`.

Le contrôleur relit l’Order et ses produits, appelle le sélecteur existant puis
SendcloudParcelPreparation avec le seul paramètre `weight_grams`. Il affiche le
poids retenu et confirme qu’aucune étiquette n’a été créée. La proposition de
départ reste distincte de la correction. Le champ et le résultat sont conservés
pour cette réponse uniquement : un nouveau GET retrouve le poids proposé. Aucun
stockage en base, cookie ou session ; aucune nouvelle table ou migration.

Les erreurs de poids sont rendues en 422, avec le message existant du préparateur.
Les poids absents des données produit restent à compléter avant de préparer un
total fiable. Les paramètres de prix, quantité, SKU, emballage, adresse ou statut
envoyés au même POST sont ignorés. Une valeur de poids structurée invalide ne
peut pas être silencieusement remplacée par le défaut.

Le formulaire fonctionne sans JavaScript (`data-turbo=false`). Il reprend les
champs, boutons et grille Bootstrap existants. Le bouton d’achat et la route
d’étiquette restent absents ; le bloc indique « Création d’étiquette non activée ».

## 4. Contrat Sendcloud v3 étudié

Documentation officielle consultée publiquement, sans identifiants ni appel
métier le 21 octobre 2026 :

- [Shipping Options v3](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options) : consultation des options pour le colis et la destination ; les objets d’adresse sont déjà utilisés par l’adaptateur existant. Une consultation n’est pas une annonce de transport.
- [Shipments v3, création et annonce synchrone](https://sendcloud.dev/api/v3/shipments/create-and-announce-a-shipment-synchronously) : endpoint futur `POST /api/v3/shipments/announce`, qui crée **et annonce** ; il n’est pas exécuté ici.
- [Schéma Shipments v3](https://sendcloud.dev/.openapi/v3/shipments/openapi.yaml), téléchargé uniquement dans `/tmp/svl-ticket21pc/shipments.yaml` : structures et champs examinés ci-dessous.
- [Détail d’un service point](https://sendcloud.dev/api/v3/service-points/retrieve-a-service-point) : source de l’identifiant et des données du point, à relire avant l’achat futur.

| Donnée du futur appel | Contrat / source à réutiliser |
| --- | --- |
| Authentification | Credentials serveur existants ; jamais dans le HTML |
| Méthode | `ship_with.type: shipping_option_code`, code réel dans `properties.shipping_option_code`, obtenu/revérifié par Shipping Options |
| Contrat | `ship_with.properties.contract_id` selon le mode choisi ; facultatif dans le schéma API, requis par la configuration actuelle en mode direct |
| Expéditeur | `from_address` complet (nom, adresse, code postal, ville, pays) ou `from_address.sender_address_id` provenant du compte |
| Destinataire | `to_address` : identité, adresse et pays fiables ; email/mobile selon l’option et les exigences transporteur |
| Relais / Locker | `to_service_point.id` Sendcloud, chaîne opaque ; le schéma accepte aussi `carrier_service_point_id`, qui n’est pas interchangeable sans correspondance explicite |
| Colis | Tableau `parcels`, poids explicite et dimensions du préparateur ; unités `g` et `cm`, valeurs chaînes |
| Document | `label_details` : format/résolution, par exemple PDF ; ce choix n’est pas encore raccordé |
| Référence | `order_number` peut identifier la commande locale ; `external_reference_id` est prévu pour une référence unique côté compte et une réponse 409 en cas de réutilisation |

Source des champs : schéma public cité. La configuration d’aperçu existante
possède l’adresse postale expéditeur mais pas son nom ou un sender ID : elle ne
doit pas être utilisée telle quelle comme adresse Shipments complète. Réutiliser
un sender ID réel serait une solution simple après lecture autorisée du compte.
Il n’est pas nécessaire d’ajouter ici une configuration exhaustive d’expéditeurs.

L’adresse du client, les coordonnées du destinataire et l’identifiant du point
restent des données distinctes. Le détail de leur normalisation pour la création
sera recetté avec l’option retenue ; aucune conversion implicite d’un identifiant
de transporteur vers Sendcloud. Pour France → France, pas de dispositif douanier
supplémentaire développé ici.

Le guide des [conditions Mondial Relay France via Sendcloud](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France)
mentionne notamment le mobile et les conditions d’emballage. L’admission E/5/G/7
reste à confirmer pour ces marchandises. La présence d’un tarif ou l’encombrement
physique ne prouve pas cette admission. Home conserve sa limite de vérification
existante ; un tarif aperçu ne lève pas ce contrôle.

## 5. Contrôles indispensables et simplifications

Conservés pour l’interface : authentification et rôle admin sur GET/POST, CSRF,
produits/quantités/poids relus côté serveur, cohérence du SKU historique, validation
existante des corrections en grammes et échappement des textes. Le POST répond
`Cache-Control: no-store`. Il n’exécute aucune transition de statut ni notification.

Avant un achat réel : poids/dimensions plausibles, mode/destination complets,
expéditeur et destinataire complets, mobile approprié, emballage accepté, option
et contrat réellement accessibles, adresse et disponibilité du point revérifiées.
Le calcul du poids ne remplace aucun de ces contrôles fournisseur existants.

Simplifications effectives :

- aucune pesée systématique ni approbation d’une correction ;
- aucun essai individuel de chaque combinaison requis pour **afficher ou corriger**
  le poids ; même un panier mixte peut être préparé localement ;
- l’avertissement de capacité explique la limite physique sans bloquer le calcul
  local ; aucun profil exact supplémentaire n’est enregistré ;
- aucun nouveau moteur financier, état métier, table, workflow ou registre.

Le contrat exact de CartParcelProfiles reste utilisé par le checkout fermé ;
il n’est pas transformé en validation obligatoire de chaque préparation admin.
Une capacité non vérifiée demeure une précaution physique pour l’achat futur,
pas une raison d’exiger une fiche de validation pour toute combinaison de produits.
Le préparateur conserve `shipping_authorized: false` et
`commercial_checkout_enabled: false` ; le contrôleur n’accorde aucune autorisation
supplémentaire à partir de la simple présence d’un poids corrigé.

## 6. Points réellement manquants avant achat

1. Expéditeur réel complet ou sender ID, option choisie par mode et choix explicite
   des conditions contractuelles du compte ; vérifier les droits Lite effectifs.
2. Coordonnées manquantes des commandes historiques, notamment mode/relais/mobile,
   dans un prochain flux admin simple ; ne pas inventer le choix du client.
3. Admission des enveloppes et recette séparément autorisée de l’option réelle,
   des destinations et du relais retenu. Confirmer Home indépendamment.
4. Action d’achat explicite, réservée aux commandes financièrement expédiables,
   et reprise d’un résultat Sendcloud incertain pour éviter un second achat.
   La référence unique prévue par l’API peut servir à cette reprise. Aucune
   infrastructure supplémentaire n’est nécessaire pour la préparation actuelle.
5. Adaptateur d’annonce autorisé, conservation minimale de l’identité distante et
   récupération du document ; à réaliser et tester dans le ticket d’achat, avec
   les contrôles existants et la correction de poids déjà raccordée ici.

La préparation locale peut être consultée sur une commande non payée ; elle
n’affirme pas que cette commande est expédiable. Un achat futur devra tenir compte
du paiement confirmé, d’une annulation et des incidents financiers non résolus.
Ces transitions et leur sécurité ne sont pas modifiées dans ce ticket.

## 7. Fichiers et vérifications

Modifiés : contrôleur et helper admin Orders, PackagingSelector (adaptation des
OrderItems déplacée), commentaire de SendcloudParcelPreparation, routes admin,
partiel `_packaging.html.erb`, tests admin Orders/packaging.

Ajoutés : partiel `_parcel_delivery_details.html.erb`, tests HTTP et système
`admin_parcel_preparation_test.rb`, présent rapport. Aucun changement de modèle,
schéma, migration, configuration métier, prix, données development ou credentials.

Les tests couvrent correction directe, défaut, poids invalides/structurés, mode
Point Relais/Locker/Home, distinction destinataire/relais, anciens modes manquants,
configuration expéditeur sans secret, textes échappés, panier mixte sans approbation,
CSRF, rôle retiré, visiteur/client, commande inconnue et absence de route d’achat.
Les attributs complets de commande/lignes/produit et compteurs commandes/jobs/
générations/réservations sont comparés avant/après préparation.

Les nouveaux tests interdisent les constructeurs HTTP Delivery et Stripe. Le
parcours mobile corrige le poids au clavier à 390 px et contrôle l’absence de
débordement horizontal et d’écriture de commande.

| Vérification | Résultat |
| --- | --- |
| Rails ciblés finaux | 67 tests, 1 126 assertions, aucun échec/erreur/skip |
| Suite Rails complète | **606 tests, 13 487 assertions**, aucun échec/erreur/skip |
| Suite système complète, Chrome local offline | **31 tests, 944 assertions**, aucun échec/erreur/skip |
| RuboCop ciblé, neuf fichiers Ruby, cache désactivé | Aucune infraction |
| `git diff --check`, espaces/newline et liens documentaires locaux | Conformes |

Les trois premières attentes de tests sur l’absence globale d’alertes ont été
restreintes aux avertissements de capacité : l’absence de mode historique doit
désormais être affichée. Aucune validation métier n’a été assouplie pour faire
passer ces tests. Journaux et capture mobile locale : `/tmp/svl-ticket21pc/`.
Les quinze captures historiques régénérées ont été restaurées et comparées à
leurs octets initiaux ; aucune modification d’image conservée dans le dépôt.

L’accès aux sockets PostgreSQL/Chrome et au schéma public a nécessité des
exécutions autorisées hors sandbox. Les seules lectures distantes ont porté sur
la documentation publique, sans clé ni donnée client. Aucun appel authentifié
Sendcloud, Stripe ou IGN, aucune réservation de transport ni facturation.

Arrêt après 21P-C, sans achat d’étiquette, expédition réelle ou ouverture publique.
