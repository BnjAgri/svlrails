# B10-E — Audit contractuel et intégration minimale proposée

16 novembre 2026 — premier passage documentaire. **Aucune intégration réalisée.**
Le [brouillon de CGV, son formulaire et le mail de non-retrait](TICKET_B10E_CGV_RETRACTATION_BROUILLON.md)
sont à valider avant toute écriture dans l’application.

## État et périmètre vérifiés

- Dépôt `svlrails`, branche `preproduction`, HEAD `b0b55de` : finition boutique
  présente ; aucun changement local au début de ce passage.
- Lecture des sources et exports locaux, du ticket [22D2](TICKET_22D2_EMAILS.md)
  notamment §3–5, et consultation de sources publiques officielles.
- Audit statique du parcours invité et des modèles d’e-mail. Aucun parcours live,
  commande, envoi d’e-mail, remboursement, appel Stripe/Sendcloud ou accès distant
  de configuration. Aucune modification des prix, de la livraison ou du code.
- La garde [CommercialCheckoutAccess](../app/services/commercial_checkout_access.rb)
  reste intacte : le code impose une ouverture explicite et ses contrôles
  existants. Aucun changement d’état du checkout n’est effectué ; sa configuration
  distante n’a pas été réinterrogée. Aucun commit ni déploiement.

## Anciennes CGV retrouvées

Source principale :
`/mnt/c/Users/BM/Downloads/svl-migration-files/exports/spiruline.WordPress.2026-10-08.xml`.
Page WordPress **ID 3**, statut exporté `publish`, slug `privacy-policy`, titre
« Mentions légales - Conditions générales de vente », dernière modification
exportée le **13 décembre 2021**. Le même titre est présent dans
`exports/wordpress.sql` ; aucune base n’a été importée. L’URL enregistrée dans
l’export est `https://www.spiruline-ventoux-luberon.fr/privacy-policy/` : le
constat vient de l’export, pas d’une vérification de sa publication actuelle.

| Contenu ancien | Traitement proposé |
| --- | --- |
| Benjamin Masson, artisan spirulinier ; adresse 1784 chemin des Brunettes, 84210 Pernes-les-Fontaines ; SIRET 53392568100017 ; e-mail du vendeur | Pistes d’identité seulement. L’adresse professionnelle actuelle, le statut et le SIRET restent `[À CONFIRMER]`. L’adresse de retour n’est pas déduite de ces mentions. |
| Prix TTC, paiement par carte, quatorze jours de rétractation | Principes réutilisables ; moyens réellement activés à confirmer, modalités de retour et de remboursement à compléter. |
| Adhésion automatique aux CGV ; photos sorties du champ contractuel et exonération en cas d’erreur | Ne pas reprendre ces formulations ; prévoir accès préalable, acceptation identifiable et informations produits exactes. |
| Livraison sous paiement + huit jours en métropole, un mois ailleurs | Ne pas reprendre : engagement actuel à confirmer et territoire actuel métropole/Corse uniquement. |
| Texte de rétractation sous un titre « Modalités de paiement » ; pas de formulaire, de médiateur ou de fonction en ligne | Restructurer et compléter. Ne pas importer les règles de port ou remises des anciennes pages boutique. |

## Ce que le parcours fournit déjà et ce qui manque

