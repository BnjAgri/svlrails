# Ticket 21O-B4 — Raccordement contrôlé du checkout invité

Branche : `boutique`. Référence de départ : `fd44feb` (21O-B3/B3-bis).

Le formulaire invité est raccordé à la création commerciale, à la réservation
promotionnelle et à la préparation Stripe. Le parcours complet est exercé avec
des capacités injectées sous Rails test et des fournisseurs synthétiques.
**Le checkout public demeure fermé. Aucun appel financier distant, expédition,
déploiement ou activation commerciale.**

## 1. Audit préalable

Lecture intégrale des rapports [21O-A](TICKET_21O_A.md),
[21O-B1](TICKET_21O_B1.md), [21O-B2](TICKET_21O_B2.md),
[21O-B3](TICKET_21O_B3.md), [21O-B3-bis](TICKET_21O_B3_BIS.md), puis des contrats
[21K](TICKET_21K.md), [21L](TICKET_21L.md), [21L-bis](TICKET_21L_BIS.md),
[21M](TICKET_21M.md) et [21N](TICKET_21N.md).

Les implémentations examinées comprennent les gardes commerciale et sandbox,
`CheckoutAttempt`, le formulaire et le contrôleur invité, `CommercialCheckout`,
`CalculateCommercialCheckout`, `Delivery::Preparation`, le registre de colis,
les adaptateurs et transports de livraison, `PromotionReservations`,
`StripeCheckoutRequest`, `PrepareStripeCheckoutSession`, `StripeOrderLock`,
`CommercialCheckoutPayment`, `CommercialCheckoutCancellation`, les notifications,
le webhook HTTP et ses traitements, ainsi que les entrées historiques de
création, paiement et annulation. Les scénarios concurrents PostgreSQL existants
ont été conservés et rejoués.

Constats structurants : 21O-A possède déjà la transaction de création et les
contrôles de disponibilité ; 21M possède les réservations et leur registre ;
21N possède les générations et leurs clés d’idempotence. Aucun de ces mécanismes
n’est réimplémenté dans le navigateur ou le contrôleur.

## 2. Composants raccordés

| Composant | Raccordement |
| --- | --- |
| Formulaire et confirmation 21O-B3 | Après acceptation du devis, action distincte « Enregistrer ma commande ». Validation serveur des coordonnées, du mode relais et de l’acceptation liée au panier. |
| `CommercialCheckout#create!` | Revalidation livraison, produits, promotion et empreinte 21K ; création atomique et retour idempotent du résultat existant. |
| `PromotionReservations` | Réservation 21M dans la transaction de création ; confirmation par le traitement financier existant. |
| `CommercialCheckout#prepare!` | Appel après commit de la commande. Persistance de la génération 21N, sans émission réseau. |
| `CommercialCheckout#pay!` | Action de test séparément autorisée, utilisant exclusivement un client injecté. Aucun client Stripe réel n’est construit. |
| Suivi invité | Nouvel écran `/commande/status`, réservé au propriétaire de `CheckoutAttempt`, affichant les montants et la livraison historisés. |
| Annulation | POST explicite vers `CommercialCheckout#cancel!` ; conservation de la réservation lorsque la situation financière est incertaine. |
| Webhook | Transport signé existant et traitement 21O-A/21N inchangés. Injection du handler commercial uniquement dans les tests, après authentification HTTP. |

Les routes nouvelles passent toutes par la garde fermée du même contrôleur.
Le suivi, la préparation, le paiement de test et l’annulation exigent un jeton
de commande existant, de type chaîne, appartenant à la session courante. Un jeton
absent, inconnu ou mal formé ne peut pas sélectionner implicitement la commande
courante. Les commandes historiques, rattachées à un compte, ou issues du banc
sandbox sont refusées par ce suivi.

`CommercialCheckout` accepte désormais un `attempt_token` explicite, optionnel,
pour reprendre une commande de la même session après le début d’un autre panier.
Il réutilise `CheckoutAttempt.for_session` et ses contrôles de propriété ; ses
verrous, calculs et transactions restent identiques. Le défaut reste inchangé
pour les appelants existants, dont le banc 21O-B2.

## 3. Transitions et frontières transactionnelles

