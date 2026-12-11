# Ticket 21P-E4-bis — Recette réelle du bouton d’import Sendcloud

23 octobre 2026, branche `sendcloud-orders`, base Git `b344cf5`.
Cette recette autorise explicitement la création locale d’une commande fictive
`paid` avec `paid_at`. **Cela ne représente aucune transaction ni preuve Stripe.**
Le rapport [E4](TICKET_21P_E4.md), antérieur à cette autorisation, est conservé.

## Base isolée et préparation

Nouvelle base PostgreSQL locale **`svlrails_sendcloud_e4bis`**, créée depuis
`template0` : zéro table publique avant chargement du schéma versionné existant,
puis zéro commande, utilisateur ou produit avant préparation. Aucune donnée
development, production ou de la recette Stripe archivée copiée ou modifiée.
Rails est démarré en **development**, avec `DATABASE_URL` pointant exclusivement
vers cette base. Aucun nouveau schéma ni migration n’est ajouté au dépôt.

Un script temporaire hors dépôt crée un administrateur local et un produit de
recette reprenant `SVL-PAIL-P250`, le prix du catalogue versionné et les poids de
`product_shipping_weights.yml`. Le nom commence par **« RECETTE 21P-E4-BIS —
NE PAS EXPÉDIER »**. Toutes les coordonnées viennent de l’unique expéditeur
français actif du compte Sendcloud ; elles sont exclues du rapport.

Le calculateur existant `CalculateCommercialCheckout`, `CommercialPolicy.load`
et `CommercialQuote` produisent les montants, la TVA et les snapshots. Les
hypothèses fiscales restent `pending_validation`, conformément à la configuration
actuelle ; cette recette ne les valide pas. Les snapshots sont fournis à la
création via les modèles Order/OrderItem, jamais réécrits ensuite.

| Donnée locale | Valeur |
| --- | --- |
| Commande / référence externe stable | `21261449460061` / `svlrails:21261449460061` |
| Article | Deux pots de spiruline 250 g, SKU `SVL-PAIL-P250` |
| Prix | 2 × 39,50 € = **79 € TTC**, remise 0 € |
| Port | **0 €**, seuil relais de 60 € atteint ; total **79 €** |
| Livraison | Mondial Relay Point Relais, NAWMARKET **`18779621`** |
| Préparation existante | E/5, **620 g**, **24 × 28 × 5 cm** |
| État initial autorisé | `paid`, `paid_at` renseigné, aucun identifiant/session/événement Stripe |

Les GET préalables confirment une unique intégration API, identique à E1-bis/E2
(suffixe `7229`), le relais Mondial Relay non expiré, ouvert le lendemain et
présent dans le périmètre de l’intégration. Sa destination est résolue par IGN.
Un GET Orders filtré par intégration/référence confirme l’absence de la commande
avant le clic ; le service applicatif refait cette recherche avant émission.

## Anomalie constatée et correction limitée

Le vrai formulaire, avec CSRF actif, répondait **422 InvalidAuthenticityToken**
au bouton « Transmettre à Sendcloud », avant tout HTTP distant. Le jeton généré
pour `prepare_parcel` ne correspondait pas à la seconde URL du bouton `formaction`.
Le nouveau test reproduisait ce refus avant correction.