| Moment et preuve dans le dépôt | Déjà présent | Manque pour l’ouverture |
| --- | --- | --- |
| [Panier](../app/views/carts/show.html.erb), [lignes](../app/views/carts/_items.html.erb), fiches produit | Références, quantités, montants ; panier corrigeable ; sous-total annoncé indicatif et vérification avant confirmation. Bouton de commande désactivé si checkout fermé. | Accès clair aux CGV et à la rétractation ; informations alimentaires complètes sur les fiches, distinctes des seules photos. |
| [Checkout invité](../app/views/commercial_checkouts/show.html.erb) | Sans compte ; coordonnées, adresse/pays, téléphone quand requis ; métropole/Corse et exclusions ; relais/locker ou domicile ; grille de frais et gratuité ; code promotionnel et recalcul du devis. | Identité légale, engagement de livraison, garanties/médiation, droits et formulaire de rétractation. Stripe est mentionné en fin de parcours, mais les moyens de paiement précis ne sont pas affichés au début. |
| [Récapitulatif](../app/views/commercial_checkouts/_summary.html.erb) et actions finales | Désignation/quantité, montants, remises, port, total TTC, destinataire et point/domicile ; devis limité à dix minutes ; confirmation du devis avant création. | Pas de CGV/version/acceptation conservée ; pas de délai contractuel. « Enregistrer ma commande » ne formule pas l’obligation de paiement. Les caractéristiques essentielles doivent être suffisantes au récapitulatif, dont poids et conditionnement si la désignation ne les contient pas. |
| [Création](../app/services/commercial_checkout.rb), [contrôleur](../app/controllers/commercial_checkouts_controller.rb) | `create!` crée Order et lignes figées, puis programme `order_created` et `new_order`. Paiement ensuite ; contrôle du total/du devis et déduplication existants. | Lier les conditions effectivement présentées et acceptées à cette commande. `commercial_version` est une version technique, pas une version de CGV. |
| [E-mail client](../app/views/order_mailer/notification.text.erb), [OrderMailer](../app/mailers/order_mailer.rb) | Texte conservable : référence, noms/SKU historisés, quantités/prix, remises, port/total, HT/TVA si disponibles, coordonnées et destination selon snapshots ; contact du vendeur. `order_created` annonce l’attente et `order_paid` un paiement vérifié. | Identité légale complète, CGV applicables, formulaire, délai de livraison convenu, garanties/médiateur et localisation de la fonction de rétractation. Aucune pièce jointe contractuelle actuellement. |
| [Suivi invité](../app/views/commercial_checkouts/status.html.erb) et [ownership](../app/models/checkout_attempt.rb) | Suivi privé lié au jeton et à la session propriétaire ; action d’annulation d’une commande en attente après contrôle financier. | Cette annulation n’est pas la rétractation légale. Aucun formulaire de rétractation, aucune confirmation dédiée ni accusé horodaté. Le suivi actuel seul ne convient pas à un autre navigateur. |
| [Footer](../app/views/shared/_footer.html.erb) et [routes](../config/routes.rb) | Nom commercial et e-mail de contact. | Pas de pages/routes CGV et rétractation ni de lien permanent vers la fonctionnalité. |

Ces constats concernent le code à `b0b55de`. Le remplissage effectif des champs
produit en production et le rendu d’une vraie session Stripe ne sont pas
certifiés par cet audit. Le message conservable actuel est utile mais ne
constitue pas encore une confirmation contractuelle complète, comme le signalait
déjà 22D2.

## Règles officielles retenues

- Avant commande : caractéristiques et total, reconnaissance explicite du
  paiement ; moyens acceptés et restrictions dès le début du processus.
  Le libellé final proposé est celui de
  [L221-14](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000032226854).
- Après conclusion : transmettre les informations contractuelles et le
  formulaire dans un contenu conservable, au plus tard à la livraison. Un lien
  vers une page modifiable ne suffit pas au choix proposé ici.
  [L221-13](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000044563210).
