# Ticket 17B — Page Composition

Page WordPress 77 reconstruite dans une vue ERB statique, à partir de
`exports/spiruline.WordPress.2026-10-08.xml` et de `screenshots/cestquoi.jpg`
dans `/mnt/c/Users/BM/Downloads/svl-migration-files`.

## Architecture et contenu

- `PagesController#composition` déclare explicitement le layout public. Le sélecteur de layout dans ApplicationController conserve sa liste actuelle ; admin et Devise restent isolés.
- Route nommée `composition`, helper `composition_path` : `/composition/`.
- `/composition` est également reconnu ; les deux réponses indiquent une seule URL canonique : `https://www.spiruline-ventoux-luberon.fr/composition/`.
- Titre : `C'est quoi ? | Spiruline Ventoux Luberon`. Description factuelle dédiée.
- Un seul H1 ; sous-titre Caveat dans un paragraphe ; quatre H2 éditoriaux.
- Textes, paragraphes, sauts de ligne et emphases repris de l’export. Les balises Office vides et le paragraphe vide sont supprimés. Le sous-titre emploie l’apostrophe demandée dans le ticket.
- Cinq images PNG originales copiées sans transformation dans `app/assets/images/legacy/`, avec dimensions et textes alternatifs. `sport.png` reste distinct de `sport.gif`.
- Grilles Bootstrap, styles sous `.svl-public .svl-composition…`, palette existante, séparateur montagne en SVG natif, cartes blanches, bordures vertes et ombres légères.
- Header et footer publics réutilisés ; lien `C'est quoi ?` ajouté au navbar.

## Ancres et liens

Ancres conservées : `cible-vitamines`, `cible-spirathlon`, `cible-composition`.
Le CTA `COMPOSITION DE LA SPIRULINE` mène à `#cible-composition`.
`Commander` mène à `/#boutique`, conformément au ticket.

Liens différés, affichés comme textes sans lien :

| Libellé conservé | Destination WordPress à migrer | Activation future |
| --- | --- | --- |
| COMMENT LA CONSOMMER ? | `/comment-la-consommer/` | Lorsque la page et sa route Rails seront disponibles |
| le site de production | `/ferme-local/` | Lorsque la page et sa route Rails seront disponibles |

Aucune route fictive, page placeholder, dépendance Divi/WooCommerce, import SQL,
HTML WordPress rendu dynamiquement, hotlink ou service d’images ajouté.

## Différences restantes avec WordPress

La hiérarchie est volontairement corrigée à un seul H1. Le H1 utilise Merriweather
conformément au ticket, alors que le titre gauche de la référence héritait de la
police générale. Bootstrap remplace les proportions/gouttières Divi ; les cartes
utilisent une ombre CSS unique au lieu d’ombres sur plusieurs modules. Les liens
éditoriaux fonctionnels et les libellés différés utilisent un vert plus sombre
pour rester lisibles sur le fond clair. Le layout public et le footer des tickets
16A–16C sont conservés. Aucun widget WordPress flottant ni recherche n’est importé.

## Captures et vérification

Captures de page complète générées par le test système Composition :

- [Desktop — 1440 px](composition-1440.png)
- [Tablette — 768 px](composition-768.png)
- [Mobile — 390 px](composition-390.png)

Pour les régénérer : `bin/rails test:system test/system/composition_test.rb`.

Les tests d’intégration couvrent l’URL historique, le layout public, la hiérarchie,
les ancres, les CTAs, les liens différés, le canonical unique et la résolution des
cinq assets. Le test navigateur vérifie la disposition, les proportions des images,
l’absence de débordement horizontal aux trois largeurs, la navigation mobile,
l’ancre Composition et le retour au catalogue.

Résultats finaux :

- Suite Rails complète exécutée plusieurs fois : 151 tests, 1660 assertions, aucun échec, erreur ou skip.
- Suite navigateur complète : 5 tests, 120 assertions, aucun échec, erreur ou skip.
- RuboCop ciblé : 4 fichiers inspectés, aucune offense.
- `git diff --check` : réussi.
- Comparaison avec les sources locales : les six modules de corps éditorial sont conservés et les cinq fichiers PNG sont identiques octet par octet.
