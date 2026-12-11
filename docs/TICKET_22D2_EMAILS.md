# Ticket 22D2 — Emails transactionnels Gmail

27 octobre 2026 — branche `preproduction`, base Git `d8e4c3b`. Les changements locaux 22D1 déjà
présents sont conservés. Aucun mot de passe Google demandé, recherché ou lu,
aucune connexion SMTP, aucun email réel, appel Stripe/Sendcloud ou déploiement.

## 1. Configuration retenue

Action Mailer et le transport SMTP de la gem Mail sont conservés. En production,
les réglages publics suivants sont appliqués par défaut et contrôlés :

| Paramètre | Configuration |
| --- | --- |
| Serveur / port | `smtp.gmail.com`, 587 |
| Chiffrement | STARTTLS **obligatoire**, vérification du certificat du serveur |
| Authentification | `plain` à l’intérieur de TLS, avec le mot de passe d’application |
| `SMTP_USERNAME` | `spirulineventoux@gmail.com` |
| `MAILER_FROM` / Reply-To | `spirulineventoux@gmail.com` |
| `ADMIN_EMAIL` | `spirulineventoux@gmail.com` |
| `SMTP_PASSWORD` | À fournir ultérieurement dans les config vars sécurisées Heroku ; aucune valeur dans ce rapport |
| `SMTP_DOMAIN` | Hôte EHLO ; défaut `APP_HOST`, sans protocole ni chemin |
| Délais réseau | Ouverture et lecture : cinq secondes chacune |

Les overrides SMTP incompatibles et les autres identités de production sont
refusés avec les **noms** des paramètres concernés, sans leurs valeurs.
La validation 22D1 de DATABASE_URL, APP_HOST, pools et paramètres indispensables
est réutilisée. Le mot de passe reste obligatoire au runtime. Les réglages publics
ont maintenant des valeurs par défaut Gmail : cela précise la configuration
générique du rapport 22D1. `SECRET_KEY_BASE_DUMMY` reste exclusivement un flag de
compilation des assets, jamais un réglage runtime.

