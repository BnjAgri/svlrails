# AGENTS.md — Silicon Vallis / projets Ruby on Rails

> **Brouillon de référence, 3 décembre 2026.** Règles issues des décisions explicites du propriétaire pendant le développement de SVL-rails. À confronter aux conventions et à l'état réel de chaque dépôt avant adoption.

## 1. Principe directeur : maîtriser le code

- **Écrire le code le plus simple qui répond correctement au besoin réel.** Chaque ligne, classe, méthode, constante et abstraction doit être compréhensible et justifiable par un développeur Rails junior.
- Ne pas anticiper des besoins hypothétiques, ajouter des états, services, couches, mécanismes de repli ou workflows « au cas où ». Réutiliser l'existant et les conventions Rails.
- **Si une solution plus complexe semble indispensable, expliquer d'abord pourquoi la solution directe ne suffit pas** ; demander l'arbitrage du propriétaire avant d'introduire une architecture nouvelle.
- Ne pas confondre sobriété et absence de protections : montants, intégrité des commandes, authentification, webhooks, idempotence, données personnelles et opérations externes doivent rester sûrs.

**Expérience motivante :** pour modifier *deux champs de texte d'un seul produit*, Codex a proposé une migration avec multiples constantes, méthode privée générique et mécanisme de retour arrière. Le propriétaire a jugé cette ingénierie disproportionnée. La migration était utile, pas cet appareil de code.

## 2. Interventions courtes et localisées

- Respecter strictement le périmètre du ticket. Pas de refactorisation, d'audit général, de changement de dépendance ou de « nettoyage opportuniste » non demandé.
- Inspecter d'abord les modèles, vues, services, tests et conventions déjà présents ; **modifier le minimum de fichiers et le minimum de lignes utiles**.
- Pour une migration éditoriale nécessaire, cibler les seuls champs et le seul SKU concernés. Ne pas créer de framework de migrations rédactionnelles. Préserver une éventuelle donnée différente **lorsqu'un risque concret est identifié**, sans multiplier les mécanismes théoriques.
- Tester prioritairement les chemins modifiés et leurs régressions directes ; une suite complète seulement quand l'enjeu l'exige.

**Expérience motivante :** les dernières fiches produits ont été améliorées en réutilisant la même grille Bootstrap et les styles existants ; le défaut du `g` isolé dans les titres a été réglé par un simple `text-nowrap`, sans CSS ou helper supplémentaire.

## 3. Stack et conventions préférées

- Pour les projets qui suivent la stack SVL : **Rails 8.1, PostgreSQL, ERB, Bootstrap 5, Importmap, Turbo, Stimulus, Propshaft** ; tests Rails et système existants. Éviter React et une nouvelle infrastructure front-end sans besoin démontré.
- Favoriser le rendu serveur, les composants Bootstrap et les partials déjà présents. Extraire une abstraction uniquement si elle réduit effectivement la duplication et rend le code plus clair.
- Pour les montants : calculs côté serveur, en centimes entiers, sans `Float` ; les prix, promotions et livraisons ne proviennent jamais de valeurs client faisant autorité.
- Se référer à la **documentation officielle et actuelle** des API/services touchés (Stripe, Sendcloud, Heroku, Gmail), surtout avant toute opération distante.

**Expérience motivante :** des CSS précompilés Propshaft obsolètes ont un jour donné un rendu local très différent de la branche fusionnée ; il faut diagnostiquer les assets et le processus Rails avant de modifier le code source.

## 4. Sécurité, données et effets de bord

- Une inspection annoncée **« lecture seule »** doit rester sans modification de fichiers métier, de base, de configuration distante, de paiement, d'email ou de commande. Expliquer précisément ce qui a été lu/testé.
- N'effectuer **aucun push, merge, déploiement, activation de checkout, modification d'ENV, appel facturable ou paiement réel** sans demande ou autorisation explicite. Préciser l'application et l'environnement ciblés.
- Ne jamais afficher secrets, tokens, mots de passe ou config vars en clair dans les sorties. Éviter les commandes qui les exposent.
- Distinguer clairement **test simulé, vérification locale, test fournisseur réel et résultat confirmé en production**.
- Réserver les opérations irréversibles, paiements et changements de données réelles à des étapes explicites ; ne pas inventer d'automatisation pour un cas traité rarement à la main.

**Expériences motivantes :** distinction déterminante entre checkout fermé et préproduction publiquement consultable ; incident d'affichage de config vars Heroku ; décision de gérer les remboursements rares directement dans Stripe plutôt que de développer un workflow Rails.

## 5. Méthode de collaboration

- **Une intervention = un ticket précis = un commit identifiable** si le ticket demande une écriture. Conserver l'état antérieur, les modifications préexistantes et les branches ; ne pas pousser ou fusionner par défaut.
- Pour les choix éditoriaux, graphiques et commerciaux : commencer, quand demandé, par **captures mobile/desktop et audit en lecture seule**, puis attendre les arbitrages avant de coder.
- Accompagner la livraison d'un compte rendu court : ce qui a changé, fichiers concernés, tests utiles, captures, hash, limitations et opérations **non réalisées**.
- Ne jamais prétendre avoir vérifié un comportement à partir d'une simple simulation ou d'une capture antérieure.
- Raisonner en fonction du **besoin d'une petite activité artisanale** et de la capacité du propriétaire à comprendre et maintenir le logiciel.

**Expériences motivantes :** refonte de l'accueil isolée sur `refonte-accueil`, fusion contrôlée vers `preproduction`, diagnostic des assets périmés avant correction, puis validation séparée et visuelle de chaque fiche.

## 6. Produit et rédaction

- Ne pas remplacer le jugement métier du propriétaire par des recommandations génériques. Partir de ses arguments éprouvés auprès de ses clients et de l'efficacité commerciale recherchée.
- Préserver les textes explicitement validés ; signaler distinctement un doute factuel, technique ou réglementaire sans réécrire de soi-même toute la page ni imposer un audit hors périmètre.
- Respecter la hiérarchie commerciale, la cohérence mobile et les CTA. Pas de composants envahissants, d'accordéons ou d'effets décoratifs sans gain utilisateur établi.

**Expériences motivantes :** retour à la voix du producteur, contenus pédagogiques avant la boutique sur l'accueil, footer raccourci, visuels de conditionnement, et signatures utilisées au marché : « L'authentique », « La pratique », « La sportive ».

## Avant chaque changement

Vérifier : **(1)** besoin exact ; **(2)** solution Rails la plus directe ; **(3)** réutilisation possible ; **(4)** risque réel à protéger ; **(5)** effet de bord autorisé ou non ; **(6)** test minimal pertinent ; **(7)** code que le propriétaire pourra relire et expliquer.
