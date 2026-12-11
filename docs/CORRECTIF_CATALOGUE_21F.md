# Correctif du catalogue 21F — Avant import

## Catalogue définitif

Le catalogue préparatoire contient désormais exactement quatre références.
Le sachet souple de paillettes de 250 g a été retiré intégralement du YAML ;
il ne fait pas partie de l'offre commerciale. Le seul conditionnement de
paillettes de 250 g est le pot rigide en PEHD alimentaire.

| Référence | SKU | Prix TTC en centimes |
| --- | --- | ---: |
| Paillettes, sachet souple 100 g | SVL-PAIL-S100 | 1750 |
| Paillettes, pot rigide PEHD alimentaire 250 g | SVL-PAIL-P250 | 3950 |
| Comprimés 100 g | SVL-COMP-100 | 2250 |
| Spirathlon®, sachet 110 g | SVL-SPIRATHLON-110 | 2500 |

Les quatre SKU et les quatre slugs sont distincts. Les prix des références
conservées sont inchangés. Le pot vide pèse 39 g ; 250 g désigne le contenu net,
pas le colis. Aucun poids d'expédition n'a été inventé.

Le Duo de la Ferme reste deux unités du pot 250 g, soit 500 g et 79 € TTC,
sans SKU indépendant, produit supplémentaire ou mécanisme de remise.

## Modifications du correctif

- `db/catalogue_21f.yml` : retrait de la référence erronée.
- `app/services/catalogue_import.rb` : validation des quatre SKU définitifs et
  unicité des slugs ; taille du plan contrôlée depuis le catalogue courant.
  Un ancien plan comportant une référence supplémentaire est refusé.
- `lib/tasks/catalogue.rake` : description de l'aperçu corrigée.
- `test/services/catalogue_import_test.rb` : prix, poids, SKU et quantités corrigés ;
  tests ajoutés du rapprochement en lecture seule et du rejet des anciens plans.
- Rapports `TICKET_21E.md`, `TICKET_21F.md`, `TICKET_21F_BIS.md` : catalogue et
  conditionnement de 250 g clarifiés ; aucune offre en sachet 250 g conservée.
- `docs/catalogue/21f-mapping.json` et `docs/catalogue/21f-preview.json` :
  correspondance locale explicite et nouvel aperçu, sans application.

Les modifications non commitées du ticket 21F-bis ont été préservées.
Aucune nouvelle migration, aucun changement du checkout, du panier, de Stripe,
des commandes, des frais de livraison ou des règles promotionnelles.

## Nouvel aperçu local — quatre références, aucun import

L'aperçu a été généré sur `development` / `svlrails_development` avec la
correspondance demandée pour le produit local :

| SKU | Opération seulement proposée dans l'aperçu |
| --- | --- |
| SVL-PAIL-S100 | Mettre à jour le produit existant ID 1, sans le recréer |
| SVL-PAIL-P250 | Créer une référence |
| SVL-COMP-100 | Créer une référence |
| SVL-SPIRATHLON-110 | Créer une référence |

Le produit local reste actuellement ID 1, « Spiruline 100 g », slug
`spiruline-100g`, SKU NULL, prix 1750 centimes, actif. Le rapprochement à
SVL-PAIL-S100 suit l'instruction explicite du correctif ; il n'est pas déduit
arbitrairement du nom. Aucun conflit de slug ou SKU détecté sur la base locale.
Sans cette correspondance explicite, l'importeur continue de refuser l'ambiguïté.
Ne pas transposer cet ID automatiquement à une autre base.

Le plan montre les données avant/après. Il proposerait un nouveau nom, slug, SKU
et conditionnement du produit ID 1, avec le même prix de 1750 centimes et le même
identifiant. Comme dans le fichier préparatoire, toutes les cibles sont inactives :
l'application du plan désactiverait donc aussi le produit local actuellement actif.
Ce changement de statut est uniquement une proposition visible dans l'aperçu,
pas une modification exécutée ; le relire avant toute application ultérieure.

**Aucun import n'a été exécuté sur les données locales réelles.** La génération
a comparé l'intégralité des attributs Product, Order et OrderItem avant/après :
aucune différence. Identifiant, prix et commandes historiques restent inchangés.
Les imports testés par la suite Rails s'exécutent uniquement en base de test.

Pour reproduire uniquement l'aperçu :

```sh
CATALOGUE_MAPPING=docs/catalogue/21f-mapping.json bin/rails catalogue:plan
```

Une application éventuelle exige une instruction distincte et un plan à jour.
Aucune commande d'application n'est exécutée dans ce correctif.

## Vérifications

- `bin/rails test` : 239 tests, 2529 assertions, aucun échec, erreur ou skip.
- RuboCop sur les trois fichiers Ruby modifiés par ce correctif : conforme.
- `git diff --check` : réussi.
- Le plan JSON contient exactement quatre entrées, sans référence supplémentaire.
- La suite couvre l'idempotence, les conflits d'identifiants, les plans périmés,
  le rollback, le rapprochement sans écriture, la préservation des commandes et
  les régressions checkout.

Arrêt après le correctif ; catalogue préparé et aperçu fourni, import non exécuté.
