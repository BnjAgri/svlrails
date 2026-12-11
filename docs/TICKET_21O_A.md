# Ticket 21O-A — Intégration technique du checkout commercial

Branche `boutique`, 19 octobre 2026. **Répétition technique en Rails test uniquement.
Aucun déploiement, ouverture publique, paiement, expédition ou achat d’étiquette.**

## 1. Audit préalable et cartographie

Lecture intégrale de [21I](TICKET_21I.md), [21J](TICKET_21J.md),
[21K](TICKET_21K.md), [21L](TICKET_21L.md), [21M](TICKET_21M.md),
[21N](TICKET_21N.md), [21L-bis](TICKET_21L_BIS.md), [21C](TICKET_21C.md)
et [21D](TICKET_21D.md), puis inspection des implémentations et tests.
Cartographie communiquée avant modification :

| Composant réel | Dépendance et point de régression |
| --- | --- |
| SessionCart / CheckoutAttempt / CheckoutOrder | Génération serveur, propriétaire et résultat unique ; ne pas supprimer silencieusement une référence indisponible avant le recalcul |
| CalculateCommercialCheckout / CommercialQuote | Seule autorité monétaire ; rattacher l’acceptation à la tentative et couvrir adresse, destinataire, email et colis |
| Order / OrderItem | Snapshots 21K immuables, nom 21F-bis ; vérifier les sommes entre tables avant commit |
| Delivery::Preparation / SendcloudRelay | Revérification hors SQL ; profil fixe d’aperçu insuffisant pour un panier variable |
| PromotionReservations | Quotas confirmés + held/review ; réserver dans la création, confirmer avec paid, libérer avec cancelled |
| StripeCheckoutRequest / StripeCheckoutAttempt / PrepareStripeCheckoutSession | Requête persistée, fenêtre de reprise et générations ; aucun raccordement à une factory Stripe réelle |
| StripeOrderLock / CreateStripeCheckoutSession / ExpireOrderCheckout | Préserver le verrou consultatif et le circuit historique ; empêcher qu’il traite un contrat commercial |
| ProcessStripeWebhook / OrderWorkflow / StripePaymentIncident | Paiement et jobs atomiques ; distinguer doublon, génération antérieure, retard et second encaissement |

Le code confirme que 21M et 21N n’étaient pas raccordés aux transitions. 21N
conserve les sessions dans son registre, sans les recopier sur Order pendant
l’émission. L’expiration historique ne renvoie pas de preuve structurée. Une
commande commerciale ne peut donc pas passer dans ce chemin par simple adaptation
des montants ; les entrées historiques refusent désormais explicitement ce cas.

## 2. Services et garde centrale

[CommercialCheckout](../app/services/commercial_checkout.rb) fournit, uniquement
via `for_test`, `quote!`, `create!`, `prepare!`, `pay!` et `cancel!`. Il reçoit la
session invitée, l’email, les règles fiscales serveur, Settings 21N, un registre
de colis, une factory de préparation de livraison et un client Stripe injecté.
Aucun compte client supplémentaire, prix, politique ou fournisseur implicite.

[CommercialCheckoutAccess](../app/services/commercial_checkout_access.rb) refuse
toujours `public!`. Il n’existe **aucun interrupteur ENV, paramètre HTTP ou réglage
permettant l’ouverture**. `for_test` est absent de CommercialCheckout et
ProcessStripeWebhook lors d’un démarrage hors test ; leurs opérations internes
vérifient également l’environnement à l’exécution. Le constructeur de
CommercialCheckout est privé. Settings doit être explicite et `livemode: false`.
Une configuration absente ou incorrecte est refusée.

La préparation 21N `prepare!` est désormais elle aussi interdite hors test ;
`call` conserve sa garde environnement + client injecté. Aucune factory Stripe
réelle ajoutée. CheckoutOrder, CreateStripeCheckoutSession, ExpireOrderCheckout
et les transitions OrderWorkflow refusent les contrats commerciaux, y compris
après relecture de la commande. Leurs erreurs sont adaptées aux erreurs métier
déjà traitées par leurs contrôleurs. Les contrats sans commercial_version gardent
leurs chemins et garanties historiques.

