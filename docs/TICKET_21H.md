# Ticket 21H — Codes promotionnels et administration

## Audit, portée et état réel

Branche `boutique`, état initial propre. Relecture des rapports 21C/21D, des
travaux catalogue/historique et de 21G ; audit technique et README pour les
conventions antérieures. Inspection de PricingRule, Product, Order/OrderItem,
CheckoutAttempt, SessionCart, CheckoutOrder, de l'administration Devise, des routes,
formulaires Simple Form/Bootstrap et tests.

PricingRule reste distinct : ses champs historiques ne représentent pas un code
unique, sa période ni des quotas. Aucun moteur existant n'est remplacé et aucune
règle de remise automatique n'est ajoutée.

**Les promotions ne sont reliées ni au panier ni au checkout ou à Stripe.**
Aucun code réel créé, activé ou envoyé. Aucun endpoint public de validation,
campagne automatisée, email marketing ou segmentation. Le service est une
quotation interne réutilisable, sans écriture et sans réservation de quota.

## Modèles et migration

Migration additive `20261015180000_create_promotion_codes.rb`, appliquée localement.
Deux tables nouvelles ; aucune colonne Order/Product modifiée, aucune réécriture
de données historiques.

### PromotionCode

- `code` : obligatoire, trim et majuscules, unicité insensible à la casse côté
  modèle et index unique PostgreSQL sur `lower(code)`. Lettres ASCII, chiffres,
  tirets/underscores ; longueur maximale 64 caractères.
- `discount_percent` : decimal sans échelle imposée, strictement positif et ≤ 100.
  Accepte les pourcentages fractionnaires sans arrondi préalable en base.
- `fixed_amount_cents` : entier strictement positif.
- Un seul de ces deux champs doit être renseigné, validation et contraintes SQL.
- `starts_at` / `ends_at` facultatifs ; début inclus, fin exclue, fin strictement
  postérieure au début si tous deux présents. Une date fournie mais invalide est
  refusée. Dates saisies dans le fuseau applicatif indiqué dans le formulaire
  (UTC dans la configuration actuelle), sans modification globale du fuseau.
- `minimum_subtotal_cents` : entier ≥ 0 facultatif, produits TTC avant remise.
- `max_uses` : entier > 0 facultatif, quota global d'utilisations confirmées.
- `once_per_customer` : booléen, défaut false.
- `active` : booléen, défaut false, activation manuelle uniquement.
- Les entiers monétaires et quotas sont bornés au stockage signé 32 bits.

Contraintes SQL : unicité, choix exclusif/présence de remise, bornes de réduction,
minimum non négatif, quota positif et ordre des dates. Les codes utilisés sont
protégés contre destroy par l'association restrictive et la clé étrangère.

### PromotionCodeRedemption

Registre préparatoire des utilisations **confirmées**, sans écrivain dans le
cycle de commande actuel : promotion_code_id, order_id, customer_email normalisé,
discount_cents exact, promotion_snapshot JSONB, confirmed_at et timestamps.

Une FK vers chaque parent et un index unique order_id imposent au plus une
promotion confirmée par commande. L'email est trim/downcase. Le montant est un
entier non négatif. L'horodatage de confirmation et un snapshot complet contenant
les paramètres commerciaux du code sont requis. Le snapshot conserve notamment
le pourcentage sous forme de chaîne décimale, le montant fixe, le minimum, les
quotas, les dates, le code et la devise EUR ; la remise exacte est une colonne
séparée. Une modification du code ne réécrit pas ce JSON ni la remise historique.

Ces attributs sont readonly via les écritures Active Record normales, et destroy
est refusé sur le registre. La suppression d'un code utilisé est refusée ; aucune
route de suppression ni d'édition du registre. Les écritures SQL directes restent
une responsabilité d'exploitation : ce ticket ne crée pas de journal SQL inviolable.
Une entrée du registre ne prouve pas à elle seule un paiement : le futur écrivain
devra la créer uniquement après confirmation authentifiée, conformément à 21C.

## Administration

