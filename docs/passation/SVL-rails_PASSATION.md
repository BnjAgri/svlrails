# SVL-rails — Note de passation

**Passation mise à jour le 3 décembre 2026.** Le fil ChatGPT a été repris depuis un point antérieur. Le dépôt Git local, lui, est sur `preproduction` au commit `bd33714`. L’accueil, la Boutique et trois fiches sont validés localement. Spirathlon® a été revu en lecture seule et reste la dernière fiche à finaliser.

Les commits, les quatre produits actifs et les trois migrations éditoriales appliquées ont été vérifiés dans le dépôt et la base de développement. Les informations sur Heroku, WordPress, Stripe et Sendcloud sont des états historiques rapportés. Le document [AGENTS.md](AGENTS.md) accompagne cette passation comme référence de collaboration.

## 1. Projet et architecture

Migration du site **Spiruline Ventoux Luberon**, de WordPress/Divi/WooCommerce vers une boutique **Rails 8.1**. Production artisanale à Pernes-les-Fontaines, vente directe, volume modeste (~200 commandes/an). Objectif : site personnel, crédible, efficace commercialement et exploitable sans sur-ingénierie.

- **Dépôt local** — `/home/benjamin/code/silicon_vallis/svlrails` (Linux/WSL), branche de travail `preproduction`, serveur de recette `http://127.0.0.1:3000/`. Le remote GitHub `BnjAgri/svlrails` est signalé historiquement.
- **Stack** : Ruby/Rails, PostgreSQL, ERB, Bootstrap 5, Importmap, Turbo, Stimulus, Propshaft, Puma, Solid Queue, Action Mailer ; Devise pour clients/admin ; tests Rails et système.
- **Frontend** : pages publiques accueil, `/boutique/`, quatre fiches, panier, blog, pages Composition/Consommation/Ferme/Questions/Points de vente ; blog reconstruit notamment depuis l'export XML WordPress (ancien index WP non fiable). Images produits locales ; carte des points de vente Mapbox (huit repères vérifiés lors de la recette publique).
- **Commerce** : `Product` et catalogue `db/catalogue_21f.yml`, panier `SessionCart`, checkout invité, `Order`/`OrderItem` et snapshots du prix/TVA/livraison/remises, paiement hébergé Stripe Checkout, confirmation par webhook signé, notifications par mail et back-office administrateur. Les calculs financiers sont en centimes côté serveur ; les webhooks ne recalculent pas les tarifs historiques.
- **Transport** : Sendcloud API v3 pour recherche de Point Relais/Locker et options Mondial Relay ; transmission des commandes payées via **Orders API v3** ; achat et impression de l'étiquette **manuellement dans Sendcloud** ; suivi consulté à la demande. Poids théorique modifiable manuellement, sans pesée systématique. Ne pas réintroduire l'ancien parcours d'achat d'étiquettes Rails.
- **Hébergement cible** : app Heroku `svl-rails`, PostgreSQL Essential-0, dyno Basic ; domaine final `www.spiruline-ventoux-luberon.fr`. Préproduction Heroku : `https://svl-rails-5d3ac84e41ee.herokuapp.com/`. Adresse transactionnelle retenue : `spirulineventoux@gmail.com` via SMTP Gmail.

## 2. Décisions métier à ne pas rouvrir sans demande

