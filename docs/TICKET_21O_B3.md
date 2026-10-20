# Ticket 21O-B3 — Interface du checkout invité

Branche `boutique`, 20 octobre 2026. Interface Rails/Bootstrap/Stimulus préparée,
**checkout commercial fermé**. Aucun déploiement ni appel financier distant.
Le fichier de demande fourni s’arrête au milieu du §9, après « Typ ». Le travail
couvre les exigences complètes reçues et les conventions visuelles existantes.

## Audit préalable

Lecture intégrale des rapports 21G, 21H, 21I, 21J, 21K, 21L, 21L-bis, 21M,
21N, 21O-A, 21O-B1 et 21O-B2. Inspection des routes, contrôleurs, vues et tests du
catalogue, panier, checkout historique, aperçu livraison et parcours commercial.

Le layout `public` fournit Bootstrap, les verts de la marque et les polices
Poppins/Merriweather/Caveat. Les fiches et le Duo restent inchangés. Réutilisation
de `ProductsHelper#shop_price`, des cartes de livraison et de `form_with`, déjà
employé pour le panier et l’aperçu 21L. Simple Form reste disponible dans le projet ;
aucune nouvelle configuration, dépendance, carte ou bibliothèque front-end.

Constat corrigé : SessionCart supprimait à la lecture les références devenues
indisponibles, ce qui pouvait changer silencieusement le panier avant le devis.
Le moteur commercial revalidait déjà le panier brut ; cette garantie est conservée.

## Garde et stratégie de rendu

Pour les requêtes satisfaisant les protections HTTP/CSRF :

| Route préparée | Accès normal, y compris administrateur |
| --- | --- |
| `GET /commande` | 403, message de fermeture |
| `POST /commande/search` | 403, avant lecture du panier ou fournisseur |
| `POST /commande/quote` | 403, avant écriture de devis |
| `POST /commande/confirm` | 403, avant confirmation |

Chaque action appelle `CommercialCheckoutAccess.public!`. Réponses privées,
`no-store`, `noindex, nofollow`, CSRF Rails conservé. Aucun paramètre, cookie,
compte ou interrupteur ENV ne lève cette garde. Aucun endpoint de paiement ni
route de prévisualisation accessible en development/production ajouté.

Les dépendances de rendu et de devis du contrôleur refusent également l’accès
par défaut. Les tests chargent explicitement
`test/support/commercial_checkout_ui.rb`, qui injecte temporairement une fixture
synthétique sous contrôle `Rails.env.test?`. Ce support n’est pas chargé par
l’application. Il ne change pas la garde centrale, n’ajoute aucune route et
n’installe aucune factory Stripe. Vérification réelle d’un démarrage development :
les quatre actions restent fermées, le renderer et `CommercialCheckout.for_test`
sont absents.

Le bouton public « Commander » reste désactivé avec une explication. Les routes
historiques `/checkout` et la reprise des commandes existantes conservent leur
comportement ; le panier ne propose plus l’ancien lien de nouvelle commande.
Les tests historiques accèdent directement à leur route pour conserver leur
couverture indépendante du nouveau parcours commercial fermé.

## Panier

SessionCart conserve IDs et quantités entières, relit Product et affiche nom,
conditionnement/poids renseignés, prix unitaire TTC, quantité et sous-total.
Actions de modification/suppression et messages en français. Le Duo reste deux
unités du pot ; aucun produit, SKU, prix ou remise de pack ajouté.

Une référence inactive ou temporairement indisponible reste visible avec message
explicite et possibilité de suppression ; sa quantité ne peut pas être augmentée
ou modifiée, hormis le retrait par zéro. Une référence supprimée conserve sa ligne
et sa quantité, avec prix et sous-total « À vérifier ». Le total inconnu n’est pas
remplacé par zéro. Ajout d’une référence indisponible toujours refusé côté serveur.
Le parcours de devis refuse le panier entier tant qu’une ligne est indisponible.

Toute édition réussie du panier efface la confirmation d’interface précédente.
Les générations de panier, la propriété et l’idempotence 21D sont conservées.

## Parcours de test sur une page

1. Panier et lien de modification, via un partial commun avec la page panier.
2. E-mail, prénom, nom, adresse de recherche, code postal, commune et France
   continentale. Aucun compte créé. Téléphone demandé seulement lorsque le
   fournisseur le requiert ; aucune donnée de facturation supplémentaire collectée.
3. Point Relais / Locker recherché et sélectionné par jeton signé. Le mode domicile
   affiche le tarif serveur mais reste désactivé et est refusé sur POST forcé.
4. Code promotionnel facultatif, application et récapitulatif détaillé.
5. Confirmation du devis puis bouton Stripe désactivé, avec explication de fermeture.

`CommercialCheckoutForm` assure les validations serveur et des messages français.
`Delivery::Request` et `Delivery::Preparation` conservent l’autorité sur l’adresse,
le pays/département résolus, la disponibilité et les exigences du transporteur.
Les champs soumis sont conservés lors d’une erreur. Pays étranger, Corse, relais
fermé, absence de résultat, téléphone manquant, fournisseur indisponible, jeton
falsifié/périmé et autre navigateur produisent des refus explicites.

Les recherches et choix utilisent les contrats 21L/21L-bis. Le devis délègue à
`CommercialCheckout#quote!`, donc à la sélection revérifiée, au profil colis serveur
exact et à `CalculateCommercialCheckout`. Aucune référence relais ou donnée
opérateur libre du navigateur ne devient une preuve. Les fixtures de test sont
fictives et signalées dans la page. Aucun profil diagnostic ou vrai colis validé
par ce ticket ; le service Home réel reste indisponible.