Aucune nouvelle route, vue publique, action admin de paiement commercial, tâche
ou callback automatique. Le webhook HTTP normal refuse le contrat commercial,
même signé et accompagné de paramètres d’activation. Les tests peuvent injecter
explicitement le handler `ProcessStripeWebhook.for_test` après la vérification
de signature du transport, sans réglage persistant de l’application.

## 3. Devis, commande et reprise

Migration additive `20261019120000` : `commercial_quote_snapshot` JSONB et
`commercial_quoted_at` sur CheckoutAttempt ; CHECK imposant les deux valeurs
absentes ou un objet non vide avec date. Ajout nullable `reason` aux incidents.
Aucun backfill, changement des tables historiques destructif ou nouvelle table.
Migration appliquée **uniquement en test** ; schéma de référence mis à jour.
La base development reste sans cette migration. Tout usage ultérieur du nouveau
code dans un environnement opérationnel exige la migration avant le code.

`quote!` relit les produits actifs/achetables, conditions et capacité promotionnelles
côté serveur. Il appelle 21K et enrichit son objet valeur avec l’email normalisé,
la sélection vérifiée et le profil colis. Aucun second calcul de prix, remise,
seuil ou taxe. L’empreinte canonique couvre ces données et reste indépendante
de l’instant de vérification de disponibilité. Le devis complet est conservé sur
la tentative propriétaire. Aucun quota réservé lors de cet aperçu.

Le panier autoritaire est la valeur brute de la session chiffrée. SessionCart
reste responsable des générations et éditions ; sa lecture d’affichage retire
les produits indisponibles. L’orchestrateur évite volontairement cette
normalisation afin de refuser le panier entier si une référence disparaît.

`create!` vérifie d’abord le propriétaire et retourne une commande commerciale
invitée déjà associée, sans nouveau fournisseur, recalcul ni notification. Sinon,
il revérifie la livraison hors SQL, puis le devis sauvegardé, son délai, la
référence acceptée et le panier relu sous verrous. Toute divergence demande une
nouvelle confirmation. Les données du navigateur ne fournissent aucun montant,
taux, département résolu, adresse canonique ou contrat de transport autoritaire.

Order et OrderItems reçoivent les snapshots 21K ; la sélection et le colis sont
dans delivery_snapshot, avec la date effective de revérification. Le constructeur
21N contrôle les sommes des lignes, remises et montant Stripe **dans cette même
transaction**, sans génération ni réseau. La réservation 21M, la liaison de
tentative et les deux jobs initiaux sont ensuite enregistrés atomiquement.
Un échec de notification annule l’ensemble ; la tentative peut être reprise.
Les désignations et montants restent indépendants des changements du catalogue.
Une indisponibilité avant création bloque ; une commande déjà créée conserve son
contrat et exige une intervention explicite si elle ne peut plus être honorée.

## 4. Verrous et frontières transactionnelles

| Opération | Ordre effectif et frontière |
| --- | --- |
| Devis et création | CheckoutAttempt → PromotionCode éventuel → Product par ID croissant ; transaction courte |
| Réservation initiale | Reprise du verrou sur l’Order nouvellement insérée, invisible aux autres transactions ; puis promotion/réservation 21M |
| Préparation/émission Stripe | StripeOrderLock ; transactions 21N Order → StripeCheckoutAttempt ; commit avant chaque appel du double |
| Paiement/incident | Order d’abord ; 21M prend PromotionCode → PromotionReservation ; mise à jour de génération ensuite ; un seul commit avec jobs |
| Annulation | StripeOrderLock pendant consultations sans transaction ; relecture Order, vérification des générations, cancelled + release 21M + observations de générations + job dans une transaction |

