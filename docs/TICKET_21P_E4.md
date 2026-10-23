# Ticket 21P-E4 — Recette réelle Rails → Sendcloud : arrêt avant import

23 octobre 2026, branche `sendcloud-orders`, commit de départ `b344cf5`.
**Recette non exécutée : aucun scénario préexistant ne prépare une commande
conforme au ticket dans la base sandbox identifiée, sans contourner les
conditions de provenance ou fabriquer une preuve de paiement.**

## Préparation et environnement

Rapports lus : [21P-E1](TICKET_21P_E1.md),
[21P-E1-bis](TICKET_21P_E1_BIS.md), [21P-E2](TICKET_21P_E2.md) et
[21P-E3](TICKET_21P_E3.md). Branche obligatoire vérifiée ; arbre Git propre avant
l’audit. `boutique` n’a pas été modifiée.

La base précédente est identifiée dans [21O-B2](TICKET_21O_B2.md) et dans
`StripeSandboxAccess::DATABASE` : **`svlrails_stripe_sandbox`**, prévue pour Rails
`development`. Son existence et son contenu technique ont été contrôlés par
PostgreSQL local, dans une transaction **`BEGIN READ ONLY`**, terminée par
`ROLLBACK`. Le catalogue des bases a été consulté via la base système `postgres`.
Aucune connexion à une base de commandes development ordinaire ou de production.

Constat dans la base dédiée :

- une commande, statut SQL `1` (`paid` selon l’enum Order), total **3 790 centimes** ;
- une recette `StripeSandboxRun`, liée à cette commande, **archivée** ;
- une ligne de commande ; aucune commande sans rattachement au banc sandbox.

Le serveur Rails n’a pas été démarré : l’arrêt intervient avant la préparation
de la nouvelle commande et avant toute manipulation du back-office. Aucun
environnement Rails n’a donc servi un import réel pendant ce ticket.

## Origine de la commande et motif d’arrêt

La seule commande existante appartient à l’ancienne recette Stripe technique.
Elle n’est ni réutilisée ni modifiée. L’examen des mécanismes existants établit :

1. `StripeSandboxBench.prepare!` crée un produit technique à **1 750 centimes**,
   quantité deux, promotion de 100 centimes, port de 390 centimes : total
   **3 790 centimes**, sans paramètre pour le Duo demandé. La préparation laisse
   la nouvelle commande **pending** ; elle ne constitue pas un paiement.
2. `StripeSandboxDelivery` impose les coordonnées synthétiques du banc, son
   relais fictif et un profil **999 g / 30 × 20 × 10 cm**. Il ne sélectionne pas
   NAWMARKET `18779621` et ne prépare pas le colis E/5 demandé.
3. `StripeSandboxAccess.verify_synthetic!` protège précisément le produit,
   l’identité et les coordonnées de cette recette. Modifier la commande archivée,
   substituer son produit ou réécrire ses snapshots ne constitue pas un scénario
   conforme ; les snapshots commerciaux sont en outre déclarés en lecture seule.
4. La fixture `orders(:guest)` ne fournit pas de commande payée. Les seeds ne
   préparent que le compte administrateur initial. Le helper Orders E2 construit
   directement `status: paid` et `paid_at`, puis écrit ses montants et son
   snapshot : il convient à ses tests simulés, mais son emploi ici contreviendrait
   à l’interdiction explicite du ticket de fabriquer cet état pour la recette réelle.
5. Les helpers de checkout/paiement automatisés utilisent les capacités
   `for_test`, des services de livraison fictifs et des événements Stripe
   synthétiques sous Rails test. Ils ne fournissent pas de scénario préexistant
   réunissant le Duo, les coordonnées autorisées, le relais réel et le back-office
   development de la base dédiée. Aucun événement ni identifiant Stripe n’a été
   inventé pour combler cette absence. Le constructeur Orders normal ne charge
   d’ailleurs pas les credentials réels sous Rails test.

L’obstacle est la **préparation de la commande autorisée**, avant toute émission.
Ce constat n’établit pas un défaut d’Orders API v3. Le moteur commercial et ses
protections ne sont pas modifiés pour poursuivre la recette.

## Résultats des étapes demandées

| Étape | Résultat de ce ticket |
| --- | --- |
| Nouvelle commande fictive conforme | Non créée ; prérequis manquant décrit ci-dessus |
| Fiche admin, rôle et CSRF | Non exercés ; aucun contournement ni session simulant une réussite |
| Duo, prix historisés, poids 620 g, E/5 et relais exact | Non validés sur une nouvelle commande |
| Activité/compatibilité actuelle de NAWMARKET | Non relue à distance après identification du blocage local |
| Identité d’intégration et recherche préalable d’absence | Non relues à distance ; les résultats historiques E1-bis/E2 ne sont pas une recette E4 |
| POST Orders | **Non effectué : zéro POST, aucune tentative incertaine** |
| Référence et identifiant Sendcloud E4 | Aucun ; l’identifiant de la recette E1-bis n’est pas réutilisé |
| Enregistrement des deux identifiants dans Rails | Non exercé ; aucune commande modifiée |
| Consultation du suivi avant expédition | Non exercée ; aucun état logistique réel affirmé |

## Sécurité, anomalies et vérifications

**Zéro appel Sendcloud, zéro appel Stripe**, aucune transaction bancaire,
étiquette, annonce ou expédition. Aucune écriture SQL, migration, modification de
commande, montant, statut, produit, recette archivée ou configuration. Aucun
secret ni coordonnée personnelle n’a été lu dans les commandes ou inscrit dans
ce rapport. La lecture PostgreSQL n’a extrait que des références techniques,
compteurs, statut, montant et indicateur d’archivage.

Aucune anomalie applicative nouvelle observée : la limitation du banc est
visible dans son code, avant utilisation. Aucun défaut distant n’est supposé.
La garde du checkout public reste fermée ; aucun déploiement, fusion ou
ouverture commerciale.

Seul ce rapport est ajouté au dépôt. Aucun code applicatif n’étant modifié,
les suites Rails/système et RuboCop ne sont pas relancées, conformément au ticket.
Vérifications documentaires : `git diff --check`, espaces, fin de fichier et liens
locaux du rapport.

## Conditions restantes avant fusion dans `boutique`

Il manque un scénario de préparation explicitement isolé et autorisé produisant
le **Duo payé fictivement**, avec provenance financière cohérente, coordonnées
autorisées et sélection réelle du relais, sans nouvelle transaction Stripe.
La recette archivée reste intacte. Aucune extension du banc n’est développée ici.

Une fois ce prérequis disponible, la recette E4 reste à réaliser : vérification
actuelle du relais et de l’intégration, référence stable unique et GET d’absence,
journal expurgé, **un seul POST via le bouton du vrai back-office**, rapprochement
par GET et comparaison des données, puis suivi sans mutation financière. Après
un résultat incertain, commencer par les lectures de rapprochement et ne pas
répéter le POST. La confirmation visuelle dans Sendcloud appartiendra ensuite au
propriétaire, sans achat d’étiquette. Le rattachement d’une expédition manuelle
reste réservé au premier envoi opérationnel.

**Arrêt après 21P-E4, au diagnostic demandé par ses conditions d’arrêt.**
