# Ticket 22E2-B6 — Recette réelle Gmail SMTP et Solid Queue

29 octobre 2026 — branche `preproduction`, application **`svl-rails`**.

**Deux emails techniques réellement envoyés, chacun après un accord explicite
distinct, et confirmés reçus par le propriétaire.** Le premier est immédiat ;
le second est passé par le worker Solid Queue existant dans Puma. Aucun retry
ou rejeu effectué. Le checkout reste fermé.

Références projet lues : [22D2](TICKET_22D2_EMAILS.md),
[B4](TICKET_22E2_B4_DEPLOIEMENT_PRIVE.md),
[remédiation B5](TICKET_22E2_B5_REMEDIATION_SECRETS.md).

## 1. Précontrôles sans envoi

| Contrôle sur la cible réelle | Résultat |
| --- | --- |
| Secret Gmail après rotation | Présence de `SMTP_PASSWORD` confirmée, valeur jamais affichée |
| Transport | `OrderSmtpDelivery`, transport Mail SMTP existant utilisé par Action Mailer |
| Gmail | Hôte attendu, port **587**, STARTTLS obligatoire, vérification du certificat active ; identité cohérente contrôlée en mémoire |
| Expéditeur et destinataire administrateur | **`spirulineventoux@gmail.com`**, configuration conforme à 22D2 |
| Puma | `web.1` Basic actif, commande Puma existante |
| Solid Queue | Adaptateur actif ; Supervisor, Dispatcher et Worker avec heartbeats récents ; `OrderMailDeliveryJob`, queue `mailers` |
| Ancienne queue | **Zéro job**, zéro exécution prête, planifiée, réclamée, bloquée ou échouée |
| Métier et accès | **Zéro commande** ; Basic activé ; switch commercial faux et garde fermée |
| Journalisation | Arguments des jobs masqués ; aucun affichage de configuration ou échange SMTP |

Ces contrôles ont construit un message en mémoire, sans ouvrir de session SMTP
ni envoyer d’email. Aucun paramètre SMTP ou credential n’a été modifié.

## 2. Envoi immédiat

Le destinataire, le contenu et le nombre de messages ont été présentés au
propriétaire ; accord explicite obtenu pour **un seul envoi immédiat**.

- Expéditeur et unique destinataire : **`spirulineventoux@gmail.com`**.
- Objet : **Recette SMTP SVL Rails — 22E2-B6**.
- Corps : « Message de vérification technique. Aucun achat ou paiement n'a été réalisé. »
- Aucune copie, copie cachée ou pièce jointe.

Un Rails runner ponctuel ciblé sur `svl-rails` a construit le message avec
`ApplicationMailer.new.mail(...)`, puis appelé `deliver` une seule fois.
Action Mailer et le transport Gmail sécurisé existant ont été conservés, sans
mailer permanent, objet Order ou nouveau job pour cet envoi immédiat.

**Résultat SMTP : transport terminé sans exception, message accepté.** Les
indicateurs sont une tentative, acceptation vraie, catégorie d’erreur absente,
zéro commande et zéro job. Les échanges SMTP, réponses brutes et données
d’authentification n’ont pas été affichés. L’observation des éventuelles erreurs
était limitée à leur catégorie : réseau, TLS, authentification ou refus Gmail.

Le propriétaire a ensuite confirmé dans Codex : **« Reçu et présent dans Envoyés »**,
après demande de vérification dans Gmail, y compris réception, Envoyés et spams.
L’acceptation SMTP seule n’a pas été considérée comme preuve de réception.

## 3. Second envoi via Solid Queue

Les actions existantes d’`OrderMailer` demandent une commande ou un incident
métier. Pour éviter toute commande factice, une action technique **temporaire**
`OrderMailer#smtp_recipe_b6` a été préparée dans ce mailer existant. Elle fixait
le destinataire et le texte, et refusait de fonctionner hors production, hors
hostname exact de `svl-rails`, sans Basic activé, avec checkout ouvert ou avec
identités email discordantes. Aucun nouveau mailer, job ou transport ajouté.

Après confirmation du premier email, le propriétaire a explicitement autorisé
les deux déploiements — ajout temporaire puis retrait — et **un seul second email** :

- Expéditeur et unique destinataire : **`spirulineventoux@gmail.com`**.
- Objet : **Recette Solid Queue SVL Rails — 22E2-B6**.
- Corps : « Message de vérification technique envoyé par Solid Queue. Aucun achat ou paiement n'a été réalisé. »

Le runner a effectué uniquement l’enqueue via
`OrderMailer.smtp_recipe_b6.deliver_later`. Le job était bien l’existant
**`OrderMailDeliveryJob`**, adaptateur **Solid Queue**, queue **`mailers`**.
Son exécution a été laissée au worker de production dans Puma : aucun
`perform_now`, worker supplémentaire ou expédition manuelle depuis la sonde.

