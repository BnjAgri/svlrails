# Checkout invité — correction CSRF et accès direct au paiement

17 novembre 2026, branche `preproduction`, base B10-E2 `6f9a62a`, après la
recette B10-F. Aucun changement de tarifs, CGV, Sendcloud ou configuration
distante ; aucun déploiement, paiement ou ouverture des ventes.

## Cause et correction locale

Le suivi conservait la balise HTML `referrer=no-referrer` introduite avec le
suivi privé en 21O-B4 (`59197e3`). Le contrôleur avait pourtant adopté
`Referrer-Policy: same-origin` en 22E1 (`21241ae`), précisément pour les POST
natifs et leur contrôle CSRF. La balise restée dans la vue annulait cet effet :
Chrome envoyait `Origin: null` et Rails répondait 422 avant tout appel Stripe.

La seule balise contradictoire est retirée. L'en-tête existant du contrôleur
devient la source de la politique effective. Aucun changement de protection
CSRF, de contrôle d'origine, d'authenticité des formulaires ou de propriété de
commande. Les directives de cache et de robots sont conservées.

Références : [politique de référent MDN](https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Referrer-Policy)
et [protection CSRF Rails](https://api.rubyonrails.org/classes/ActionController/RequestForgeryProtection.html).

## Suppression du second clic

Après l'enregistrement de la commande et la préparation locale de la génération,
`create` réutilise désormais le même appel `pay!`, les mêmes gardes et la même
validation d'URL que l'action `payment`. Ce petit bloc commun reste dans le
contrôleur. L'émission demeure hors transaction SQL. Aucun nouveau service,
endpoint, automatisme JavaScript ou mécanisme de paiement n'est ajouté.

En cas de succès, la réponse 303 mène directement à Stripe. La branche existante
de répétition d'une commande déjà enregistrée retourne son suivi sans recréer
la commande ni réémettre le paiement. Les verrous et clés d'idempotence existants
continuent de protéger les appels concurrents et les reprises incertaines.

Les exceptions de préparation ou de paiement reviennent au même suivi avec
la commande conservée. Le client peut reprendre sans ressaisir ses données.
Les retours Stripe, reprises, contrôles financiers et annulations conservent
leurs routes et leurs actions existantes. Une redirection ne confirme jamais
le paiement ; les contrôles serveur et webhooks existants restent nécessaires.

## Vérifications et limite Stripe

Chrome local, largeur 390 px, CSRF et contrôle d'origine actifs :

- POST natif du suivi accepté ; absence de jeton et jeton invalide rejetés ;
- référent présent sur le POST local, puis absent de la requête navigateur
  destinée à `checkout.stripe.com`, y compris depuis un suivi avec jeton ;
- commande Duo en relais : 79,00 €, livraison offerte ; domicile : 87,90 €,
  dont 8,90 € de livraison ; accès direct après validation ;
- répétition du formulaire d'origine : une commande, une génération et une
  seule création de session ; reprise du suivi : lecture de la même session ;
- timeout simulé pendant le paiement direct : suivi utilisable, données et
  total conservés, reprise avec la même requête et la même clé d'idempotence.

Les tests HTTP refusent également une origine `null` ou étrangère avec un jeton
CSRF valide. Les suites de concurrence utilisent les verrous PostgreSQL réels.
Les tests des fabriques de production utilisent leurs transports simulés ;
aucune clé live réelle ni aucun fournisseur réel n'est appelé.

Résultats finaux : **683 tests Rails, 15 281 assertions**, puis **8 tests
navigateur, 244 assertions**, sans échec, erreur ni skip. RuboCop ciblé :
5 fichiers sans infraction ; `git diff --check` conforme. Journaux :
`/tmp/svl-b10f-rails.log`, `/tmp/svl-b10f-final-browser.log`.

La relance Chrome 143 utilise `/tmp/svl_b10f_browser_test.rb`, comme lors de
B10-E2 : seule l'erreur précise de nœud périmé mal classée par ce navigateur
est requalifiée pour la reprise bornée de Capybara. Aucune assertion ignorée et
aucun contournement ajouté au dépôt.

Le contrôle local en lecture seule retrouve `svlrails_development`, le checkout
fermé et des clés de test présentes, mais aucune activation ni compte attendu
pour le banc isolé. Le banc existant prépare en outre son propre panier
synthétique, pas ces deux commandes Duo. Il n'a pas été reconfiguré ni élargi.
Les sessions et la livraison sont simulées dans les tests ; la navigation
Stripe est bloquée au niveau navigateur pour observer ses en-têtes sans contact
externe. **L'affichage réel des montants 79,00 € et 87,90 € dans Stripe Checkout
reste à vérifier dans le sandbox dédié, sans payer.** Une réponse 303 et un
montant de requête correct ne constituent pas cette validation visuelle.
