# Feuille de route de SVL Rails

L’objectif immédiat est l’ouverture de la boutique après vérification de la cible et recette de la chaîne de commande. L’[état de reprise](HANDOVER.md) porte les constats et leurs dates. Les [décisions](DECISIONS.md) cadrent les changements.

## 1. Comparer le dépôt à Heroku en lecture seule

La comparaison en lecture seule du 4 décembre a identifié la release et le SHA du slug de `svl-rails`. Les lectures ciblées du slug, de la vitrine et de PostgreSQL ont permis d’établir les écarts consignés dans la [passation](HANDOVER.md#références-et-périmètre). Reprendre ces contrôles si la release active ou le candidat change.

- État public de la vitrine et fermeture du checkout, accès admin, Basic éventuel, hôte de recette, canonicals, sitemap et anciennes URL WordPress.
- Présence, visibilité et disponibilité des quatre SKU, version du schéma et des quatre migrations éditoriales, dont `20261203213000`. Comparer les fiches, CGV et emails au code déployé sans déclencher d’envoi.
- Présence des paramètres attendus de Stripe, Sendcloud, hôte et emails, état du worker et métadonnées des sauvegardes. Restituer les seules métadonnées utiles. Les contrôles Stripe ou Sendcloud directs relèvent du périmètre d’autorisation correspondant.

La référence distante a ensuite été récupérée depuis Heroku Git et ses cinq commits propres ont été comparés à `66cd211`. [Revue des cinq commits](HANDOVER.md#publication-github-et-revue-des-cinq-commits-heroku) · [Précédent relevé B10 du 4 novembre](TICKET_22E2_B10_PREPARATION_OUVERTURE.md) · [Règles de travail](../AGENTS.md)

## 2. Régler les points d’ouverture confirmés

**Terminé — Mise à niveau et recette de la vitrine Heroku.** La release `v54` sert `6bf7f81`. Les quatre migrations éditoriales, les fiches et le lot fidélité ont été vérifiés. Le checkout reste fermé. [Compte rendu du déploiement](HANDOVER.md#déploiement-heroku-et-recette-de-la-vitrine-du-4-décembre)

1. **Terminé en local —** Aperçu livraison vérifié pour le domicile, le Point Relais et le Locker avec intégrations simulées. Les contrôles Sendcloud en conditions réelles restent dans la recette commerciale. [Recette locale](HANDOVER.md#aperçu-livraison-local)
2. **Terminé en local —** Panier refait pour mobile et ordinateur. La redirection après ajout est conservée, « Ajouter d’autres produits » rejoint le bloc « Commander » et le badge Panier affiche le total des unités, visible sur mobile et masqué à zéro. [Recette du panier](HANDOVER.md#panier)
3. **Terminé en local —** Les coordonnées, la livraison, le total et les CGV tiennent sur une seule page avant Stripe. Benjamin a validé le widget officiel Sendcloud. Le Locker, le Point Relais et le domicile ont passé les contrôles d’éligibilité Sendcloud avec l’expéditeur SVL, et Rails a affiché les récapitulatifs et les montants attendus. [Passation](HANDOVER.md#checkout-sur-une-page)
4. **Finaliser les CGV et vérifier la rétractation.** Préparer des CGV courtes en français courant, le formulaire type en annexe et l’encadré officiel des garanties. Vérifier la version acceptée et jointe au mail de confirmation, le lien et le parcours de rétractation en ligne ainsi que son accusé de réception. Reprendre la clause de non-retrait déjà validée. La réexpédition se fait à la demande du client et au coût réel du nouvel envoi, sans supplément si l’erreur vient de SVL ou du transporteur. Valider aussi les coordonnées du vendeur, la médiation, le traitement fiscal et la cohérence du texte avec le port compris du lot fidélité. [CGV v5, article 4](../config/sales_terms/b10-e2-2026-11-18-v5.txt)
5. Vérifier avec le propriétaire les références et textes à publier. Reprendre les preuves datées disponibles pour Stripe, Sendcloud, les emails et les sauvegardes et compléter les vérifications manquantes.

**Résultat attendu** — Cible de recette prête, catalogue et conditions validés, parcours de paiement, notifications et expédition configurés pour le périmètre autorisé. [Règles de livraison et de TVA](DECISIONS.md#livraison-et-calcul-commercial) · [Contrat et demandes clients](ARCHITECTURE.md#emails-demandes-clients-et-administration)

### Contenus à préparer en parallèle

- Poursuivre la récupération du blog WordPress, relire les textes et images repris, compléter les contenus et médias manquants et valider leur rendu avant publication. [Snapshot WordPress](../db/blog_wordpress_2026_10_08.json)
- Vérifier avec le propriétaire la liste complète des points de vente, leurs coordonnées et leur affichage sur la carte Mapbox et dans la liste publique. [Liste confirmée](../db/stockists_confirmed.yml) · [Carte](../app/javascript/controllers/stockist_map_controller.js)

## 3. Recetter la commande de bout en bout

Préparer avec le propriétaire un scénario borné, les destinataires, le montant, l’autorisation de test et le critère d’arrêt. Couvrir le panier, le devis et ses remises, le choix Mondial Relay et les CGV, la redirection Stripe, le paiement et le webhook, le suivi client, les deux mails, la fiche admin et la transmission Sendcloud. Vérifier en particulier la reprise du point sélectionné dans Sendcloud. L’achat ou l’impression d’une étiquette et le remboursement d’une transaction live éventuelle sont des opérations à autoriser selon le scénario. Tester les variantes domicile, Point Relais et Locker au niveau nécessaire pour couvrir les écarts constatés.

- **Stripe Checkout test vérifié en local.** Paiement direct et abandon puis reprise à 37,90 € TTC, avec webhook signé et notifications simulées uniques pour chacun des deux paiements. Le rejeu du webhook a été vérifié en test d’intégration. [Recette Stripe](HANDOVER.md#recette-stripe-checkout-en-mode-test)
- **Sendcloud Orders API v3 vérifié.** Deux commandes fictives payées via Stripe test ont été transmises depuis le back-office local. Le détail Orders restitue l’identifiant du Point Relais et du Locker choisi dans Rails. La recherche d’expéditions retourne zéro colis pour les deux commandes. La préparation manuelle et le rattachement d’une expédition restent à recetter au stade opérationnel. [Recette Sendcloud Orders](HANDOVER.md#recette-sendcloud-orders-api-v3)
- **Interface en français vérifiée en local.** Rails et Stripe Checkout test ont été contrôlés dans Chrome réglé en anglais sur mobile et ordinateur. Le widget officiel reçoit `fr-fr`. La faute du message sans résultat, les textes anglais de ses fiches et les libellés Mapbox relèvent des fournisseurs. Vérifier la langue des tableaux de bord dans une session vendeur authentifiée, puis contrôler les deux commandes Sendcloud déjà importées. [Recette et captures du sélecteur](HANDOVER.md#traduction-du-sélecteur-point-relais-et-locker)

**Résultat attendu** — Chaîne démontrée et références de recette datées, rapprochement des montants et du statut, reprise du bon point confirmée, blocages restants consignés. [Parcours](ARCHITECTURE.md#checkout-invité-commande-et-stripe) · [Expédition](ARCHITECTURE.md#livraison-et-expédition)

## 4. Préparer la bascule du domaine et l’ouverture du checkout

Préparer l’ordre des opérations et le repli avec le propriétaire. Vérifier le DNS, le certificat, les hôtes Rails, les URL de retour, la destination webhook Stripe, les liens d’emails, les canonicals, le sitemap et les redirections WordPress. Prévoir des contrôles avant et après bascule, et un accord explicite pour l’ouverture du checkout. La garde de vente doit permettre de refermer les nouvelles ventes tout en conservant le règlement des sessions live déjà émises.

**Résultat attendu** — Plan de bascule et de repli utilisable, objectifs de recette atteints et décision d’ouverture explicite. [Préparation B10](TICKET_22E2_B10_PREPARATION_OUVERTURE.md) · [Hébergement](ARCHITECTURE.md#hébergement-et-configuration)

## 5. Travaux ultérieurs

- Améliorer la lisibilité et l’exploitation du back-office à partir des besoins observés pendant les premières commandes.
- Préparer le bilan annuel avec un export simple des commandes, de la TVA et une trace exploitable des remboursements manuels Stripe.
- Remplacer les visuels provisoires des lots lorsque les photos de conditionnement sont disponibles. [Note du 3 décembre](passation/SVL-rails_PASSATION.md)
