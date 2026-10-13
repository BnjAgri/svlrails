# Ticket 16C — Polissage de la homepage

Référence consultée le 13 octobre 2026 : https://www.spiruline-ventoux-luberon.fr/

## Fichiers modifiés

- `app/assets/stylesheets/site.css` : styles toujours limités à `.svl-public`.
- `app/views/home/index.html.erb` : classes de présentation pour les prix et les liens secondaires.
- `app/views/shared/_navbar.html.erb` : lien Boutique vers l’ancre Rails existante ; état actif réservé aux liens de page.
- `app/views/shared/_footer.html.erb` : grille responsive des colonnes publiques.
- `test/system/homepage_test.rb` : défilement réel vers les images lazy, attente du chargement, vérification des largeurs et captures complètes persistantes.
- Ce rapport et les trois PNG adjacents.

## Ajustements visuels

Navigation à 15 px, graisse normale comme dans la référence, espacement horizontal plus généreux et lien Boutique fonctionnel. Hero toujours en deux colonnes sur desktop : rythme titre/introduction/produits affiné, portrait centré au-dessus des sachets, bouton Commander mieux espacé. Empilement mobile conservé.

Cartes blanches sur fond vert conservées, padding légèrement augmenté, images alignées sur desktop ; sur tablette et mobile les illustrations restent limitées à leur largeur d’origine. Titres, paragraphes et légendes sont mieux espacés, les légendes restent sans liens factices.

Boutique : titre plus visible, prix plus lisibles, boutons d’ajout alignés en bas des blocs, bordures des cartes supprimées. Connexion et Blog deviennent des liens secondaires ; Voir le panier reste visible. Les données et formulaires restent dynamiques.

Footer : colonnes alignées avec le contenu, logo centré dans sa colonne, typographie et espacements harmonisés ; deux colonnes de texte puis logo sur tablette, empilement sur mobile. Marges latérales mobiles de 20 px.

## Validation

- `bin/rails test` : 149 tests, 1598 assertions, aucun échec, erreur ou skip.
- `bin/rails test:system` : 4 tests, 71 assertions, aucun échec, erreur ou skip.
- `git diff --check` : réussi.
- Vérification navigateur à 1440, 768 et 390 px : absence de débordement horizontal, images chargées, composition responsive, accès clavier au CTA, ajout au panier invité et actualisation des prix. Les tests existants couvrent aussi le menu mobile et l’isolation des layouts admin/Devise.

## Captures

- [Desktop — 1440 px](homepage-1440.png)
- [Tablette — 768 px](homepage-768.png)
- [Mobile — 390 px](homepage-390.png)

Captures de page complète générées par Chrome/Selenium avec le catalogue de test (un produit actif « Spiruline test » à 17.40). Elles ne représentent pas le stock réel. Les GIF peuvent afficher une phase différente de leur animation à chaque génération. Pour les régénérer : `bin/rails test:system`.

## Différences restantes avec WordPress/Divi

Le menu reste réduit aux destinations disponibles dans Rails et n’inclut pas de recherche. Les CTAs éditoriaux restent des légendes en attendant les pages migrées. La boutique dynamique intégrée et la disposition responsive restent spécifiques à Rails. La transition vers le footer reste sobre : le bandeau vidéo et les liens légaux/crédit du site original, absents des assets/pages migrés, ne sont pas ajoutés.

Textes éditoriaux, images, palette, polices et fonctionnalités Rails conservés. Aucun changement de modèles, routes, contrôleurs, authentification, checkout ou logique panier ; aucune dépendance ajoutée.