| Offre | Prix TTC | Règle / positionnement |
|---|---:|---|
| Paillettes sachet 100 g | **17,50 €** | Découverte / cure ponctuelle « 3 semaines à 1 mois » (formulation validée) |
| Paillettes pot 250 g | **39,50 €** | « La grande cure », annoncée « 2 à 3 mois » (formulation validée) |
| Comprimés 100 g | **22,50 €** | « La pratique » : 8 comprimés ≈ 5 g/jour, citron pressé dilué dans l'eau privilégié |
| Spirathlon® sachet 110 g | **25,00 €** | « La sportive » ; mélange spiruline–acérola, fiche en cours |
| Duo de la Ferme | **79 €** | 2 pots de 250 g ; **aucune réduction sur les pots** ; relais/Locker offert ; pastille « Le pack malin » sur l'accueil |
| Lot fidélité 4 sachets paillettes 100 g | **66 €** | « Le choix de nos habitués » ; livraison Mondial Relay **domicile, relais ou Locker comprise** si panier composé uniquement de ces 4 sachets ; panier mixte : lot à 66 €, port habituel |
| Lot 10 sachets paillettes 100 g | **150 €** | Meilleur prix au kilo (150 €/kg) ; livraison relais offerte par seuil ; domicile **8,90 €** ; favoriser si le marché y répond |