`/admin/promotion_codes` : liste des codes, valeur de remise, période/fuseau,
minimum, nombre d'utilisations confirmées et maximum, limite par email, activation
manuelle et liens de modification. Les comptes confirmés viennent du registre,
agrégés sans afficher de liste d'emails. Ils restent à zéro dans la base réelle
puisque le cycle de confirmation n'est pas branché.

Routes index/new/create/edit/update uniquement. Boutons Activer/Désactiver via
PATCH autorisé. Simple Form et Bootstrap existants, erreurs serveur affichées,
choix exclusif pourcentage/montant fixe expliqué dans le formulaire.

Admin::BaseController assure authentification Devise et contrôle admin à chaque
requête. Visiteur : redirection connexion ; client : 403. Les paramètres permis
sont exclusivement ceux de la promotion, sans rôles, commandes, compteurs ni
utilisations imbriquées. CSRF Rails conservé ; aucun controller API ni exemption.
L'administration est la seule interface ajoutée, et n'expose aucun client.

## Service de validation et calcul

`ValidatePromotionCode.new(code:, items:, customer_email: nil, at: Time.current).call`

`items` est un Hash d'identifiants de produits vers des quantités entières positives,
par exemple `{ product.id => 2 }`. Les IDs chaînes sont acceptés ; doublons après
normalisation, panier vide, quantités non entières ou hors borne sont refusés.
Le service recharge les produits avec Product.purchasable et leurs prix en base :
aucun sous-total, taux, prix ou montant de transport envoyé par un navigateur n'est
accepté comme entrée monétaire. Un produit inactif, temporairement indisponible ou
absent invalide la quotation complète, au lieu de l'exclure silencieusement.

Contrôles : recherche du code normalisé, activation, dates, panier, sous-total
produits, minimum avant remise, quota confirmé et limite par email. Toutes les
références actives et achetables sont éligibles, sans ciblage. Les sous-totaux
hors borne du stockage actuel sont refusés.

Le résultat expose `success?`, promotion_code_id, subtotal_cents, discount_cents,
discounted_subtotal_cents, snapshot, error_code et message. Une erreur renvoie
zéro remise et aucun snapshot exploitable comme promotion acceptée. Codes métier :
unknown_code, inactive_code, not_started, expired, invalid_cart,
unavailable_products, insufficient_subtotal, quota_reached, customer_required,
already_used. Aucun message ne révèle l'email ou la commande d'un autre client.

Un seul code scalaire par appel, aucun mécanisme de cumul. Le futur checkout doit
également garantir ce choix unique sur sa commande : pas de somme de plusieurs
quotations. L'index unique order_id protège déjà le registre confirmé.

### Calculs et arrondis

- Sous-total éligible = somme des prix TTC en centimes relus × quantités.
- Pourcentage : `subtotal * BigDecimal(percent) / 100`, arrondi HALF_UP une seule
  fois au centime sur le sous-total total, puis conversion en entier.
- Fixe : montant entier en centimes ; dans les deux cas, réduction plafonnée au
  sous-total éligible. Total produits après remise = sous-total − remise, jamais
  négatif. Un résultat de remise nul est possible sur un petit panier après arrondi.
- Aucun flottant binaire utilisé pour les calculs monétaires. Exemple : 12,5 % de
  100 centimes = 12,5 centimes, arrondis à 13 ; pour 200 centimes, 25 centimes.
- Les frais de transport sont absents de cette base de calcul. Le minimum est
  évalué avant remise. Le futur seuil de livraison gratuite devra être évalué sur
  `discounted_subtotal_cents`, après remise ; aucune livraison calculée ici.

## Limites par client

La comparaison utilise l'email normalisé pour invités et comptes connectés.
Pour un code limité par client, une adresse syntaxiquement valide est nécessaire.
L'historique reste associé au même promotion_code_id même si son libellé change.

