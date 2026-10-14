# Ticket 20E — Révision éditoriale de la homepage

Branche : `editorial`.

Les titres et les paragraphes des trois cartes ont été remplacés par les textes
fournis dans le ticket, dans l'ordre Fatigue, Douleurs chroniques, Sport. Le bloc
Sport comprend le passage dédié au Spirathlon®. Les illustrations `fatigue.gif`,
`douleur.gif` et `sport.gif`, le partial et la structure des cartes sont conservés.
Le hero, les métadonnées, les produits et les autres pages ne sont pas modifiés.

CTA :

- « Découvrez ce que contient ma spiruline » → `composition_path`.
- « Découvrez la composition de la spiruline » → `composition_path`
  (remplace le lien vers la consommation).
- « Découvrez le Spirathlon® » → `composition_path(anchor: "cible-spirathlon")`.

Captures persistantes générées par le test système de la homepage :

- `homepage-1440.png`
- `homepage-768.png`
- `homepage-390.png`

## Fichiers et validation

- `app/views/home/index.html.erb` : nouveaux titres, paragraphes et CTA.
- `test/integration/public_layout_test.rb` : vérification de l'ordre, des images,
  des nouveaux contenus et des destinations.
- `test/system/homepage_test.rb` : captures dans le répertoire du ticket 20E.
- `test/system/storefront_corrections_test.rb` : nouveaux libellés et destinations
  pour les contrôles au clavier.
- Ce rapport et les trois captures PNG.

Résultats :

- `bin/rails test` : 158 tests, 1 879 assertions, aucun échec, aucune erreur.
- `bin/rails test:system` : 11 tests, 559 assertions, aucun échec, aucune erreur.
  Exécution avec Chrome local et `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39`.
- `git diff --check` : aucune erreur.
- Captures examinées à 1440, 768 et 390 px. Trois colonnes sur grand écran,
  cartes empilées sur tablette et mobile. La carte Sport est naturellement plus
  haute ; aucun changement CSS n'a été nécessaire.
- Aucun débordement horizontal aux largeurs 320, 390, 768, 1199, 1200 et 1440 px,
  y compris avec le menu mobile ouvert. CTA vérifiés au clavier, ancre Spirathlon
  comprise. Aucune régression détectée par les suites exécutées.

## Anciennes formulations conservées dans le hero

Ces mentions restent visibles, conformément au périmètre du ticket :

- Titre de page et titre principal : « Source naturelle de protéines pour votre vitalité ».
- « Pour les coups de fatigue, les carences, les douleurs chroniques. »
- « Sachet de 100 g pour 1 mois de cure. »
- « Pour la récupération des sportifs, un coup de fouet rapide ».
- « 1 mois de cure. » dans la présentation du Spirathlon.
- « spiruline enrichie en acérola (vitamine C) ».

Le pied de page conserve aussi « Aidez-nous à diffuser les bienfaits de la
spiruline… ». Le nom accessible de la section des cartes reste « Les bienfaits
de la spiruline ». Ces formulations ne sont pas réécrites dans ce ticket.

## Validation restant nécessaire avant publication commerciale

Les textes fournis ne sont pas présentés comme juridiquement approuvés.
La carte Douleurs chroniques reste soumise à une validation réglementaire
spécifique, notamment pour les liens entre phycocyanine, activité antioxydante,
stress oxydatif et inflammation.

Les formulations nutritionnelles et de santé restent à vérifier, dont les neuf
acides aminés essentiels et les mentions relatives aux protéines, au fer et à la
vitamine C. Les rôles de la vitamine C et du fer ne constituent pas une validation
d'effets du Spirathlon : les teneurs représentatives et les conditions
d'utilisation des allégations restent à vérifier avant publication commerciale.
Les anciennes formulations du hero listées ci-dessus restent également à revoir.

Aucun avertissement réglementaire interne n'est ajouté à la page publique.
