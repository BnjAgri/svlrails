# Consignes de développement de SVL Rails

La branche de travail est `preproduction`. Pour reprendre une session, lire ce fichier puis la [passation](docs/HANDOVER.md). Vérifier la branche, le `HEAD` et l’état du dépôt avant d’intervenir. Préserver les modifications préexistantes et les branches locales.

## Développer et vérifier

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
- **Déploiement Heroku.** Après validation sur `preproduction`, intégrer les changements à la branche principale du dépôt GitHub (`main` ou `master`, selon le dépôt). Publier cette branche, puis déployer sur Heroku le SHA exact publié. Les branches de travail, de recette et temporaires ne sont jamais des sources de déploiement Heroku.
- Garder secrets, clés, données de clients et valeurs de configuration confidentielles hors des fichiers, diffs, sorties et comptes rendus. Pour les contrôles de configuration, restituer uniquement les noms, la présence et les métadonnées nécessaires.

## Entretenir la documentation

Lorsqu’un ticket change une décision, un parcours, une priorité ou le point de reprise, mettre à jour le document concerné dans le même commit. Actualiser `docs/ROADMAP.md` dans le ticket qui termine, ajoute, reporte, bloque ou réordonne un chantier. Garder les prochains chantiers dans leur ordre d’exécution. En fin de session, reporter dans `docs/HANDOVER.md` le dernier jalon vérifié, les limites des vérifications et la prochaine action concrète. Garder chaque ticket identifiable dans Git et respecter le moment de la relecture prévu par le ticket.

- [README](README.md) pour l’installation locale et les commandes de test.
- [Architecture](docs/ARCHITECTURE.md) pour les parcours et les points d’entrée du code.
- [Décisions](docs/DECISIONS.md) pour les arbitrages métier, éditoriaux et techniques.
- [Feuille de route](docs/ROADMAP.md) pour l’ordre des chantiers et les résultats attendus.
- [Passation](docs/HANDOVER.md) pour l’état daté et la reprise de la prochaine session.