Une commande préexistante n’est jamais verrouillée après avoir pris sa promotion.
Les devis prennent les mêmes verrous que la création pour une observation cohérente.
Les reprises retournent leur résultat avant les verrous promotion/produits.
Les opérations réseau refusent une transaction externe. Le verrou consultatif
est conservé et les nouveaux chemins utilisent `Order.uncached`, comme 21N.
Les verrous de ligne restent disponibles au webhook pendant les consultations.
Les Queue des tests synchronisent les courses ; aucune synchronisation mémoire
ne constitue une autorité métier. Index uniques et CHECK PostgreSQL de 21D/M/N
restent les garanties fortes. Les connexions doivent préserver leur session SQL ;
le transaction pooling demeure incompatible avec StripeOrderLock.

## 5. Livraison et péremption

[Delivery::CartParcelProfiles](../app/services/delivery/cart_parcel_profiles.rb)
est un registre serveur **vide par défaut**. Une correspondance exacte SKU/quantités
et unique est requise, avec validation explicite, référence, configuration de
colis complète et exclusion `diagnostics_only`. Le profil capture poids emballé,
dimensions, expéditeur et empreinte de configuration incluant option et contrat.
Une mutation de configuration invalide la correspondance. Le contrat vérifié par
Preparation doit porter cette même empreinte. Le profil est revérifié après
consultations et sous les verrous produits.

Aucun fichier de diagnostic, profil DUO_POTS_250G, poids net ou estimation E/5
n’est chargé par ce registre. Les seuls profils fournis sont synthétiques et
définis dans les tests. Aucun profil réel n’est validé ou configuré par ce ticket.
La référence de validation est une attestation serveur à obtenir du propriétaire,
pas une certification que le logiciel pourrait produire.

Les jetons 21L restent liés à session/saisie/politique et expirent après dix minutes.
Le devis attaché à la tentative expire aussi après dix minutes. **Chaque création
revérifie les fournisseurs**, puis refuse une preuve de plus d’une minute lors de
la construction sous verrous. Une attente SQL excessive exige donc une nouvelle
vérification. Relais fermé, adresse/service/contrat/profil modifié, erreur réseau
ou connexion absente : refus, aucune substitution ni commande partielle.
Ces délais techniques ne libèrent jamais une réservation promotionnelle.

Les frais viennent exclusivement de 21K et du brouillon 21L : relais 390 sous
6000 après remise, gratuit dès 6000 inclus ; domicile 890 seulement avec le double
Home de simulation. Le vrai UnverifiedHome reste bloquant. Corse, fiscalité,
emballage, dimensions, coûts et conditions commerciales restent à valider.

## 6. Stripe et paiements

`prepare!` et `pay!` délèguent au registre 21N. Un timeout reprend exactement la
même génération, clé et requête ; pas de nouvelle clé arbitraire. Session inconnue,
ancienne création hors fenêtre, session potentiellement payable ou incohérente :
review/refus. Aucune lecture du catalogue pour construire la requête Stripe.
Les anciennes sessions restent identifiables ; leur expiration ne rouvre aucune
commande. Les tests existants de fenêtre 23 h et remplacement continuent de passer.

[CommercialCheckoutPayment](../app/services/commercial_checkout_payment.rb)
complète le handler test du webhook : vérifications événement/session, mode,
client_reference_id, EUR, montant entier, métadonnées exactes, génération,
empreinte, environnement de test et identifiant PaymentIntent. La génération doit
avoir été émise. Une session connue différente est refusée. Un webhook signé peut
identifier une génération `creating` avant le retour HTTP : sa session est alors
conservée dans la même transaction que la décision financière.

Paiement régulier : paid, paid_at, identifiants de session/intent sur Order,
confirmation 21M et registre, génération completed et deux jobs atomiques.
Une promotion expirée/désactivée après réservation conserve les conditions promises.
Une commande sans réservation fonctionne ; un snapshot promotionnel sans réservation
est refusé. Un événement répété ou un autre événement du même encaissement ne
consomme ni n’envoie une seconde notification.

## 7. Incidents et non-acquittement

Raisons conservées : paiement tardif, paiement sur génération antérieure, montant
ou devise différents, second encaissement distinct, état déjà à rapprocher.
Order reste cancelled après paiement tardif ; aucun paid_at, réouverture,
remboursement ou envoi automatique. Une réservation released repasse en review
en conservant la preuve initiale et rebloque le quota. Le motif et l’alerte demandent
le rapprochement de la capacité, y compris après réattribution éventuelle.

