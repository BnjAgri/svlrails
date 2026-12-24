# Emails transactionnels de Spiruline Ventoux Luberon

## Inventaire

Les objets de commande se terminent par « — Commande n°… ». Les notifications métiers passent par `OrderMailDeliveryJob` sur la file `mailers`. Les jobs de commande déclenchés dans la transaction de paiement ou de statut sont enregistrés avec celle-ci. Le modèle `User` délègue lui aussi les notifications Devise à `deliver_later`.

| Message | Déclencheur et destinataire | Objet | Template et présentation | Usage actuel |
| --- | --- | --- | --- | --- |
| Confirmation de compte | Création d’un compte ou renvoi des instructions. Adresse à confirmer. | Confirmez votre adresse email | `customer_mailer/confirmation_instructions` en texte et HTML sous `buyer_mailer`. | Actif, y compris si le compte est créé pendant le checkout. |
| Confirmation d’une nouvelle adresse | Modification d’adresse avec `reconfirmable`. Nouvelle adresse. | Confirmez votre adresse email | Même template de confirmation et lien avec token de reconfirmation. | Actif dans la gestion du compte. |
| Réinitialisation | Demande de récupération pour un compte correspondant. Adresse du compte. | Réinitialisez votre mot de passe | `customer_mailer/reset_password_instructions` en texte et HTML sous `buyer_mailer`. | Actif. |
| Autres notifications Devise | Déblocage, notification de changement de mot de passe ou d’adresse. | Instructions pour déverrouiller le compte, Mot de passe modifié, Email modifié | Templates Devise correspondants. | Module `lockable` absent et notifications simples de changement désactivées. |
| Paiement confirmé | Webhook Stripe vérifié, transition de paiement et mise en file. Client. | Votre commande est confirmée | `order_mailer/notification` HTML et texte. HTML sous `buyer_mailer`, avec logo CID et CGV acceptées jointes en texte si présentes. | Actif pour le checkout commercial et les paiements historiques concernés. Lien de rétractation et lien signé de rattachement pour l’invité. |
| Expédition | Action historique admin, état payé → expédié. Client. | Commande expédiée | `order_mailer/notification.text.erb`, texte simple. | Réservé au parcours historique. |
| Fin de commande | Action historique admin, état expédié → terminé. Client. | Commande terminée | `order_mailer/notification` en texte et HTML sous `buyer_mailer`. | Réservé au parcours historique. |
| Annulation | Annulation autorisée du parcours historique ou commercial, après vérifications du paiement. Client. | Commande annulée | `order_mailer/notification` HTML sous `buyer_mailer` et version texte. | Actif dans les parcours qui permettent l’annulation. Le message précise la portée de l’annulation vis-à-vis du remboursement. |
| Commande en attente | Ancien job sérialisé. Client. | Commande enregistrée — paiement à confirmer | `order_mailer/notification.text.erb`, texte simple, CGV jointes si enregistrées. | Compatibilité avec les anciens jobs. |
| Nouvelle commande en attente | Ancien job sérialisé. Vendeur configuré. | Nouvelle commande — paiement à confirmer | `order_mailer/notification.text.erb`, texte simple. | Compatibilité avec les anciens jobs. |
| Commande à préparer | Même paiement vérifié que la confirmation client. Vendeur configuré. | Nouvelle commande payée à préparer | `order_mailer/admin_order_paid.text.erb`, texte simple et lien admin si hôte configuré. | Actif pour la préparation du colis. |
| Incident de paiement | Incident Stripe enregistré nécessitant un examen. Vendeur configuré. | Paiement à vérifier | `order_mailer/payment_review_required.text.erb`, texte simple. | Actif sur incident, avec références de rapprochement côté vendeur. |
| Contact | Formulaire valide après contrôles antispam. Adresse de la boutique, réponse vers l’auteur. | Demande de contact — Spiruline Ventoux Luberon | `order_mailer/contact_requested.text.erb`, texte simple. | Actif. Le visiteur reçoit une confirmation à l’écran. |
| Accusé de rétractation | Déclaration enregistrée et notifiée une fois. Client. | Accusé de réception de votre rétractation | `order_mailer/withdrawal` HTML sous `buyer_mailer` et version texte. | Actif. Horodatage et copie de la déclaration. |
| Rétractation vendeur | Même déclaration, mise en file avec l’accusé. Boutique, réponse vers le client. | Déclaration de rétractation reçue | `order_mailer/withdrawal.text.erb`, texte simple. | Actif. |

