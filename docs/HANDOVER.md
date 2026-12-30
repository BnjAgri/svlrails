# Passation de SVL Rails — 30 décembre 2026

## CRO-03 — Validé et déployé sur Heroku v93

Sur `cro`, le hero affiche le prix du format de 100 g achetable le moins cher parmi les familles présentées et mène directement à `/boutique/`. La section historique `#boutique` réutilise les cartes CRO-02 pour les trois familles et le lot de quatre. Les éléments de confiance précèdent les contenus fatigue, douleurs et sport, puis le pied de page avec marché, revendeurs et contact. Boutique et Panier restent visibles avec le menu mobile fermé.

La recette locale a contrôlé les six largeurs de référence, dont la visibilité du prix, du bouton d’achat du hero et de la navigation à 320 × 640. Les tests ciblés passent avec 38 tests et 924 assertions. Ils couvrent les ancres, le prix dynamique, le panier mixte, les navigations Turbo et l’attribution Umami simulée de l’accueil et de la boutique. Le dernier rejeu complet sur le diff validé passe avec **792 tests Rails et 17 624 assertions** et **68 tests Chrome et 1 918 assertions**, sans échec. RuboCop ciblé et contrôle du diff réussis. [Captures avant/après](ARCHITECTURE.md#cro-03--accueil)

Les retouches de revue agrandissent le portrait sur ordinateur, laissent toute la largeur au titre sur mobile et mettent le lot de quatre en bandeau sur ordinateur. Sur ordinateur, le dropdown Bootstrap « La spiruline », Ma ferme et Blog sont centrés entre le logo et les accès Boutique, Panier et Compte. Sur mobile, le hamburger présente directement les cinq liens éditoriaux. Boutique, Compte et Panier restent visibles menu fermé. Ces accès et le hamburger se répartissent l’espace après le logo avec `flex-grow-1` et `justify-content-evenly` sur mobile. Le contrôle final passe aux six largeurs, dont 320 px menu fermé et ouvert. Le H1 de la page Ma ferme adopte le texte validé. Les captures finales emploient Merriweather et Poppins, chargées lors de la recette Chrome.

Le propriétaire a autorisé le déploiement le 30 décembre. Le SHA `2589cd8270603a3728a97557aab997e86615a53c` a été intégré en avance rapide et publié sur `master`, puis déployé au même SHA sur `svl-rails`. La release **v93** est réussie, créée le **30 décembre 2026 à 15 h 14 min 00 s (Europe/Paris)**. `web.1` Basic est actif. L’accueil, `/up`, `/boutique/`, `/questions/`, `/ferme-local/` et `/cart` répondent en HTTP 200.

Chrome a vérifié le menu desktop au clavier, le hamburger à 320 px, le prix du hero, le CTA Turbo, la boutique et les ajouts directs dans un panier éphémère. Le Duo ajouté depuis la boutique affiche 79 € de produits. Le lot de quatre ajouté depuis l’accueil affiche 66 € livré à domicile. Les événements `home_shop_view`, `home_shop_click`, `view_shop` et les ajouts avec les sources `home` et `shop` ont été interceptés dans Chrome, sans envoi à Umami Cloud.

Reprendre sur `cro`, synchronisée avec `master` au commit documentaire publié après recette. Heroku reste au SHA applicatif de v93. Le 3 janvier, analyser les métriques INFRA-01 en tenant compte du changement de release. CRO-04 reste à démarrer.

## INFRA-01 — Activé sur v92, suivi poursuivi sur v93

Le propriétaire a confirmé que le démarrage de Ruby n’active pas YJIT explicitement. Le SHA publié `ef00cf91eab9fe339c576aaae61ddc3207ada9c3`, qui fixe `config.yjit = false` en production, a été déployé sur `svl-rails` en **v92**, le **30 décembre 2026 à 14 h 24 min 58 s (Europe/Paris)**. La release est réussie, le SHA Git Heroku concorde et `web.1` Basic est actif. L’accueil, `/up`, `/boutique/`, `/questions/` et `/cart` répondent en HTTP 200.

Le démarrage local en mode production confirme la valeur Rails à `false`. Le Ruby local est compilé sans YJIT. En production, la désactivation est attendue d’après la configuration publiée et la confirmation du propriétaire. L’état de YJIT dans le processus et l’exécution des jobs Solid Queue n’ont pas pu être mesurés directement. Puma et Solid Queue gardent leur configuration. Les suites locales finales passent avec 792 tests Rails et 68 tests Chrome. Le premier passage Rails avait un échec isolé sur l’expiration de la limitation de connexions, absent au rejeu complet.

Avant le déploiement de v93, les logs système de `web.1` sous v92 ont livré **130 échantillons** du 30 décembre de **14 h 25 min 39 s à 15 h 12 min 55 s (Europe/Paris)**. Mémoire moyenne **365,59 Mo**, maximum **389,04 Mo**, swap maximal **0 Mo**, **0 R14 observé** dans le relevé. Cette fenêtre partielle est à conserver séparément. La référence communiquée sur 24 h sous v91 était de **527 Mo** en moyenne, **588 Mo** au maximum et jusqu’à **environ 70 Mo** de swap, avec des R14 récurrents. [Métriques système Heroku](https://devcenter.heroku.com/articles/log-runtime-metrics#memory-swap)

Comparer les métriques le **3 janvier 2027**, avec des fenêtres identifiées par release et sans agréger v92 et v93. Le déploiement a interrompu la fenêtre initiale de 24 h sous v92. La configuration INFRA-01 est conservée dans v93. Le nombre exact de R14, le p95 HTTP et les indicateurs historiques de Solid Queue restent indisponibles pour v91. Consigner les mesures accessibles. [Mesures et retour arrière](DECISIONS.md#infra-01--essai-sans-yjit)

## CRO-02 — Validé et déployé sur Heroku v91

Les retouches de CRO-02 distinguent le prix TTC, la comparaison avec l’achat à l’unité, l’économie, le prix aux 100 g et les conditions de port. Elles conservent le fond vert du lot économique et renforcent la lisibilité des durées de cure. Chrome a contrôlé les quatre offres à 320, 375, 390, 768, 1 024 et 1 440 px avec les assets servis par Rails et des polices de repli. À 320 × 640, le premier prix est visible et le premier bouton se termine à 623 px. [Boutique et captures avant/après](ARCHITECTURE.md#cro-02--boutique)

Le propriétaire a validé le critère de quantité existant pour le lot économique. Le panier et le devis appliquent le port offert en Point Relais, en Locker et à domicile lorsque le panier contient exactement quatre sachets de paillettes 100 g, y compris avec d’autres références. Le calcul utilise la ligne produit existante. Les CGV v8, la FAQ et les textes d’offre précisent la même règle. [Arbitrage](DECISIONS.md#livraison-et-calcul-commercial)

Le panier mixte de quatre sachets et d’un pot revient à 105,50 €, port compris dans les trois modes, du devis à la requête Stripe simulée. Les tests vérifient le retour au barème à cinq sachets, ainsi qu’après retrait des sachets. Les suites complètes sur base isolée passent avec **792 tests Rails et 17 625 assertions** et **68 tests système et 2 008 assertions**. La recette visuelle totalise 45 assertions. RuboCop ciblé et contrôle du diff réussis.

La boutique et la FAQ indiquent désormais la durée de conservation après récolte et la provenance de la dernière saison. La reprise de cette information sur les fiches est prévue dans [CRO-04](ROADMAP.md#campagne-doptimisation-commerciale). La recette ciblée passe avec 21 tests Rails et 3 tests Chrome, dont le contrôle de la boutique aux six largeurs. La FAQ commence par la conservation, illustrée d’un calendrier « 2 ans ». Les sept questions alternent texte et illustration, le hero affiche « Tout savoir sur ma spiruline » avec sa typographie Caveat, sa grille et son illustration et les réponses sur la conservation et les visites situent la saison d’avril à fin septembre. La FAQ a été vérifiée sous Chrome à 390, 768, 1 200 et 1 440 px avec 2 tests système et 242 assertions. Les 2 tests d’intégration passent avec 98 assertions.

Le propriétaire a validé CRO-02. Le SHA `7c9b4860fa35729946461fc20830e14e00ed50ab`, intégré en avance rapide et publié sur `master`, est le SHA exact déployé sur `svl-rails`. La release **v91** est réussie. L’accueil, `/up`, `/boutique/`, `/questions/` et `/cart` répondent en HTTP 200. Chrome a vérifié les sept actions d’achat, les prix des quatre offres, la mention de conservation, l’accroche et l’ordre de la FAQ. Dans un panier éphémère, quatre sachets et un pot reviennent à **105,50 € produits et livraison comprise** à domicile ou en Point Relais / Locker. La recette de production s’est arrêtée au panier. [Déploiement Git Heroku](https://devcenter.heroku.com/articles/git#deploy-your-code)

Reprendre sur `cro`, synchronisée avec `master`, pour CRO-03. Les deux branches reçoivent ce relevé documentaire sur GitHub. La release v91 reste le point de départ en production.

## CRO-01 — Instrumentation Umami en production

Instrumenté sur `master` à partir de la référence CRO-00 publiée dans `33096a1`. Chrome confirme une seule page vue par nouvelle navigation Turbo et l’absence de renvoi lors des retours, avances et rafraîchissements testés. La recette couvre l’ajout unitaire et le lot depuis une fiche, les soumissions invalides, le devis de retrait, l’exclusion du navigateur du propriétaire et la confirmation de paiement Stripe sans retour client. **117 tests et 2 258 assertions réussis** avec Umami intercepté, Stripe et Sendcloud simulés. RuboCop ciblé et contrôle du diff réussis.

`begin_payment` et `purchase` sont des volumes serveur distincts de l’entonnoir navigateur. Les ventes payées vérifiées dans Rails font foi. [Événements](ARCHITECTURE.md#événements-cro-01) · [Entonnoirs](ARCHITECTURE.md#entonnoirs-et-exclusion-du-propriétaire)

Déploiement Git sur `svl-rails` confirmé par Heroku en **v90**, au SHA `17ea7f83ac74d47f634f007897ac75b286028272`, identique à la référence relue sur GitHub puis sur Heroku. L’accueil, `/up`, `/boutique/` et `/cart` répondent en HTTP 200. Le propriétaire confirme avoir observé `view_shop` dans Umami Cloud après le déploiement. [Déploiement Git Heroku](https://devcenter.heroku.com/articles/git#deploy-your-code)

## CRO-00 — Référence du 29 décembre 2026

Audit sur le commit `70af1c5` de `master`, avec recette Chrome à 375 et 1 440 px sur une copie locale et une base temporaire. 97 tests et 1 880 assertions passent. L’audit consigne les règles de prix et de port, le comportement Umami sur Turbo, les données structurées et les points à vérifier avant les optimisations. La référence de trafic et de ventes en production reste à établir. Ce ticket livre uniquement la documentation et les captures. Les modifications antérieures de CRO-01 restent dans le répertoire de travail pour reprise après validation de la référence. [Audit et captures](ARCHITECTURE.md#cro-00--audit-initial-et-référence) · [Campagne](ROADMAP.md#campagne-doptimisation-commerciale)

## Dernière recette locale

Le fond gris chaud `#f4f8e8` de l’accueil remplace le vert anis sur « Comment la consommer », « Ma ferme », « Questions » et « Composition ». Les fonds et les raccords avec les bandeaux ont été vérifiés dans Chrome à 390 et 1 440 px avec le CSS servi par Rails. Les tests du gabarit public passent avec 163 assertions sur 3 tests. Le changement est local.

## Production

Le propriétaire confirme le push Heroku du ticket livraison. Le commit correspondant dans le dépôt local est `88877766b96228229a9a38588ef0e65ffb43a465`. Le propriétaire confirme les tarifs de livraison en production. [Ticket livraison](ROADMAP.md#1-livraison-et-argumentaire-commercial)

Le checkout est ouvert depuis la bascule WordPress vers Rails du 12 décembre, selon le dernier état consigné. Le filtre antispam du contact et le lien de suivi Sendcloud dans la fiche admin ont été déployés le 22 décembre. [Historique dans Git](https://github.com/BnjAgri/svlrails/blob/88877766b96228229a9a38588ef0e65ffb43a465/docs/HANDOVER.md)

## Reprise

**Webhook Sendcloud.** Le propriétaire confirme l’activation et le succès du test de connexion. La recette du premier scan transporteur réel reste à effectuer. [Procédure](SENDCLOUD_WEBHOOK.md)

**Back-office Clients.** Ticket validé avec les dernières retouches. Recette locale de 26 tests et 307 assertions. Fiche client et référence de commande Rails contrôlées dans Chrome à 390 et 1 440 px avec des données fictives. Le ticket suivant est désormais déployé. [Bilan annuel](#déploiement-et-recette-du-bilan-annuel) [Priorités](ROADMAP.md)

Le propriétaire confirme la recette réelle de la chaîne de commande, les tarifs de livraison et l’activation d’Umami Cloud avec réception de pages vues et d’ajouts au panier. Le précédent contrôle technique a vérifié que la release Heroku `v82` réutilise le slug de `v81`, déployé depuis `10853c8`. La recette emails n’a relu ni les commandes réelles ni les données Umami.

**Emails transactionnels.** Sur `emails`, maquette validée par le propriétaire. Layout commun appliqué aux emails Devise de confirmation et de réinitialisation, ainsi qu’aux confirmations et accusés clients concernés. Recette locale de 38 tests et 633 assertions, 14 captures Chrome, aucun envoi réel. Diff et présentation validés par le propriétaire. Signature finale « Benjamin, artisan spirulinier », vérifiée en HTML et en texte lors du rejeu de 19 tests mailers et 388 assertions. Le propriétaire a validé le commit `aa86580` et autorisé sa publication et son déploiement. La recette de production se limite aux vérifications sans envoi. Prochain chantier : webhook Sendcloud et confirmation d’expédition automatique. L’expédition reste réservée au ticket Sendcloud avec l’intitulé « Votre spiruline est en route ! ». [Inventaire et présentation](EMAILS_TRANSACTIONNELS.md)

- Le devis Locker signalé le 12 décembre sur Chrome Android en 5G reste à diagnostiquer. Lors d’un rejeu autorisé, s’arrêter au devis et relever l’heure, le statut, l’identifiant de requête et le motif technique disponible. [Relevé de l’incident](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#devis-locker-signalé-le-12-décembre-vers-20-h-04)
- Les rotations des identifiants de production sont consignées. La révocation des identifiants locaux exposés reste à confirmer par un relevé de noms et de statuts. [Suivi de l’incident](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md#incident-dexposition-des-variables-de-production-du-12-décembre)

## Bilan annuel — étude locale du 25 décembre 2026

Branche `annual-report` depuis `8a8ba6d`. Le commit éditorial `e83d9d6` est conservé sur `master`. Heroku `v87` demeure le point de départ annoncé, sans nouvelle vérification distante.

Page admin annuelle, agrégats mensuels et CSV implémentés localement. Les opérations sont rapprochées par PaymentIntent avec `Order.verified_sales`, en conservant les montants historiques. Les dates viennent des mouvements du solde Stripe. Le propriétaire a validé le TTC exact et la ventilation HT, TVA et port indisponible des remboursements partiels. Le bilan signale les opérations non rapprochées, les données manquantes et la limite historique de 2026. [Règles et permissions](DECISIONS.md#bilan-annuel)

Recette locale avec Stripe simulé — 19 tests fonctionnels et d’intégration, 162 assertions, plus 1 test Chrome et 10 assertions. Vérifications ordinateur à 1 440 px et smartphone à 390 px avec les assets servis par Rails. Captures dans `tmp/annual-report/`, diff complet dans `tmp/annual-report/diff-complet.patch`. RuboCop ciblé et `git diff --check` passent. Le premier lancement des tests a rencontré la restriction du socket PostgreSQL du sandbox, résolue par une exécution locale autorisée. Chrome a également été relancé avec les binaires installés et Selenium hors ligne.

Le propriétaire a validé le diff et les captures, puis la publication et le déploiement. Le CSV relit les données au téléchargement, ce qui peut refléter un changement Stripe intervenu depuis l’affichage.

Corrections avant validation — filtre WordPress à la date civile de bascule, clé restreinte dédiée et alertes de litige, contrepassation et échec de remboursement. Recette ciblée avec Stripe simulé, 22 tests et 180 assertions réussis. Diff correctif dans `tmp/annual-report/diff-correctif.patch`. [Configuration Stripe et Heroku](DECISIONS.md#configurer-la-clé-du-bilan-après-validation)

### Qualification Stripe et Heroku avant déploiement

Le contrôle local au processus Heroku de `svl-rails` a renvoyé `true` pour la présence de `STRIPE_REPORT_SECRET_KEY`. Les trois permissions de lecture déclarées par le propriétaire sont Balance, Charges and Refunds et Payment Disputes. Le code liste les mouvements sans `expand[]=data.source` et lit individuellement les sources nécessaires avec ces permissions.

Recette réelle 2026 dans un dyno ponctuel, avec une transaction PostgreSQL en lecture seule et une sortie agrégée. La liste Stripe des mouvements, la lecture individuelle des charges et la liste des remboursements ont abouti. Deux encaissements rapprochés, zéro écart TTC ou port avec Rails et aucune alerte. Montants vérifiés — 76,12 € HT, 4,18 € de TVA, 80,30 € TTC dont 12,80 € de port. Aucun remboursement retenu. Le net de 80,30 € concorde avec les douze mois et les deux lignes du CSV. Aucun litige ou remboursement dans les mouvements contrôlés pour qualifier la lecture unitaire de ces objets en production.

Recette finale locale avec Stripe simulé — 23 tests et 181 assertions, dont les lectures unitaires de remboursements et de litiges. RuboCop ciblé et contrôle du diff réussis. Aucun secret ni donnée client dans les résultats. Aucune écriture Stripe, transaction réelle, modification de configuration ou opération de déploiement. Le propriétaire a ensuite validé le ticket.

### Déploiement et recette du bilan annuel

La release Heroku **v89** de `svl-rails` est active et réussie. Heroku indique le préfixe `91b58763`, correspondant au SHA exact `91b58763ea144529312419bd731eab2ec4d7822a` poussé après publication sur GitHub. Le commit éditorial `e83d9d6` figure dans son historique. La variable de métadonnées du dyno n’a pas corroboré le SHA complet.

Le domaine public et `/up` répondent en HTTP 200. Sans session, le bilan redirige vers la connexion et le CSV répond en HTTP 401. Dans un dyno ponctuel de la release active, une identité admin fictive injectée dans le processus de recette et une transaction PostgreSQL en lecture seule ont permis de vérifier le HTML et le CSV. Ils répondent en HTTP 200 et concordent à **80,30 € nets** pour deux lignes CSV. Le contrôle a uniquement restitué ces résultats agrégés.

Restent à vérifier sur des opérations réelles les remboursements et litiges Stripe ainsi que le premier scan Sendcloud. Ce relevé de recette est publié dans un commit documentaire après le déploiement.