| Preuve | Résultat |
| --- | --- |
| Enqueue | **Une tentative, un job créé**, ID Solid Queue **1** |
| Exécution | `finished_at` renseigné ; job terminé, aucune `FailedExecution` |
| État après exécution | Ni prêt, ni planifié, ni réclamé ; aucun autre job |
| SMTP | Exécution du job de livraison terminée sans erreur ; aucune réponse SMTP brute consultée |
| Réception | Le propriétaire confirme **« Reçu et présent dans Envoyés »** pour ce second objet distinct |

Le job terminé est **conservé**, sans purge ni reprise ; ne pas le rejouer,
son action temporaire ayant été retirée après la recette. Aucun Order, statut
financier ou destinataire client utilisé pour déclencher cet email.

## 4. Retrait et vérifications finales

| Étape autorisée | Commit / release |
| --- | --- |
| Ajout temporaire, 16 lignes dans `OrderMailer` uniquement | `114a925868b9ab50d84dcd8cf2bae96c2aa10a27`, **v19** |
| Retrait après exécution et réception confirmées | `27123d0446326c76f654ad90cafcad08a02e12bd`, **v20** |

Les deux builds, phases de release et vérifications de déploiement ont réussi.
Le SHA du remote explicitement nommé `svl-heroku` a été confirmé pour chaque
déploiement. Sa première lecture immédiate n’était pas concordante ; une
rélecture seule a confirmé le SHA attendu, sans répéter les pushes ou les envois.
Avant l’enqueue, le fichier réellement déployé avait également l’empreinte du
fichier relu et testé.

Après v20 : action temporaire absente ; source du mailer restaurée et
**aucune différence de fichiers versionnés** avec l’état applicatif pré-B6,
commit `1c49ab29dfbb6b822491cc1f03c0b1bb19321340`.
Le transport et le job de production sont inchangés.

- Supervisor, Dispatcher et Worker actifs après redémarrage.
- **Un job terminé conservé** ; zéro exécution prête, planifiée, réclamée,
  bloquée ou échouée.
- **Un administrateur et quatre produits conservés** ; zéro commande,
  tentative checkout/Stripe ou expédition Sendcloud.
- `/admin` anonyme **401**, `/up` avec Basic **200**, `/commande` avec Basic **403**.
- Toutes les sondes finales terminent avec un code de sortie **0**.

Validation locale de l’action temporaire : **18 tests ciblés, 267 assertions**,
aucun échec/erreur/skip ; transport de test uniquement, aucun SMTP réel.
RuboCop : un fichier, aucune infraction. L’accès PostgreSQL local restreint par
le sandbox a nécessité une relance autorisée des tests ciblés. Aucun défaut
SMTP, TLS, authentification, Gmail ou Solid Queue observé pendant les envois.
Les suites Rails complètes et système n’ont pas été relancées ; le code final
est revenu à son contenu initial.

## 5. Confidentialité et recommandation de lancement

Tous les appels distants ont leurs sorties capturées en mémoire et ne publient
que des résultats sélectionnés. Aucun appel aux Config Vars, aux détails complets
de release ou à un dump de logs. Aucun mot de passe, secret Rails, URL PostgreSQL,
identifiant Basic, cookie, jeton ou Authorization dans les nouveaux résultats.
Les traces d’erreur éventuelles sont classées sans recopier leur message brut.
Les preuves expurgées et scripts sont sous `/tmp/svl-ticket22e2b6/`.

**Recommandation : conserver Action Mailer, Gmail et Solid Queue dans Puma.**
Le transport réel et son exécution asynchrone sont maintenant vérifiés depuis
Heroku vers la boîte propriétaire. Cette recette ne qualifie pas la réception
par des boîtes clientes externes ni tous les contenus des notifications métier.
Avant lancement, terminer les exigences de 22D2 et la recette commerciale
explicitement autorisée ; surveiller les jobs en attente/échoués et la boîte
propriétaire. Diagnostiquer avant toute reprise manuelle d’un job précis pour
éviter les doublons ; aucune nouvelle supervision ou politique de retry créée.

Références officielles consultées :
[Rails 8.1 — Action Mailer](https://guides.rubyonrails.org/v8.1/action_mailer_basics.html),
[Rails 8.1 — Active Job/Solid Queue](https://guides.rubyonrails.org/v8.1/active_job_basics.html),
[Gmail SMTP/TLS](https://developers.google.com/workspace/gmail/imap/imap-smtp),
[Heroku One-Off Dynos](https://devcenter.heroku.com/articles/one-off-dynos).

**Bilan : deux emails techniques autorisés, deux réceptions confirmées ; aucun
envoi supplémentaire.** Aucune commande, transaction Stripe, expédition,
API Sendcloud, nouvelle ressource permanente Heroku, modification Ionos/DNS,
ouverture commerciale ou fusion dans `boutique`. `git diff --check` exécuté.
**Arrêt après B6.**
