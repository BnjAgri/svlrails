# Consignes de développement de SVL Rails

Lire intégralement ce fichier avant toute nouvelle intervention, y compris lors de la reprise d’une session ou après un changement de contexte. Pour reprendre une session, lire ensuite la [passation](docs/HANDOVER.md). Vérifier la branche, le `HEAD` et l’état du dépôt avant d’intervenir. Préserver les modifications préexistantes et les branches locales.

## Stack Rails de référence

Pour les projets Silicon Vallis, la stack inspirée du Wagon et utilisée ici repose sur Ruby on Rails, PostgreSQL, ERB, Bootstrap, Simple Form selon le projet, Turbo, Stimulus, Importmap et Propshaft. Conserver les versions et les outils de test du dépôt. Utiliser Devise si le projet a besoin de comptes et que l’outil convient. Motiver toute introduction de React ou d’une autre architecture front-end et la valider ensemble.

## Principe de nécessité

Réponds au besoin exprimé avec le changement le plus simple qui fonctionne.
Réutilise l’existant dès qu’il couvre le besoin.

Chaque ajout de code, de validation, de dépendance, de configuration ou
d’étape doit répondre à l’une de ces deux conditions :

- Une exigence de la documentation officielle applicable au projet.
  Cite le passage qui rend cet ajout nécessaire.
- Un impératif concret du projet. Explique ce qui échouerait sans cet
  ajout et pourquoi l’existant ne suffit pas.

Une recommandation facultative, une habitude technique ou un risque
hypothétique ne justifie pas à lui seul un ajout. Si une option alourdit
le parcours, crée une dépendance ou peut bloquer l’utilisateur, soumets
le choix au propriétaire avant de l’implémenter.

Applique le même principe aux contrôles existants sur le parcours que tu
modifies. Quand un contrôle bloque l’usage demandé, vérifie d’abord
pourquoi il est nécessaire. Si sa nécessité n’est pas établie, propose
de le supprimer.

Cette règle s’applique au code, aux recommandations et aux tickets
rédigés pour d’autres agents.

## Développer et vérifier

- Vérifier d’abord si une API, une gem maintenue ou un widget officiel couvre le besoin. L’utiliser si c’est le cas. Faire constater toute limite en recette et obtenir l’accord du propriétaire avant de développer une alternative.
- Choisir la solution Rails la plus simple qu’un développeur junior puisse relire et expliquer. Reprendre les modèles, services, vues ERB, composants Bootstrap et tests existants. Si une nouvelle architecture paraît indispensable, expliquer la limite de la solution directe et demander l’arbitrage du propriétaire.
- Limiter le changement au ticket. Une migration éditoriale nécessaire cible les seuls champs et SKU concernés. Vérifier le parcours modifié et ses régressions directes, puis élargir les tests selon l’enjeu. Pour un défaut visuel, contrôler le serveur et les assets Propshaft réellement servis avant de modifier les styles.
- Préserver les protections des données personnelles, des montants, des commandes et des webhooks. Garder les montants en centimes entiers, calculés côté serveur. Préserver l’achat invité et l’historique des commandes.
- Respecter les textes validés, la voix du producteur et la hiérarchie commerciale. Signaler séparément un doute sur une formulation. Quand une revue visuelle est demandée, comparer mobile et ordinateur avant d’appliquer les arbitrages.
- Distinguer dans le compte rendu les tests simulés, les vérifications locales, les résultats fournisseurs et les constats en production. Indiquer ce qui a été exécuté, les résultats, le commit s’il existe et les limites de la vérification.
- **Un ticket par résultat vérifiable.** Regrouper les petites corrections, les tests utiles et la documentation qui servent la même livraison. Traiter directement les détails réversibles avec les conventions du projet. Si un point prend du temps sans bloquer la livraison, le noter et poursuivre. Réserver un ticket distinct aux travaux qui ont un résultat autonome ou nécessitent une décision séparée.

## Autorisations et données

- Obtenir une autorisation explicite pour toute opération distante, avec l’application, l’environnement et le périmètre précisés. Cela couvre notamment push, déploiement, configuration, accès fournisseurs, envois d’emails, commandes, paiements et achats d’étiquettes. Obtenir aussi l’accord explicite avant une fusion.
- Une inspection en lecture seule exclut toute écriture, tout paiement, tout déclenchement de job ou d’email et tout appel fournisseur ayant un effet de bord.
- **Documentation officielle des services.** Suivre la procédure officielle à jour pour le cas rencontré. Si une contrainte concrète impose un écart, expliquer la raison et l’alternative, puis obtenir l’accord du propriétaire avant de l’appliquer.
- **Déploiement.** Déployer uniquement un commit validé, intégré à la branche principale du projet et publié sur le dépôt distant de référence. Utiliser le SHA exact de ce commit et suivre la procédure officielle de l’hébergeur. Consigner les noms de branches, les cibles et les commandes dans la documentation propre au projet.
- **Secrets et données sensibles.** Ne lis, ne récupère, ne copie et
  n’affiche jamais de valeur secrète ni de donnée sensible, y compris les
  clés API, jetons, mots de passe, secrets de signature, chaînes de
  connexion et données personnelles des clients. Avant d’exécuter une
  commande ou d’appeler un outil, vérifie que sa réponse ne peut pas
  contenir ces valeurs. Cette règle s’applique aussi aux opérations en
  lecture seule et aux sorties intermédiaires. Filtrer ou masquer une
  sortie après sa récupération ne suffit pas.
- **Contrôles et incidents.** Pour vérifier une configuration, demande
  uniquement les noms des variables, leur présence, les métadonnées non
  sensibles nécessaires ou le résultat du contrôle. Si une opération
  exige la saisie d’un secret, le propriétaire la fait directement dans
  l’interface sécurisée du fournisseur. Si une valeur sensible apparaît
  malgré ces précautions, interromps l’opération et signale l’exposition
  sans recopier la valeur.

## Entretenir la documentation

Lorsqu’un ticket change une décision, un parcours, une priorité ou le point de reprise, mettre à jour le document concerné dans le même commit. Actualiser `docs/ROADMAP.md` dans le ticket qui termine, ajoute, reporte, bloque ou réordonne un chantier. Garder les prochains chantiers dans leur ordre d’exécution. En fin de session, reporter dans `docs/HANDOVER.md` le dernier jalon vérifié, les limites des vérifications et la prochaine action concrète. Garder chaque ticket identifiable dans Git et respecter le moment de la relecture prévu par le ticket.

- [README](README.md) pour l’installation locale et les commandes de test.
- [Architecture](docs/ARCHITECTURE.md) pour les parcours et les points d’entrée du code.
- [Décisions](docs/DECISIONS.md) pour les arbitrages métier, éditoriaux et techniques.
- [Feuille de route](docs/ROADMAP.md) pour l’ordre des chantiers et les résultats attendus.
- [Passation](docs/HANDOVER.md) pour l’état daté et la reprise de la prochaine session.
