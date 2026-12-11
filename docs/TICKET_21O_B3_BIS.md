# Ticket 21O-B3-bis — Optimisation ergonomique du checkout invité

Branche `boutique`, 20 octobre 2026. Améliorations ciblées de l’interface 21O-B3,
sans raccordement Stripe, migration, ouverture publique ou déploiement.
Les travaux 21O-B3 et leur revue visuelle déjà présents sont conservés.

## Navigation et focus

Chaque réponse à une soumission choisit une seule cible de focus :

| Action | Cible après le rechargement complet |
| --- | --- |
| Recherche de relais, même sans résultat | Titre des résultats de recherche |
| Sélection d’un relais | Titre du récapitulatif |
| Application d’un code | Message de résultat près du champ promotionnel |
| Actualisation du devis | Titre du récapitulatif |
| Confirmation | Message de confirmation |
| Erreur de saisie, de livraison ou de devis | Résumé des erreurs et liens de correction |

Le contrôleur fournit un identifiant parmi ces cibles fixes ; aucun sélecteur
arbitraire du navigateur n’est utilisé. Les éléments concernés portent `tabindex=-1`
et un attribut HTML natif `autofocus` uniquement dans la réponse à l’action.
L’ouverture initiale de la page ne prend pas le focus. Aucun minuteur, écouteur de
défilement, élément fixe ou nouvelle dépendance.

La navigation fonctionne sans JavaScript : le navigateur gère le focus et affiche
la cible. Le défilement animé global Bootstrap est désactivé uniquement pour cette
page, pour éviter une animation après chaque soumission. Les liens du résumé
d’erreurs utilisent la navigation d’ancre native plutôt que l’interception Turbo,
afin de donner réellement le focus au champ correspondant. Stimulus ne déplace
plus le focus ; il conserve l’invalidation du devis lors des modifications et
masque aussi un ancien message d’application de code après une édition.

## Présentation

À 390 px et moins : marges des sections réduites de 24 à 16 px, padding de 16 à
14 px, interlignes de grille et marges de paragraphes légèrement resserrés.
Les explications sont raccourcies, en conservant les exigences des champs,
l’utilisation de l’adresse de recherche, les destinations exclues, la durée du
devis, la revérification et l’effet de seuil de la livraison après remise.
La page reste unique, sans accordéon ni composant fixe. Les tailles de texte
restent celles du site et les contrôles interactifs gardent au moins 44 px de haut.

Le récapitulatif présente désormais :

- un bloc Total TTC plus grand, en vert foncé sur fond vert clair ;
- une remise identifiée par son libellé, son signe et une couleur distincte ;
- une séparation avant les frais de livraison ;
- deux parties nommées « Destinataire » et « Point Relais/Locker choisi », côte à
  côte sur ordinateur et empilées sur mobile ;
- une action principale de confirmation plus visible, pleine largeur sur petit
  écran, avec l’actualisation en action secondaire.

Le bouton Stripe existant reste désactivé. Aucun bouton de paiement opérationnel
ni montant supplémentaire n’est ajouté.

Le champ promotionnel et son bouton partagent une hauteur de **44 px**. Un code
accepté affiche un message près du champ ; l’absence de code est également
explicite après actualisation. Les erreurs restent présentées dans le résumé
accessible, avec le focus à cet endroit. Les montants viennent toujours de 21K :
aucun calcul financier n’a été introduit dans Stimulus.

## Vocabulaire et erreurs

Les textes visibles parlent de disponibilité du code et de commande/récapitulatif.
Les termes « quota », « tentative » et « serveur » ont été retirés de l’interface.
Les erreurs de devis invitent à actualiser et vérifier les nouveaux montants ; un
relais indisponible ou une sélection périmée demande une nouvelle recherche et
un nouveau choix.

`CommercialCheckoutsHelper` traduit les exceptions pour l’affichage uniquement :
les exceptions d’origine, leurs codes, noms de classes et messages techniques
restent inchangés. Aucun changement des journaux ou des services financiers.
Les erreurs techniques non destinées au client deviennent une invitation à
réessayer, sans afficher SQL, configuration, contrat ou détails fournisseur.

## Captures avant/après

Même scénario synthétique que la revue précédente : deux pots fictifs à 30 €,
code de test SYSTEMUI de 1 centime, produits après remise 59,99 €, port 3,90 €,
total **63,89 €**. Ces données sont uniquement des fixtures Rails test.

