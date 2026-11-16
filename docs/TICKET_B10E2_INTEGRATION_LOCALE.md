# B10-E2 — CGV, contact et rétractation : intégration locale

16 novembre 2026 — branche `preproduction`, base `b0b55de`.
Les deux documents B10-E déjà présents ont été conservés sans modification.
Cette instruction consolidée remplace leurs propositions pour l’implémentation :
notamment, **une seule transmission des CGV**, avec la confirmation de création,
et aucune demande de numéro vendeur.

## Résultat local

- `/cgv` : page lisible et imprimable, téléchargement texte, formulaire type et
  encadré réglementaire complet des garanties. Texte explicitement préparatoire,
  raccourci en langage courant ; formulaire type et encadré conservés en annexes.
- Liens vers les CGV dans le footer, le panier et le checkout avant commande.
  Case non précochée ; contrôle côté serveur de l’acceptation et de la version.
  Le bouton final indique « Commander avec obligation de paiement ».
- Engagement affiché : **« Livraison sous 7 jours ouvrés »**, préparation et
  transport compris, métropole/Corse, **à compter de la confirmation du paiement**.
  Le libellé est confirmé par l’instruction de clôture de B10-E2. Ce n’est pas
  un délai légal ; aucun lieu d’expédition ni calculateur de dates n’est ajouté.
- `/nous-contacter` : sans compte, uniquement nom, e-mail, message et référence
  de commande facultative. Un e-mail destiné à `spirulineventoux@gmail.com`, avec
  Reply-To client ; ni pièce jointe ni ticket créé. Aucun formulaire adapté
  n’existait dans le dépôt. Le layout public et `OrderMailer` sont réutilisés.
- `/retractation` : lien distinct « Renoncer au contrat ici », accessible ventes
  fermées et sans session d’achat. Identification libre de l’achat, relecture,
  correction et bouton de confirmation. Aucun motif ni connexion imposés.
  L’accusé client et la copie à `spirulineventoux@gmail.com` contiennent la
  déclaration et sa date/heure d’envoi, avec fuseau UTC explicite.

Les déclarations sont conservées sans lien automatique à une commande et sans
consultation de données de commande à partir d’un numéro public. La relecture
se fait par POST ; les coordonnées ne figurent pas dans les URL. La confirmation
est signée, expirante et protégée par CSRF ; le contenu libre est échappé dans
les vues. Les nouveaux paramètres sensibles sont filtrés dans les logs. Une
limitation de fréquence réutilise le cache Rails existant.

## Conditions conservées et confirmation existante

La migration locale ajoute quatre attributs à Order : `terms_version`,
`terms_accepted_at`, `terms_text`, `delivery_commitment`. Ils sont non modifiables
par les mises à jour Active Record ordinaires après création. Il n’y a pas de
nouvelle table ou de module d’archivage des CGV. Les anciennes commandes restent
sans CGV inventées ou ajoutées rétroactivement.

La version préparée est `b10-e2-2026-11-16-v2-draft`. La copie est construite côté
serveur et enregistrée dans la même transaction que la nouvelle commande, avant
la programmation du mail existant `OrderMailer#order_created`. Ce message joint
**un unique fichier texte UTF-8**, contenant les CGV, le formulaire et l’encadré.
Son corps reprend la version acceptée et le libellé de livraison conservé.
Le mail `order_paid` conserve son contrôle de paiement et n’ajoute aucune copie
des CGV. Aucun second envoi contractuel, PDF ou nouvel événement n’est créé.

Un changement ultérieur du texte courant n’affecte pas le rendu d’un ancien job :
la pièce jointe vient d’Order, pas du catalogue ou du fichier courant. Pour une
copie manuelle sur demande, l’exploitant peut lire `terms_version` et `terms_text`
de la commande concernée dans la console Rails et transmettre ce texte avec le
récapitulatif historisé. Aucun envoi manuel n’a été exécuté pendant ce travail.
Une future modification publiée des CGV devra recevoir une nouvelle version.

## Rétractation et traitement manuel

La petite table `withdrawal_requests` conserve la déclaration confirmée, son
horodatage et une clé unique de soumission. Une répétition de la même confirmation
ne crée ni nouvelle déclaration ni nouveaux jobs d’e-mail. `notified_at` marque
la programmation des deux e-mails, pas une preuve de leur livraison SMTP.
La déclaration persiste si la programmation échoue ; la même confirmation peut
être reprise sans déplacer son horodatage. Les échecs SMTP ultérieurs relèvent
du job et de la reprise existants, comme en 22D2.

La page et les e-mails accusent réception de la déclaration, sans annoncer un
remboursement. Ils ne modifient aucun statut et n’appellent pas l’annulation
financière du checkout. Les remboursements restent manuels dans le Dashboard
Stripe. L’e-mail documentaire B10-E pour les colis non retirés est conservé :
aucun webhook, bouton de réexpédition ou encaissement automatique ajouté.

## Périmètre préservé et décisions confirmées

Aucun numéro vendeur n’est affiché ou repris dans les contenus ajoutés ; aucun
champ ni réglage professionnel de téléphone n’est créé. Le téléphone destinataire
du parcours de livraison reste intact. **Les mentions relatives au téléphone
vendeur et au médiateur restent non couvertes**, conformément au périmètre reçu.
Aucune démarche de médiation n’est lancée et aucun médiateur n’est renseigné.
Les fiches alimentaires restent le chantier séparé prévu, sans données inventées.