Une adresse n'est pas une preuve d'identité : alias, variantes avec + et plusieurs
adresses permettent des usages distincts ; une adresse partagée peut limiter
plusieurs personnes. Pas de suppression des +, points ou règles spécifiques à un
fournisseur. Pas de fusion implicite avec un compte ou une identité. Les quotas
sont des règles commerciales, pas une garantie d'identification physique.

## Quotas concurrents : conception pour l'intégration future

La validation actuelle est **consultative** : lire un nombre d'utilisations ne
réserve rien et deux quotations simultanées peuvent toutes deux être valides.
Le registre et l'index unique commande préparent la confirmation, mais ne suffisent
pas à assurer seuls le quota global ou par email entre deux commandes différentes.
Aucun écrivain de réservation/confirmation n'est implémenté dans ce ticket.

Stratégie proposée pour le futur ticket, à valider avec les politiques métier :

1. Ajouter une réservation persistante, rattachée à l'identité de tentative 21D et
   à la future commande, avec unicité par tentative/commande, email normalisé,
   état et snapshot du devis. Ne pas utiliser la session seule comme compteur.
2. Dans la transaction de création de commande existante, verrouiller la promotion
   (`SELECT ... FOR UPDATE`) puis relire sa validité. Vérifier le quota contre
   **confirmations + réservations encore bloquantes**, et la limite email contre
   ces mêmes états. Tous les écrivains doivent prendre le même verrou et respecter
   un ordre commun des verrous avec CheckoutAttempt/Order/Product pour éviter les
   interblocages. Créer la réservation et le snapshot une seule fois.
3. Une répétition de la tentative retrouve sa commande et son snapshot sans nouvelle
   réservation, sans recalcul d'une remise déjà enregistrée et sans doubler les
   compteurs. Abaisser un quota ou désactiver le code ne réécrit aucune commande
   déjà figée ; tant que le quota disponible est insuffisant, refuser les nouvelles
   réservations. Les réservations déjà accordées sont honorées selon la politique
   à arrêter pour l'intégration.
4. Confirmation d'un paiement vérifié : verrouiller les mêmes ressources, convertir
   atomiquement la réservation en confirmation et insérer une seule entrée du
   registre (order_id unique). Les webhooks répétés sont sans effet supplémentaire.
   Créer le registre depuis le snapshot de commande, pas depuis le code courant.
5. Affichage du panier : aucune réservation et aucune confirmation. Réserver au
   moment de la création de commande seulement, avant l'ouverture du paiement.

### Abandon, échec, annulation, paiement incertain ou tardif

- Un simple abandon navigateur ne prouve pas qu'une session Stripe est impayable.
  Conserver la réservation tant que le paiement reste possible ou incertain.
- Un échec de tentative de paiement peut être suivi d'un nouvel essai : ne pas
  libérer automatiquement le quota tant que la session peut encore être payée.
- Expiration/libération : un TTL peut déclencher une vérification, mais ne doit
  jamais libérer à lui seul un quota lié à un paiement potentiellement payable.
  Confirmer d'abord l'état distant et l'impossibilité de paiement selon 21C.
- Annulation sécurisée : libérer seulement après les contrôles d'expiration/non
  paiement existants et une transition locale cohérente, atomiquement avec la
  réservation. Ne pas maintenir de transaction SQL pendant l'appel réseau Stripe.
- Timeout/crash ou issue inconnue de création de session : réservation bloquante
  et reprise/rapprochement selon le marqueur d'incertitude 21C ; ne pas déduire
  l'absence de paiement d'une erreur réseau ni créer une seconde réservation.
- Paiement finalement confirmé : consommation définitive, même s'il arrive après
  un abandon navigateur. Un paiement anormal sur commande annulée suit l'incident
  de rapprochement 21C ; ne pas ignorer l'encaissement pour faire respecter un quota
  ni modifier automatiquement le montant payé. Réconciliation administrative si
  une incohérence exceptionnelle a déjà libéré le quota.
- Proposition conservatrice : un remboursement ne recrédite pas automatiquement
  un quota confirmé ; une éventuelle restitution nécessite une politique séparée
  et une trace explicite, sans effacer l'utilisation historique.

