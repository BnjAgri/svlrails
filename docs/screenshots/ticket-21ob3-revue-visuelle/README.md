# Revue visuelle du checkout invité — 21O-B3

Captures du rendu Rails existant, réalisées le 20 octobre 2026 sur la branche
`boutique`, dans Chrome headless, en Rails **test uniquement**. Aucun code
applicatif, test permanent, prix catalogue ou règle commerciale modifié.

Dans VS Code, ouvrir ce fichier puis **Ouvrir l’aperçu** (`Ctrl+Shift+V`).
Les liens ci-dessous ouvrent directement les PNG, sans serveur à démarrer.

## Parcours capturé

| Étape | Ordinateur, 1440 px | Mobile, 390 px |
| --- | --- | --- |
| 1. Saisie des coordonnées | [01-coordonnees.png](ordinateur-1440/01-coordonnees.png) | [01-coordonnees.png](mobile-390/01-coordonnees.png) |
| 2. Point Relais proposé et bouton de sélection | [02-choix-point-relais.png](ordinateur-1440/02-choix-point-relais.png) | [02-choix-point-relais.png](mobile-390/02-choix-point-relais.png) |
| 3. Code promotionnel appliqué | [03-code-promotionnel-applique.png](ordinateur-1440/03-code-promotionnel-applique.png) | [03-code-promotionnel-applique.png](mobile-390/03-code-promotionnel-applique.png) |
| 4. Récapitulatif avant confirmation | [04-recapitulatif.png](ordinateur-1440/04-recapitulatif.png) | [04-recapitulatif.png](mobile-390/04-recapitulatif.png) |
| 5. Confirmation du devis, paiement désactivé | [05-devis-confirme.png](ordinateur-1440/05-devis-confirme.png) | [05-devis-confirme.png](mobile-390/05-devis-confirme.png) |
| Page complète après confirmation | [06-page-complete-confirmee.png](ordinateur-1440/06-page-complete-confirmee.png) | [06-page-complete-confirmee.png](mobile-390/06-page-complete-confirmee.png) |

Les vues 01 à 05 sont des captures de la fenêtre, centrées par défilement sur
l’étape concernée ; aucun contenu ni style n’a été retouché. La vue 02 montre le
choix disponible juste avant le clic ; le relais sélectionné apparaît ensuite
dans le récapitulatif. Les vues 06 montrent toute la page, du bandeau au pied de
page, sans changement de largeur de rendu.

Dimensions des PNG : ordinateur **1440 × 957** pour les détails et
**1440 × 3176** pour la page complète ; mobile **390 × 701** pour les détails et
**390 × 4515** pour la page complète. Les dimensions et positions de défilement
sont conservées dans les fichiers `captures.json` de chaque sous-dossier.

## Données du parcours

Réutilisation exacte des fixtures navigateur de 21O-B3 : Alice Exemple,
`invite@example.test`, « 1 rue Fictive », « Ville de test », produit « Pot fictif
250 g », deux unités à 30 €, et « Relais fictif de test ». Ces prix de fixture ne
sont pas les prix du catalogue réel. La promotion synthétique `SYSTEMUI` retranche
un centime : 60 € → 59,99 € de produits, port de 3,90 €, total de **63,89 €**.
Ce cas de seuil était déjà présent dans le test existant ; aucune règle changée.
Le téléphone n’apparaît pas car ce fournisseur fictif ne l’exige pas.

## Bilan ergonomique

- **Lecture satisfaisante dans ces rendus** : champs et boutons lisibles, mode
  domicile clairement indisponible, remise/port/total distingués, confirmation
  visible et paiement désactivé. Aucun débordement horizontal à 1440 ou 390 px.
- **Retour en haut après les soumissions** : recherche, application du code et
  confirmation ramènent la fenêtre à `scrollY = 0`. Il faut redescendre pour voir
  le résultat. Les captures détaillées utilisent donc un défilement explicite.
- **Parcours mobile long** : la page confirmée atteint 4515 px. La liste des
  relais, le récapitulatif et la confirmation sont éloignés des premiers champs ;
  le défilement répété mérite une discussion avant raccordement.
- **Textes et repères d’état à simplifier** : « réserver son quota », « cette
  tentative » et « Le serveur vérifiera… » exposent des termes techniques. Après
  application du code, le champ garde le bouton « Appliquer » sans message
  d’acceptation à proximité ; l’acceptation se lit dans la remise du récapitulatif.

Ces observations ne sont pas des corrections appliquées. La revue porte sur un
parcours réussi avec un seul relais fictif et sur le rendu desktop/mobile ; elle
ne constitue pas un nouvel audit complet d’accessibilité ou une recette Stripe.

## Contrôles et conservation

Le scénario temporaire `/tmp/svl21ob3-revue-visuelle/visual_review_test.rb` réutilise
la classe et le support de `test/system/commercial_checkout_ui_test.rb`, sans les
modifier. Deux scénarios de capture exécutés : **2 tests, 48 assertions, zéro
échec, erreur ou skip**. Journal : `/tmp/svl21ob3-revue-visuelle/browser.log`.
Les suites complètes de 534 tests Rails et 24 tests système n’ont pas été relancées
pour cette production de captures.

La garde publique est vérifiée avant et après chaque parcours : page de fermeture,
aucun formulaire accessible. L’injection de rendu reste limitée au support Rails
test existant. La construction du transport HTTP Delivery et du client Stripe
est interdite dans les scénarios. Aucun appel Sendcloud/IGN réel, paiement,
commande, réservation promotionnelle, génération Stripe ou job de notification
créé par le parcours. Les données synthétiques créées dans la base de test sont
nettoyées par les setup/teardown existants.

Les 407 fichiers existants relevés avant la revue ont conservé leur empreinte
SHA-256, y compris le code non encore commité de 21O-B3 et les captures historiques.
Seuls les fichiers de ce dossier ont été ajoutés. Les bases development et sandbox,
la recette archivée et les secrets n’ont pas été utilisés ou modifiés.

Arrêt après cette revue visuelle, sans correction ni raccordement Stripe.
