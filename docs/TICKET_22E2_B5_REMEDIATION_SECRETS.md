# Remédiation de l’incident 22E2-B5 — Rotation PostgreSQL

29 octobre 2026 — branche `preproduction`.
Suivi de l’[incident documenté en B5](TICKET_22E2_B5_BACKOFFICE_INITIAL.md#4-incident-de-confidentialité-et-renouvellements-nécessaires).

**Rotation PostgreSQL effectuée sur la seule base dédiée autorisée ; contrôles
techniques réussis et connexion administrateur confirmée par le propriétaire.**
Aucune nouvelle valeur secrète affichée ou enregistrée.

## 1. Périmètre et précontrôle

Le propriétaire déclare avoir remplacé directement dans Heroku
`RECIPE_ACCESS_PASSWORD`, `SECRET_KEY_BASE` et `SMTP_PASSWORD`, et révoqué l’ancien
mot de passe d’application Gmail. Aucune de ces valeurs n’a été affichée,
copiée dans un fichier ou modifiée par l’agent pendant cette remédiation.
Aucun test SMTP ou email réel.

Son autorisation suivante porte exclusivement sur la rotation PostgreSQL native,
sans `--force`, pour la base désignée. Avant l’opération, les lectures de
métadonnées ont confirmé :

| Élément | Résultat |
| --- | --- |
| Application et propriétaire | `svl-rails`, `benjamin.masson@gmail.com` |
| Région et stack | EU, `heroku-24` |
| Base et plan | `postgresql-slippery-30349`, Essential-0 |
| Application propriétaire de la base | `svl-rails` |
| Unique attachement | `svl-rails::DATABASE` |

Un état de référence a été relevé en lecture seule : un administrateur,
quatre produits conformes au catalogue et inactifs. Des empreintes de champs
non secrets servent à comparer avant/après : identité interne, rôle et
horodatages du compte ; identités, champs catalogue et horodatages des produits.
Aucune adresse de connexion administrateur ou empreinte de mot de passe lue.

## 2. Opération réalisée

Commande native exécutée, avec sortie et erreurs capturées en mémoire :

```sh
heroku pg:credentials:rotate postgresql-slippery-30349 --app svl-rails --confirm svl-rails
```

**Commande réussie, sans `--force` ni `--all`.** Le contrôle de cible et
d’attachement exclusif a été répété immédiatement avant la commande.
La connexion attachée est mise à jour par Heroku ; aucune URL ou identité
PostgreSQL n’a été affichée, copiée ou définie manuellement.

Après l’opération, la lecture native des seuls états confirme **actif**, sans
rotation encore en cours. Ses sorties brutes, susceptibles de contenir des noms
de connexion, n’ont pas été transmises à la conversation ni enregistrées.
La procédure suit la [documentation officielle de rotation Heroku](https://devcenter.heroku.com/articles/heroku-postgresql-credentials#rotate-credentials),
qui prévoit la mise à jour de la connexion et le redémarrage des applications
attachées. L’unique attachement confirmé limite ce périmètre à `svl-rails`.

## 3. Vérifications après rotation

| Contrôle demandé | Résultat |
| --- | --- |
| Connexion PostgreSQL de Rails | `SELECT 1` réussi ; connexion TLS confirmée |
| Puma | `web.1` Basic en état `up`, commande Puma existante ; `/up` authentifié **200** |
| Solid Queue | Supervisor, Dispatcher et Worker présents, avec heartbeats de moins de deux minutes |
| Administrateur | Un utilisateur, administrateur ; empreinte des champs non secrets identique avant/après |
| Catalogue | Quatre produits inactifs, conformes au YAML de référence ; empreinte identique avant/après |
| Basic | `/admin` anonyme **401** ; avec Basic, redirection **302** vers Devise |
| Formulaire administrateur | `/users/sign_in` sous Basic **200** |
| Connexion Devise réelle | Le propriétaire confirme après rotation la connexion administrateur et l’accès au tableau de bord et à la page Produits, à la suite de la procédure demandée en fenêtre privée |
| Fermeture commerciale | Switch toujours faux, garde fermée ; `/commande` sous Basic **403** |
| Confidentialité des nouvelles sorties | Statuts, booléens, comptages et noms de ressources autorisés uniquement ; aucune valeur secrète |

Les sondes avant/après terminent avec un code de sortie **0**. Les comparaisons
confirment la conservation du compte et des quatre produits, sans écriture métier.
Pour la connexion Devise réelle, aucun mot de passe administrateur n’a été
redemandé dans la conversation ni réintroduit dans l’environnement : le
propriétaire a confirmé le 29 octobre 2026 dans Codex que la connexion et la page
Produits sont accessibles avec ses identifiants habituels. Cette preuve est son
retour de contrôle navigateur, distinct des sondes techniques automatisées.

## 4. Mesures de confidentialité et clôture

- Aucun appel aux commandes de Config Vars, aux détails de release ou aux URL
  de credentials. Aucune consultation des logs applicatifs.
- Tous les appels Heroku distants utilisent des sorties capturées. Seuls des
  champs explicitement sélectionnés et typés sont émis ; les erreurs brutes sont
  masquées. Les valeurs nécessaires à Basic restent en mémoire dans le dyno.
- Les fichiers de preuve sous `/tmp/svl-remediation-secrets/` contiennent seulement
  les contrôles de cible, le résultat de rotation, son état et les résultats
  expurgés avant/après. Aucun identifiant PostgreSQL, mot de passe, cookie ou
  secret Rails n’y est enregistré.

L’exposition historique reste documentée dans B5 ; cette remédiation n’efface
pas la sortie d’outil précédente. Les remplacements déclarés par le propriétaire
et la rotation PostgreSQL sont consignés sans réutiliser les anciennes valeurs.

Aucune modification d’autre application Heroku, de DNS ou de données métier ;
aucun nouveau déploiement, service, paiement, email ou appel fournisseur.
Le checkout reste fermé. Les suites Rails ne sont pas relancées : aucun code
applicatif n’a changé. `git diff --check` et contrôle d’espacement du rapport
effectués. **Vérifications de remédiation clôturées après confirmation propriétaire
de la connexion Devise et de l’accès aux produits.**