Un encaissement distinct est tracé même si Order est paid/sent/done. Sa promotion
déjà confirmed et son registre restent inchangés. Déduplication des incidents par
event ID, alertes par session **et PaymentIntent**, afin qu’un nouvel encaissement
ne soit pas masqué par une alerte antérieure. Les générations nonpayable anciennes
gardent cet état lorsqu’un successeur existe : les changer en review violerait
l’index d’unicité sans empêcher un encaissement réellement déjà survenu.
L’incident porte la vérité financière à rapprocher.

Incident, réservation, état de génération et job d’alerte sont atomiques. Échec
d’insertion, confirmation promotionnelle ou mise en queue : rollback et exception
propagée ; le contrôleur n’acquitte pas un traitement échoué. L’alerte mail et le
texte admin existants décrivent désormais un incident financier sans supposer
que toute commande concernée soit annulée. Aucune refonte administrative.

## 8. Annulation et libération

[CommercialCheckoutCancellation](../app/services/commercial_checkout_cancellation.rb)
ne possède aucune factory cliente. Sous StripeOrderLock, il relit **toutes les
générations émises**, y compris les anciennes nonpayable, hors SQL. Il vérifie
l’identité distante avant toute expiration simulée, puis relit expired/unpaid ;
un PaymentIntent éventuel doit être retrouvé sous le même ID et canceled.

Création inconnue sans session, réponse incomplète, état payable ou réseau en échec :
pas d’annulation ni libération. La réservation et la génération courante passent
en review lorsque possible ; le quota reste bloqué. Une reprise de paiement après
ce signal de rapprochement demande une résolution explicite, pas une nouvelle clé.

La transaction finale revalide Order et les identités/états de toutes les générations.
Elle conserve la preuve complète, recopie la dernière session observée sur Order
pour le contrat de release! 21M, écrit cancelled et libère atomiquement. Une
génération préparée jamais émise est bloquée par Order cancelled et signalée
`cancelled_before_emission`. Sans émission, preuve `no_checkout`, sans fournisseur.
Si le webhook a gagné pendant le réseau, l’annulation échoue et la consommation
confirmée reste intacte. Ni délai local, retour cancel ni timeout ne valent preuve.

## 9. Notifications et reprise

Réutilisation d’OrderMailDeliveryJob et Solid Queue dans la base principale,
avec `enqueue_after_transaction_commit = false` : les insertions de jobs font
partie du commit métier ; leur exécution intervient après visibilité du commit.
Aucun email client exécuté par ces scénarios ; les autres tests mail utilisent
le transport Rails test. Pas de nouvelle outbox ni système de tâches récurrentes.

Les reprises de création, paiement, incident et annulation ne réinsèrent pas les
notifications déjà validées. Une panne de queue annule les écritures et autorise
la reprise. Cela garantit l’idempotence des déclenchements transactionnels,
pas une livraison SMTP exactement une fois après acceptation distante suivie
d’un crash ; la surveillance et la reprise des jobs restent nécessaires.

## 10. Validation et couverture

38 nouveaux scénarios dans les quatre fichiers `commercial_checkout*test.rb`
de services/intégration et leur support dédié, complétés par les suites 21C–21N.
Couverture : invité avec/sans promotion, usage unique, dernière place concurrente,
rejeu/rollback/propriété, panier/prix/produit modifiés, devis expiré/falsifié,
preuve de livraison périmée, seuil avec remise à 6000 puis 5900, Home simulé,
relais fermé, colis non validé/inadapté, connexion absente, Stripe disponible,
timeout/reprise identique, session inconnue, paiement et répétitions, webhook avant
sauvegarde, ancien paiement, double encaissement sur même session ou générations
distinctes, montant divergent, confirmation/notifications/incidents en échec,
annulation prouvée/incertaine, paiement tardif et refus des entrées publiques.

Les cinq nouveaux tests concurrents utilisent de vraies connexions PostgreSQL,
PID distincts, transactions synchronisées et observation de `pg_blocking_pids`
pour les courses de création. Ils vérifient dernière utilisation, replay de
tentative, rollback libérant la capacité, webhook pendant annulation et webhook
avant réponse Stripe. Aucun mock de verrou ni réseau sous transaction.

