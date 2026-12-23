# AGENTS.md — Silicon Vallis

## 1. Avant toute intervention

- Lire intégralement ce fichier, y compris après un changement de contexte.
- À la reprise, lire docs/HANDOVER.md et consulter docs/ROADMAP.md.
- Vérifier la branche, le HEAD et l’état du dépôt.
- Préserver les modifications préexistantes et les branches locales.
- Consulter les autres documents selon les besoins du ticket,
  notamment docs/DECISIONS.md pour les règles métier concernées.

## 2. Principe de nécessité

Répondre au besoin exprimé par la solution la plus simple qui fonctionne.
Réutiliser systématiquement l’existant lorsqu’il suffit.

Tout ajout de code, contrôle, dépendance, configuration ou étape doit
répondre à au moins une des conditions suivantes :

- Une exigence de la documentation officielle applicable, à citer.
- Un impératif concret du projet, en précisant ce qui échouerait
  sans cet ajout et pourquoi l’existant ne suffit pas.

Une préférence technique, une précaution facultative ou un risque
hypothétique ne suffisent pas.

Soumettre au propriétaire tout choix susceptible de complexifier
l’architecture, d’alourdir le parcours, d’ajouter une dépendance
ou de bloquer l’utilisateur.

Réexaminer les contrôles existants qui entravent le besoin exprimé.
Proposer leur suppression si leur nécessité n’est pas établie.

Appliquer ces principes au code, aux recommandations et aux tickets.

## 3. Développement

- Respecter la stack, les conventions et les versions du dépôt.
- Pour les projets Rails, privilégier PostgreSQL, ERB, Bootstrap,
  Turbo, Stimulus, Importmap, Propshaft, Simple Form et Devise
  selon les besoins.
- Produire du code lisible et explicable par un développeur junior.
- Privilégier les API, bibliothèques maintenues et widgets officiels.
  Démontrer leurs limites en recette avant de proposer une alternative.
- Obtenir l’accord du propriétaire avant toute nouvelle architecture,
  intégration alternative ou introduction de React.
- Respecter les décisions métier, les contenus validés et l’identité
  graphique. Signaler séparément les réserves éventuelles.
- Limiter les modifications et migrations au périmètre du ticket.

## 4. Efficacité et vérifications

- Un ticket par résultat vérifiable. Regrouper les corrections,
  tests et documents concourant au même résultat.
- Traiter directement les détails réversibles selon les conventions
  existantes. Signaler les points secondaires sans bloquer la livraison.
- Vérifier le parcours modifié et ses régressions directes.
  Proportionner les tests à l’enjeu et réutiliser les tests existants.
- Privilégier les tests de comportement utilisateur et métier.
  Éviter les assertions fragiles portant sur des détails d’implémentation.
- En cas d’échec, distinguer défaut applicatif, environnement
  et instabilité du test avant de modifier le code.
- Pour un défaut visuel, vérifier les assets réellement servis.
  Contrôler le rendu mobile et ordinateur.
- Rendre compte succinctement des changements, résultats,
  limites et commit éventuel. Distinguer simulations, vérifications
  locales, fournisseurs et production.

## 5. Sécurité et autorisations

- Toute opération distante ou fusion exige une autorisation explicite
  précisant la cible, l’environnement et le périmètre.
  Respecter les autorisations déjà accordées dans ce périmètre.
- Une lecture seule exclut toute écriture et tout effet de bord.
- Suivre les procédures officielles à jour des fournisseurs.
  Justifier et faire valider tout écart.
- Déployer uniquement le SHA exact d’un commit validé, intégré
  à la branche principale et publié sur le dépôt de référence.

### Secrets et données sensibles

- Ne jamais lire, récupérer, copier ou afficher de secrets,
  identifiants confidentiels ou données personnelles de clients.
- Vérifier avant chaque commande ou appel d’outil que sa réponse
  ne peut exposer ces données, même en lecture seule ou dans
  une sortie intermédiaire.
- Filtrer à la source. Un masquage après récupération ne suffit pas.
- Limiter les contrôles aux noms, présences, métadonnées non sensibles
  et résultats nécessaires.
- Le propriétaire saisit les secrets directement dans les interfaces
  sécurisées des fournisseurs.
- En cas d’exposition accidentelle, interrompre l’opération et
  signaler l’incident sans reproduire les données.

## 6. Documentation et continuité

Maintenir uniquement les documents concernés par le changement,
dans le même commit que celui-ci.

- README.md : installation et commandes de test.
- docs/ARCHITECTURE.md : structure et parcours applicatifs.
- docs/DECISIONS.md : arbitrages et règles propres au projet.
- docs/ROADMAP.md : chantiers, priorités et résultats attendus.
- docs/HANDOVER.md : dernier état vérifié, limites et prochaine action.

Actualiser la feuille de route à chaque changement de chantier
ou de priorité. Actualiser la passation en fin de session.

Garder les tickets identifiables dans Git et respecter les étapes
de relecture convenues.