Seule correction applicative : le formulaire partagé reçoit explicitement
`form_authenticity_token`, jeton masqué de session accepté pour ses deux actions.
La protection CSRF, les contrôles administrateur et financiers restent actifs.
Référence : [protection CSRF Rails](https://api.rubyonrails.org/classes/ActionController/RequestForgeryProtection.html#method-i-form_authenticity_token).
Le test d’intégration exerce les deux POST avec le jeton réellement rendu, sans
désactiver CSRF. Aucun helper ou mécanisme permanent de recette n’est ajouté.

Deux ajustements concernent uniquement le pilotage temporaire : attendre la fin
de la connexion navigateur avant de revenir à la fiche ; abandonner un contrôle
supplémentaire de géocodage strict de l’expéditeur, refusé par IGN et non requis
par Orders. Les coordonnées exactes du compte sont conservées ; aucune validation
applicative n’est assouplie. Ces étapes n’ont émis aucun POST Sendcloud.

## Parcours réel et résultat distant

**Import réussi : un seul POST `/api/v3/orders`, réponse HTTP 201**, via le vrai
bouton admin. Rails mémorise `sendcloud_order_id: 891763151` et l’identifiant de
l’intégration vérifiée (suffixe `7229`). Référence stable :
**`svlrails:21261449460061`**, numéro **`21261449460061`**.

La liste Orders filtrée restitue une seule commande, sans pagination ; le GET
de détail confirme les deux identifiants et la référence, le nom explicite de
recette, le SKU, la quantité deux, 39,50 € par pot, 79 € de ligne et de total en
EUR, le mode Point Relais, **`18779621`**, **620 g** et **24/28/5 cm**.
Les coordonnées relues concordent avec celles de l’exploitant, sans les reproduire
ici. Les 23 contrôles du rapprochement final sont tous conformes.

Le bouton **« Actualiser le suivi »** effectue les GET Orders/Shipments et affiche
**« Importée »**, avec la note « Aucun colis rattaché trouvé ». Aucune étiquette
n’est affirmée. Tous les attributs de la commande sont identiques avant/après
suivi ; les montants, snapshots et lignes sont également inchangés après import,
hors les deux références Sendcloud et `updated_at`. Une nouvelle consultation
normale de la fiche ne contacte pas Sendcloud et ne propose plus de transmission.

Le serveur de recette écoute uniquement sur `127.0.0.1`. Le navigateur Chrome
utilise le formulaire Devise normal, la fiche admin, son bouton d’import, le
contrôleur existant et `Delivery::SendcloudOrders.build` avec le vrai `HttpJson`.
Aucun payload d’import autonome, double HTTP, session admin injectée ou factory
de test n’est utilisé pour l’import réel.

Le journal temporaire ne contient que méthodes, chemins, statuts HTTP et actions
de contrôleurs, sans paramètres, secrets ou coordonnées. Un fichier exclusif est
réservé immédiatement avant l’unique POST réseau et interdit une seconde émission,
même après une réponse incertaine. Ce dispositif reste hors du dépôt.
Décompte de toute la recette, contrôles préparatoires inclus : **15 GET Sendcloud,
2 GET IGN, 1 POST Orders**, aucune autre écriture distante. Le serveur local a
été arrêté à la fin du parcours navigateur. Les scripts exécutables temporaires
et le mot de passe local en clair sont supprimés après vérification ; preuves et
journaux restent privés dans `/tmp/svl-ticket21pe4-bis/` (0700, fichiers 0600).

## Vérifications et conditions restantes

| Vérification après correction | Résultat |
| --- | --- |
| Suite Rails complète | **652 tests, 13 978 assertions**, aucun échec/erreur/skip |
| Suite système complète finale | **32 tests, 955 assertions**, aucun échec/erreur/skip |
| RuboCop complet | **226 fichiers**, aucune infraction |
| `git diff --check`, espaces et liens du rapport | Conformes |

La première suite système complète a terminé avec 32 tests, zéro échec et une
erreur interne Chrome « Node with given id does not belong to the document »
dans le checkout invité sans JavaScript. Une nouvelle exécution complète, sans
changement de code ni d’attente de test, est entièrement verte. Les deux journaux
sont conservés ; aucune erreur Sendcloud n’a été masquée.

Fichiers applicatifs modifiés : `app/views/admin/orders/_packaging.html.erb` et
`test/integration/admin_sendcloud_orders_test.rb`. Le présent rapport est ajouté.
Les quinze captures historiques régénérées ont été restaurées ; les empreintes
des 46 captures versionnées sont identiques à celles du début de recette.

Aucune modification des mécanismes Stripe, de prix, catalogue réel, garde
commerciale, rôle ou validation financière. Aucun achat, expédition, étiquette,
webhook, job, synchronisation, cache, déploiement ou fusion. Checkout public fermé.
La commande fictive devra rester identifiée comme recette et ne pas être expédiée.

Restent avant exploitation : confirmation visuelle du propriétaire dans Sendcloud
sans achat, puis vérification du rattachement d’une expédition manuelle au premier
envoi opérationnel. Les réserves métier et de données d’E2/E3 restent applicables.

Arrêt après 21P-E4-bis, sans fusion dans `boutique`.