| Étape | Garanties |
| --- | --- |
| Recherche, devis, confirmation | Aucun Order, réservation ou génération Stripe ; marqueur de confirmation de session lié au jeton et au digest. |
| Soumission initiale | Formulaire valide, acceptation présente, devis encore valable, vérification du relais et du colis hors transaction SQL. Les montants transmis par le navigateur sont ignorés. |
| Création 21O-A | Verrou CheckoutAttempt, puis promotion et produits ordonnés ; recalcul 21K et comparaison du digest. Order, OrderItems, réservation, association de la commande et deux notifications Solid Queue sont atomiques. |
| Préparation 21N | Après commit précédent : verrou consultatif et transaction courte Order → génération. Aucun appel Stripe de `prepare!`. Une panne laisse la commande reprenable depuis son suivi. |
| Émission simulée | Autorisation de test supplémentaire ; `pay!` réutilise la génération et sa clé. Appels du double hors transaction SQL. Timeout : état `creating` conservé, aucune deuxième commande ou nouvelle clé. |
| Retour navigateur | GET en lecture ; `paid`, `payment_status`, `session_id` ou `cancelled` ne modifient rien. Le suivi attend la confirmation serveur. |
| Webhook authentifié | Transaction existante : Order payé et `paid_at`, réservation confirmée, utilisation promotionnelle, génération et notifications. Rejeu sans double notification ni double utilisation. |
| Annulation | Vérification financière existante sous verrou consultatif, hors transaction pendant les appels du double ; annulation/libération atomiques seulement après preuve suffisante. Incertitude : review et capacité conservée. |

Un replay après commit retrouve la commande avant la validation du formulaire,
la lecture du catalogue ou un nouvel appel de livraison. Les doubles clics
concurrents restent sérialisés par 21O-A. Le panier consommé ne permet pas une
deuxième commande par simple resoumission ; un ajout volontaire ultérieur démarre
une autre génération de panier selon le comportement existant de `SessionCart`.

## 4. Messages et suivi client

Le parcours présente la confirmation du devis, le besoin d’actualiser un devis
périmé ou modifié, le retrait d’un produit indisponible, l’indisponibilité du code
promotionnel et le choix d’un autre relais. Les erreurs de la dernière vérification
21M sont traduites sans modifier leurs codes internes.

Le suivi distingue commande enregistrée, préparation en attente ou incertaine,
paiement à confirmer, vérification financière nécessaire, paiement confirmé et
commande annulée après vérification. Les échecs temporaires invitent à reprendre
la même commande. Une reprise de préparation n’affirme pas l’absence de paiement :
une émission précédente peut avoir eu un résultat inconnu.

Le statut financier affiché provient exclusivement de l’Order persistant et des
générations existantes. « Paiement confirmé » exige un statut payé/expédié/terminé
et `paid_at`, sans incident financier non résolu. Aucun nouveau statut financier,
calcul ou champ de base de données n’est introduit.

Le suivi conserve une page unique, les montants TTC existants, la séparation
destinataire/relais et les boutons tactiles. L’enregistrement et les actions du
suivi utilisent des formulaires ordinaires et une redirection 303. Le résultat reçoit un focus natif sur son titre
après action ; aucun défilement JavaScript n’est ajouté. Le bouton Stripe reste
désactivé dans le rendu normal. Un bouton vers le double n’apparaît que si une
fixture Rails test accorde explicitement l’autorisation d’émission.

## 5. Protections et parties non activées

- `CommercialCheckoutAccess.public!` reste inchangé et refuse systématiquement.
  Les factories applicatives du contrôleur restent fermées ; aucune configuration,
  ENV, donnée de session, permission administrateur ou paramètre HTTP ne les ouvre.
- La capacité UI est le renderer explicitement chargé depuis `test/support`,
  protégé par `Rails.env.test?` à son chargement et à chaque accès. L’émission et la
  redirection ont une seconde autorisation de test, désactivée par défaut.
- La redirection exige `livemode: false`, un identifiant `cs_test_` et une URL HTTPS
  de `checkout.stripe.com`, sans identifiants ni port alternatif. Elle utilise le
  résultat du service, jamais une URL fournie par le navigateur. Les tests HTTP
  vérifient l’en-tête Location ; aucun navigateur n’ouvre Stripe.
- Contrôle de propriété avant lecture/mutation, indépendamment d’une connexion
  administrateur. Aucun `checkout_order_id` historique n’est créé. Le jeton seul
  ne suffit pas à consulter une commande depuis une autre session.
- CSRF conservé sur tous les POST ; réponses privées `no-store`, `noindex,
  nofollow` et `Referrer-Policy: no-referrer`. Le filtrage des coordonnées et des
  jetons reste en place. Le retour navigateur n’est jamais une preuve financière.
- Registre de colis vide par défaut, sans profil opérationnel ajouté. Les profils
  des tests sont explicitement synthétiques. Home et Corse restent bloqués.
- Aucun changement de politique, prix, calcul, fiscalité, schéma ou migration.
  Aucun changement de garde, de banc sandbox, de recette archivée, de traitement
  webhook, de mécanisme de réservation ou d’envoi d’expédition.
- Les seules écritures métier de cette intervention proviennent des suites Rails
  test. Aucun paiement distant, SMTP, Sendcloud/IGN réel, étiquette, expédition,
  activation de compte, déploiement ou ouverture publique.

