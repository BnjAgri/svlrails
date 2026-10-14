# Ticket 20G — Équilibrage éditorial de la homepage

Les trois cartes reprennent les textes et CTA fournis par le propriétaire :

1. « Fatigue et alimentation » — « Découvrir sa composition → » vers `composition_path`.
2. « Antioxydants et inflammation » — « Découvrir la spiruline → » vers `composition_path`.
3. « Sportifs : protéines, fer et vitamine C » — « Découvrir le Spirathlon® → »
   vers `composition_path(anchor: "cible-spirathlon")`.

Chaque carte contient désormais deux paragraphes. L'ordre et les illustrations
`fatigue.gif`, `douleur.gif`, `sport.gif` sont conservés, ainsi que les cartes
blanches, leur structure et leurs styles. Aucun accordéon n'est ajouté.
Le hero issu du ticket 20F est strictement préservé. Aucun changement CSS,
de dépendance, de produit, de tarif ou d'autre page.

Les textes sont validés sur le plan éditorial ; cela ne constitue pas une
approbation réglementaire des allégations nutritionnelles et de santé.
La proportion de 10 % d'acérola est reprise du texte fourni, sans ajout d'autre
donnée nutritionnelle chiffrée ni de nouvelle promesse médicale.

## Fichiers modifiés pour le ticket 20G

- `app/views/home/index.html.erb` : textes et CTA des cartes uniquement.
- `test/integration/public_layout_test.rb` : nouveaux titres, textes et CTA ;
  vérifications de l'ordre et des images conservées.
- `test/system/storefront_corrections_test.rb` : nouveaux CTA dans les contrôles clavier.
- `test/system/homepage_test.rb` : destination des captures et mesure des hauteurs.
- Ce rapport et les trois captures : `homepage-1440.png`, `homepage-768.png`,
  `homepage-390.png`.

Les modifications du hero du ticket 20F, déjà présentes dans l'arbre de travail,
sont conservées dans le même fichier.

## Rendu et hauteurs

Captures examinées aux trois largeurs demandées. Les cartes restent en trois
colonnes à 1440 px et s'empilent à 768 et 390 px. Aucun ajustement CSS nécessaire.

Hauteurs mesurées en pixels CSS après chargement des polices, pour la partie
blanche des cartes (hors CTA), dans l'ordre Fatigue, Inflammation, Sport :

| Largeur | Fatigue | Inflammation | Sport | Écart maximal |
| --- | ---: | ---: | ---: | ---: |
| 1440 px | 618,3 | 618,3 | 618,3 | 0 |
| 768 px | 453,1 | 478,3 | 453,1 | 25,2 |
| 390 px | 604,3 | 630,3 | 630,3 | 26 |

Les différences sur tablette et mobile proviennent des retours à la ligne des
titres et paragraphes ; elles ne nécessitent pas d'égalisation des hauteurs pour
ces cartes empilées.

## Validation

- `bin/rails test` : 158 tests, 1 879 assertions, aucun échec, aucune erreur.
- `bin/rails test:system` : 11 tests, 559 assertions, aucun échec, aucune erreur.
  Chrome local utilisé avec `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39`.
- `git diff --check` : aucune erreur.
- Titres, ordre, images et CTA vérifiés par les tests d'intégration ; CTA testés
  au clavier, y compris l'ancre Spirathlon.
- Aucun débordement horizontal à 390, 768 et 1440 px. Les contrôles existants
  passent aussi à 320, 1199 et 1200 px, menu mobile ouvert compris.
- Les captures historiques régénérées par la suite système sont remises à leur
  état initial. Seules les captures du ticket 20G sont ajoutées.
