# Ticket 20B — FAQ Des questions ?

Migration statique de la page WordPress 162, fondée sur l’audit 20A et
`exports/spiruline.WordPress.2026-10-08.xml` dans
`/mnt/c/Users/BM/Downloads/svl-migration-files`.

## Fichiers créés et modifiés

- `app/controllers/pages_controller.rb` : action questions, layout public existant.
- `config/routes.rb` : route nommée questions, helper `/questions/`.
- `app/views/pages/questions.html.erb` : bandeau, cinq H2/réponses toujours visibles, contact mail final.
- `app/views/pages/consumption.html.erb` et `farm.html.erb` : liens FAQ précédemment différés activés.
- `app/views/shared/_navbar.html.erb` : lien Des questions ?.
- `app/assets/stylesheets/site.css` : rangées FAQ, images et bordure gauche du contact ; espacement desktop du menu ajusté pour huit destinations.
- Cinq nouveaux fichiers sous `app/assets/images/legacy/`.
- Tests d’intégration et système Questions ; tests Consumption/Farm adaptés aux nouveaux liens.
- Ce rapport et les trois captures adjacentes.

Aucun modèle, migration, changement catalogue/checkout/panier/Stripe/admin/Devise,
mailer, import SQL, gem, JavaScript supplémentaire ou configuration Cloudinary.
Aucun contrôleur FAQ Stimulus ni composant accordéon n’est créé.

## Contenu et réutilisation

Un H1 Questions - Réponses, accroche en paragraphe Caveat, cinq H2. Les cinq
réponses de base, leurs paragraphes et leurs quatre emphases sont conservés,
ainsi que le contact final. Seules les balises Office/strong vides et les
paragraphes sans texte sont retirés. Les réponses sont affichées dès le rendu
serveur et restent visibles sans JavaScript.

Layout public, navbar/footer partagés, conteneur, couleurs, bandeau, divider
montagne SVG, cartes, bordures, ombres, polices et actions sont réutilisés depuis
Composition/Consumption/Farm. Bootstrap fournit les colonnes 3/9 et 9/3 alternées.
Les identifiants question-1 à question-5 servent à aria-labelledby ; ils ne
prétendent pas reproduire des fragments WordPress, absents de cette page.

## Images

| Asset | Dimensions | Usage |
| --- | --- | --- |
| Q_illust.png | 211 × 192 | Bandeau |
| Q_paillettes02.png | 220 × 327 | Question 1 |
| Q_visite.png | 320 × 321 | Question 2 |
| Q_gout.png | 320 × 372 | Question 3 |
| Packaging12-228x185-1.png | 228 × 185 | Question 4, asset existant réutilisé |
| boites.jpg | 320 × 256 | Question 5 |

Les cinq nouveaux originaux viennent de `uploads/2021/11/`, sans transformation.
Le packaging n’est pas dupliqué. Helpers Propshaft, dimensions originales et alt
descriptifs ; aucune image WordPress hotlinkée. Les illustrations restent les
mêmes sur desktop, tablette et téléphone. Les substitutions Divi de trois images
par la photo de compote ne sont volontairement pas reproduites, conformément au ticket.

## Liens et SEO

- Route et canonical historique : `https://www.spiruline-ventoux-luberon.fr/questions/`.
- Variante sans slash reconnue avec le même canonical, présent une seule fois.
- Titre : Des questions ? | Spiruline Ventoux Luberon.
- Description factuelle sur les questions abordées, sans ajouter d’allégations.
- composition spiruline → composition_path.
- ma ferme → farm_path.
- accès boutique → `/#boutique`, navigation native pour le fragment.
- Contact → mail_to spirulineventoux@gmail.com.
- D'autres questions ? reste un libellé associé au bloc mail, sans formulaire inventé.
- Consumption Des questions ? et Farm Questions fréquentes → questions_path.
- Navbar Des questions ? → questions_path ; footer inchangé.

## Variante Banaste exclue

Seul le contenu normal/base de la quatrième réponse est rendu : Internet et
présence au marché. Le `content__hover` historique ajoutait une appartenance à
La Banaste, une boutique coopérative, les formulations « Tout en Bio et garanti
de nos fermes, sans ambigüité… » et un lien `https://www.la-banaste.fr/`.

