# Ticket 22E2-B7 — Sauvegardes PostgreSQL Heroku

29 octobre 2026 — branche `preproduction`.

**Sauvegarde quotidienne native activée et capture manuelle initiale `b001`
réussie.** Checkout fermé. Aucun téléchargement ni restauration exécuté.

## 1. Cible et état initial

| Métadonnée contrôlée avant les opérations | Résultat |
| --- | --- |
| Application et propriétaire | `svl-rails`, `benjamin.masson@gmail.com` |
| Base | `postgresql-slippery-30349` |
| Plan | PostgreSQL Essential-0 |
| Application propriétaire de la base | `svl-rails` |
| Unique attachement | `svl-rails::DATABASE` |
| Sauvegardes et planifications initiales | Aucune |

L’identité et l’attachement exclusif ont été revérifiés avant chaque opération.
Les commandes distantes sont explicitement ciblées sur `svl-rails` ; aucune
application tierce ou autre base utilisée. Aucune URL de connexion ni identité
PostgreSQL affichée.

## 2. Planification quotidienne

Absente au départ, elle a été ajoutée avec l’outil natif demandé :

```sh
heroku pg:backups:schedule postgresql-slippery-30349 --at '03:00 Europe/Paris' --app svl-rails
```

La relecture de `pg:backups:schedules --app svl-rails` confirme une planification
**quotidienne à 03 h, fuseau `Europe/Paris`**, sur l’attachement primaire.
Aucun cron, outil Rails de sauvegarde, stockage externe ou add-on créé.
La première exécution automatique reste à constater : une planification active
n’est pas une preuve de capture quotidienne réussie.

Selon la [documentation PGBackups Heroku](https://devcenter.heroku.com/articles/heroku-postgres-backups#scheduled-backups-retention-limits),
Essential conserve **7 sauvegardes quotidiennes, 1 hebdomadaire et aucune
mensuelle** ; la limite des captures manuelles est **5**. Au-delà, Heroku supprime
la plus ancienne capture manuelle lors d’une nouvelle capture. Aucune ancienne
sauvegarde n’a été supprimée dans B7.

## 3. Capture manuelle initiale autorisée

Après présentation de la cible et de la localisation des copies, le propriétaire
a explicitement autorisé dans Codex une capture manuelle unique, sans
téléchargement ni restauration.

```sh
heroku pg:backups:capture postgresql-slippery-30349 --app svl-rails
```

La commande a réussi ; les métadonnées suivantes ont été relues avec
`pg:backups:info b001 --app svl-rails`, en filtrant toute sortie de logs :

| Métadonnée de la capture | Valeur |
| --- | --- |
| Identifiant / type | `b001` / Manual |
| Source | Attachement `DATABASE` de la base dédiée |
| Statut final | **Completed**, sans avertissement signalé par ce statut |
| Début, heure de Paris | **29/10/2026 à 19:38:19**, UTC+01:00 |
| Fin, heure de Paris | **29/10/2026 à 19:38:32**, UTC+01:00 |
| Début / fin UTC | 18:38:19 / 18:38:32, le 29/10/2026 |
| Taille de sauvegarde affichée par Heroku | **122.21 KB**, archive compressée |
| Taille source affichée par PGBackups | **10.21 MB** |

Une seule capture manuelle effectuée, sans répétition. Le contrôle final confirme
Basic actif, switch commercial faux, garde fermée et `/commande` authentifié
en HTTPS **403**.

## 4. Localisation, confidentialité et suivi

Heroku indique que les captures PGBackups sont **stockées aux États-Unis, même
pour une base située en EU**. Cette propriété native a été présentée au
propriétaire avant son accord de capture et reste à prendre en compte pour les
données futures. Aucun stockage supplémentaire n’a été provisionné.
[Localisation officielle des copies](https://devcenter.heroku.com/articles/heroku-postgres-backups#data-residency).

Les sorties CLI sont capturées en mémoire ; seuls identifiants de ressources,
statuts, dates, tailles, fuseau et résultats booléens ont été conservés. Aucun
appel aux Config Vars, détails complets de release ou URL publique de sauvegarde.
Cette version de la CLI imprime les logs avec `pg:backups:info` : ils ont été
exclus des nouvelles sorties et des fichiers de preuve.
Preuves de métadonnées uniquement : `/tmp/svl-ticket22e2b7/`.

Heroku ne notifie pas les échecs des captures planifiées. Vérifier régulièrement
leur réussite depuis PGBackups et recontrôler la planification après un changement
de base ou d’attachement. Aucun système de supervision ajouté.
[Planification et suivi](https://devcenter.heroku.com/articles/heroku-postgres-backups#scheduled-backups).

## 5. Téléchargement et restauration — procédure future uniquement

Sur un poste autorisé, dans un répertoire privé existant **hors Git**, protéger
les permissions puis utiliser le téléchargement natif avec l’ID relu :

```sh
umask 077
heroku pg:backups:download b001 --app svl-rails --output svl-b001.dump
```

Ne pas afficher ou publier une URL issue de `pg:backups:url`. Le dump contient
les données applicatives confidentielles ; ne pas le joindre au rapport ou au
dépôt. Le téléchargement n’est pas exécuté dans B7.
[Téléchargement officiel PGBackups](https://devcenter.heroku.com/articles/heroku-postgres-backups#downloading-your-backups).

Pour éprouver la restauration, choisir et faire autoriser **une base PostgreSQL
locale vide, dédiée**, distincte des bases actives et de développement/test.
Confirmer le serveur local, le port, le nom de base et les droits locaux avant
exécution. Utiliser un client `pg_restore` compatible avec le format du dump et
la version PostgreSQL ; vérifier sa version. Exemple à adapter uniquement à
cette cible locale préalablement confirmée :

```sh
pg_restore --version
pg_restore --host=localhost --port=5432 --dbname=svl_b7_restore_isolee \
  --no-owner --no-acl --exit-on-error --single-transaction svl-b001.dump
```

Le nom local ci-dessus est un exemple, **aucune base de restauration créée**.
La cible doit être vide ; ne pas utiliser `--clean` ou pointer ce scénario sur
la base active. Ne pas démarrer Rails, Puma, Solid Queue ou un mailer sur la copie.
Après restauration isolée, contrôler en lecture seule le schéma, les contraintes,
les comptages et, lorsqu’elles existeront, la cohérence des données financières
et des jobs. Une capture `Completed` ne prouve pas à elle seule cette restauration.

Cette procédure reprend l’[export PGBackups et la restauration locale documentés
par Heroku](https://devcenter.heroku.com/articles/heroku-postgres-import-export#restore-to-local-database),
avec arrêt sur erreur et transaction unique pour la cible vide.
La commande native `pg:backups:restore` efface les données de sa cible :
**aucune restauration sur `svl-rails` n’est autorisée ou exécutée ici**.
[Comportement officiel de restauration](https://devcenter.heroku.com/articles/heroku-postgres-backups#restore-a-backup).

## 6. Vérification finale et périmètre

Planification et statut/date/taille de `b001` confirmés par une seconde lecture ;
checkout toujours fermé. Aucun code applicatif ou donnée métier modifié, aucun
paiement, email, appel Sendcloud, déploiement, changement Ionos/DNS ou nouvel
add-on. Les suites Rails ne sont pas relancées pour ce rapport ;
`git diff --check`, liens locaux et espaces vérifiés.
**Arrêt après le rapport B7.**
