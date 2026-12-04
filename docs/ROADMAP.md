# Feuille de route de SVL Rails

L’objectif immédiat est l’ouverture de la boutique après vérification de la cible et recette de la chaîne de commande. L’[état de reprise](HANDOVER.md) porte les constats et leurs dates. Les [décisions](DECISIONS.md) cadrent les changements.

## 1. Comparer le dépôt à Heroku en lecture seule

Après relecture et commit documentaire, obtenir l’autorisation pour une comparaison en lecture seule de l’application `svl-rails`. Relever la release active et le SHA applicatif déployé, puis comparer ce SHA à `preproduction` local. À partir du diff, des routes et de lectures filtrées de l’état distant, vérifier les points suivants.

- État public de la vitrine et fermeture du checkout, accès admin, Basic éventuel, hôte de recette, canonicals, sitemap et anciennes URL WordPress.
- Présence, visibilité et disponibilité des quatre SKU, version du schéma et des quatre migrations éditoriales, dont `20261203213000`. Comparer les fiches, CGV et emails au code déployé sans déclencher d’envoi.
- Présence des paramètres attendus de Stripe, Sendcloud, hôte et emails, état du worker et métadonnées des sauvegardes. Restituer les seules métadonnées utiles. Les contrôles Stripe ou Sendcloud directs relèvent du périmètre d’autorisation correspondant.

**Résultat attendu** — Tableau daté avec la release et le SHA constatés, les différences de code ou de données, les points d’ouverture réellement pendants et les constats encore invérifiables. Si le SHA manque ou si l’état de la base est inaccessible en lecture seule, noter précisément le contrôle restant. [Précédent relevé B10 du 4 novembre](TICKET_22E2_B10_PREPARATION_OUVERTURE.md) · [Règles de travail](../AGENTS.md)

## 2. Régler les points d’ouverture confirmés

Traiter les écarts de l’étape 1 par tickets ciblés. Selon le résultat, vérifier avec le propriétaire les références et textes à publier, la configuration Sendcloud et les modes réellement disponibles, ainsi que les CGV, les coordonnées du vendeur, la médiation et la validation fiscale. Vérifier la cohérence des CGV avec le port compris du lot fidélité. Reprendre les preuves datées disponibles pour Stripe, emails et sauvegardes et compléter uniquement les vérifications manquantes.

**Résultat attendu** — Cible de recette prête, catalogue et conditions validés, parcours de paiement, notifications et expédition configurés pour le périmètre autorisé. [Règles de livraison et de TVA](DECISIONS.md#livraison-et-calcul-commercial) · [Contrat et demandes clients](ARCHITECTURE.md#emails-demandes-clients-et-administration)

## 3. Recetter la commande de bout en bout

Préparer avec le propriétaire un scénario borné, les destinataires, le montant, l’autorisation de test et le critère d’arrêt. Couvrir le panier, le devis et ses remises, le choix Mondial Relay et les CGV, la redirection Stripe, le paiement et le webhook, le suivi client, les deux mails, la fiche admin et la transmission Sendcloud. Vérifier en particulier la reprise du point sélectionné dans Sendcloud. L’achat ou l’impression d’une étiquette et le remboursement d’une transaction live éventuelle sont des opérations à autoriser selon le scénario. Tester les variantes domicile, Point Relais et Locker au niveau nécessaire pour couvrir les écarts constatés.

**Résultat attendu** — Chaîne démontrée et références de recette datées, rapprochement des montants et du statut, reprise du bon point confirmée, blocages restants consignés. [Parcours](ARCHITECTURE.md#checkout-invité-commande-et-stripe) · [Expédition](ARCHITECTURE.md#livraison-et-expédition)

## 4. Préparer la bascule du domaine et l’ouverture du checkout

Préparer l’ordre des opérations et le repli avec le propriétaire. Vérifier le DNS, le certificat, les hôtes Rails, les URL de retour, la destination webhook Stripe, les liens d’emails, les canonicals, le sitemap et les redirections WordPress. Prévoir des contrôles avant et après bascule, et un accord explicite pour l’ouverture du checkout. La garde de vente doit permettre de refermer les nouvelles ventes tout en conservant le règlement des sessions live déjà émises.

**Résultat attendu** — Plan de bascule et de repli utilisable, objectifs de recette atteints et décision d’ouverture explicite. [Préparation B10](TICKET_22E2_B10_PREPARATION_OUVERTURE.md) · [Hébergement](ARCHITECTURE.md#hébergement-et-configuration)

## 5. Travaux ultérieurs

- Améliorer la lisibilité et l’exploitation du back-office à partir des besoins observés pendant les premières commandes.
- Préparer le bilan annuel avec un export simple des commandes, de la TVA et une trace exploitable des remboursements manuels Stripe.
- Remplacer les visuels provisoires des lots lorsque les photos de conditionnement sont disponibles. [Note du 3 décembre](passation/SVL-rails_PASSATION.md)