Cette variante n’est ni fusionnée, ni rendue au survol, ni exposée par un lien.
Aucun texte Banaste ni lien la-banaste n’apparaît dans la réponse HTML. La source
WordPress reste intacte ; une éventuelle réintégration nécessite une validation
éditoriale ultérieure de la relation commerciale et des affirmations Bio/origine.

## Revue éditoriale et réglementaire avant production

La migration de développement ne vaut pas approbation de publication. Les
formulations historiques suivantes sont conservées sans renforcement et doivent
être vérifiées séparément ; aucune note de revue n’est affichée aux visiteurs.

| Contexte | Passage / sujet à vérifier |
| --- | --- |
| Question 1 | « plus de 80% de la spiruline vendue en France est importée » : statistiques, date, pays et périmètre |
| Question 1 | « offrant de confortables marges aux pharmacies et magasins Bio » : comparaison commerciale |
| Question 1 | Séchage industriel « à plus de 200°C » et « fortement altérer les vitamines et protéines » : procédés et justification scientifique |
| Question 1 | Généralisation aux poudres, gélules/comprimés ; origine, goût/odeur et prix comparés : cohérence avec les produits actuels et preuves |
| Question 2 | Politique de visites, saison d’Avril à Octobre, journées de plus de 14h et 50°C : actualité |
| Question 3 | Séchage à froid, séchage/protection dans la journée, dégradation des vitamines, odeur comme critère de qualité : procédés et limites |
| Question 4 | Présence chaque samedi matin au marché de Pernes les Fontaines : actualité |
| Question 5 | « 10 euros de Colissimo pour un pot qui en vaut 39 » : frais et prix historiques |
| Question 5 | Vente en ligne uniquement en sachets et caractéristiques « étanches, opaques, alimentaires » : catalogue et emballage actuels |

Le checkout actuel initialise les frais à zéro ; le texte historique Colissimo
ne décrit pas une nouvelle règle de livraison implémentée par ce ticket.
Aucune posologie, politique de paiement/retour/remboursement ou certification
supplémentaire n’a été ajoutée.

## Responsive et différences WordPress

Alternance desktop originale conservée. Sous 992 px, colonnes empilées dans
l’ordre du document : image puis réponse pour les questions 1/3/5, réponse puis
image pour 2/4. Les ratios des images sont préservés. Menu replié sous 1200 px ;
espacement réduit sur desktop et typographie légèrement réduite entre 1200 et
1399 px pour conserver tous les liens sur une ligne.

Bootstrap remplace les proportions/gouttières Divi. Le H1 reprend Merriweather
comme les autres migrations. Les ombres et liens verts foncés existants restent
utilisés. Le contact final reprend la bordure gauche verte originale. Pas de
substitution de texte au survol, ni de photo de compote répétée. Aucun screenshot
WordPress FAQ n’était fourni pour une comparaison pixel à pixel.

## Captures

- [Desktop — 1440 px](questions-1440.png)
- [Tablette — 768 px](questions-768.png)
- [Mobile — 390 px](questions-390.png)

Régénération : `bin/rails test test/system/questions_test.rb`.
Les tests vérifient aussi le navbar desktop à 1200 px et le contenu avec
l’exécution JavaScript de la page désactivée dans Chrome.

## Validation finale

- `bin/rails test` : 157 tests, 1850 assertions, aucun échec, erreur ou skip.
- Suite système complète : 9 tests, 519 assertions, aucun échec, erreur ou skip, y compris l’affichage avec JavaScript désactivé.
- RuboCop ciblé : 7 fichiers Ruby inspectés, aucune offense.
- `git diff --check` : réussi.
- Comparaison avec l’export : les cinq réponses de base, le contact et les emphases sont conservés ; les six images (cinq nouvelles, une réutilisée) sont identiques octet par octet.
- Absence de débordement à 1440, 1200, 768 et 390 px ; navigation desktop/mobile, alternance des colonnes, ratios et sources correctes des images vérifiés.
- Tous les nouveaux liens, y compris les entrées FAQ depuis Consumption/Farm, sont exercés dans le navigateur.
- Les captures des tickets précédents, régénérées automatiquement par leurs tests, ont été restaurées. Seules les captures 20B sont ajoutées.