| Format | Avant | Après |
| --- | --- | --- |
| Ordinateur, 1440 px | [Page complète](screenshots/ticket-21ob3-revue-visuelle/ordinateur-1440/06-page-complete-confirmee.png) | [Page complète](screenshots/ticket-21ob3-bis/checkout-1440.png) |
| Mobile, 390 px | [Page complète](screenshots/ticket-21ob3-revue-visuelle/mobile-390/06-page-complete-confirmee.png) | [Page complète](screenshots/ticket-21ob3-bis/checkout-390.png) |

Les captures nouvelles proviennent de Chrome, sans retouche de pixels ou de styles
pour la prise de vue. La capture native de page entière ne change pas la largeur
de mise en page. Les captures historiques sont préservées.

Dimensions après vérification finale : **1440 × 3255** et **390 × 4341**.
Sur mobile, la hauteur passe de 4515 à 4341 px, soit 174 px de moins (environ 4 %),
malgré l’ajout du message promotionnel et des libellés de livraison.
La hauteur sur ordinateur augmente légèrement pour ces nouveaux repères ; la
réduction de densité reste ciblée sur les petits écrans.

## Vérifications

- `bin/rails test` : **536 tests, 12 220 assertions**, aucun échec, erreur ou skip.
- Suite système complète, Chrome local offline : **28 tests, 880 assertions**,
  aucun échec, erreur ou skip.
- RuboCop sur les quatre fichiers Ruby concernés : aucune infraction.
- `git diff --check` : conforme.
- Démarrage development : les quatre actions commerciales restent en 403,
  sans factory ou renderer de test chargé.
- Empreintes : les **100 fichiers existants** des services, modèles,
  configurations et base sont inchangés ; les captures antérieures ont été
  restaurées à leurs octets initiaux après la suite système.

Le premier passage de la suite système complète a rencontré une erreur de pilote
Chrome (« Node with given id does not belong to the document ») pendant l’arrivée
au panier d’un scénario sans JavaScript. La préparation attend désormais l’URL du
panier avant ses assertions ; JavaScript est ensuite désactivé avant d’ouvrir le
checkout et le reste pour tout ce parcours. Le passage complet suivant réussit,
sans rescue supplémentaire ni assouplissement des assertions de focus.

Les nouveaux tests HTTP vérifient les cibles de focus rendues, leur unicité,
l’absence de focus imposé au GET initial et la présentation des erreurs sans
modifier l’exception sous-jacente, notamment le code `quota_reached`.

Quatre parcours clavier couvrent 320 et 390 px, avec Stimulus et avec JavaScript
réellement désactivé via Chrome : recherche, Tab vers le choix du relais,
sélection, application du code, égalité des hauteurs champ/bouton, actualisation,
Tab vers la confirmation, confirmation, invalidation et erreur de saisie.
Les tests contrôlent le focus réel (`:focus`), sa présence dans la fenêtre,
l’absence de débordement et le retour du lien d’erreur vers le champ.

Les scénarios 21O-B3 de devis modifié/expiré/falsifié, de changement d’adresse,
d’autre navigateur, de CSRF et de filtrage des coordonnées restent exercés.
Les nouveaux parcours navigateur interdisent explicitement de construire un
client Stripe ou le transport HTTP Delivery. La garde publique est inchangée et
les refus visiteur/administrateur sont rejoués dans les tests HTTP.

## Périmètre conservé

Aucun changement de prix, politique, calcul, réservation, persistance, route,
modèle, schéma ou protection de paiement dans ce ticket. Aucun nouvel état métier
ni nouvelle donnée de session : seuls des états de présentation sont ajoutés au
contrôleur. Les bases development et sandbox, les produits réels, les secrets et
la recette archivée ne sont pas modifiés. Les écritures des scénarios restent
confinées aux bases Rails test et à leurs fixtures.

Aucun appel Stripe, Sendcloud ou IGN réel, paiement, envoi SMTP, expédition ou
étiquette. Les services et leurs journaux techniques restent identiques à l’état
initial de ce ticket. Aucun fichier WordPress ni paiement Crédit Agricole touché.

Arrêt après 21O-B3-bis. Checkout public fermé ; aucun déploiement ou activation.
