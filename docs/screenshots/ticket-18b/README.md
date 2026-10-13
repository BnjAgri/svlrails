# Ticket 18B — Comment la consommer ?

Migration statique de la page WordPress 119, fondée sur l’audit 18A,
`exports/spiruline.WordPress.2026-10-08.xml` et `screenshots/conso.jpg`.
Sources locales : `/mnt/c/Users/BM/Downloads/svl-migration-files`.

## Fichiers et architecture

- `app/controllers/pages_controller.rb` : action `consumption`, layout public existant conservé.
- `config/routes.rb` : route nommée `consumption`, helper `/comment-la-consommer/`.
- `app/views/pages/consumption.html.erb` : vue ERB statique, un H1, accroche en paragraphe Caveat, deux H2, cinq recommandations en liste sémantique avec texte et emphase historiques.
- `app/views/pages/composition.html.erb` : activation du CTA COMMENT LA CONSOMMER ?.
- `app/views/shared/_navbar.html.erb` : lien vers la nouvelle page.
- `app/assets/stylesheets/site.css` : petits ajustements scoped du sous-titre et de la liste ; espacement du navbar public entre 992 et 1199 px pour accueillir le lien supplémentaire.
- Tests d’intégration et système Consumption ; adaptation des tests Composition pour le nouveau lien.
- Quatre assets originaux, ce rapport et les trois captures.

Les cartes, bordures, ombres, couleurs, divider SVG, actions et grilles de
Composition sont réutilisés via le wrapper `svl-composition svl-consumption`.
Les partials navbar/footer et le layout public restent partagés. Aucun modèle,
import SQL, changement commercial, dépendance Divi/WooCommerce, Cloudinary,
HTML WordPress dynamique ou gem ajouté.

## Assets Propshaft

Copiés à l’identique dans `app/assets/images/legacy/` depuis `uploads/2021/11/` :

| Fichier | Dimensions | Usage |
| --- | --- | --- |
| morning.png | 221 × 140 | Bandeau |
| spiru_conso_compote.jpg | 270 × 353 | Photo portrait desktop |
| spiru_conso_compote_tablet.jpg | 270 × 158 | Photo paysage tablette/mobile |
| conso_verre.png | 270 × 325 | Illustration de la deuxième section |

Les quatre fichiers sont versionnés et servis par les helpers Rails, sans hotlink.
Le `<picture>` utilise la photo paysage jusqu’à 991.98 px, cohérent avec la grille
Bootstrap existante. Les attributs width/height du source et de l’image réservent
le bon ratio pour chaque format. Trois éléments img et un source représentent
les quatre fichiers. Les alt décrivent les illustrations sans ajouter de bénéfice santé.

## Navigation et SEO

- URL canonique unique : `https://www.spiruline-ventoux-luberon.fr/comment-la-consommer/`.
- La variante sans slash est aussi reconnue avec le même canonical.
- Titre : `Comment la consommer ? | Spiruline Ventoux Luberon`.
- Meta description factuelle sur les façons de mélanger les paillettes sans les chauffer.
- les particularités du spirathlon → `/composition/#cible-spirathlon`.
- Commander → `/#boutique`.
- Composition → `/comment-la-consommer/` via son ancien libellé différé.
- Des questions ? reste un texte, en attendant `/questions/` ; aucune route fictive.
- Les liens vers des fragments utilisent la navigation native, comme les CTAs déjà migrés.

## Revue éditoriale requise avant mise en production

Le contenu historique est conservé pour cette migration de développement. Il ne
constitue pas une validation scientifique ou réglementaire. Les passages suivants,
identifiés dans l’audit 18A, doivent être revus avant une publication en production.
Aucun avertissement de revue n’est inséré dans le rendu destiné aux visiteurs.

Bandeau :

> N'oubliez pas, une cuillère par jour

Première carte — apports nutritionnels, quantité et consignes pratiques :

> En tant que super aliment, la spiruline constitue un apport massif en différentes vitamines, protéines et minéraux. Elle se consomme généralement à raison de 5 grammes par jour, soit une cuillère à café bien remplie à dissoudre dans un jus de fruits, un verre d’eau, un yaourt, une compote, sur une salade… Tout est possible, à condition de ne pas la chauffer.

Deuxième carte — détoxification, progression de dose, carences, vitamine C,
recommandations de quantité/durée/pauses, fatigue, douleurs et récupération sportive :

> C’est un vrai détoxifiant pour le foie et les reins, il est conseillé de démarrer sa cure à demi dose, soit une cuillère rase. Ensuite, à chaque besoin sa cure.

> POUR LES CARENCES EN FER : 5 g de spiruline par jour dans un jus de citron pendant 3 mois, ou 3 pots de Spirathlon, naturellement riche en vitamine C.

> POUR LES VEGETARIENS ET LES VEGANS : 5 à 10 g de spiruline/jour toute l’année avec une pause de 15 jours tous les 3 mois.

> POUR LES PETITS COUPS DE FATIGUE PONCTUELS : 5 g/jour pendant 1 mois.

> POUR LES DOULEURS CHRONIQUES : 5 g/jour à l’année avec une pause de 15 jours tous les 3 mois.

> POUR LES SPORTIFS : Le Spirathlon est fait pour vous ! 5 à 10 g/jour durant la phase de préparation d’une épreuve, afin de bien récupérer lors des entrainements soutenus.

Le visuel `conso_verre.png` contient également des symboles de nutriments,
notamment B12 et plusieurs vitamines/minéraux ; son message nutritionnel implicite
est à inclure dans la revue. Ne pas considérer automatiquement ces formulations
et représentations comme conformes parce qu’elles existaient sur WordPress.

## Différences visuelles restantes

Bootstrap remplace les proportions et gouttières Divi, avec le seuil 992 px au lieu
du seuil historique proche de 980 px. La liste devient sémantique, avec des marqueurs
natifs. Le H1 reprend Merriweather comme Composition ; l’accroche conserve Caveat
sans H3. Les liens utilisent le vert foncé accessible déjà adopté dans Composition.
Les ombres CSS et le footer Rails existants remplacent les modules Divi. Aucun
widget WordPress flottant ni recherche n’est repris. Les photos restent dans leur
résolution d’origine : la variante paysage peut paraître floue lorsqu’elle est agrandie.

## Captures

- [Desktop — 1440 px](consumption-1440.png)
- [Tablette — 768 px](consumption-768.png)
- [Mobile — 390 px](consumption-390.png)

Régénération : `bin/rails test:system test/system/consumption_test.rb`.
Le test vérifie aussi le seuil desktop à 992 px, sans générer une capture supplémentaire.

## Validation finale

- `bin/rails test` : 153 tests, 1719 assertions, aucun échec, erreur ou skip.
- `bin/rails test:system` : 6 tests, 180 assertions, aucun échec, erreur ou skip.
- RuboCop ciblé : 6 fichiers Ruby inspectés, aucune offense.
- `git diff --check` : réussi.
- Comparaison locale avec l’export : les deux corps éditoriaux et toutes les emphases sont conservés ; les quatre images sont identiques octet par octet.
- Le navigateur vérifie le choix du source portrait/paysage, les ratios des images, les liens aller-retour Consumption/Composition, le catalogue, le menu mobile et l’absence de débordement à 1440, 992, 768 et 390 px.
- Les anciennes captures des tickets 16C et 17B, régénérées automatiquement par leurs tests, sont conservées dans leur version précédente pour limiter les nouveaux artifacts au ticket 18B.
