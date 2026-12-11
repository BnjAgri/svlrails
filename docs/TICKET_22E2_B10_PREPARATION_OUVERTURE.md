# Ticket 22E2-B10 — Préparation de l'ouverture commerciale

4 novembre 2026 — branche `preproduction`, application **`svl-rails`**.
Référence acquise : [B9, §20](TICKET_22E2_B9_STRIPE_LIVE_PREVOL.md#20-lot-3--désactivation-b8-et-raccordement-live-achevés),
release Heroku **v31**, commit applicatif
`3803eb9d8a281b43393815164e1e36d140526686`.

**NO-GO pour une ouverture publique immédiate.** Quatre points restent à
terminer : publication du catalogue, configuration Sendcloud sur Heroku,
raccordement du domaine commercial et documents contractuels prévus en 22D2.
Les validations existantes sont conservées ; aucune nouvelle campagne de tests
n'est nécessaire en l'absence d'anomalie concrète.

## 1. Contrôles ciblés et acquis réutilisés

Lectures Platform API Heroku, SQL sous TLS en transaction **READ ONLY**, et
métadonnées PGBackups uniquement. Les réponses sont filtrées avant affichage :
aucune clé, adresse privée d'expéditeur, URL PostgreSQL, argument de job ou log
brut. Aucun déchiffrement de credentials, appel Sendcloud ou nouvelle recette
Stripe/SMTP. Les tests précédemment validés ne sont pas relancés.

### Catalogue, tarifs et livraison

Les quatre produits présents en base ont les prix TTC attendus, mais sont
**tous inactifs**. Aucun n'est marqué temporairement indisponible.

| Produit | SKU | Prix TTC |
|---|---|---:|
| Paillettes 100 g | `SVL-PAIL-S100` | 17,50 € |
| Pot de paillettes 250 g | `SVL-PAIL-P250` | 39,50 € |
| Comprimés 100 g | `SVL-COMP-100` | 22,50 € |
| Spirathlon 110 g | `SVL-SPIRATHLON-110` | 25,00 € |

Aucune règle tarifaire ni promotion n'est enregistrée. Le Duo reste deux pots
à **79 € TTC**, sans produit ou remise supplémentaire. Les poids d'expédition
en base sont vides ; les poids confirmés par SKU dans
`config/product_shipping_weights.yml` et le calcul de colis existant restent
utilisables. Ce champ vide ne constitue donc pas à lui seul un blocage.

Les [décisions définitives 22E1](DECISIONS_PROPRIETAIRE_22E1.md) prévalent sur
les anciennes propositions de lancement sans domicile ou sans Corse :

- Relais/Locker Mondial Relay : **3,90 € TTC**, gratuit dès **60 € de produits
  après remise**, seuil inclus.
- Domicile Mondial Relay : **8,90 € TTC**, sans gratuité.
- Même parcours et mêmes TTC en Corse ; TVA configurée des quatre références
  alimentaires et du port accessoire : **5,5 % continent, 2,10 % Corse**.

Les options fournisseur et les cas continent/Corse déjà couverts par
[22E1-bis](TICKET_22E1_BIS_RECETTE_MONDIAL_RELAY.md) sont acquis, ainsi que
l'acceptation des emballages par le propriétaire. Pas de nouvelle qualification
générale de ces décisions.

### Stripe, emails et protection contre les doubles traitements

- **Stripe : B9 acquis.** Clé restreinte live raccordée, secret webhook unique,
  destination live activée et B8 désactivée. Le serveur confirme le paiement
  sur webhook signé avec contrôles de mode, identité, génération, devise et
  montant ; le retour navigateur ne confirme pas l'encaissement. Aucune chaîne
  complète avec paiement live n'a encore été observée.
- **Emails : [B6](TICKET_22E2_B6_RECETTE_GMAIL.md) acquis.** Les contrôles actuels
  confirment Gmail SMTP, les identités attendues et la présence du mot de passe.
  Expéditeur et destinataire administrateur : **`spirulineventoux@gmail.com`** ;
  les notifications client vont à l'adresse enregistrée sur sa commande.
  Supervisor, Dispatcher et Worker Solid Queue ont des heartbeats récents ;
  zéro job prêt, planifié, réclamé ou échoué lors de la lecture.
- **Déduplication acquise :** tentative de commande persistée, verrous, clés
  d'idempotence Stripe et contrôle des transitions financières. Le rejeu du même
  paiement ne recrée pas les notifications de confirmation. Un incident reste
  à rapprocher, sans nouvelle génération ou second paiement improvisé.

### Sendcloud et exploitation des échecs

L'import réel par le bouton administrateur est acquis en
[21P-E4-bis](TICKET_21P_E4_BIS.md). Le fonctionnement reste volontairement
manuel : commande payée et sans incident → « Transmettre à Sendcloud » →
préparation et achat de l'étiquette dans Sendcloud. Le webhook Stripe ne crée
pas automatiquement d'expédition ou d'étiquette.

**Blocage actuel :** `SENDCLOUD_PUBLIC_KEY`, `SENDCLOUD_SECRET_KEY` et les trois
champs `SENDCLOUD_SENDER_STREET`, `SENDCLOUD_SENDER_POSTCODE`,
`SENDCLOUD_SENDER_CITY` sont absents des Config Vars Heroku. La clé master Rails
est également absente et aucune clé de déchiffrement n'est versionnée dans le
commit applicatif. Le raccordement d'exploitation Sendcloud reste à réaliser.
Réutiliser les clés existantes et l'expéditeur réel, les options déjà qualifiées
et le mode broker prévu par défaut ; aucun nouveau mécanisme à ajouter.

En cas d'import incertain, reprendre la même commande : le service recherche
d'abord sa référence stable dans l'intégration avant tout nouvel import.
Une erreur SMTP après paiement ne remet pas en cause l'encaissement : examiner
le job et les messages déjà envoyés avant une reprise ciblée. Une acceptation
SMTP suivie d'une coupure peut produire un doublon lors d'une reprise ; ne pas
rejouer le webhook ni demander un second paiement pour réparer un email.

### Accès, domaine et sauvegardes

- `COMMERCIAL_CHECKOUT_ENABLED=false`, `RECIPE_ACCESS_ENABLED=true`.
- `APP_HOST` est toujours le hostname Heroku ; aucun domaine commercial n'est
  attaché à l'application. Le domaine canonique prévu en 22E2-A est
  `www.spiruline-ventoux-luberon.fr`.
- Sauvegarde quotidienne du `DATABASE_URL` à **03 h Europe/Paris**, confirmée.
  Dernière capture **`a007`**, **Completed**, le **04/11/2026 à 03:02:06 CET**.
  La procédure de restauration [B7](TICKET_22E2_B7_SAUVEGARDES.md) est documentée,
  sans restauration éprouvée ; aucune nouvelle capture ou restauration exécutée.
- Zéro commande et zéro incident de paiement non résolu lors de la lecture.

**Dépendance concrète du domaine :** `config/environments/production.rb`
n'autorise que `APP_HOST` ; seule la route `/up` est exclue de ce contrôle.
Lors du passage au domaine commercial, il faudra aussi modifier l'URL de la
destination Stripe live existante vers ce domaine. Conserver l'URL Heroku avec
un autre `APP_HOST` ferait refuser les webhooks par le contrôle d'hôte.
Préparer le domaine, le DNS et HTTPS, puis aligner l'hôte et l'URL webhook avant
de permettre un achat. Cette opération demande son autorisation propre.
[Domaines Heroku](https://devcenter.heroku.com/articles/custom-domains),
[mise à jour officielle d'une destination Stripe](https://docs.stripe.com/api/webhook_endpoints/update).

## 2. Les quatre points réellement bloquants

1. **Catalogue non publié :** confirmer les disponibilités puis activer les
   références proposées à la vente, aux prix déjà validés.
2. **Sendcloud non raccordé sur Heroku :** renseigner les deux clés et les trois
   champs expéditeur ; conserver les services validés, dont Home obligatoire.
3. **Domaine commercial non raccordé :** préparer DNS/HTTPS et cohérence
   `APP_HOST`/retours/emails/URL webhook, sans intervention distante à ce stade.
4. **Documents contractuels attendus en 22D2 :** reprendre les textes SVL
   approuvés, leur version applicable et les informations de livraison, puis les
   intégrer aux pages et à la confirmation conservable prévue dans
   `OrderMailer#order_paid`. Ces éléments ne sont actuellement pas intégrés.

La fermeture du checkout et Basic sont des gardes volontaires à lever dans
l'ordre prévu. Les mentions historiques `draft`/`pending_validation` de la
politique ne justifient pas de rouvrir les décisions acquises de 22E1 ni de
modifier ses drapeaux préparatoires pour lancer le parcours commercial.

## 3. Séquence minimale proposée — aucune exécution autorisée ici

1. **Finaliser sous Basic, checkout fermé**, après autorisation du lot concret :
   configuration Sendcloud, catalogue disponible, documents et raccordement du
   domaine/HTTPS/`APP_HOST`/URL de la destination Stripe existante. Les paramètres
   sensibles seront fournis directement par le propriétaire, sans valeur dans
   une commande ou un rapport. Aucune nouvelle infrastructure proposée.
2. **Premier achat réel contrôlé, Basic maintenu**, après accord couvrant
   l'activation du checkout, le paiement, les notifications et la logistique.
   Proposition : un sachet de paillettes 100 g + domicile, **26,40 € TTC**, pour
   un acheteur convenu, une vraie destination et un mobile valide, avec
   expédition effective. Utiliser le parcours existant. Vérifier une seule
   commande et Session, l'égalité des montants, le webhook acquitté, `paid` et
   `paid_at`, les notifications de création puis de paiement pour le client et
   le propriétaire. Transmettre ensuite cette même commande par le bouton admin,
   vérifier un seul import Sendcloud, puis préparer et acheter manuellement
   l'étiquette sous l'autorisation prévue.
3. **Ouvrir au public après réussite et accord**, en retirant Basic
   (`RECIPE_ACCESS_ENABLED=false`) et en conservant le checkout actif. En cas
   d'écart pendant le premier achat, fermer les nouvelles ventes et rapprocher
   les identifiants de cette commande ; garder le webhook live disponible pour
   solder les paiements déjà engagés, sans second paiement ni import aveugle.

**Bilan : GO pour finaliser ces prérequis puis un achat contrôlé ; NO-GO pour
l'ouverture publique tant qu'ils ne sont pas satisfaits.** Cette revue ne
déclenche aucune écriture distante, modification applicative, migration,
activation, paiement, email, import Sendcloud ou achat d'étiquette. Le présent
document consigne les résultats à la demande de commit du propriétaire.
