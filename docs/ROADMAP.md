# Feuille de route de SVL Rails

L’objectif immédiat est l’ouverture de la boutique après vérification de la cible et recette de la chaîne de commande. L’[état de reprise](HANDOVER.md) porte les constats et leurs dates. Les [décisions](DECISIONS.md) cadrent les changements.

## Chantiers de contenu

### Page Composition — réorganisation validée en local

La page présente l’introduction, la composition nutritionnelle, la production à la ferme puis Spirathlon®. Les actions de production mènent à la boutique, à la page Consommation et à la ferme. L’encart Spirathlon® reçoit les liens de l’accueil et de Consommation et reprend la recette de la fiche. [Recette et captures](HANDOVER.md#réorganisation-de-la-page-composition)

### Présentation de Spirathlon® — recette locale des trois emplacements

L’accueil mène à l’encart Composition, qui explique l’association, affiche le format et le prix du catalogue et mène à la fiche produit. La boutique montre le repère de vitamine C et conserve l’ajout au panier. Rapprocher la teneur de vitamine C de l’étiquetage avant publication. [Recette et captures](HANDOVER.md#présentation-de-spirathlon)

### « Mes commandes » — recette locale terminée le 9 décembre

L’audit `6d024f7` a relevé les limites de rattachement et de reprise. `d265710` implémente ces parcours et `60a128e` corrige l’accès depuis la navbar. La recette du 9 décembre confirme le rattachement d’une seule commande après achat invité Stripe test, depuis un autre navigateur et après vérification de l’e-mail. Le panier, la saisie et le choix de livraison reprennent après connexion. Le banc confirme le dernier domicile proposé, la vérification et la confirmation de l’ancien point, l’enregistrement de l’adresse sur accord et le libellé corrigé de la première vérification du domicile. [Résultats de recette](HANDOVER.md#recette-du-9-décembre--mes-commandes-validé-en-local)

Reporter à la recette de préouverture autorisée la vérification de l’ancien point auprès de Sendcloud, la remise des messages Devise et du reçu et l’hôte de leurs liens. Le checkout Heroku reste fermé.

### Renouveler une commande depuis l’historique — validé en local

« Renouveler cette commande » ajoute au panier en cours les articles disponibles d’une commande payée du compte. Les références communes cumulent leurs quantités dans la limite habituelle. Le panier affiche les prix et offres du jour, les changements de prix unitaire et les quantités écartées. Le client peut ajuster le panier avant de poursuivre le checkout. [Recette](HANDOVER.md#renouveler-une-commande-depuis-lhistorique)

### Consentement newsletter et export des abonnements actifs — validés en local

Le suivi de paiement confirmé propose l’inscription facultative en invité et avec un compte. L’accord est conservé par adresse, le retrait demande une confirmation sans compte, et le back-office exporte les abonnements actifs avec leur lien individuel. Prévoir la migration et vérifier l’hôte des liens de l’export lors de la recette de préouverture autorisée. [Recette](HANDOVER.md#newsletter-après-paiement-et-export-administratif)

### Blog historique — publications et redirections vérifiées en local

`f7fab77` publie Trail et Cyclisme à leur date historique avec les attributions validées. Leurs anciennes URL redirigent en 301 vers leurs fiches, et « Dans les médias... » garde son URL historique. Les deux anciennes entrées des revendeurs mènent à `/points-de-vente/`. Protéines était en brouillon à ce jalon, puis `65228a1` l’a publié au 21/01/2022. La fiche et les trois redirections historiques ont été vérifiées sur Rails local à la clôture. L’état souhaité pour Protéines reste à confirmer au vu de la demande de le garder en brouillon. [Verdicts et relevé HTTP](HANDOVER.md#bouclage-du-blog-historique)

### Valider les points de vente et la carte Mapbox

Reprendre la page locale `/points-de-vente/`. Rails affiche le marché et la liste des revendeurs visibles par commune. Le fichier de référence contient sept revendeurs confirmés. La carte Stimulus place le marché et les revendeurs qui possèdent des coordonnées, lorsque le jeton public Mapbox est configuré. Le HTML local du 8 décembre affiche les sept fiches confirmées sans conteneur Mapbox. Vérifier leur présence sur la cible. Le précédent relevé public comptait huit repères. [Page Rails](../app/views/stockists/index.html.erb) · [Liste confirmée](../db/stockists_confirmed.yml) · [Carte](../app/javascript/controllers/stockist_map_controller.js) · [Relevé précédent](passation/SVL-rails_PASSATION.md)

Faire confirmer avec le propriétaire les points toujours actifs, les adresses et les coordonnées. Rapprocher le fichier et les entrées visibles sur la cible, puis inscrire les manques éventuels. Vérifier sur mobile et ordinateur que chaque repère correspond à la bonne fiche et que les itinéraires sont utilisables. Tester la carte chargée, absente et en échec de chargement, avec la liste et ses liens toujours consultables. Vérifier aussi la redirection de l’ancienne URL des points de vente. [Comportement prévu](ARCHITECTURE.md#vitrine-blog-et-continuité-wordpress)

## 1. Revue de préouverture Heroku en lecture seule

Ouvrir cette revue en parallèle des suites de « Mes commandes » et de la validation des points de vente. Le dernier déploiement documenté sur `svl-rails` est la release `v54` du 4 décembre, slug `6bf7f817e2659091c06e03df6c70097fc4093f2e`. Prendre la branche locale `preproduction`, qui inclut la refonte de « Mes commandes », comme base de comparaison. Fixer le SHA exact du candidat après les corrections et la validation. Le dernier contrôle public rapporté, le 8 décembre, donnait HTTP 403 pour `/commande`. Relever la release et le slug effectivement actifs avant toute intervention. [Déploiement v54](HANDOVER.md#déploiement-heroku-et-recette-de-la-vitrine-du-4-décembre) · [Dernier contrôle public](HANDOVER.md#traduction-du-sélecteur-point-relais-et-locker)

- Comparer le candidat au SHA déployé et relever les écarts de code, de données et de configuration. Vérifier l’état public de la vitrine et la fermeture du checkout, l’accès admin, la protection éventuelle, les quatre SKU, le schéma et les migrations, ainsi que la dernière sauvegarde réussie et le moyen de retour arrière.
- Revoir Stripe live, ses URL de retour, la destination et la signature du webhook. Vérifier les services et l’intégration Sendcloud sur la cible, l’expéditeur et le colis de référence. Contrôler Gmail, les destinataires, l’hôte des liens des reçus et des messages Devise, et le worker. Relire les CGV servies et la version jointe au mail, sans déclencher d’envoi. Vérifier le DNS, le certificat, les hôtes Rails, les URL canoniques, le sitemap et le `noindex` de la recette. Relever uniquement les métadonnées nécessaires et respecter le périmètre d’autorisation de chaque fournisseur.
- Rejouer les écarts navigateur Consommation, FAQ et CGV. Comparer le rendu et les liens aux contenus validés. Corriger les régressions confirmées et actualiser les attentes de test qui portent sur d’anciens textes. Consigner ce qui doit être réglé avant l’ouverture. [Vérifications navigateur](HANDOVER.md#vérifications-de-cette-session-et-sources-à-compléter)

Le relevé historique des cinq commits Heroku et la préparation B10 servent de base à la comparaison. Le push et le déploiement du candidat requièrent des autorisations distinctes de la revue. [Revue des cinq commits](HANDOVER.md#publication-github-et-revue-des-cinq-commits-heroku) · [Préparation B10](TICKET_22E2_B10_PREPARATION_OUVERTURE.md) · [Règles de travail](../AGENTS.md)

## 2. Régler les points d’ouverture confirmés

**Terminé — Mise à niveau et recette de la vitrine Heroku.** La dernière release déployée et vérifiée au 4 décembre est `v54` sur `6bf7f81`. Les quatre migrations éditoriales, les fiches et le lot fidélité ont été vérifiés. Le checkout reste fermé. [Compte rendu du déploiement](HANDOVER.md#déploiement-heroku-et-recette-de-la-vitrine-du-4-décembre)

1. **Terminé en local —** Aperçu livraison vérifié pour le domicile, le Point Relais et le Locker avec intégrations simulées. L’éligibilité a ensuite été vérifiée avec Sendcloud réel. La préparation de l’expédition reste dans la recette commerciale. [Recette locale](HANDOVER.md#aperçu-livraison-local)
2. **Terminé en local —** Panier refait pour mobile et ordinateur. La redirection après ajout est conservée, « Ajouter d’autres produits » rejoint le bloc « Commander » et le badge Panier affiche le total des unités, visible sur mobile et masqué à zéro. [Recette du panier](HANDOVER.md#panier)
3. **Terminé en local —** Les coordonnées, la livraison, le total et les CGV tiennent sur une seule page avant Stripe. Benjamin a validé le widget officiel Sendcloud. Le Locker, le Point Relais et le domicile ont passé les contrôles d’éligibilité Sendcloud avec l’expéditeur SVL, et Rails a affiché les récapitulatifs et les montants attendus. [Passation](HANDOVER.md#checkout-sur-une-page)
4. **Finaliser les CGV et vérifier la rétractation.** Préparer des CGV courtes en français courant, le formulaire type en annexe et l’encadré officiel des garanties. Vérifier la version acceptée et jointe au mail de confirmation, le lien et le parcours de rétractation en ligne ainsi que son accusé de réception. Reprendre la clause de non-retrait déjà validée. La réexpédition se fait à la demande du client et au coût réel du nouvel envoi, sans supplément si l’erreur vient de SVL ou du transporteur. Valider aussi les coordonnées du vendeur, la médiation, le traitement fiscal et la cohérence du texte avec le port compris du lot fidélité. [CGV v5, article 4](../config/sales_terms/b10-e2-2026-11-18-v5.txt)
5. Vérifier avec le propriétaire les références et textes à publier. Reprendre les preuves datées disponibles pour Stripe, Sendcloud, les emails et les sauvegardes et compléter les vérifications manquantes.

**Résultat attendu** — Cible de recette prête, catalogue et conditions validés, parcours de paiement, notifications et expédition configurés pour le périmètre autorisé. [Règles de livraison et de TVA](DECISIONS.md#livraison-et-calcul-commercial) · [Contrat et demandes clients](ARCHITECTURE.md#emails-demandes-clients-et-administration)

### Audit de sécurité avant ouverture

L’audit local du 9 décembre 2026 a couvert les soumissions publiques, Turbo et Stimulus, « Mes commandes », le checkout, le webhook Stripe, la newsletter et le back-office sur `59a1d13f8df22655c8f20c58713d0059ed867eb2`. Le verdict d’ouverture reste **NO-GO** tant que les écarts bloquants et les contrôles de la cible attendent leur validation.

1. **Accès et checkout, écarts A, B et C.** Recette locale validée dans `251cff8`. Confirmation Devise et reprise de livraison par POST explicite, limites de soumission partagées sur PostgreSQL, back-office réservé aux administrateurs confirmés et filtrage des liens Stripe dans les journaux Rails. Avant la bascule, vérifier le compte de Benjamin, la migration du cache, le fonctionnement des compteurs et le masquage des requêtes dans les journaux du routeur Heroku. [Seuils, recette et contrôles sur la cible](HANDOVER.md#sécuriser-les-accès-et-le-checkout)
2. **Blocage d’expédition avant remboursement, écart D.** Recette validée en local. Bloquer dans Rails, vérifier Sendcloud si une transmission a été engagée et effectuer le remboursement dans le Dashboard Stripe. Avant la recette autorisée sur la cible, appliquer la migration du registre des blocages. [Procédure opérateur](HANDOVER.md#bloquer-lexpédition-avant-un-remboursement-manuel)
3. **Réservations promotionnelles abandonnées, écart E.** Garder les codes à quota ou à usage unique hors de ce lot. Recetter la libération après rapprochement du paiement avant de mettre ces codes en service.

## 3. Recetter la commande de bout en bout

Les jalons locaux servent de référence pour la recette réelle.

- **Stripe Checkout test (`c43d6b9`).** Le total de 37,90 € TTC concorde dans Rails et Stripe. Paiement direct, retour et reprise après abandon validés. Webhook signé traité et rejeu couvert sans doublon. Les notifications ont été simulées. [Recette Stripe](HANDOVER.md#recette-stripe-checkout-en-mode-test)
- **Sendcloud Orders API v3 (`d0ea037`).** Deux commandes fictives payées via Stripe test ont été importées depuis le back-office local. Le détail Sendcloud confirme les identifiants du Point Relais et du Locker choisis dans Rails, et la recherche d’expéditions retourne zéro colis rattaché. [Recette Sendcloud Orders](HANDOVER.md#recette-sendcloud-orders-api-v3)
- **Interfaces françaises (`272ddf6`, `a7b4e94`).** Rails et Stripe Checkout test ont été vérifiés en français dans Chrome réglé en anglais. Le widget Point Relais et Locker fonctionne sur mobile et ordinateur. Les limites de traduction et de contrôle vendeur restent suivies ci-dessous. [Recette Rails et Stripe](HANDOVER.md#recette-des-interfaces-en-français) · [Recette du widget](HANDOVER.md#traduction-du-sélecteur-point-relais-et-locker)

Après la revue de préouverture, obtenir l’accord explicite sur une commande réelle contrôlée sur la cible finale, avec le montant, les destinataires, l’accès autorisé au checkout, le critère d’arrêt et le traitement convenu d’un remboursement éventuel. Maintenir le checkout fermé au public pendant l’essai. Rapprocher le panier, le devis et ses remises, la livraison et les CGV, puis vérifier le paiement, le webhook signé, le suivi client, les emails client et vendeur réellement reçus et la commande dans le back-office. Dans Sendcloud, vérifier l’import, le point de retrait repris et la préparation manuelle du colis. Préciser séparément si l’achat ou l’impression d’une étiquette, l’annonce au transporteur et le suivi sont autorisés. Couvrir les variantes domicile, Point Relais et Locker au niveau requis par les écarts de la revue.

**Résultat attendu** — Commande réelle rapprochée sur la cible finale et périmètre d’expédition vérifié. Consigner les preuves et les éventuels écarts avant la bascule. [Parcours](ARCHITECTURE.md#checkout-invité-commande-et-stripe) · [Expédition](ARCHITECTURE.md#livraison-et-expédition)

## 4. Préparer la bascule du domaine et l’ouverture du checkout

### Dernière étape avant la bascule — Passage en PWA

Préparer une version installable du site SVL avec un nom et des icônes cohérents avec la boutique. Vérifier l’installation et la réouverture depuis l’écran d’accueil sur Android et iPhone. Recetter en mode installé le panier, « Mes commandes », la livraison et le retour depuis Stripe.

Limiter la mise en cache aux ressources publiques. Les pages de compte et de commande doivent continuer à utiliser les données à jour du serveur. Valider cette recette avant la bascule, puis refaire un contrôle rapide sur le domaine définitif.

### Bascule du domaine et ouverture du checkout

Après la recette réelle et l’accord de bascule, vérifier le DNS, le certificat, les hôtes Rails, les URL de retour, le webhook Stripe et les liens des emails avant et après le changement de domaine. Rejouer les redirections WordPress inventoriées, contrôler les URL canoniques, le sitemap et l’indexation du domaine final, ainsi que la protection de l’hôte de recette. Fixer les critères d’arrêt et le retour arrière, y compris la fermeture des nouvelles ventes tout en conservant le règlement des sessions live déjà émises. Ouvrir le checkout après validation des contrôles et accord explicite du propriétaire. [Préparation B10](TICKET_22E2_B10_PREPARATION_OUVERTURE.md) · [Repli du code et des données](HANDOVER.md#repli-du-code-et-des-données) · [Hébergement](ARCHITECTURE.md#hébergement-et-configuration)

### Suivi fournisseur en parallèle

Préparer le signalement à Sendcloud de la faute « Essayez une autre endroit » et des textes « Opening hours unknown », « Please check with the location directly » et « Service point picker » malgré `fr-fr`. Consigner les libellés Mapbox « Improve this map » et « Popes’ Palace », dont le réglage de langue est inaccessible depuis le widget. Avec une session vendeur authentifiée et l’autorisation requise, vérifier les écrans de traitement dans Stripe et Sendcloud et ouvrir les deux commandes de recette déjà importées. [Libellés, captures et références](HANDOVER.md#traduction-du-sélecteur-point-relais-et-locker)

Les écarts de traduction du widget ne bloquent pas à eux seuls l’ouverture au vu des sélections validées. La langue des tableaux de bord reste un suivi distinct. Un défaut d’accès ou de traitement vendeur qui empêche le paiement, l’expédition ou le suivi doit être levé avant ouverture.

## 5. Travaux ultérieurs

- Améliorer la lisibilité et l’exploitation du back-office à partir des besoins observés pendant les premières commandes.
- Préparer le bilan annuel avec un export simple des commandes, de la TVA et une trace exploitable des remboursements manuels Stripe.
- Remplacer les visuels provisoires des lots lorsque les photos de conditionnement sont disponibles. [Note du 3 décembre](passation/SVL-rails_PASSATION.md)