Les tarifs affichés sont lus dans la politique de Delivery::Preparation. Le devis
utilise exclusivement 21K, avec capacité promotionnelle consultative 21M. Cas
vérifié : 6000 centimes de produits, remise de 1 centime, produits nets 5999,
port 390, total **6389 centimes**, affiché avant confirmation. Une promotion
invalide/expirée bloque le devis ; elle n’est pas supprimée silencieusement.
Aucune réservation, commande, génération Stripe ou notification créée par l’UI.

## Confirmation, invalidation et données personnelles

Le devis est enregistré dans les colonnes existantes de CheckoutAttempt, après
vérification du propriétaire. Confirmer exige le digest du devis réellement
présenté et non expiré, puis une nouvelle vérification de livraison et un nouveau
calcul serveur. Un changement de prix, d’e-mail, de code, d’adresse, de relais ou
de panier demande une nouvelle confirmation ; un changement financier affiche le
nouveau détail. Aucun montant fourni par le navigateur n’est utilisé.

La confirmation d’interface est un marqueur dans la session chiffrée, contenant
uniquement le token de tentative propriétaire et le digest accepté. Elle ne vaut
ni commande, ni réservation, ni autorisation de payer. Toute nouvelle soumission
invalide ce marqueur et écarte l’ancien snapshot avant validation. La création
future devra passer par `CommercialCheckout#create!`, qui conserve ses contrôles
sous verrous, sa revalidation et sa réservation atomique existants. Cette méthode
n’est pas appelée par le nouveau contrôleur.

Stimulus masque le récapitulatif et désactive sa confirmation après édition. Un
changement de livraison efface aussi le jeton et les anciens résultats ; les
modifications e-mail/code permettent une actualisation avec le relais revérifié.
Une nouvelle recherche ne renvoie jamais l’ancien jeton dans un champ caché qui
pourrait écraser le bouton du nouveau choix. Le serveur exerce les mêmes refus
sans JavaScript. Aucune formule monétaire en JavaScript.

Les coordonnées individuelles sont déjà filtrées des paramètres HTTP. Ajout du
filtrage des snapshots commercial/livraison/promotion et de `request_payload` :
les JSON sérialisés dans les binds SQL contenaient autrement les coordonnées.
Un test capture le logger Active Record et vérifie leur absence. Aucun nouveau
journal de formulaire, secret ou corps HTTP opérateur. La conservation des devis
sur CheckoutAttempt suit le mécanisme 21O-A existant ; une politique de durée et
de purge opérationnelle reste à définir avant ouverture.

## Responsive et accessibilité

Une H1, étapes liées aux sections, labels explicites et autocomplete, fieldset/
legend pour la livraison, messages d’erreur liés aux champs, focus sur le résumé
d’erreurs et régions de statut. Prix en euros/français, focus visible, boutons
accessibles au clavier. Le tableau du panier se présente verticalement sur mobile,
avec ses en-têtes conservés pour l’accessibilité. Vert foncé, accents existants,
cartes sobres et polices du site. Contrôles de débordement à 320/390/768/1440 px,
y compris le récapitulatif mobile et le panier indisponible. Aucune dépendance ajoutée.

## Validation

- `bin/rails test` : **534 tests, 12 187 assertions**, aucun échec, erreur ou skip.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **24 tests, 703 assertions**, aucun échec, erreur ou skip.
- Tests HTTP ciblés interface et promotions : **18 tests, 295 assertions**,
  aucun échec, erreur ou skip.
- Tests navigateur ciblés de l’interface : **3 tests, 42 assertions**, aucun
  échec, erreur ou skip ; captures mobile et ordinateur inspectées.
- RuboCop sur les **18 fichiers Ruby concernés** : aucune infraction.
- `git diff --check`, espaces/newlines des nouveaux fichiers : conformes.
- Démarrage development : quatre actions en 403, factories/support de test absents.

Les nouveaux scénarios couvrent fermeture publique/admin, CSRF, saisies serveur,
sélection vérifiée, absence d’écritures financières, promotion/effet de seuil,
reconfirmation, expiration, falsification, autre navigateur, téléphone, Corse,
panne fournisseur et filtrage SQL. Les trois tests navigateur exercent clavier,
formats mobiles/ordinateur, application du code, confirmation, nouvelle recherche
après modification, suppression d’un produit indisponible et fonctionnement sans
le contrôleur Stimulus.

Les attentes historiques modifiées correspondent aux changements voulus : panier
français, références indisponibles conservées et bouton de nouvelle commande fermé.
Les suites financières historiques et commerciales restent exécutées. Les captures
historiques régénérées par les tests système ont été restaurées depuis leur copie
initiale ; les captures de ce ticket utilisent seulement des données synthétiques
et sont enregistrées dans `/tmp/svl21ob3-*.png`.

## Limites et ouverture future

Aucune migration ou modification des bases development/sandbox, des recettes
archivées, produits réels, prix, politiques ou secrets. Banc sandbox et services
financiers inchangés, hormis un commentaire de SessionCart dans l’orchestrateur.
Aucun appel Sendcloud/Stripe, SMTP, étiquette ou expédition réalisé par ce ticket.
Le site WordPress et les paiements Crédit Agricole ne sont pas concernés.

Avant ouverture : validations commerciales/fiscales/logistiques des tickets
précédents, profils réels de colis, services autorisés et formats contractuels des
coordonnées, conservation des données et contrôle de débit ; raccordement de la
confirmation à la création atomique et au paiement dans un ticket distinct, avec
recette et autorisation d’ouverture séparées. Aucun de ces états n’est déduit de
la seule présence des vues. Le domicile et la Corse restent fermés.