Identité et adresse désormais confirmées et intégrées :
**Spiruline Ventoux Luberon — Benjamin Masson, 1784 chemin des Brunettes,
84210 Pernes-les-Fontaines**. Le siège, les retours de colis et les courriers de
rétractation utilisent cette même adresse. Les moyens de paiement sont indiqués
simplement au début de la commande, à partir du réglage existant ; la carte est
le moyen de lancement déjà qualifié dans B9. Aucun réglage Stripe n’est modifié.

Délai retenu sur instruction de Benjamin : « Livraison sous 7 jours ouvrés à
compter de la confirmation du paiement », préparation et transport compris,
Corse comprise. La mention interne de validation a été retirée du libellé
partagé par les écrans et l’e-mail, ainsi que de la copie des conditions.
La tenue opérationnelle de cet engagement relève de SVL ; aucune nouvelle
qualification du transporteur n’a été réalisée dans ce ticket.

## Retouche de lisibilité et parcours mobile

Le corps des CGV passe de **1 136 à 720 mots**, hors annexes. Le formulaire type
est conservé avec l’adresse confirmée ; l’encadré réglementaire reste intégral
et identique à la première version. Ils ne sont pas répétés dans le corps.
L’ancien fichier préparatoire est conservé ; la version active devient la v2,
sans réécrire les conditions éventuellement déjà historisées sur une commande.

Les liens CGV du panier, du checkout et du footer ouvrent un nouvel onglet.
Le navigateur conserve le formulaire d’achat et le panier. La case d’acceptation
reste dans le récapitulatif, sans écran supplémentaire. Total, délai et action
principale sont rapprochés ; le suivi juste avant Stripe affiche aussi le délai
historisé. Les formulaires de contact et de rétractation ne sont pas modifiés
et restent séparés de la commande.

## Étape intermédiaire avant Stripe — conservée pour la recette

Le parcours normal simulé confirme que la création de commande prépare le
paiement puis redirige vers le suivi, où « Continuer vers le paiement » reste
nécessaire. Cet écran n’est donc pas réservé aux reprises dans le code actuel.
Aucune redirection ni action Stripe n’a été modifiée pour B10-E2. La recette
confirmera ce comportement dans les conditions réelles ; une éventuelle
redirection directe en cas de succès, avec conservation des actions de reprise
et d’annulation, sera traitée séparément.

## Vérifications exécutées

| Contrôle | Résultat |
| --- | --- |
| Tests Rails ciblés après retouche | **48 tests, 1 033 assertions**, aucun échec, erreur ou skip |
| Tests navigateur après retouche | **14 tests, 425 assertions**, aucun échec, erreur ou skip |
| RuboCop ciblé après retouche | **7 fichiers**, aucune infraction |
| Assets | Précompilation locale réussie |
| Migration | Schéma ajouté à PostgreSQL local ; aucune migration distante |

Les tests vérifient l’accès aux CGV avant commande, la version absente/obsolète,
la copie figée malgré un texte courant différent, l’absence de seconde pièce
jointe au paiement, les deux formulaires sans compte, leurs destinataires,
l’horodatage, CSRF, les confirmations répétées et la reprise après échec de mise
en file. Ils vérifient également l’absence de numéro vendeur dans les nouveaux
contenus et le maintien de la fermeture du checkout. Les tests de livraison et
Stripe emploient les fournisseurs simulés existants ; les e-mails restent dans
le transport de test ou dans la file de test.

Chrome local à **390 et 1 440 px** : pas de débordement, formulaires utilisables,
corrections avant confirmation, header/footer masqués pour l’impression des CGV.
Captures dans `/tmp/svl-b10e2-cgv-{390,1440}.png` et
`/tmp/svl-b10e2-retractation-{390,1440}.png`. Journaux :
`/tmp/svl-b10e2-commit-targeted.log`, `/tmp/svl-b10e2-commit-system.log`.

La relance navigateur finale utilise un lanceur temporaire
`/tmp/svl_b10e2_finition_browser_test.rb` : Chrome 143 signalait parfois un nœud
DOM périmé comme une erreur inconnue. Le lanceur requalifie uniquement cette
erreur précise pour permettre la reprise normale de Capybara ; aucune assertion
n’est ignorée et aucun code applicatif n’est modifié pour ce contournement.

Captures du parcours simulé, avec données fictives :
[validation de la commande sur mobile](screenshots/b10-e2/validation-390.png) et
[dernier écran avant Stripe](screenshots/b10-e2/avant-stripe-390.png).
Les tests vérifient les champs et le panier après lecture des CGV dans un autre
onglet, puis la présence simultanée du total, du délai et du bouton principal
sur mobile. L’acceptation laisse le récapitulatif et la page en place. Les
anciennes captures des autres tickets ont été restituées sans modification.

Sources officielles relues pour les textes :
[encadré des garanties, annexe D211-2 A](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000045981314),
[fonction et accusé de rétractation D221-5](https://www.legifrance.gouv.fr/codes/article_lc/LEGIARTI000053303365).
Les autres bases légales et l’audit WordPress restent dans B10-E.

Aucun appel réel à Stripe ou Sendcloud, aucun e-mail réel, aucun changement de
prix, de tarifs ou modes de livraison, de variables d’environnement ou de garde
d’ouverture. Ce lot fait l’objet du commit B10-E2 dédié demandé, sans déploiement.
**Le checkout commercial reste fermé.**