Deux tests raccordent réellement les adaptateurs Sendcloud v3 et IGN au parcours,
avec transports HTTP injectés : aucune socket externe, aucun endpoint étiquette,
calculate_quotes toujours false, poids provenant du profil exact et secrets
synthétiques absents des snapshots. Les tests HTTP vérifient aussi la signature,
le refus public et, par injection strictement locale au test, le paiement atomique
et sa reprise après panne du second job.

Résultats finaux :

- `bin/rails test` : **501 tests, 11 658 assertions**, zéro échec, erreur ou skip.
- `SE_OFFLINE=true SE_BROWSER_VERSION=155.0.8059.39 bin/rails test:system` :
  **21 tests, 661 assertions**, zéro échec, erreur ou skip.
- RuboCop sur les **17 fichiers Ruby** concernés : aucune infraction.
- `git diff --check`, contrôle des espaces/newlines des nouveaux fichiers et
  conservation des captures système : réussis.
- Contrôle PostgreSQL development avant/après et refus hors test : réussis.

La première suite complète a relevé un type d’exception d’annulation incompatible
avec 21N et un libellé attendu par l’alerte admin historique. Les interfaces ont
été adaptées sans modifier ces tests. Les exécutions complètes suivantes passent.
Logs locaux et empreintes non sensibles dans `/tmp/svl-ticket21oa/`.

## 11. Écarts, données et fonctionnalités volontairement non branchées

21N proposait de remplacer la garde test lors de 21O : **21O-A la conserve et
étend ce refus à la préparation hors test**. Les générations restent distinctes
des champs historiques ; ces champs Order ne sont renseignés qu’au paiement ou
à l’annulation pour identifier le résultat et respecter la preuve 21M. L’expiration
historique n’est pas transformée en moteur de générations : un adaptateur de
simulation dédié traite toutes les preuves commerciales et conserve 21C.

Pas de conflit architectural majeur constaté. Les contrôles des sommes 21K/21N,
verrous, contraintes et files transactionnelles existants suffisent ; pas de
nouveau moteur financier, registre redondant ou synchronisation distribuée.

Empreintes et nombres de lignes des **23 tables development** identiques avant/après,
contrôle PostgreSQL en lecture seule sans affichage de données clients. Aucun
changement de prix, activation produit, politique, identifiant opérationnel,
secret, commande ou job development. Contrôle hors test réel : interfaces
`for_test` absentes, préparation et services commerciaux refusés avant fournisseur.
Les captures système régénérées ont été restaurées à leurs octets initiaux.

Restent non branchés : interface publique commerciale, activation de produits,
publication de politique, fournisseur Stripe réel, appel Sendcloud réel du parcours,
colis réel approuvé, Home opérationnel, Corse, étiquette, expédition, remboursement,
facturation définitive, comptes clients, nettoyage/réconciliation automatique.

## 12. Conditions préalables à 21O-B

- Validation écrite des politiques commerciales, fiscales, minima/moyens de paiement
  et conditions de réservation après expiration d’un code.
- Colis réellement pesés/mesurés, emballage et marchandises acceptés ; registre
  serveur adapté aux paniers proposés, contrats/services et expéditeur vérifiés.
- Recette des vraies adresses/relais, droits du compte et Home séparément ; Corse
  maintenue fermée tant que ses propres conditions restent non validées.
- Configuration Stripe/domaine/URLs/API vérifiée et recette séparément autorisée
  en environnement Stripe de test ; aucun remplacement automatique de la garde.
- Intégration des formulaires, affichage du devis et du changement de seuil, contrôle
  de débit, autorisations et politique de conservation des données personnelles.
- Procédure de rapprochement des créations inconnues, paiements tardifs/doubles,
  capacités en review et jobs échoués ; aucun remboursement automatique.
- Migration avant usage opérationnel, puis validation et autorisation distinctes
  de déploiement et d’ouverture. **Arrêt après 21O-A.**