[Mailers](../app/mailers) · [Job](../app/jobs/order_mail_delivery_job.rb) · [Configuration Devise](../config/initializers/devise.rb) · [Transitions](../app/services/order_workflow.rb)

## Aperçus

La classe d’aperçu utilise des destinataires `example.test` et des tokens Devise fictifs. Pour la commande, les exemples sont construits dans une transaction annulée après rendu. Rails sert les aperçus en développement sous `/rails/mailers/transactional_mailer`. Utiliser une base locale dédiée avec schéma et un expéditeur fictif via `MAILER_FROM`. Les captures utilisent Chrome à 960 et 390 px, avec retour visuel à la ligne pour les messages texte. Rails transforme les images CID pour l’aperçu navigateur. La réception dans Gmail, Outlook ou Apple Mail reste à recetter après arbitrage. [Classe d’aperçu](../test/mailers/previews/transactional_mailer_preview.rb) · [Rails Action Mailer Preview](https://guides.rubyonrails.org/action_mailer_basics.html#previewing-emails)

## Présentation validée

Le layout `buyer_mailer` utilise le logo CID, l’en-tête vert profond `#005553`, le filet `#88B022`, le fond clair et un pied de page avec l’adresse de contact. Les emails de compte ont un bouton HTML et une alternative texte contenant le lien. Ils saluent le client par son prénom lorsqu’il est disponible. La confirmation d’adresse porte la signature « Benjamin, artisan spirulinier » en HTML et en texte.

Les templates clients conservent les montants historisés de la commande, les CGV, les liens de rétractation et de rattachement invité. Le texte de rétractation conserve le nom déclaré dans le récapitulatif. Les emails historiques d’expédition et de commande en attente restent en texte. Les notifications internes conservent leurs formats. Les captures Chrome couvrent la largeur 960 px et 390 px. Le rendu dans les logiciels de messagerie reste à vérifier.

[Fichiers Devise](../app/views/customer_mailer) · [Layout](../app/views/layouts/buyer_mailer.html.erb) · [Vues de commande](../app/views/order_mailer)

## Futur webhook Sendcloud

L’action admin `mark_sent` délègue à `OrderWorkflow#mark_sent!`. Sous verrou, elle vérifie l’état payé, écrit `sent_at` et met en file `OrderMailer.order_sent`. Un second passage sur le même état ne crée pas de notification. La garde `CommercialCheckoutAccess.historical!` refuse les commandes portant une version commerciale. Cette transition fournit un exemple de persistance et de mise en file atomiques, avec un mail client réutilisable. Le texte actuel ne donne aucun lien de suivi.

La lecture de suivi admin via `Delivery::SendcloudOrders#status` rapproche la commande et le colis. Elle distingue déjà l’étiquette créée et la prise en charge par le chauffeur. La simple consultation ou création d’une étiquette ne change pas le statut Rails. Le futur ticket doit choisir le statut fournisseur faisant foi, vérifier le rapprochement avec une commande commerciale payée, traiter les doublons et événements hors ordre, conserver la garde historique et décider des données de suivi à afficher au client. [Suivi existant](../app/services/delivery/sendcloud_orders.rb) · [Garde historique](../app/services/commercial_checkout_access.rb)

Intitulé retenu pour le futur email client « Votre spiruline est en route ! ». Reprendre la signature « Benjamin, artisan spirulinier ».