Ces transitions, la libération, les traitements de récupération et les tests
concurrents correspondants restent à implémenter ensemble, hors de ce ticket.

## Adaptations du futur checkout

- Raccorder une seule promotion à une tentative, avec revalidation et réservation
  atomiques. Ne jamais considérer le résultat consultatif actuel comme un droit
  permanent à une remise ou un quota acquis.
- Ajouter les champs nullable de snapshot promotionnel sur la future commande
  (code, paramètres commerciaux, sous-total éligible), ou une association de
  réservation conservant ces données ; utiliser Order.discount_cents existant pour
  le montant exact. Les anciennes commandes restent sans promotion, sans backfill.
- Figer ces données lors de la création, avant Stripe, et les préserver sur reprise
  21D et confirmation : le registre confirmé recevra le même snapshot plus tard.
- Adapter ensemble calculs de total, paramètres Stripe et vérifications webhook :
  aujourd'hui Stripe refuse les remises non nulles. Ce ticket ne change pas cette
  protection ni les montants acceptés. Prévoir la ventilation de remise entre
  lignes et les règles fiscales dans leur ticket dédié.
- Brancher réservation, confirmation, expiration et incidents avec des tests de
  concurrence, paiements tardifs et pannes ; valider la politique d'annulation.

## Fichiers et vérifications

Créés : PromotionCode, PromotionCodeRedemption, ValidatePromotionCode,
Admin::PromotionCodesController, quatre vues d'administration, une migration,
les tests des deux modèles, du service, de l'administration et un test système,
ainsi que ce rapport. Modifiés : routes, lien du tableau de bord et schéma généré.
Aucun fichier d'implémentation du panier, du checkout, des paiements, webhooks,
mailers, livraisons, PricingRule, catalogue ou commandes n'a été modifié.

- `bin/rails test` : **280 tests, 2990 assertions**, aucun échec, erreur ou skip.
- `bin/rails test:system test/system/admin_promotion_codes_test.rb` : la commande
  exécute la suite système dans cet environnement, **18 tests, 639 assertions**,
  aucun échec, erreur ou skip. Chrome local fixé avec `SE_OFFLINE=true`
  et `SE_BROWSER_VERSION=155.0.8059.39`, log `/tmp/svl-ticket21h-system.log`.
- RuboCop : **11 fichiers Ruby écrits à la main**, aucune infraction.
  Le schéma conserve le format généré par Rails.
- `git diff --check` : réussi.
- Modèles : normalisation et unicité insensible à la casse, y compris index SQL,
  remises exclusives/bornes, dates, booleans, quotas entiers, snapshot indépendant,
  historique readonly, refus de suppression d'un code utilisé, unicité par commande.
- Service : recherche, taux entier/fractionnaire, montant fixe, plafonnement,
  arrondi HALF_UP, début inclus/fin exclue, minimum avant remise, quota confirmé,
  email normalisé, produits indisponibles, quantités invalides, absence d'écriture.
- Administration : création/modification/activation/désactivation et erreurs,
  accès refusé pour visiteurs/clients, révocation de rôle, paramètres filtrés,
  compteur confirmé sans exposition d'email ni route de suppression.
- Régressions : prix et commandes inchangés ; même un code actif à 100 % soumis
  dans les paramètres du panier/checkout actuel n'applique aucune remise et ne
  crée aucune utilisation. Les suites existantes paiement, 21C, 21D et 21G passent.
- Contrôle development en lecture seule après migration : **zéro code réel et
  zéro utilisation**, quatre produits toujours inactifs avec IDs/prix inchangés,
  deux commandes et une ligne préservées. Empreinte des attributs Order, OrderItem,
  PricingRule, CheckoutAttempt et StripePaymentIncident identique au reçu après
  import 21F. Aucun appel Stripe, paiement réel ou email marketing effectué.
- Captures historiques régénérées par les anciens tests système remises à leur
  contenu initial ; elles ne font pas partie du ticket.

Arrêt après 21H, sans branchement des promotions au cycle de commande actuel.
