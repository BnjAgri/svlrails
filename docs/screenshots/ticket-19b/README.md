# Ticket 19B — Ma ferme

Migration de la page WordPress 133, fondée sur l’audit 19A et le fichier
`exports/spiruline.WordPress.2026-10-08.xml` dans
`/mnt/c/Users/BM/Downloads/svl-migration-files`.

## Fichiers créés et modifiés

- `app/controllers/pages_controller.rb` : action farm, layout public existant.
- `config/routes.rb` : route nommée farm, helper `/ferme-local/`.
- `app/views/pages/farm.html.erb` : bandeau, trois colonnes Description / Philosophie / Médias, photos et vidéo.
- `app/views/pages/composition.html.erb` : lien le site de production activé.
- `app/views/shared/_navbar.html.erb` : lien Ma ferme, menu déplié à partir de 1200 px.
- `app/assets/stylesheets/site.css` : ajustements scoped de la grille, des photos et du lecteur ; règles de menu replié adaptées au seuil 1200 px.
- Trois JPG originaux sous `app/assets/images/legacy/`.
- Tests d’intégration et système Farm ; tests Composition et Consumption adaptés aux liens et au seuil de navigation.
- Ce rapport et les trois captures adjacentes.

La page réutilise le layout public, les partials navbar/footer, le conteneur
svl-home-width, les cartes, actions, polices, couleurs et divider de Composition,
ainsi que le sous-titre de Consumption. Aucun modèle, gem, import SQL, service
Cloudinary ou composant Divi ajouté. Les autres fonctionnalités restent inchangées.

## Contenu et assets

Les textes, sauts de ligne et emphases sont conservés. Seule la répétition
« fruit de de » devient « fruit de », conformément au ticket. Les paragraphes
Office vides sont supprimés. L’accroche est un paragraphe Caveat ; un seul H1.

| Image originale copiée sans transformation | Dimensions | Emplacement |
| --- | --- | --- |
| spiru_ferme03.jpg | 322 × 169 | Bandeau |
| serre02.jpg | 322 × 192 | Après Description |
| serre03.jpg | 322 × 202 | Après Philosophie |

Les fichiers viennent de `uploads/2021/11/`, sont versionnés dans Rails et servis
par Propshaft avec des alt descriptifs et des dimensions préservant leur ratio.

## Liens et SEO

- Canonical unique : `https://www.spiruline-ventoux-luberon.fr/ferme-local/`.
- Variante sans slash également reconnue, avec le même canonical.
- Titre : Ma ferme | Spiruline Ventoux Luberon.
- Description factuelle : ferme, production artisanale de spiruline, Pernes-les-Fontaines.
- Composition → le site de production → `/ferme-local/`.
- Navbar Ma ferme → route farm.
- Les reportages média → route blog existante.
- Commander → `/#boutique`, avec navigation native pour le fragment.
- Questions fréquentes : texte visible sans lien, jusqu’à migration de `/questions/`.

## Vidéo YouTube

Iframe : `https://www.youtube.com/embed/Qna81rSlvPQ`, titre descriptif, loading lazy,
fullscreen autorisé, ratio Bootstrap 16:9, sans autoplay ni slider/script Divi.
Lien de secours : `https://www.youtube.com/watch?v=Qna81rSlvPQ`.

La consultation automatisée de la page YouTube a échoué. Dans Chrome, le lecteur
et son aperçu « PRODUCTEUR DE SPIRULINE » ont chargé dans les captures desktop, tablette et mobile. L’URL et les
attributs de l’intégration sont testés, mais la lecture complète de la vidéo
n’est pas confirmée dans cet environnement. La vidéo n’est ni supprimée ni remplacée.
Une vérification manuelle de sa lecture reste à faire avant publication.

## Éléments éditoriaux à vérifier ultérieurement

Conserver le texte pendant cette migration ne confirme pas sa véracité actuelle :

- « 100 % locale, pour une qualité optimale » : périmètre de l’origine locale et critères de qualité.
- « dix ans d’amélioration continue, d’expérimentations, d’innovation » : référence temporelle conservée, à revoir.
- « une serre tropicale de 1000 m2 accueillant 4 grands bassins de spiruline » : dimensions et installation actuelles.
- Bâtiment dédié aux opérations de récolte, séchage et conditionnement : opérations réalisées sur place à confirmer.
- « L’idéal pour assurer une qualité optimale, à taille artisanale » et « une priorité absolue à la qualité sur la quantité » : positionnement et justificatifs.
- Localisation à Pernes les Fontaines, parcours professionnel et reconversion en 2010 : informations factuelles à confirmer si nécessaire.
- « depuis plus de 10 ans », « De nombreux médias », « TV, presse, radios » : dates, inventaire des reportages et présence dans le Blog Rails.

Aucune certification, statistique supplémentaire ou affirmation environnementale
n’a été inventée. Ces notes ne sont pas incluses dans la page visible.

## Responsive et différences restantes

Trois colonnes à partir de 992 px, empilées dans l’ordre original en dessous.
Navbar replié sous 1200 px pour accueillir les sept destinations sans les comprimer.
Bootstrap remplace les proportions/gouttières Divi ; le H1 reprend Merriweather
comme les autres pages migrées. Les cartes utilisent l’ombre CSS existante ; les
photos ont une ombre blanche légère. Le lecteur unique remplace le slider à une
vidéo et ajoute le lien accessible demandé. Footer Rails et liens verts foncés
existants conservés. Les photos restent limitées à leur résolution originale.
Aucune capture WordPress Ma ferme n’était fournie pour une comparaison pixel à pixel.

## Captures

- [Desktop — 1440 px](farm-1440.png)
- [Tablette — 768 px](farm-768.png)
- [Mobile — 390 px](farm-390.png)

Régénération : `bin/rails test:system test/system/farm_test.rb`.
La validation navigateur couvre aussi 1200 px (navbar desktop) et 992 px
(navbar replié et colonnes encore côte à côte).

## Validation finale

- `bin/rails test` : 155 tests, 1775 assertions, aucun échec, erreur ou skip.
- `bin/rails test:system` : 7 tests, 303 assertions, aucun échec, erreur ou skip.
- RuboCop ciblé : 6 fichiers Ruby inspectés, aucune offense.
- `git diff --check` : réussi.
- Textes et emphases comparés à l’export : seule la correction demandée « de de » a été effectuée ; les trois photos sont identiques octet par octet.
- Absence de débordement à 1440, 1200, 992, 768 et 390 px. Navbar sans retour à la ligne à 1440/1200 px ; menu replié testé sous 1200 px. Colonnes et ratios des photos/vidéo vérifiés.
- Liens Composition → ferme, ferme → Blog/catalogue et navbar → ferme vérifiés dans le navigateur.
- Les captures historiques des tickets précédents, régénérées automatiquement par leurs tests, ont été restaurées ; seules les nouvelles captures 19B sont ajoutées.
