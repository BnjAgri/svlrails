# Revue du panier au paiement — 4 décembre 2026

Revue locale de `preproduction` à partir de `7dd4b42`, en Chrome 143 à **390 × 844** et **1440 × 1000 px**. Les trois modes de livraison ont été parcourus à chaque largeur depuis un panier rempli. Les fournisseurs, la session de paiement et le webhook ont été simulés. Le navigateur a observé la redirection HTTP 303 vers Stripe, bloquée avant tout accès externe. Le formulaire hébergé par Stripe reste à vérifier lors de la recette commerciale. Le checkout Heroku reste fermé selon le [dernier constat de la passation](https://github.com/BnjAgri/svlrails/blob/53cca34de4b2fcccb7dfebf6d6db31f04a79f740/docs/HANDOVER.md?plain=1#L562).

## Parcours actuel

Depuis « Commander » dans le panier, le client arrive sur « Votre commande » et renseigne une seule fois son e-mail, son prénom, son nom, sa rue, son code postal et sa commune. La France et le mode Point Relais / Locker sont présélectionnés. Le domicile demande de changer de mode. Un téléphone peut s’ajouter si le service le demande.

1. « Vérifier les possibilités de livraison » fait apparaître les résultats. Le client choisit un Point Relais, un Locker ou l’unique adresse proposée pour le domicile.
2. Le choix affiche le récapitulatif des produits et du destinataire, la remise, le port et le total TTC. « Confirmer ce devis » recharge cet état et déverrouille la case d’acceptation des CGV et le bouton de paiement.
3. Le client accepte les CGV et clique sur « Commander avec obligation de paiement ». Le cas nominal redirige directement vers Stripe. L’écran de suivi sert au retour ou à la reprise si la préparation du paiement est interrompue.

Les « écrans » ci-dessous comptent les états successifs présentés au client, panier de départ et destination Stripe inclus. Recherche, résultats, récapitulatif et confirmation affichent le même formulaire Rails avec des états différents. Les actions comptées incluent le clic de départ et l’acceptation des CGV. Les six champs à saisir et les actions facultatives ou de correction sont hors décompte.

| Livraison | Actuel | Recommandé | Actions retirées |
| --- | --- | --- | --- |
| Point Relais | 6 écrans · 6 actions | 5 écrans · 5 actions | « Confirmer ce devis » |
| Locker | 6 écrans · 6 actions | 5 écrans · 5 actions | « Confirmer ce devis » |
| Domicile | 6 écrans · 7 actions | 4 écrans · 4 actions | Radio domicile séparée du lancement de la recherche, choix de l’unique résultat domicile et « Confirmer ce devis » |

### Ce que montre la recette

- **Achat invité et corrections.** Aucun compte n’est demandé. Après un code postal invalide sur mobile, les autres valeurs restent renseignées. Sur ordinateur, le passage du domicile au Point Relais puis le retour au domicile conservent les coordonnées, invalident le précédent total et demandent de vérifier la nouvelle livraison. Le lieu sélectionné est nommé dans le récapitulatif. Pour changer le mode, le client doit revenir à la section du formulaire qui contient les choix.
- **Montants.** Pour deux produits fictifs à 60,00 €, le domicile affiche 8,90 € de port et 68,90 € TTC. Le Point Relais et le Locker affichent la livraison offerte et 60,00 € TTC. En Point Relais sur mobile, un code saisi avant la recherche est pris en compte au choix du point. La remise de 0,01 € ramène les produits à 59,99 €, ajoute 3,90 € de port et donne un total de 63,89 €. Les montants correspondent au contenu de la requête préparée pour Stripe et le code n’a demandé aucun clic sur « Appliquer » dans ce cas. L’e-mail saisi est transmis à Stripe par la requête. [Résumé du checkout](../app/views/commercial_checkouts/_summary.html.erb) · [Requête Stripe](../app/services/stripe_checkout_request.rb)
- **Lecture.** À 390 px, les montants se lisent sans débordement horizontal. Les conditions de livraison et le texte du devis séparent le total de l’action, et la case CGV apparaît après le rechargement. À 1440 px, la destination et le destinataire se lisent côte à côte, avec davantage d’espace pour voir le total et l’action ensemble. L’intitulé « Actualiser le devis » reste visible à côté du bouton final même après confirmation.
- **Retour Stripe.** Le retour de succès affiche « Paiement en cours de vérification », invite à patienter et propose « Actualiser le suivi ». Après le webhook fictif, le suivi indique « Paiement confirmé » et annonce le mail avec les CGV jointes. Le retour d’abandon affiche « Commande enregistrée » avec des actions de reprise et d’annulation. Le changement de statut vers « Commande annulée » intervient après l’action dédiée et la preuve simulée que la session est expirée et impayée. Le suivi masque alors l’action de paiement. Le libellé générique au retour d’abandon et les deux actions de reprise laissent hésiter sur la marche à suivre. [Écran de suivi](../app/views/commercial_checkouts/status.html.erb)

Les deux captures mobiles montrent le même total autour de la confirmation intermédiaire. Les CGV et l’action qui mène à Stripe apparaissent au second état. [Avant « Confirmer ce devis »](screenshots/revue-checkout/mobile-avant-confirmation.png) · [Après confirmation](screenshots/revue-checkout/mobile-avant-stripe.png)

## Parcours recommandé

Dans « Votre commande », saisir les coordonnées, puis cliquer sur « Choisir un Point Relais ou Locker » ou « Vérifier la livraison à domicile ». Pour le retrait, sélectionner le lieu dans les résultats. Pour le domicile, afficher directement l’adresse vérifiée et le total. Dans le récapitulatif, vérifier les produits, la remise éventuelle, le lieu, le port et le total TTC, accepter les CGV, puis cliquer sur « Commander avec obligation de paiement » pour rejoindre Stripe.

1. **Réunir la confirmation du devis et l’envoi vers Stripe.** Afficher la case CGV et le bouton final dès que le récapitulatif est valide. Garder la vérification serveur du devis affiché, de son expiration, des montants, de la livraison et de la version des CGV. Si quelque chose change, montrer le nouveau total et redemander une validation avant de créer la commande ou d’émettre une session Stripe. [Contrôleur du checkout](../app/controllers/commercial_checkouts_controller.rb)
2. **Lancer la vérification en choisissant le mode.** Utiliser les deux actions de livraison sous les coordonnées à la place du couple radio et bouton générique. Au domicile, utiliser l’unique adresse vérifiée pour calculer le total immédiatement. Garder le choix explicite du Point Relais ou du Locker, car il fixe le lieu réel du retrait. Ajouter « Modifier la livraison » près du lieu affiché. Préserver les coordonnées lors d’une correction et demander uniquement les informations manquantes si le service l’exige.
3. **Rapprocher le total et l’action suivante.** Regrouper total TTC, CGV et bouton final sur mobile, avec le code promo facultatif près du récapitulatif. Donner une action principale par état de retour. Après un abandon, indiquer que le paiement reste à effectuer et proposer « Reprendre le paiement » si la session est réutilisable. Pour une annulation vérifiée, proposer un retour au panier ou à la boutique. Conserver l’actualisation du suivi pendant la vérification et le message de confirmation après paiement vérifié.

Valider ce trajet avant toute modification du code. Lors de la réalisation, rejouer les trois livraisons, les corrections de coordonnées, les remises qui changent le port, l’expiration du devis, la prévention des commandes en double et les retours du paiement. Garder pour la recette commerciale le contrôle de l’écran Stripe, des services disponibles, de la transmission du lieu choisi et des emails. [Feuille de route](ROADMAP.md#3-recetter-la-commande-de-bout-en-bout)

## Parcours réalisé et recette locale

Avec JavaScript actif, le trajet nominal charge trois pages avant le retour, le panier, `/commande` et le paiement. En reprenant la convention de décompte de la revue `20ff23e`, les résultats et le récapitulatif comptent comme des états même lorsqu’ils s’affichent sur place. L’arrivée au paiement hébergé est représentée localement par le simulateur.

| Livraison | Revue `20ff23e` | Parcours réalisé |
| --- | --- | --- |
| Point Relais ou Locker | 6 écrans · 6 actions | 5 états · 5 actions |
| Domicile | 6 écrans · 7 actions | 4 états · 4 actions |

En Point Relais ou Locker, « Choisir mon Point Relais ou Locker » ouvre le widget Sendcloud filtré sur Mondial Relay. Le widget affiche le secteur du code postal et de la commune, et laisse consulter les points sur un fond de rues ou dans sa liste. À 400 px, le chevron à droite de la recherche replie la liste pour dégager la carte. Après confirmation d’un point, le récapitulatif présente son nom, son adresse, le port et le total TTC. « Changer le point de retrait » rouvre le widget avec les coordonnées déjà saisies. [Paramètres du widget](https://sendcloud-public.gitlab.io/spp-integration-example/)

Au domicile, cocher « À domicile ». Dès que les champs nécessaires sont valides, le récapitulatif affiche l’adresse vérifiée et le total sur place. Un refus de livraison invite à choisir l’autre mode. Un échec technique permet de réessayer. Sans JavaScript, le bouton de vérification à domicile reste disponible.

Le clic sur « Commander et payer » enregistre une commande invitée avant la redirection. Le bouton affiche le montant TTC du récapitulatif. En cas de changement, le serveur réaffiche le total à valider et remet la case CGV à zéro. Un retour Stripe interrompu permet de reprendre le paiement depuis la même commande si sa session est encore ouverte. La reprise vérifie la session côté serveur. Le retour de succès affiche l’attente tant que le serveur n’a pas confirmé le paiement. [Contrôleur](../app/controllers/commercial_checkouts_controller.rb) · [Vérification et reprise Stripe](../app/services/prepare_stripe_checkout_session.rb)

### Ouvrir la recette dans un navigateur

Depuis le dépôt, avec PostgreSQL local démarré, les gems installées et un rôle autorisé à créer une base locale, lancer la commande suivante. Le dossier du socket PostgreSQL est `/var/run/postgresql` par défaut. Pour une instance dédiée, fournir `PGHOST` avec le dossier du socket et `PGPORT` avec son port. Activer « Service Points » et Mondial Relay dans l’intégration API Sendcloud. Dans la configuration locale protégée, renseigner `SENDCLOUD_PUBLIC_KEY`, `SENDCLOUD_SECRET_KEY`, `SENDCLOUD_SENDER_STREET`, `SENDCLOUD_SENDER_POSTCODE` et `SENDCLOUD_SENDER_CITY` ou leurs équivalents dans les credentials Rails. Le lanceur utilise les dimensions mesurées du colis de deux pots. [Configuration officielle](https://support.sendcloud.com/hc/en-us/articles/44403180314641-Service-points-for-API-Integrations)

```sh
CHECKOUT_PREVIEW_SENDCLOUD=1 bundle exec ruby script/checkout_preview.rb
```

1. Ouvrir [la recette locale](http://127.0.0.1:3100/recette-checkout), cliquer sur « Préparer le panier de recette », puis « Commander ». Le panier contient deux pots fictifs à 60,00 €.
2. Saisir `invite@example.test`, Alice, Exemple, `1 rue de la République`, `84000`, `Avignon` et `0600000000`. La France est préremplie. Sélectionner un Point Relais ou Locker disponible pour obtenir un total de **60,00 €**. Pour vérifier le seuil de port, appliquer le code `RECETTE` au retrait. La remise de 0,01 € donne un port de 3,90 € et un total de **63,89 €**.
3. Accepter les CGV et cliquer sur « Commander et payer ». Dans « Paiement simulé », choisir le retour confirmé, en attente ou interrompu. Pour essayer l’annulation définitive, interrompre le paiement puis cliquer sur « Vérifier et annuler la commande ». Repartir du lien de recette pour lancer un nouveau parcours.

Le serveur écoute sur `127.0.0.1` et crée ou met à jour la base dédiée `svlrails_checkout_preview`. En mode Sendcloud, les appels de livraison consultent les points, leur disponibilité et les options de livraison. Stripe reste simulé et les jobs restent en mémoire, sans envoi d’e-mail. Pour essayer le domicile en simulation hors ligne, omettre `CHECKOUT_PREVIEW_SENDCLOUD` et saisir `1 rue Fictive`, `84000`, `Ville de test` avec les mêmes coordonnées de contact. Arrêter le serveur avec Ctrl+C. [Lanceur](../script/checkout_preview.rb)
