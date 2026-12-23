# Feuille de route de SVL Rails

Les ventes en ligne sont très faibles depuis la migration WordPress vers Rails du 12 décembre 2026. La priorité est de rendre la livraison plus attractive, puis de mesurer où les visiteurs quittent le parcours d’achat. L’[état de reprise](HANDOVER.md) porte les constats et leurs dates. Les [décisions](DECISIONS.md) cadrent les changements.

## Prochains tickets commerciaux

### 1. Livraison et argumentaire commercial

**Implémenté et recetté en local, en attente de publication.** Le barème, les estimations panier, la mise en avant du retrait, la FAQ illustrée et les CGV v7 sont intégrés dans le même commit. [Recette](HANDOVER.md#reprise-commerciale-du-23-décembre)

- Abaisser le tarif TTC à domicile de 8,90 € à 5,90 € et celui du Point Relais et du Locker de 3,90 € à 3,50 €. Le Point Relais et le Locker restent offerts dès 60 € de produits après remise. Conserver les prix des produits et les offres en vigueur. Le lot fidélité de quatre sachets de paillettes 100 g reste à 66 €, port compris dans les trois modes s’il constitue toute la commande. Dans un panier mixte, le lot garde son prix et le barème habituel s’applique au port. [Règles actuelles du lot et de la livraison](DECISIONS.md#livraison-et-calcul-commercial)
- Afficher les tarifs et les conditions de gratuité dès la boutique. Présenter dans le panier les totaux TTC estimés après remise pour chaque mode, à partir du barème existant. Au checkout, mettre en valeur le Point Relais et le Locker et conserver la confirmation du total par le devis Rails.
- Expliquer le choix de Mondial Relay dans la FAQ et y renvoyer depuis la boutique. Mettre en avant la souplesse des horaires selon le point choisi, les économies et la simplicité du retrait. Harmoniser les tarifs et mentions sur le site, notamment dans les fiches produits, la FAQ et les CGV applicables aux nouvelles commandes. Préserver les CGV déjà acceptées et l’historique.

**Résultat attendu.** Sur mobile et ordinateur, les tarifs annoncés en boutique, les estimations du panier, les devis du checkout et le montant transmis à Stripe en recette concordent pour les trois modes. Vérifier les paniers sous le seuil et au seuil après remise, le lot seul et le panier mixte. Maintenir le checkout ouvert en production.

### 2. Mesure d’audience et analyse de la conversion

- Partir des données agrégées déjà accessibles dans le périmètre autorisé, notamment les commandes payées dans Rails, les signaux techniques existants et, si disponible, le trafic issu de la recherche dans Search Console. Relever les étapes que ces sources ne permettent pas de mesurer avant de soumettre au propriétaire l’intérêt d’un essai léger et temporaire de Google Analytics 4 (GA4).
- Prévoir de mesurer les sources de trafic, les consultations de produits, les ajouts au panier, les accès au checkout, les choix confirmés de livraison par mode et les paiements confirmés. Si GA4 est retenu, étudier les événements e-commerce officiels `view_item`, `add_to_cart`, `begin_checkout`, `add_shipping_info` et `purchase`. Prendre les paiements confirmés dans Rails comme référence pour le total des ventes. Examiner les signaux techniques disponibles pour distinguer abandons et échecs de devis, de sélection de livraison ou de paiement. [Événements e-commerce GA4](https://developers.google.com/analytics/devguides/collection/ga4/ecommerce)
- Pour l’essai GA4, prévoir un consentement préalable, libre, éclairé, spécifique et exprimé par une action positive. Présenter la finalité et les destinataires, permettre un refus aussi simple que l’acceptation et un retrait à tout moment. Étudier le mode de consentement de base pour que la balise et les envois restent bloqués tant que le visiteur n’a pas accepté, ainsi qu’après retrait. Le choix reste facultatif et le checkout accessible dans tous les cas. La CNIL exige le « consentement préalable de l’internaute » pour les traceurs soumis au consentement. [Règles de la CNIL](https://www.cnil.fr/fr/cookies-et-autres-traceurs/que-dit-la-loi) · [Mise en conformité selon la CNIL](https://www.cnil.fr/fr/cookies-et-autres-traceurs/regles/cookies/comment-mettre-mon-site-web-en-conformite) · [Mode de consentement de base de Google](https://developers.google.com/tag-platform/security/concepts/consent-mode#basic_consent_mode)
- Limiter les données collectées à la mesure demandée, sans usage publicitaire. Exclure les coordonnées client, les identifiants de compte ou de commande, les références Stripe et les URL privées ou paramètres sensibles. Définir la durée de conservation et l’arrêt de la collecte avant l’activation. Soumettre tout nouveau contrôle, service ou dépendance au propriétaire avec le besoin concret et la limite de l’existant. [Données à exclure de Google Analytics](https://support.google.com/analytics/answer/6366371)

**Résultat attendu.** Documenter la décision sur GA4 et le périmètre de mesure retenu. Après deux semaines de mesure, puis après un mois, présenter les volumes par étape, les ruptures observées, les échecs techniques confirmés et les limites liées au faible trafic et à la part des visiteurs qui consentent.

## Chantiers de contenu

### Page Composition — réorganisation validée en local

La page présente l’introduction, la composition nutritionnelle, la production à la ferme puis Spirathlon®. Les actions de production mènent à la boutique, à la page Consommation et à la ferme. L’encart Spirathlon® reçoit les liens de l’accueil et de Consommation et reprend la recette de la fiche. [Recette et captures](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L359)

### Présentation de Spirathlon® — recette locale des trois emplacements

L’accueil mène à l’encart Composition, qui explique l’association, affiche le format et le prix du catalogue et mène à la fiche produit. La boutique montre le repère de vitamine C et conserve l’ajout au panier. Rapprocher la teneur de vitamine C de l’étiquetage avant publication. [Recette et captures](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L367)

### « Mes commandes » — recette locale terminée le 9 décembre

L’audit `6d024f7` a relevé les limites de rattachement et de reprise. `d265710` implémente ces parcours et `60a128e` corrige l’accès depuis la navbar. La recette du 9 décembre confirme le rattachement d’une seule commande après achat invité Stripe test, depuis un autre navigateur et après vérification de l’e-mail. Le panier, la saisie et le choix de livraison reprennent après connexion. Le banc confirme le dernier domicile proposé, la vérification et la confirmation de l’ancien point, l’enregistrement de l’adresse sur accord et le libellé corrigé de la première vérification du domicile. [Résultats de recette](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L397)

Rejouer après déploiement autorisé la vérification de l’ancien point auprès de Sendcloud, la remise des messages Devise et du reçu et l’hôte de leurs liens. La revue du 11 décembre confirme la fermeture du checkout Heroku.

### Renouveler une commande depuis l’historique — validé en local

« Renouveler cette commande » ajoute au panier en cours les articles disponibles d’une commande payée du compte. Les références communes cumulent leurs quantités dans la limite habituelle. Le panier affiche les prix et offres du jour, les changements de prix unitaire et les quantités écartées. Le client peut ajuster le panier avant de poursuivre le checkout. [Recette](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L391)

### Consentement newsletter et export des abonnements actifs — validés en local

Le suivi de paiement confirmé propose l’inscription facultative en invité et avec un compte. L’accord est conservé par adresse, le retrait demande une confirmation sans compte, et le back-office exporte les abonnements actifs avec leur lien individuel. Prévoir la migration et vérifier l’hôte des liens de l’export lors de la recette de préouverture autorisée. [Recette](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L381)

### Blog historique — publications et redirections vérifiées en local

`f7fab77` publie Trail et Cyclisme à leur date historique avec les attributions validées. Leurs anciennes URL redirigent en 301 vers leurs fiches, et « Dans les médias... » garde son URL historique. Les deux anciennes entrées des revendeurs mènent à `/points-de-vente/`. **Publier « Protéines, que vous apporte vraiment la spiruline ? » avec son texte historique intégral et la date du 21 janvier 2022.** Le 11 décembre, la recette locale du candidat confirme sa présence dans le blog et le sitemap, sa fiche en 200 et les 301 directes depuis le permalien WordPress et `/?p=2107`. Rejouer ces contrôles après déploiement. [Verdicts et relevé HTTP](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L434) · [Migration](../db/migrate/20261208181000_publish_wordpress_protein_article.rb) · [Snapshot](../db/blog_wordpress_2026_10_08.json)

### Valider les points de vente et la carte Mapbox

Le 11 décembre, `/points-de-vente/` affiche les sept revendeurs confirmés. Les données de la carte contiennent huit repères, marché compris. [Page Rails](../app/views/stockists/index.html.erb) · [Liste confirmée](../db/stockists_confirmed.yml) · [Revue Heroku](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L273)

Faire confirmer avec le propriétaire les points toujours actifs, les adresses et les coordonnées. Vérifier sur mobile et ordinateur que chaque repère correspond à la bonne fiche et que les itinéraires sont utilisables. Tester la carte chargée, absente et en échec de chargement, avec la liste et ses liens toujours consultables. Rejouer les deux redirections historiques sur le candidat. Sur `v54`, `/2420-2/` redirige vers les points de vente et `/?p=2420` sert encore l’accueil. [Comportement prévu](ARCHITECTURE.md#vitrine-blog-et-continuité-wordpress)

## Dossier de la mise en ligne du 12 décembre

Les sections 1 à 4 conservent les étapes de préouverture et les preuves de bascule. Les mentions d’un checkout fermé sont des constats ou consignes de cette période. La passation indique l’état de production et les vérifications encore ouvertes. [Production](HANDOVER.md#production)

## 1. Revue de préouverture Heroku en lecture seule

La revue confirme `v54` sur `6bf7f817e2659091c06e03df6c70097fc4093f2e`, la vitrine accessible, les quatre SKU visibles et `/commande` en HTTP 403. Le candidat local `preproduction` à `c53f22b2ccbc04a5ff0e20f2cb18d776065db2e7` contient les corrections A à D. Six migrations restent à appliquer. Le rôle administrateur de Benjamin est vérifié et sa confirmation par e-mail attend Devise sur la cible. La dernière sauvegarde réussie est `a044` et la release de repli du prochain déploiement est `v54`. [Constats et migrations](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L273)

La configuration Heroku est relevée pour Stripe, Sendcloud, Gmail, Solid Queue et les hôtes. Le routeur a masqué la requête fictive sur la release active. Les preuves de remise des emails, du parcours de paiement, de livraison et d’expédition restent à produire sur le candidat. Le verdict d’ouverture reste **NO-GO**. [Recette du candidat](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L300)

## 2. Régler les points d’ouverture confirmés

**Terminé — Mise à niveau et recette de la vitrine Heroku.** La dernière release déployée et vérifiée au 4 décembre est `v54` sur `6bf7f81`. Les quatre migrations éditoriales, les fiches et le lot fidélité ont été vérifiés. Le checkout reste fermé. [Compte rendu du déploiement](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L562)

1. **Terminé en local —** Aperçu livraison vérifié pour le domicile, le Point Relais et le Locker avec intégrations simulées. L’éligibilité a ensuite été vérifiée avec Sendcloud réel. La préparation de l’expédition reste dans la recette commerciale. [Recette locale](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L555)
2. **Terminé en local —** Panier refait pour mobile et ordinateur. La redirection après ajout est conservée, « Ajouter d’autres produits » rejoint le bloc « Commander » et le badge Panier affiche le total des unités, visible sur mobile et masqué à zéro. [Recette du panier](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L547)
3. **Terminé en local —** Les coordonnées, la livraison, le total et les CGV tiennent sur une seule page avant Stripe. Benjamin a validé le widget officiel Sendcloud. Le Locker, le Point Relais et le domicile ont passé les contrôles d’éligibilité Sendcloud avec l’expéditeur SVL, et Rails a affiché les récapitulatifs et les montants attendus. [Passation](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L533)
4. **Finaliser les CGV et vérifier la rétractation.** Préparer des CGV courtes en français courant, le formulaire type en annexe et l’encadré officiel des garanties. Vérifier la version acceptée et jointe au mail de confirmation, le lien et le parcours de rétractation en ligne ainsi que son accusé de réception. Reprendre la clause de non-retrait déjà validée. La réexpédition se fait à la demande du client et au coût réel du nouvel envoi, sans supplément si l’erreur vient de SVL ou du transporteur. Valider aussi les coordonnées du vendeur, la médiation, le traitement fiscal et la cohérence du texte avec le port compris du lot fidélité. [CGV v5, article 4](../config/sales_terms/b10-e2-2026-11-18-v5.txt)
5. Vérifier avec le propriétaire les références et textes à publier. Reprendre les preuves datées disponibles pour Stripe, Sendcloud, les emails et les sauvegardes et compléter les vérifications manquantes.
6. Valider le candidat et les prérequis du déploiement, puis reprendre sous autorisation le schéma, la confirmation administrateur, Solid Cache et le routeur avant la commande contrôlée. Rejouer Consommation, FAQ et CGV sur mobile et ordinateur avec les textes et liens validés. [Ordre de recette](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L300)

**Résultat attendu** — Cible de recette prête, catalogue et conditions validés, parcours de paiement, notifications et expédition configurés pour le périmètre autorisé. [Règles de livraison et de TVA](DECISIONS.md#livraison-et-calcul-commercial) · [Contrat et demandes clients](ARCHITECTURE.md#emails-demandes-clients-et-administration)

### Back-office — recette locale du 11 décembre

Pagination et statuts des commandes, suppression des points de vente et intertitres des articles prêts pour relecture avant commit. Rejouer ces trois parcours sur le candidat lors de la recette autorisée. [Passation](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L319)

### Audit de sécurité avant ouverture

Ruby 3.3.14 est verrouillé et Brakeman 8.1.1 ne signale plus la CVE-2026-132825 en local. Obtenir une CI verte sur le commit candidat avant fusion et vérifier la version Ruby du build Heroku au déploiement autorisé. [Mise à jour de Ruby](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L219) · [Avis Ruby](https://www.ruby-lang.org/en/news/2026/11/18/multiple-vulnerabilities-in-regexp-and-string/)

Bundler Audit passe en local avec la base d’avis actualisée après les mises à jour ciblées de Rails et des dépendances concernées. Rejouer l’audit dans GitHub Actions sur le candidat publié avant fusion et déploiement. [Mises à jour de sécurité de la PR 30](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L235)

L’audit local du 9 décembre 2026 a couvert les soumissions publiques, Turbo et Stimulus, « Mes commandes », le checkout, le webhook Stripe, la newsletter et le back-office sur `59a1d13f8df22655c8f20c58713d0059ed867eb2`. Le verdict d’ouverture reste **NO-GO** tant que les écarts bloquants et les contrôles de la cible attendent leur validation.

1. **Accès et checkout, écarts A, B et C.** Recette locale validée dans `251cff8`. Après déploiement, vérifier la confirmation Devise, la reprise de livraison, le cache PostgreSQL et un seuil HTTP 429. La preuve du cumul entre dynos attend une recette avec deux dynos web. Rejouer le masquage du routeur sur le retour Stripe et vérifier le filtrage Rails. [Seuils et preuve locale](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L327)
2. **Blocage d’expédition avant remboursement, écart D.** Recette locale validée dans `c53f22b`. Vérifier sur la cible la migration et le refus de transmission Sendcloud sur une commande payée bloquée. Bloquer dans Rails, vérifier Sendcloud si nécessaire et rembourser manuellement dans Stripe. [Procédure opérateur](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L349)
3. **Réservations promotionnelles abandonnées, écart E.** Garder les codes à quota ou à usage unique hors de ce lot. Recetter la libération après rapprochement du paiement avant de mettre ces codes en service.

## 3. Recetter la commande de bout en bout

Les jalons locaux servent de référence pour la recette réelle.

- **Stripe Checkout test (`c43d6b9`).** Le total de 37,90 € TTC concorde dans Rails et Stripe. Paiement direct, retour et reprise après abandon validés. Webhook signé traité et rejeu couvert sans doublon. Les notifications ont été simulées. [Recette Stripe](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L523)
- **Sendcloud Orders API v3 (`d0ea037`).** Deux commandes fictives payées via Stripe test ont été importées depuis le back-office local. Le détail Sendcloud confirme les identifiants du Point Relais et du Locker choisis dans Rails, et la recherche d’expéditions retourne zéro colis rattaché. [Recette Sendcloud Orders](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L510)
- **Interfaces françaises (`272ddf6`, `a7b4e94`).** Rails et Stripe Checkout test ont été vérifiés en français dans Chrome réglé en anglais. Le widget Point Relais et Locker fonctionne sur mobile et ordinateur. Les limites de traduction et de contrôle vendeur restent suivies ci-dessous. [Recette Rails et Stripe](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L499) · [Recette du widget](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L476)

Les essais Heroku des commandes n° 34 et n° 35 prouvent le devis, puis l’arrivée sur Stripe live sans encaissement. Le Locker est couvert par la qualification Sendcloud, le devis local et l’import de recette. Les paiements de vérification éventuels passent par le banc Stripe test. Sur Heroku, la première vraie vente servira à rapprocher le paiement, le webhook signé, le retour, le suivi, les e-mails client et vendeur, puis l’import Sendcloud et le point repris. Le texte et la présentation du mail de confirmation restent un chantier éditorial distinct. [Reprise du 12 décembre](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L174)

**Checkout Heroku.** Vérifier `COMMERCIAL_CHECKOUT_ENABLED` en lecture seule. Cesser les ouvertures et fermetures temporaires pour les tests. Chaque changement de configuration redémarre le dyno. Activer le checkout une seule fois après la bascule DNS, les vérifications du domaine final et le feu vert du propriétaire. La fermeture reste une mesure de repli. [Configuration Heroku](https://devcenter.heroku.com/articles/config-vars)

## 4. Préparer la bascule du domaine et l’ouverture du checkout

L’ouverture a été réalisée le 12 décembre sur `v76`. La boutique, le panier invité et l’accès à `/commande` depuis **Commander** sont vérifiés sur le domaine final. Le prochain contrôle porte sur le paiement, le webhook signé, les e-mails et l’import Sendcloud lors de la première vente réelle. [Relevé d’ouverture](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L82)

Le diff local attend la relecture avant déploiement. Il regroupe le retrait des annonces de préouverture et les CGV v6, avec l’article 5 révisé et l’accès à la rétractation depuis les CGV et la page de contact. [Recette des CGV](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L59) · [Retrait des annonces](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L65)

**Ordre des opérations**

1. Figer le SHA de bascule sur `master`, le publier sur GitHub si nécessaire et le vérifier sur Heroku, checkout fermé. La fiche admin peut suivre si elle attend validation. Si elle entre dans le candidat, contrôler son rendu sur les n° 34 et 35 après déploiement. Vérifier la vitrine et la PWA sur l’hôte de recette. Pour tout rejeu d’achat en navigateur ou dans la PWA, utiliser le banc Stripe test. [État du candidat](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L174)
2. Après accord pour la préparation du domaine, rattacher `www.spiruline-ventoux-luberon.fr` à `svl-rails` et relever sa cible DNS. Qualifier la méthode TLS et le délai éventuel d’émission ACM après pointage. Sauvegarder l’affectation WordPress et le relevé Ionos de repli. Confirmer dans Stripe l’état des sessions déjà émises sur l’ancien hôte et l’URL de la destination live avant un changement d’hôte. [Domaines Heroku](https://devcenter.heroku.com/articles/custom-domains) · [ACM](https://devcenter.heroku.com/articles/automated-certificate-management)
3. Après le feu vert DNS, remplacer les enregistrements web de `www` par le CNAME attribué à ce nom et conserver le domaine nu sur sa redirection Ionos actuelle. Coordonner `APP_HOST=www.spiruline-ventoux-luberon.fr` avec le basculement du webhook live dès que le nouvel hôte est joignable en HTTPS. Les retours des sessions déjà émises gardent leur URL de recette. Assurer leur traitement avant de retirer cet hôte. [CNAME Ionos](https://www.ionos.fr/assistance/domaines/configurer-des-enregistrements-cname-pour-des-sous-domaines/configurer-un-enregistrement-cname-pour-un-sous-domaine-existant/) · [Mise à jour de la destination Stripe](https://docs.stripe.com/api/webhook_endpoints/update)
4. Sur le domaine final, vérifier DNS, HTTPS, redirection du domaine nu, boutique, routes historiques, canonical, sitemap et indexation. Vérifier l’installation de la PWA depuis `www`, les hôtes des liens d’e-mails et des retours Stripe ainsi que la destination live, son activation et le secret correspondant par métadonnées. Confirmer `/commande` en 403. [Inventaire et contrôles](#bascule-du-domaine-et-ouverture-du-checkout)
5. Après validation du domaine final et feu vert pour les ventes, activer le checkout une fois. Vérifier l’accès à `/commande` depuis un panier et effectuer les contrôles live à la première vraie vente comme indiqué ci-dessus.

### Passage en PWA

La PWA est prête pour la recette sur Heroku. Le manifeste Rails ouvre l’accueil en mode autonome sous le nom « Spiruline Ventoux Luberon ». Le favicon et les icônes proviennent du JPEG fourni. La recette locale a confirmé l’installation et le lancement sous Chrome de bureau à largeur mobile. Sur Android, installer depuis le menu Chrome et ouvrir depuis l’icône. Sur iPhone, utiliser Safari, ajouter à l’écran d’accueil et activer « Ouvrir comme app web ». Vérifier le lancement autonome sur iPhone et Android lorsque ces appareils sont disponibles. Utiliser les preuves d’achat existantes et le banc test pour un rejeu nécessaire. [Recette de commande](#3-recetter-la-commande-de-bout-en-bout) · [Chrome Android](https://support.google.com/chrome/answer/9658361?co=GENIE.Platform%3DAndroid) · [Safari iPhone](https://support.apple.com/en-az/guide/iphone/iphea86e5236/26/ios/26)

Le service worker utilise le réseau et ne crée aucun cache applicatif. Pendant la recette, couper la connexion sur le panier et le suivi, puis soumettre un formulaire de test. Vérifier le message d’indisponibilité et l’indication que le résultat d’un envoi doit être vérifié avant de recommencer. Se déconnecter, fermer l’application et la rouvrir. Vérifier que les pages de compte et de suivi exigent toujours les droits prévus. Après la bascule, installer la PWA depuis le domaine final et vérifier que l’icône ouvre `www`.

### Bascule du domaine et ouverture du checkout

Rails sur Heroku reprend le site WordPress hébergé chez Ionos. L’origine publique canonique est `https://www.spiruline-ventoux-luberon.fr`.

**Domaine, messagerie et repli**

1. Avant l’accord de bascule, consigner dans le dossier d’exploitation la zone Ionos et les serveurs DNS, les enregistrements web de `@` et `www` (type, valeur, TTL), leurs réglages d’affectation ou de redirection, la destination WordPress et l’état HTTPS. Conserver l’hébergement WordPress, sa base, ses fichiers et ses médias pendant la période de repli. Préserver les MX, SPF, DKIM, DMARC, les sous-domaines de messagerie et la validation Search Console. [Gestion DNS Ionos](https://www.ionos.fr/assistance/domaines/)
2. À la bascule autorisée, configurer `www` avec le CNAME indiqué pour ce domaine dans Heroku. Pour `spiruline-ventoux-luberon.fr`, qualifier la redirection HTTP permanente vers `https://www.spiruline-ventoux-luberon.fr` avec certificat valide et conservation du chemin et des paramètres utiles. Vérifier que le service Ionos le permet sur le contrat en place. Si besoin, faire valider une autre solution compatible avec Heroku, par exemple un ALIAS/ANAME à la racine avec redirection sur la cible. Relever les réponses DNS publiques et vérifier la chaîne, le nom et la validité du certificat sur les deux hôtes, ainsi que les variantes HTTP et HTTPS. Contrôler que les enregistrements mail approuvés restent présents. [Domaines Heroku](https://devcenter.heroku.com/articles/custom-domains) · [Domaine nu sur Heroku](https://devcenter.heroku.com/articles/apex-domains) · [Certificats Heroku](https://devcenter.heroku.com/articles/automated-certificate-management) · [Redirection chez Ionos](https://www.ionos.fr/assistance/domaines/configurer-une-redirection-de-domaine/rediriger-un-domaine-vers-un-autre/)
3. Vérifier `APP_HOST` et les hôtes acceptés par Rails. Le réglage actuel autorise seulement `APP_HOST` hors route de santé. Si le même déploiement doit continuer à servir l’hôte de recette, valider sa coexistence avec `www` et le `noindex` propre à la recette. Confirmer avant ouverture l’URL exacte `https://www.spiruline-ventoux-luberon.fr/webhooks/stripe` dans la destination live, les événements attendus et le secret correspondant. Vérifier la configuration des retours succès et annulation sur le domaine final. Confirmer la livraison signée et les retours lors de la première vente réelle. Contrôler les liens HTTPS des messages de confirmation Devise, de récupération et des reçus, ainsi que les liens de désinscription générés par l’export newsletter. Confirmer la remise des messages de commande lors de la première vente réelle. Prévoir le traitement des retours et des événements des sessions live déjà émises sur l’ancien hôte. [Préparation B10](TICKET_22E2_B10_PREPARATION_OUVERTURE.md) · [Hébergement](ARCHITECTURE.md#hébergement-et-configuration)
4. Suspendre l’ouverture en cas de défaut DNS ou HTTPS, de rupture des liens ou du webhook, de page prioritaire indisponible ou de blocage de l’indexation. Si le propriétaire décide le repli, fermer les nouvelles ventes Rails, restaurer les réglages web Ionos de `@` et `www` et leur affectation WordPress. Vérifier DNS, HTTPS, pages publiques et messagerie après propagation. Conserver les commandes, paiements et événements déjà reçus dans Rails, avec un chemin de traitement des sessions Stripe en cours. [Repli du code et des données](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L623)

Le 11 décembre puis lors de la reprise du 12, **avant bascule**, le certificat du domaine nu a été vérifié séparément de la redirection. Le GET HTTPS sur `/composition/?utm_source=recette-bascule&controle=svl` a été redirigé en 301 directe vers `www`, chemin et paramètres conservés. La destination répond 200. Après bascule, reprendre exactement cette URL et vérifier le certificat, le statut initial, le `Location` et le 200 final servi par Rails. [Relevé de recette](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L197)

**Correspondance des URL historiques**

Les résultats attendus ci-dessous s’appliquent en HTTPS sur `www`. Pour chaque chemin conservé, attendre un 200 à la même adresse. Pour chaque changement d’adresse, vérifier le premier statut et le `Location`, puis le 200 de la destination équivalente, en un seul saut. Les écarts marqués à qualifier demandent une décision avant de figer la liste de recette. [Inventaire WordPress](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L458) · [Routes Rails](../config/routes.rb) · [Tests de continuité](../test/integration/seo_continuity_test.rb)

| Ancienne URL ou chemin de référence | Destination Rails | Résultat attendu ou décision |
| --- | --- | --- |
| `/`, `/composition/`, `/comment-la-consommer/`, `/ferme-local/`, `/questions/` | Même chemin pour chaque page | 200 |
| `/?page_id=77`, `/?page_id=119`, `/?page_id=133`, `/?page_id=162` | Respectivement `/composition/`, `/comment-la-consommer/`, `/ferme-local/`, `/questions/` | Le candidat reprend les quatre 301 directes servies par WordPress. Vérifier la 301 et le 200 de chaque destination sur le domaine final. |
| `/points-de-vente/` et ses entrées historiques `/2420-2/`, `/?p=2420` | `/points-de-vente/` | 200 sur la liste, 301 pour les deux entrées historiques |
| `/boutique/` et `/categorie-produit/non-classe/` | `/boutique/` | 200 sur la boutique, 301 pour la catégorie |
| `/produit/spiruline-pure/`, `/etiquette-produit/100g-de-spiruline-pure/` | `/boutique/spiruline-paillettes-sachet-100g/` | 301 sur chaque alias, fiche en 200 |
| `/produit/spiruline-comprimes/` | `/boutique/spiruline-comprimes-100g/` | 301, fiche en 200 |
| `/produit/spirathlon/`, `/etiquette-produit/100g-de-spiruline-pure-10g-dacerola-vitamine-c/` | `/boutique/spirathlon-sachet-110g/` | 301 sur chaque alias, fiche en 200 |
| `/boutique/spiruline-paillettes-pot-250g/` | Même chemin | Fiche en 200. Aucun alias WordPress distinct relevé. |
| `/blog/`, `/blog`, `/?page_id=1776` | `/blog/` | 200 sur l’index, 301 pour les alias |
| `/dans-les-medias/`, `/dans-les-medias`, `/?p=1782`, `/category/media/`, `/blog/dans-les-medias`, `/blog/dans-les-medias/` | `/dans-les-medias/` | 200 sur le chemin historique, 301 pour les alias |
| `/spiruline-et-trail/`, `/?p=2026`, `/blog/spiruline-et-trail/` | `/blog/spiruline-et-trail` | 301 pour les alias, article en 200 |
| `/spiruline-et-cyclisme/`, `/?p=2037`, `/blog/spiruline-et-cyclisme/` | `/blog/spiruline-et-cyclisme` | 301 pour les alias, article en 200 |
| `/proteines-que-vous-apporte-vraiment-la-spiruline/`, `/?p=2107` | `/blog/proteines-que-vous-apporte-vraiment-la-spiruline` | 301 directe pour les deux alias, article en 200 à la date du 21 janvier 2022 |
| `/category/alimentation/` | Rails redirige actuellement vers la fiche « Protéines » | Destination de la catégorie à arbitrer indépendamment de la publication de l’article. |
| `/spiruline-proteine/` | Rails redirige actuellement vers `/` | Équivalent à valider. Sans équivalent utile, prévoir 404 ou 410. |
| `/wp-sitemap.xml` | `/sitemap.xml` | 301 directe, sitemap XML en 200 |
| `/wp-content/uploads/` suivi de `2021/11/Blog-media.jpg`, `2021/12/stefnoel.jpg`, `2021/12/polilook.jpg`, `2022/01/steak.jpg` ou `2023/01/carte-distributeurs.jpg` | Même chemin pour chacun des cinq JPEG | 200 et contenu image attendu, vérifiés en local lors de l’inventaire. Les backlinks et variantes dimensionnées restent à qualifier. |

Compléter la liste avec les liens entrants de Search Console, les accès WordPress et les URL de l’export ou du sitemap historiques disponibles avant la bascule, en particulier pour les médias et les anciens chemins sans barre finale. Inclure les pages secondaires et alias commerciaux supplémentaires lorsqu’une source les confirme. Pour chaque URL sans équivalent, décider de son maintien, d’un remplacement réellement équivalent, ou d’un 404/410 pour un contenu retiré. [Migration avec changements d’URL](https://developers.google.com/search/docs/crawling-indexing/site-move-with-url-changes)

**Indexation et ouverture**

- Garder `noindex` sur l’hôte de recette et vérifier la réponse effectivement servie. Sur le domaine commercial après la bascule, contrôler les réponses publiques en 200, les règles de `robots.txt`, la balise robots et l’en-tête `X-Robots-Tag`. L’accueil, les pages éditoriales, les fiches visibles et les articles publiés doivent être explorables et indexables. Le panier, les comptes et les suivis de commande gardent leurs protections.
- Vérifier sur chaque type de page un canonical unique vers son URL HTTPS sur `www`. Les liens internes de navigation, de contenu et de fiche doivent viser directement les destinations canoniques, avec des ancres valides. Vérifier que `robots.txt` annonce `https://www.spiruline-ventoux-luberon.fr/sitemap.xml` et que chaque entrée du sitemap est une URL publique indexable qui répond directement 200. Écarter les brouillons, les URL de recette, les doublons, les redirections et les pages privées. [Sitemaps Google](https://developers.google.com/search/docs/crawling-indexing/sitemaps/build-sitemap)
- Vérifier l’accès à la propriété Search Console du domaine, soumettre le sitemap final et inspecter quelques URL représentatives. Suivre le rapport d’indexation et les réponses 404/301 dans les premières semaines, avec une attention aux liens entrants perdus, aux chaînes et aux mauvaises destinations. L’ouverture dépend de la validation des contrôles et de l’accord explicite du propriétaire. [Changement d’hébergement](https://developers.google.com/search/docs/crawling-indexing/site-move-no-url-changes) · [Suivi d’une migration d’URL](https://developers.google.com/search/docs/crawling-indexing/site-move-with-url-changes)

### Suivi fournisseur en parallèle

Préparer le signalement à Sendcloud de la faute « Essayez une autre endroit » et des textes « Opening hours unknown », « Please check with the location directly » et « Service point picker » malgré `fr-fr`. Consigner les libellés Mapbox « Improve this map » et « Popes’ Palace », dont le réglage de langue est inaccessible depuis le widget. Avec une session vendeur authentifiée et l’autorisation requise, vérifier les écrans de traitement dans Stripe et Sendcloud et ouvrir les deux commandes de recette déjà importées. [Libellés, captures et références](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L476)

Les écarts de traduction du widget ne bloquent pas à eux seuls l’ouverture au vu des sélections validées. La langue des tableaux de bord reste un suivi distinct. Un défaut d’accès ou de traitement vendeur qui empêche le paiement, l’expédition ou le suivi doit être levé avant ouverture.

## 5. Travaux ultérieurs

- **Filtre antispam du contact, déployé le 22 décembre.** La page publique a été vérifiée. La soumission et l’envoi de l’e-mail ont été recettés en local. [Dernier état](HANDOVER.md#filtre-antispam-du-contact)
- **Fiche admin des commandes commerciales, déployée le 22 décembre.** La commande commerciale payée donne accès au suivi Sendcloud depuis le haut de la fiche. Le rendu en session admin reste à vérifier lors d’une recette autorisée. [Dernier état](HANDOVER.md#suivi-sendcloud-depuis-la-fiche-admin--22-décembre)
- Améliorer la lisibilité et l’exploitation du back-office à partir des besoins observés pendant les premières commandes.
- Préparer le bilan annuel avec un export simple des commandes, de la TVA et une trace exploitable des remboursements manuels Stripe.
- Remplacer les visuels provisoires des lots lorsque les photos de conditionnement sont disponibles. [Note du 3 décembre](passation/SVL-rails_PASSATION.md)