## 6. Vérifications

Les nouveaux scénarios HTTP couvrent : achat avec/sans code ; confirmation
obligatoire ; panier, prix ou délai modifiés ; produit indisponible ; dernière
utilisation promotionnelle consommée après devis ; relais fermé ; Home/Corse ;
refus final de réservation ou d’éligibilité Stripe ; rollback d’une notification
à la création ; préparation impossible après commit et reprise ; timeout avec
requête/clé/génération identiques ; URL de redirection trompeuse ; notification
de paiement échouée puis webhook signé répété ; retour navigateur avant webhook ;
annulation incertaine et annulation sans émission ; autre session, y compris
administrateur ; jeton inconnu/absent/mal formé ; CSRF ; fermeture publique.

Les tests de refus development/production exécutent les mêmes actions HTTP avec
`Rails.env` substitué, y compris avec le renderer de test présent et un admin.
Ils vérifient le refus avant toute création ou fournisseur. Les tests Rails
sans renderer vérifient aussi la fermeture sous Rails test.

La suite existante exerce les courses réelles sur connexions PostgreSQL distinctes :
deux commandes pour la dernière promotion, double clic sur la même commande,
rollback du premier créateur laissant la capacité au concurrent, webhook pendant
annulation et webhook précédant le retour de création Stripe. Aucun verrou SQL
n’est remplacé par un double.

Deux nouveaux parcours navigateur au clavier couvrent le devis avec promotion,
l’enregistrement, le suivi en attente et le webhook HTTP signé jusqu’à l’affichage
payé : 390 px avec Stimulus, 320 px avec JavaScript désactivé par Chrome. Focus
réel et absence de débordement horizontal vérifiés. Les parcours 21O-B3/bis
existants à 320/390 px avec/sans JavaScript restent dans la suite complète.

Les constructeurs de client Stripe réel et de transport Delivery réel sont
interdits dans les nouveaux parcours connectés. Les fournisseurs injectés sont
des doubles. Les callbacks Stripe enregistrent l’absence de transaction SQL lors
des appels. Les notifications sont insérées dans la base test puis nettoyées,
sans exécution SMTP.

| Vérification | Résultat |
| --- | --- |
| `bin/rails test` | **559 tests, 12 675 assertions**, aucune erreur, aucun échec, aucun skip. |
| `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` | **30 tests, 934 assertions**, aucune erreur, aucun échec, aucun skip. |
| RuboCop sur les huit fichiers Ruby concernés, cache désactivé | Conforme, aucune infraction. |
| `git diff --check` | Conforme. |

Le dernier passage Rails inclut également la reprise de préparation après un
timeout : elle conserve la génération incertaine et ne prétend pas qu’aucun
paiement n’a eu lieu. Les premiers essais navigateur ont nécessité l’accès
autorisé au socket PostgreSQL et à Chrome en dehors du sandbox de fichiers ;
ils n’ont pas nécessité d’accès à un fournisseur distant.

Les quinze captures archivées régénérées par la suite système, dont celles de
21O-B3-bis, ont été restaurées à leurs octets initiaux ; aucun fichier de
`docs/screenshots/` n’est modifié. Journaux locaux : `/tmp/svl-ticket21ob4/`.

## 7. Obstacles avant recette préproduction

Les doubles ne valident ni les emballages réels, ni les contrats et droits du
compte Sendcloud, ni le compte Stripe, ses moyens de paiement et l’acceptation
effective de la requête par son API. Restent nécessaires :

1. Validation écrite des règles commerciales et fiscales, des minima/moyens de
   paiement et de la durée de réservation ; aucun de ces points n’est validé par
   les données synthétiques de ce ticket.
2. Mesure/pesée des emballages et validation des profils exacts de panier,
   expéditeur, services et contrats ; recette de disponibilité réelle séparément
   autorisée. Home et Corse demeurent des périmètres non ouverts.
3. Configuration vérifiée du compte Stripe, du domaine, des URL de suivi/retour,
   de l’API et du webhook de préproduction. Les URL et configurations des tests
   ne constituent pas une configuration commerciale. Le banc 21O-B2 reste réservé
   à sa recette ; il ne fournit aucune autorisation au checkout ordinaire.
4. Procédure de rapprochement des créations inconnues, paiements tardifs/doubles,
   réservations en review et notifications échouées ; surveillance des jobs et
   conservation des données personnelles. Aucune résolution automatique ajoutée.
5. Préparation des bases/migrations opérationnelles déjà exigées par les contrats,
   infrastructure compatible avec les verrous de session PostgreSQL, contrôle de
   débit et validation de recette. Tout raccordement distant ou assouplissement de
   la garde nécessitera un ticket et une autorisation distincts.

**Arrêt après 21O-B4. Aucun déploiement, appel financier distant ou ouverture publique.**