- Délai normal : [L221-18](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000032226842)
  et calcul [L221-19](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000032226840).
  L’information omise expose à une prolongation de douze mois ; si elle est
  fournie pendant cette prolongation, nouveau délai de quatorze jours suivant
  sa réception : [L221-20](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000044563199).
  La preuve de la déclaration incombe au consommateur :
  [L221-22](https://www.legifrance.gouv.fr/codes/section_lc/LEGITEXT000006069565/LEGISCTA000032221365/?anchor=LEGIARTI000032226832).
- Renvoi et dépréciation : [L221-23](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000044563188).
  Remboursement et report seulement jusqu’au premier fait entre retour et preuve
  d’expédition : [L221-24](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000032226828).
  Traitement manuel dans le Dashboard Stripe, sans nouvel automatisme.
- [L221-28, 4° et 5°](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000044563170)
  ne créent pas d’exclusion générale des aliments secs. La clause proposée
  distingue les sachets à zip non thermosoudés et les pots à bague, conformément
  aux décisions de Benjamin. Une bague rompue à l’arrivée relève aussi de
  l’examen de conformité, pas d’une renonciation présumée du client.
- Depuis le **19 juin 2026**, fonction gratuite en ligne requise pour ces
  contrats : [L221-21](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000053310520).
  Accès visible, déclaration, étape de confirmation et accusé durable avec
  contenu/date/heure : [D221-5](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000053303365).
- La version finale des CGV doit inclure l’encadré des garanties prévu par
  [D211-2](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000045987267)
  selon son [modèle pour les biens](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000045981314).
  Le résumé du brouillon ne remplace pas cet encadré réglementaire.

## Mentions alimentaires : chantier séparé, fiche par fiche

L’[article 14 du règlement 1169/2011, version consolidée du 1er avril 2025](https://eur-lex.europa.eu/legal-content/FR/TXT/PDF/?qid=1789216412894&uri=CELEX%3A02011R1169-20250401)
impose la disponibilité des informations alimentaires avant achat, avec exception
pour la DDM/DLC, et leur totalité à la livraison. La
[DGCCRF, fiche mise à jour en 2026](https://www.economie.gouv.fr/dgccrf/les-fiches-pratiques/etiquetage-des-denrees-alimentaires-les-regles-connaitre)
le rappelle. Retenir du texte français lisible sur la fiche ; les étiquettes
photographiées ne doivent pas être la seule façon d’y accéder.

| Référence | Informations à faire valider et transcrire |
| --- | --- |
| `SVL-PAIL-S100`, sachet 100 g | Dénomination exacte, composition réellement vendue, conservation avant/après ouverture et usage. Le « 100 % spiruline » n’est pas déduit d’une photo. |
| `SVL-PAIL-P250`, pot 250 g, et Duo de deux pots | Même vérification pour le produit réel ; quantité de chaque pot et du Duo ; bague et portée limitée de l’exception d’hygiène. |
| `SVL-COMP-100`, 100 g | Dénomination, composition complète y compris éventuels auxiliaires/additifs, conservation et usage. Le format comprimé ne suffit pas à conclure à un statut de complément alimentaire. |
| `SVL-SPIRATHLON-110`, 110 g | Le YAML préparé annonce 100 g de spiruline + 10 g d’acérola titré à 18 % de vitamine C. Faire confirmer la recette et la présentation des pourcentages, tous ingrédients et éventuels supports/additifs, conservation et usage. Aucune allégation nutritionnelle n’est validée par cet audit. |

Pour chaque fiche, compléter également allergènes éventuels mis en évidence,
quantité nette, opérateur responsable et adresse, origine/provenance lorsque
requise, ainsi que déclaration nutritionnelle ou justification de l’exemption
applicable. Ingrédients, pourcentages mis en avant et mode d’emploi doivent être
adaptés au produit. `[À CONFIRMER]` pour les données absentes : ne pas inventer
d’absence d’allergènes, de valeurs nutritionnelles ou d’exemption artisanale.
La DDM/DLC réelle et le lot doivent accompagner le produit livré. Ne pas fixer
sur toutes les fiches une date prise sur une photo de lot.

La [vue produit](../app/views/products/show.html.erb) sait déjà afficher poids,
conditionnement, description, ingrédients et conservation. Le
[catalogue YAML préparé](../db/catalogue_21f.yml) n’en renseigne qu’une partie et
ne prouve pas le contenu de la base actuelle. Réutiliser ces champs lorsque cela
suffit. **Aucune référence n’est qualifiée ici de complément alimentaire** ; si
Benjamin confirme ce statut pour une référence, compléter ses mentions
spécifiques avant sa publication.

## Informations courtes à confirmer par Benjamin

1. **Vendeur** — `[À CONFIRMER]` identité légale, forme/statut, SIRET actuel,
   immatriculation et TVA si applicables, adresse professionnelle et téléphone.
   Les anciennes valeurs WordPress sont des pistes, pas une validation actuelle.
2. **Retours et notifications** — `[À CONFIRMER]` destinataire/adresse postale
   acceptant effectivement les retours et adresse des notifications de
   rétractation ; confirmer si ce sont les mêmes.
3. **Médiateur** — `[À CONFIRMER]` organisme réellement désigné et adhésion
   effective, coordonnées et URL de saisine. Ne pas choisir un organisme au
   hasard pour remplir la page.
4. **Engagement de livraison** — `[À CONFIRMER]` délai total tenable, préparation
   incluse, point de départ et jours ouvrés/calendaires. Ne pas reconduire sans
   validation l’ancien délai de huit jours. Les tarifs et modes ne sont pas à
   redécider ici.
5. **Produits** — `[À CONFIRMER]` informations alimentaires du tableau, éventuel
   statut réglementaire particulier par référence ; confirmation matérielle du
   zip sans thermosoudure et de la bague des pots avant publication de la clause.
   La décision de traitement elle-même est déjà acquise.
6. **Texte et moment d’engagement** — `[À CONFIRMER]` validation du brouillon,
   identifiant/date d’effet des CGV, URL de rétractation et moyens de paiement à
   afficher d’après la configuration déjà qualifiée. Proposition cohérente avec
   le code : engagement au clic final créant Order ; le mail de création porte
   donc les conditions, puis le mail payé confirme seulement l’encaissement.

## Mini-plan d’intégration — seulement après validation

**Accès et consentement.** Une page CGV lisible et imprimable, contenant le
formulaire et l’encadré garanties, liée depuis le footer, le panier et le
récapitulatif. Près du bouton final, lien vers la version présentée et case
non précochée d’acceptation, contrôlée côté serveur. Garder « Confirmer ce devis »
pour l’étape préalable ; nommer le bouton créant la commande « Commander avec
obligation de paiement ». Présenter dès l’entrée les moyens de paiement acceptés
et garder les restrictions déjà affichées. Compléter le délai et les
caractéristiques essentielles du récapitulatif sans toucher à son calcul.

**Conditions conservées et e-mails.** Un jeu de documents approuvés immuable par
version, avec CGV, formulaire et garanties ; référence de cette version, date
d’acceptation et engagement de livraison figés sur Order à sa création. Le
serveur vérifie que la version acceptée est bien celle présentée ; une modification
avant la création exige une nouvelle lecture/acceptation. Le champ technique
`commercial_version` n’est pas détourné.

Réutiliser `OrderMailer#order_created` : joindre un document texte UTF-8 complet
de la version figée, ou inclure ce contenu directement dans l’e-mail. Un PDF
n’est pas nécessaire. Le récapitulatif conserve les montants/destination
historisés ; y ajouter l’engagement de livraison. Reprendre le même jeu dans
`order_paid`, au point prévu par 22D2, en conservant la vérification financière.
Au rejeu d’un ancien job, charger la version liée à la commande, jamais les
« dernières CGV » ; une ancienne commande sans document historique n’en reçoit
pas un artificiellement daté. Garder les déclenchements et la queue existants.

**Rétractation sans compte.** Prévoir une petite page publique, par exemple
`/retractation` (chemin à valider), avec lien visible « Renoncer au contrat ici »
dans le footer et les confirmations. Elle reste accessible même si les ventes
sont fermées et sans la session du checkout. Demander nom/prénom, identification
de l’achat (référence si connue, sinon éléments permettant de l’identifier),
biens concernés et e-mail auquel recevoir l’accusé. Ne pas imposer de motif ni
le formulaire papier signé.

Afficher une étape de relecture, avec possibilité de corriger, puis le bouton
« Confirmer la rétractation ». À cet envoi, enregistrer déclaration exacte et
horodatage serveur ; confirmer à l’écran et envoyer sans délai un accusé avec
contenu et date/heure de l’envoi de la déclaration (fuseau explicite). Réutiliser
`OrderMailer` et `OrderMailDeliveryJob`, avec le petit enregistrement de demande
nécessaire à la preuve et aux reprises. L’accusé confirme la réception de la
déclaration, pas l’éligibilité ni un remboursement exécuté.

Ne pas bloquer le dépôt au motif qu’une référence ne correspond pas
automatiquement ou qu’une date de livraison manque : rapprocher manuellement.
N’exposer aucune donnée de commande à partir d’un numéro public ; l’accusé ne
reprend que les informations soumises. Prévoir CSRF, limites de saisie et
limitation simple des abus. La déclaration reçue et son horodatage survivent à
un échec d’e-mail ; surveiller/reprendre le job existant sans déplacer cette date.

**Traitement humain.** Benjamin vérifie le motif d’un non-retrait et utilise le
mail type ; il examine les déclarations et les exceptions au cas réel. Les
remboursements restent manuels dans le Dashboard Stripe, en respectant les
délais légaux. Aucun nouveau webhook, portail de retours, bouton de réexpédition,
débit ou remboursement automatique. Ni la déclaration ni son accusé ne déclenche
le bouton actuel d’annulation financière.

## Changements techniques strictement nécessaires avant ouverture

1. Publier les textes **validés et complétés** : CGV, formulaire, encadré légal
   garanties et coordonnées vendeur/médiateur ; ajouter les accès préalables.
2. Compléter les fiches en texte lisible avec les mentions alimentaires validées,
   puis le récapitulatif avec les caractéristiques/délai nécessaires et les
   moyens de paiement au début du parcours ; corriger le libellé final.
3. Conserver version des conditions, acceptation et engagement de livraison sur
   la commande, puis les transmettre avec le formulaire via les e-mails existants.
4. Ajouter uniquement déclaration/relecture/confirmation de rétractation sans
   compte, preuve horodatée et accusé durable par le mailer existant, utilisables
   même quand le checkout est fermé.
5. Recetter ces ajouts localement : absence d’acceptation, version modifiée,
   création/paiement et ancien job, demande depuis un autre navigateur, double
   soumission et échec/reprise du mail, lecture mobile et clavier. Conserver les
   gardes de fermeture et les règles de prix/livraison/Stripe/Sendcloud actuelles.