Le port TLS et l’authentification par mot de passe d’application correspondent
aux indications Google. La validation en deux étapes et le mot de passe
d’application existent déjà d’après le propriétaire ; aucun réglage Google
modifié. [SMTP Gmail](https://developers.google.com/workspace/gmail/imap/imap-smtp),
[mots de passe d’application](https://support.google.com/mail/answer/185833?hl=fr).

Développement : livraison fichier existante dans `tmp/mails`. Tests : transport
en mémoire et doubles de SMTP ; aucune connexion Gmail. Aucun `.env`, credential
chiffré, compte, secret ou add-on créé/modifié. Ne pas copier le mot de passe dans
une commande de shell ni dans ce dépôt.

## 2. Fichiers modifiés pour 22D2

| Fichier | Raison |
| --- | --- |
| `config/initializers/order_email.rb` | Défauts Gmail de production, validation et branchement du transport existant protégé |
| `lib/production_configuration.rb` | Réutilisation des contrôles 22D1 ; cohérence serveur/port/authentification/identités Gmail ; STARTTLS et certificat |
| `lib/order_smtp_delivery.rb` | Petite sous-classe de `Mail::SMTP` : remplacer les erreurs brutes avant journalisation et stockage du job |
| `app/mailers/application_mailer.rb` | Reply-To vendeur et erreur d’expéditeur en français |
| `app/mailers/order_mailer.rb` | Sujets/messages français, lecture des snapshots et garde de confirmation financière |
| `app/helpers/order_mailer_helper.rb` | Présentation française des centimes, statuts et motifs d’incident ; aucun calcul commercial |
| `app/views/order_mailer/notification.text.erb` | Récapitulatif client/admin en texte français à partir des données enregistrées |
| `app/views/order_mailer/payment_review_required.text.erb` | Incident administratif en français, sans motif libre brut |
| `test/mailers/order_mailer_test.rb` | Adaptation des assertions et refus des confirmations prématurées/contestées |
| `test/mailers/commercial_order_mailer_test.rb` | Remise, livraison, historique, rejeu, erreur SMTP et reprise de job |
| `test/lib/gmail_configuration_test.rb`, `test/lib/order_smtp_delivery_test.rb` | Configuration Gmail et erreurs de transport, sans connexion |
| `test/system/shop_test.rb` | Attendre l’ajout effectif au panier avant de rendre le produit indisponible ; suppression d’une course du test existant |
| README et ce rapport | Documentation actualisée et conditions de recette réelle |

Aucune modification d’OrderMailDeliveryJob, des services de paiement/notification,
des déclenchements, du schéma, des règles commerciales ou de la configuration
Puma/Solid Queue validée en 22D1.

## 3. Notifications conservées et déclenchements

| Notification | Moment et destinataire | Sens du message |
| --- | --- | --- |
| `order_created` | Création commerciale validée, client | Commande enregistrée **en attente** ; ne confirme aucun encaissement |
| `new_order` | Même transaction, propriétaire | Nouvelle commande en attente ; ne pas préparer avant confirmation et contrôles |
| `order_paid` | Paiement vérifié par serveur, client | Confirmation du paiement, récapitulatif et total TTC encaissé |
| `admin_order_paid` | Même transition, propriétaire | Paiement confirmé et préparation à organiser |
| `order_cancelled` | Annulation vérifiée, client | Annulation ; ne vaut pas confirmation de remboursement |
| `payment_review_required` | Incident financier, propriétaire uniquement | Ne pas expédier ; rapprocher les identifiants dans Stripe |
| `order_sent`, `order_done` | Transitions manuelles historiques existantes, client | Expédition/fin du traitement historique ; aucun nouveau déclenchement ajouté |

Le parcours commercial passe par `CommercialCheckoutNotifications`,
`CommercialCheckoutPayment` et `CommercialCheckoutCancellation`. La branche
historique encore utile aux paiements engagés utilise `OrderWorkflow` et
`ProcessStripeWebhook`. Leurs verrous et conditions de déduplication sont
conservés : un rejeu du même paiement ne recrée pas les deux jobs de confirmation.
Les incidents gardent leur déduplication existante par événement et paiement.
Les recettes sandbox conservent leur registre simulé, sans émission de mail.

Un retour navigateur ne déclenche pas une confirmation. Une session Stripe
complétée mais encore `unpaid` ne déclenche pas de mail de succès. Le mailer ajoute
un contrôle au rendu : `paid_at`, état paid/sent/done et aucun incident non résolu.
Si un incident apparaît entre l’enqueue et l’exécution du job, le mail de succès
est bloqué pour examen. Il ne change pas le statut financier.

Le message de création décrit l’événement passé « enregistrée en attente » ;
l’état actuel est également affiché, car un job peut être exécuté après la
confirmation. Les deux notifications client de création et de paiement ont donc
des sens distincts. Aucun mail de relance, nouvelle expédition Sendcloud, suivi,
remboursement ou notification automatique supplémentaire créé.

## 4. Contenu et exemples expurgés

Les prix viennent des lignes OrderItem : nom/SKU, quantité, prix unitaire,
remise, HT et TVA enregistrés. Le total et le port viennent d’Order, les
coordonnées du point et le téléphone de `delivery_snapshot.selection` lorsqu’il
existe. La présentation des centimes utilise les entiers ; aucune interrogation
du catalogue pour recalculer les montants, la remise ou la fiscalité.

Exemple fictif de confirmation client, extrait du scénario testé ; noms,
références et coordonnées remplacés. Ce n’est ni une vente ni une preuve d’envoi :

```text
Objet : Paiement confirmé — Commande n°[référence]

Votre paiement a été confirmé. Merci pour votre commande.
Commande n°[référence]
État actuel : Payée
Client : [prénom et nom]
E-mail : [adresse du client]
Téléphone : [téléphone enregistré]

Articles commandés :
- [désignation et SKU historisés] : 2 × 17,50 € TTC
  Total de la ligne après remise : 34,00 € (remise de 1,00 €)
Sous-total des articles TTC : 35,00 €
Remise totale ([code enregistré]) : −1,00 €
Frais de livraison TTC : 3,90 €
Total TTC encaissé : 37,90 €
Total HT : 35,93 €
Dont TVA : 1,97 €

Livraison : Point Relais / Locker
Référence du point : [référence enregistrée]
Point choisi : [nom et adresse enregistrés]
Adresse du destinataire : [coordonnées enregistrées]

Nous allons préparer votre commande pour sa remise au transporteur.
Les informations d’acheminement seront communiquées lorsqu’elles seront disponibles.

Spiruline Ventoux Luberon
Contact : spirulineventoux@gmail.com
```

Le scénario à 79 € conserve le port offert et affiche explicitement
« Offerts (0,00 €) ». Le contrat Home simulé affiche « À domicile », l’adresse
et 8,90 € de port ; il n’affiche pas un relais. Aucun numéro de suivi, date de
livraison ou délai de préparation inventé. La phrase de préparation à venir
n’est affichée que si l’état actuel est encore paid.

Extrait propriétaire payé :

```text
Objet : Paiement confirmé — Commande n°[référence]
Le paiement de cette commande a été confirmé. Vous pouvez organiser sa préparation
après les contrôles habituels.
[Même récapitulatif historisé, coordonnées utiles et total TTC encaissé]
```

Extrait d’incident, propriétaire uniquement :

```text
Objet : Paiement à vérifier — Commande n°[référence]
Vérification administrative requise : incident de paiement sur la commande n°[référence].
État de la commande : Annulée.
N’expédiez pas cette commande et ne considérez pas qu’un remboursement a été effectué.
Rapprochez ce paiement dans Stripe et contactez le client si nécessaire.
Motif : [explication française correspondant au motif enregistré]
Événement Stripe : [identifiant]
Session de paiement : [identifiant]
Identifiant de paiement : [identifiant ou « non renseigné »]
Constaté le : [date enregistrée, UTC]
Montant constaté : [montant et devise enregistrés]
```

## 5. Informations contractuelles et limites des snapshots

Le récapitulatif en texte email constitue un contenu conservable, mais **aucune
conformité contractuelle complète n’est déclarée** : les textes approuvés ne sont
pas fournis. Le point d’intégration est identifié dans `OrderMailer#order_paid` :
Action Mailer permet d’ajouter le texte approuvé au message ou de joindre son
document durable, sans nouveau service ni génération de facture/PDF.

Avant ouverture, fournir identité juridique complète, SIRET/TVA le cas échéant,
adresse professionnelle/retours, téléphone, CGV, modalités de rétractation et
formulaire applicable, SAV/garanties/médiation et délais de préparation/livraison
réellement tenables. Les textes doivent être relus et approuvés par le propriétaire.
Ne pas inventer ces éléments dans un mail ni simplement renvoyer vers une page
modifiable comme seule preuve des conditions applicables.

Il faut aussi établir la correspondance entre version commerciale enregistrée
et version des conditions effectivement acceptées. Les snapshots actuels ne
portent pas de texte/version de CGV, de délai contractuel, ni de document de
rétractation. Ne pas joindre automatiquement « les dernières CGV » à d’anciens
jobs. L’ajout effectif des textes/documents et sa recette restent nécessaires
après fourniture/validation de ces éléments ; aucun stockage supplémentaire ni
pièce jointe fictive n’est créé ici.

Autres limites précises :

- Une sélection complète historise nom/adresse/référence du point et téléphone.
  Un devis financier seul peut n’avoir que le mode et la référence : le mail
  affiche les données connues et invite à contacter le vendeur pour le point,
  sans reconstruire ses coordonnées depuis Sendcloud.
- Le contrat actuel distingue relay/home, pas systématiquement Relais et Locker :
  conserver le libellé « Point Relais / Locker », sans inventer le type du point.
- Les anciennes commandes peuvent ne pas avoir mode, SKU, fiscalité ou téléphone.
  Les montants conservés sont affichés ; aucune donnée n’est fabriquée. Si le nom
  historique manque, le fallback existant indique explicitement qu’il s’agit du
  nom actuel du catalogue, sans backfill.
- Aucun suivi ou engagement de livraison stocké à ce stade n’est transformé en
  promesse. Les totaux HT/TVA ne sont affichés que si les ventilations existent.

Les décisions `DECISIONS_PROPRIETAIRE_22E1.md` sont respectées : Home obligatoire
à l’ouverture, Corse dans le parcours standard aux mêmes TTC et avec fiscalité
appropriée, enveloppes acceptées. Les tests de contenu Home utilisent uniquement
le contrat existant et ses fournisseurs fictifs ; **Home/Corse ne sont pas rendus
opérationnels par 22D2**. Après 22E1, recetter les snapshots réels des deux modes,
continent/2A/2B, le point ou domicile choisi, le téléphone, les remises, le port
et les ventilations territoriales. Aucun tarif, taux ou refus géographique modifié.

## 6. Solid Queue, erreurs et exploitation

Architecture 22D1 conservée : Puma avec le plugin Solid Queue, PostgreSQL primaire,
un worker existant à deux threads dans le dyno web, `OrderMailDeliveryJob` sur
la queue mailers. Pas de worker distant supplémentaire, Redis ou moteur de retry.

`enqueue_after_transaction_commit = false` reste intact : la transition financière
et les insertions de jobs partagent la transaction. Un échec d’enqueue annule la
transition ; un échec **SMTP après commit** n’annule pas le paiement. Il laisse
une `SolidQueue::FailedExecution`, inspectable et reprenable manuellement.

`OrderSmtpDelivery` reste le transport Mail SMTP par héritage. Il remplace les
réponses brutes d’authentification, de serveur, TLS et réseau par un message
français stable ; la cause brute n’est pas propagée. Cette protection intervient
avant les logs Action Mailer et l’enregistrement de l’erreur du job. Les motifs
d’incident libres ne sont pas interpolés dans les messages administratifs : les
motifs connus ont une traduction, les autres une consigne générale de rapprochement.
Les secrets SMTP ne figurent pas dans les arguments des jobs.

En exploitation : vérifier jobs échoués et jobs en attente, diagnostiquer à partir
de l’identifiant et de la catégorie sûre, corriger la configuration si nécessaire,
puis reprendre un seul job avec `SolidQueue::FailedExecution.find(id).retry`.
Ne pas rejouer le webhook ni changer paid en pending pour réparer un email.
Une coupure peut suivre l’acceptation SMTP : vérifier d’abord les messages envoyés
et la réception, car une reprise peut produire un doublon. Ni le marqueur paid
ni le transport ne garantissent une émission exactement une fois.

Garder les logs de production au niveau info, sans trace des échanges SMTP ni
dump de configuration. Les corps email contiennent les coordonnées nécessaires
à la commande : accès restreint aux logs, à la base et à la boîte Gmail.

## 7. Vérifications

Ruby **3.3.13**, Bundler **2.7.2**, PostgreSQL et Chrome locaux. Les transports
email des tests sont en mémoire ou remplacés par des doubles ; aucun SMTP réel.

| Vérification | Résultat |
| --- | --- |
| Tests ciblés finaux | **51 tests, 732 assertions**, aucun échec, erreur ou skip |
| Suite Rails finale | **626 tests, 13 883 assertions**, aucun échec, erreur ou skip |
| Suite système finale | **32 tests, 959 assertions**, aucun échec, erreur ou skip ; Chrome 155.0.8059.39 en mode Selenium offline |
| RuboCop final | **226 fichiers**, aucune infraction |
| Syntaxe / assets | Syntaxe Ruby des configurations/mailers/transport conforme ; assets production précompilés avec SECRET_KEY_BASE_DUMMY, sans secrets runtime |
| Diff final | `git diff --check` conforme ; changements 22D1 préservés, aucun réglage commercial modifié |

Les tests vérifient l’expéditeur, Reply-To et destinataires, le français, les
remises et montants figés, port offert/payant, point/téléphone, contrat Home
fictif, nom/prix/SKU modifiés dans le catalogue, historique sans nom enregistré,
absence de succès prématuré, rejeu d’événement, garde sur incident, atomicité
des notifications et échec d’enqueue. L’essai SMTP échoue via un double avant
création de toute session : commande et réservation confirmées inchangées,
erreur conservée, réponse confidentielle fictive absente du log et de l’erreur
stockée, puis reprise manuelle du même job avec le transport de test.

Un test en sous-processus initialise réellement Rails en production avec des
configurations/credentials fictifs en mémoire et une interdiction explicite de
`Net::SMTP.new`. Il confirme les réglages du mailer effectivement chargé et le
transport sécurisé ; aucune base distante ou connexion SMTP n’est nécessaire.
Ce test a révélé un ordre d’initialisation qui laissait le transport par défaut
sur un mailer déjà chargé : le branchement passe désormais par le hook Action
Mailer. Un import explicite de net/smtp rend aussi le test d’erreurs indépendant
de l’ordre d’exécution des autres tests.

La première suite système a obtenu **32 tests, 952 assertions, un échec** dans
`ShopTest` : la mutation de disponibilité précédait la fin du POST d’ajout au
panier. Le test attend maintenant la ligne et sa quantité avant la mutation ;
aucun code panier modifié. La suite complète relancée est conforme. L’accès aux sockets locaux initialement refusé par
le sandbox a nécessité la relance autorisée des suites.

Preuves dans `/tmp/svl-ticket22d2/` : `targeted-final.log`, `rails-final.log`,
`system.log` (première passe), `system-final.log`, `rubocop-final.log`,
`assets-final.log`. Les captures régénérées sont conservées dans `screenshots-after`
et les originales, sauvegardées dans `screenshots-before`, rétablies dans le dépôt.
Les résultats locaux ne certifient ni
délivrabilité Gmail, ni quotas disponibles, ni fonctionnement d’un dyno distant.

## 8. Première recette SMTP réelle — conditions, non exécutée

Une autorisation explicite d’envoi réel reste nécessaire pour cette recette.
Avant celle-ci :

1. Identifier la cible fermée et configurer les paramètres Rails/PostgreSQL/host
   et Gmail, dont SMTP_PASSWORD fourni **directement par le propriétaire** dans
   les variables sécurisées ; ne pas le demander dans le chat ou le recopier dans
   une commande. Ne pas activer SECRET_KEY_BASE_DUMMY au runtime.
2. Confirmer que la queue ne contient pas de jobs de recettes destinés à de vrais
   clients. Choisir des destinataires et une commande de recette explicitement
   autorisés, sans créer de faux paiement réel ou lancer une opération Stripe.
3. Qualifier le droit de connexion depuis l’hébergement, STARTTLS/certificat et
   authentification. La présence d’un mot de passe d’application ne prouve pas
   qu’une connexion depuis Heroku sera acceptée.
4. Sous cette autorisation séparée seulement, vérifier réception client et
   propriétaire, expéditeur/Reply-To, contenu, classement spam et en-têtes Google.
   Vérifier la livraison à une boîte externe et le comportement quand le compte
   propriétaire est aussi expéditeur/destinataire, sans supposer l’affichage Gmail.
5. Éprouver un échec contrôlé, le job conservé et sa reprise sans changement de
   paiement ni double notification ; contrôler le redémarrage du web/worker.
6. Avant ouverture commerciale, compléter les éléments contractuels du §5 et
   recetter les contenus après 22E1. Cette recette SMTP ne vaut pas ouverture du
   checkout, validation live Stripe ou autorisation de déploiement.

## 9. Délivrabilité et risques résiduels

Gmail personnel impose des limites, notamment autour de 500 messages par jour ;
les messages habituels du compte s’y ajoutent. Le volume annuel de commandes ne
garantit pas l’absence de pic ou de blocage. Quatre messages création/paiement
par commande représentent déjà environ 800 messages/an, hors incidents et
transitions historiques. Aucun nouveau forfait nécessaire ni souscrit ici.
[Limites Gmail personnel](https://support.google.com/mail/answer/22839?hl=fr).

Réception, spam, quotas, blocage de connexion, indisponibilité Google, adresse
client erronée ou rejet ultérieur restent à surveiller dans la boîte et les jobs.
Une acceptation SMTP ne garantit pas la remise finale dans la boîte du client.
Le compte Gmail reste partagé avec l’usage habituel du propriétaire ; conserver
sa surveillance humaine. Un changement de mot de passe Google peut révoquer les
mots de passe d’application : traiter alors l’authentification et les jobs en
échec, sans modifier les paiements.
[Gestion des mots de passe d’application](https://support.google.com/mail/answer/185833?hl=fr).

L’expéditeur demeure `@gmail.com` : aucun enregistrement SPF/DKIM/DMARC du domaine
de la boutique n’est ajouté pour prétendre envoyer depuis une autre identité.
Les en-têtes et l’authentification effective Google seront vérifiés à la recette.
Aucun nouveau prestataire, abonnement, tracking d’emails ou webhook ajouté.

**Arrêt après 22D2. Aucun email réel, connexion Gmail, déploiement, modification
de boutique, ouverture du checkout ou lancement 22E1/22E2.**