- Livraison **France métropolitaine et Corse traitées commercialement de la même façon**, Mondial Relay exclusivement. Relais/Locker **3,90 € sous 60 € après remise ; gratuit dès 60 €**. Domicile **8,90 €** hors exception explicite du lot de quatre. TVA de référence **5,5 %** sur les quatre produits (nuances territoriales fiscales déjà prévues dans le moteur, à vérifier lors de l'ouverture).
- Paillettes : **5 g par jour, environ une cuillère à café bien bombée**, à **dissoudre** dans un jus riche en vitamine C, un yaourt ou une compote ; possible sur salade ; ne pas chauffer. Comprimés : **8 par jour ≈ 5 g**, citron fraîchement pressé dilué dans un peu d'eau de préférence, autre jus riche en vitamine C ou eau ; prises répartissables.
- Positionnement commercial éprouvé au marché : **paillettes « L'authentique » ; comprimés « La pratique » ; Spirathlon® « La sportive »**. Production locale, origine traçable, maîtrise de la culture/récolte/séchage, relation directe au producteur. Ne pas transformer le petit site artisanal en site de grande marque ni multiplier les audits légaux au détriment du travail éditorial demandé.
- Remboursements très rares : traitement manuel dans le Dashboard Stripe, **pas** de workflow de remboursement Rails. Prévoir ultérieurement une trace exploitable pour le bilan annuel.

## 3. Design et réalisations validées localement

- Accueil refondu : portrait et texte de vente directe en tête ; trois cartes pédagogiques **avant** la boutique ; Duo mis en avant ; quatre produits avec miniatures ; footer raccourci, crédit Silicon Vallis textuel. Boutique complète avec Duo, offres de 4/10 sachets illustrées par deux WebP provisoires (shooting réel envisagé), puis références à l'unité.
- Style : verts de marque `#004442`, `#005553`, secondaire `#88B022`, accent `#E4F39F` ; polices Poppins, Merriweather, Caveat. Mobile 390 px et desktop 1440 px servent aux validations.
- **Trois fiches validées** : Paillettes sachet 100 g, Paillettes pot 250 g, Comprimés 100 g. Photos ramenées à environ **271 px de hauteur sur mobile**, prix/quantité/CTA visibles au premier écran 390 × 844. Présentation et conseils dans une **grille Bootstrap 7/5 dès 992 px**, empilée et toujours visible sur mobile ; sans accordéon.
- Le sachet 100 g donne la priorité à l’achat à l’unité et présente les deux lots après les conseils. Le pot 250 g affiche « La grande cure » et un petit lien vers `/boutique/#duo-de-la-ferme`. Les Comprimés présentent « La pratique » et leurs conseils de prise, avec les liens habituels vers la Boutique. Les trois fiches indiquent près du prix « Livraison à domicile ou en Point Relais, calculée dans le panier. »
- Le correctif ERB `bd33714` applique `text-nowrap` aux suffixes **100 g** et **250 g** dans les H1. Les trois fiches ont été contrôlées à 390 et 1440 px, avec cinq tests d’intégration réussis (177 assertions). Le titre Spirathlon® tient sur une ligne aux deux largeurs malgré l’absence de ce balisage pour **110 g**.
- Une anomalie visuelle après fusion était causée par **des assets Propshaft précompilés périmés**, et non par le code de la refonte. Diagnostic/rétablissement local effectués. Avant de retoucher les styles, vérifier serveur Rails, environnement, manifeste et CSS réellement servi.

| Fiche validée | Route locale | Commits |
|---|---|---|
| Paillettes sachet 100 g | `/boutique/spiruline-paillettes-sachet-100g/` | `c2dd657` et `9a44f93` |
| Paillettes pot 250 g | `/boutique/spiruline-paillettes-pot-250g/` | `1cb77d5` |
| Comprimés 100 g | `/boutique/spiruline-comprimes-100g/` | `8834b56` |

**Chronologie vérifiée.** Refonte accueil `9d15589`, finitions `cb240d7`, fusion `1e9b0c1`, visuels lots `e206272`, lot fidélité `5042c15`, rédaction lot `0b5ccee`, puis les trois fiches ci-dessus et le correctif des H1 `bd33714`. Git indique **37 commits d’avance sur la référence locale `origin/preproduction`**. Aucun accès au remote ni déploiement pendant la mise à jour de la passation.

**Base locale vérifiée.** Les quatre SKU sont actifs dans `svlrails_development`. Les migrations `20261203180000` (sachet 100 g), `20261203193000` (pot 250 g) et `20261203200000` (comprimés) sont appliquées. Aucune migration locale en attente au moment du contrôle. La migration des comprimés fournit l’exemple récent d’une mise à jour éditoriale directe de deux champs sur un seul SKU.

## 4. Prochaine fiche à finaliser — Spirathlon®

**Revue en lecture seule achevée.** `/boutique/spirathlon-sachet-110g/` répond HTTP 200 et affiche un sachet de **110 g à 25 € TTC**. À 390 × 844 px, la photo mesure 348 px de haut. Le prix commence vers 751 px, le champ quantité vers 881 px et le bouton vers 941 px. Le prix est donc visible au premier écran et l’achat nécessite de défiler. La fiche répète la composition et affiche « Hors frais de livraison ». Elle ne présente en texte ni les conseils de prise ni le positionnement « La sportive ».

- Captures intégrales locales, de l’en-tête au pied de page, sans débordement horizontal ni ressource manquante. `tmp/revue-fiche-spirathlon/spirathlon-390.png` (390 × 1 971 px) et `tmp/revue-fiche-spirathlon/spirathlon-1440.png` (1 440 × 1 368 px).
- La photo produit indique « 5g/jour soit une pleine cuillère à café », « Bien agiter et refermer après usage » et « Produit artisanalement à Pernes-les-Fontaines ». « Performance, forme, récupération » figure sur l’étiquette photographiée. La page Composition décrit déjà le goût acidulé apporté par l’acérola.

**Pistes éditoriales à soumettre au producteur**

- Titre de section **« La sportive : ma spiruline associée à l'acérola »** ; production artisanale locale, acérola riche en vitamine C, goût acidulé, usage notamment sportif mais pas exclusif.
- Composition proposée : **100 g de spiruline + 10 g d'acérola titré à 18 % de vitamine C**, sans autre ingrédient.
- Conseils proposés : **5 g/jour**, environ une cuillère à café bien bombée ; **dissoudre** dans jus, yaourt ou compote ; l'acérola apporte une touche acidulée ; ne pas chauffer.
- Mise en page à discuter/valider : photo mobile ~271 px, achat au premier écran, mention de livraison harmonisée, grille 7/5 sur desktop, empilement mobile, pas de renvoi promotionnel superflu.

**Arbitrage avant rédaction finale.** La fiche, la base locale, le fichier catalogue et l’étiquette photographiée concordent sur **100 g de spiruline + 10 g d’acérola pour 110 g**, soit **90,91 % / 9,09 %**. Le brief de revue fournissait aussi le ratio **90 % / 10 %**. Avec un acérola titré à 18 %, la recette 100 + 10 donne théoriquement **1,64 % de vitamine C**, soit **environ 82 mg pour 5 g**. Le ratio 90/10 donne théoriquement **1,8 %**, soit **90 mg pour 5 g**. Les sources consultées ne donnent aucune mesure de la teneur du produit fini. Faire confirmer la recette effectivement fabriquée et les conseils à reprendre avant de figer les textes.

**Suite recommandée** : arbitrer ratio et texte, puis rédiger sur demande « PROMPT » un ticket Codex **ciblé** de finalisation de Spirathlon®, avec une migration éditoriale *minimale* pour les deux champs si nécessaire, captures 390/1440, tests ciblés, commit local, **sans push ni déploiement**.

## 5. État de préproduction et points ouverts

- Le dernier état Heroku **explicitement rapporté** : préproduction accessible publiquement pour revue, HTTP Basic désactivé ; checkout commercial **fermé** ; `/commande` en **403** ; administration protégée ; noindex/nofollow spécifique à l'hôte Heroku ; canonicals/sitemap tournés vers le domaine commercial ; contrôle rapporté en release **v53**. Réactiver le Basic existant se faisait historiquement par `RECIPE_ACCESS_ENABLED=true`. **Ces informations doivent être recontrôlées avant toute opération distante** ; aucun état Heroku de décembre plus récent n'a été vérifié ici.
- Domaine final encore sur l'ancien WordPress/Ionos dans le contexte connu ; **bascule DNS non confirmée**. Redirections des trois anciens produits, sitemap et pages principales avaient été testés sur Heroku ; ne pas en déduire une mise en production.
- **CGV/rétractation et emails** : travail avancé dans les tickets B10-E et audits ultérieurs, mais **version réellement publiée, coordonnées obligatoires, médiateur, et séquence finale d'emails à recontrôler**. Une revue mails a envisagé confirmation client après paiement avec CGV jointes + avis vendeur, suppression des notifications inutiles avant paiement ; ne pas traiter ce projet d'audit comme déjà entièrement déployé.
- **Sendcloud** : import Orders et consultation à la demande implémentés ; achat d'étiquette manuel. Reprise exacte du Point Relais dans l'interface Sendcloud après import **pas complètement prouvée sur une commande/étiquette réelle**.
- **Paiement live** : clés Stripe et webhook live avaient été configurés en novembre, mais **aucun paiement réel confirmé** dans le contexte disponible. Checkout fermé ; une recette de bout en bout autorisée restera nécessaire avant ouverture.
- **Catalogue prod / assets / mails** — Les quatre produits étaient initialement inactifs sur Heroku. Ils sont actifs dans la base de développement. Avant une opération distante, vérifier leur état sur l’app cible, les migrations éditoriales, le commit déployé et le `APP_HOST`.
- **Autres tâches futures** : bilan annuel de commandes/TVA/export simple ; lisibilité du back-office ; traçabilité des remboursements manuels ; vérification juridique/fiscale avant ouverture, sans sur-ingénierie.

## 6. Comment reprendre dans le nouveau fil

**Message à transmettre dans le nouveau fil**

> Les trois premières fiches produits, l’accueil et la Boutique sont validés localement. Le dépôt est sur `preproduction` au commit `bd33714`, et les trois migrations éditoriales sont appliquées en développement. La revue Spirathlon® est terminée en lecture seule. Reprenons par la confirmation de la recette et des conseils de prise, puis par la rédaction de « La sportive ». Attends que j’écrive **PROMPT** pour préparer le ticket Codex ciblé. Le prochain ticket est local, sans push ni déploiement.

Pour le prochain ticket Codex, les points d’entrée utiles sont `db/catalogue_21f.yml`, `app/views/products/show.html.erb`, `app/assets/stylesheets/site.css`, `db/migrate/20261203200000_update_comprimes_copy.rb` et `test/integration/products_test.rb`. Les étapes d’ouverture de la boutique restent à traiter séparément, selon les points ouverts ci-dessus.
