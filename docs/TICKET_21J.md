# Ticket 21J — Politique commerciale, livraison et cadrage fiscal

Branche `boutique`, 15 octobre 2026. **Préparation et simulations uniquement.**
Lecture des rapports [21I](TICKET_21I.md), [21C](TICKET_21C.md),
[21D](TICKET_21D.md), [21G](TICKET_21G.md), [21H](TICKET_21H.md), du catalogue et
inspection du checkout, des tentatives et du service de promotions existants.
Les travaux 21H/21I déjà présents et non commités sont conservés.

Le fichier de demande fourni s'arrête à « Corse refusée si configuration ».
Le cas couvert suit la règle explicite de la section géographique : Corse refusée
tant que désactivée ou que ses conditions restent non validées.

## Livrables et limites

- [Configuration versionnée](../config/commercial_policy.yml) : `21J-v1`, EUR,
  montants TTC entiers, publication `draft`, checkout commercial désactivé.
- [CommercialPolicy](../app/models/commercial_policy.rb) : objet Ruby sans
  persistance, configuration figée récursivement, classification géographique et
  lecture des seuls frais de livraison en simulation.
- [Tests](../test/models/commercial_policy_test.rb) : seuils, modes, destinations,
  garde de publication, fiscalité déclarative et configuration immuable.
- [Fiche fiscale](VALIDATION_FISCALE_21J.md) : hypothèses et validation à obtenir.

Aucune migration nécessaire : aucun nouveau stockage transactionnel ni donnée
administrable dans ce ticket. Aucun import, activation de produit, commande réelle
ou appel transporteur/Stripe. Aucun changement de prix ou de données historiques.

Le checkout actuel conserve sa livraison à zéro et sa remise à zéro. La
configuration nouvelle n'est référencée par aucun chemin panier, commande ou
paiement. CheckoutOrder, CheckoutAttempt, annulations, idempotence, webhooks et
promotions 21H sont intégralement conservés.

## Politique commerciale retenue pour préparation

| Référence | SKU | Prix catalogue TTC |
| --- | --- | ---: |
| Paillettes — sachet souple 100 g | `SVL-PAIL-S100` | 1750 centimes |
| Paillettes — pot PEHD alimentaire 250 g | `SVL-PAIL-P250` | 3950 centimes |
| Comprimés 100 g | `SVL-COMP-100` | 2250 centimes |
| Spirathlon® — sachet 110 g | `SVL-SPIRATHLON-110` | 2500 centimes |

Source de prix inchangée : Product et catalogue 21F ; pas de deuxième catalogue
tarifaire dans la configuration de livraison. Le Duo reste deux pots, 7900 centimes,
sans produit, SKU ou remise autonome. Aucun sachet souple 250 g.

| Mode | Règle sur les produits TTC après promotion |
| --- | --- |
| `relay` | 390 centimes si sous-total < 6000 ; zéro si ≥ 6000, seuil inclusif |
| `home` | 890 centimes, y compris au-dessus de 6000 ; aucun seuil de gratuité |

Ces prix client sont approuvés provisoirement ; leur validation finale reste
`pending_validation`. Ils ne représentent ni un coût transporteur ni une table de
prix au poids. Aucune TVA n'est ajoutée aux prix TTC.

Promotions déclarées : au plus une par commande, aucune réduction du port,
minimum du code avant remise et seuil relais après remise. Une réservation valide
à la création conservera la remise malgré l'expiration du code pendant le paiement.
Cette garantie est une politique à intégrer ultérieurement ; 21H ne crée aucune
réservation. Les quotas futurs suivent 21I : confirmés plus réservations retenues
ou à rapprocher, sans compter deux fois une confirmation. Pas de libération sur
simple TTL, retour navigateur ou annulation distante ambiguë ; préserver 21C.

## Géographie et couverture à valider

France continentale initiale : pays `FR` et département administratif dans la liste
explicite `01` à `19`, `21` à `95`. Corse : `2A` ou `2B`, zone distincte désactivée.
Tous les autres pays ou départements, notamment DROM-COM, sont exclus. Un code
inconnu, absent, `20`, `96` ou ultramarin ne rejoint jamais la zone continentale.

Le département attendu doit être résolu côté serveur depuis une référence
d'adresse fiable. `zone_for` classe cette donnée ; **il ne vérifie pas une adresse**.
Le pays FR seul est refusé pour une simulation, et aucun code postal à cinq chiffres
ne vaut preuve d'admissibilité. Ne jamais brancher directement un département
déclaré par le navigateur. La résolution d'adresse, les correspondances commune/
département/pays et la disponibilité réelle du service restent à intégrer et tester
dans les tickets suivants. Une zone continentale admise en simulation ne constitue
pas une couverture contractuelle validée.

Corse : même l'activation de `enabled_for_preview` ne suffit pas ; il faut aussi
`conditions_validation_state: validated`. Le test d'une configuration hypothétique
validée ne change pas le fichier livré, où la Corse reste désactivée. Fiscalité,
tarifs/suppléments et couverture doivent être approuvés avant une future publication.

| Vérification avant ouverture | État et preuve attendue |
| --- | --- |
| Relais et Locker en zone initiale | `pending_validation` : services admis, couverture et limites du contrat Start ; vérifier le point choisi côté serveur avant paiement |
| Domicile | `pending_validation` : transporteur/service, couverture et tranches/suppléments ; 8,90 € ne prouve pas la couverture des coûts |
| Corse | `pending_validation` : services réellement disponibles, prix, suppléments et traitement fiscal |
| Destinataire | `pending_validation` : nom, adresse et coordonnées requises selon service/contrat, notamment téléphone ; aucune exigence contractuelle inventée |
| Coûts et colis | `pending_validation` : grille Start datée, base HT/TTC et TVA récupérable ou non, emballages et pesées réelles |

## Simulation de rentabilité du transport

Tarifs client en TTC. Aucun coût indicatif transporteur chiffré n'a été fourni ni
vérifié dans un contrat Start : ils restent inconnus (`pending_validation`), jamais
remplacés par zéro ou par un tarif public supposé contractuel. Pas d'appel API.

Dans le tableau, Cᵣ et Cₕ sont les coûts respectifs **inconnus** du transporteur pour
chaque colis et service. L'écart brut = prix client TTC − coût payé sur une base
comparable ; négatif = subvention. Ce n'est pas une marge comptable : une analyse
HT nécessite d'abord les régimes de TVA et la déductibilité validés. Les emballages
et la manutention ne sont pas chiffrés non plus.

| Panier | Produits après remise | Port relais / domicile TTC | Coût indicatif | Écart brut relais / domicile | Poids / tranche |
| --- | ---: | ---: | --- | --- | --- |
| Un sachet 100 g | 17,50 € | 3,90 € / 8,90 € | Cᵣ / Cₕ inconnus | 3,90 − Cᵣ / 8,90 − Cₕ | Net 100 g ; colis et tranche inconnus |
| Quatre sachets 100 g | 70,00 € | 0 € / 8,90 € | Cᵣ / Cₕ inconnus | −Cᵣ / 8,90 − Cₕ | Net 400 g ; colis et tranche inconnus |
| Duo : deux pots 250 g | 79,00 € | 0 € / 8,90 € | Cᵣ / Cₕ inconnus | −Cᵣ / 8,90 − Cₕ | Tranche < 1 kg confirmée opérationnellement par le propriétaire ; poids exact non connu |
| Dix sachets 100 g | 175,00 € | 0 € / 8,90 € | Cᵣ / Cₕ inconnus | −Cᵣ / 8,90 − Cₕ | Net 1000 g, emballage à ajouter ; poids colis et tranche non établis |
| 60,00 € avant remise → 59,99 € | 59,99 € | 3,90 € / 8,90 € | Cᵣ / Cₕ inconnus | 3,90 − Cᵣ / 8,90 − Cₕ | Exemple : deux sachets 100 g + un Spirathlon ; colis et tranche inconnus |

Pour le Duo : net 500 g + deux pots vides de 39 g = 578 g avant emballage
d'expédition. La confirmation propriétaire porte sur la tranche < 1 kg, pas sur
un poids exact ni sur un coût de transport. Les inconnues de poids antérieures à
21J sont donc levées pour cette tranche uniquement.

**Risques** : relais offert = coût d'expédition entièrement absorbé. À domicile,
le forfait reste 8,90 € même pour dix sachets ou une commande plus importante ;
toute hausse de coût par poids, supplément ou zone peut entraîner une
sous-facturation. Le port relais à 3,90 € peut aussi être inférieur au coût réel.
Confirmer les coûts puis refaire la matrice avant publication ; pas de conclusion
de rentabilité tant que ces coûts manquent.

Effet de seuil explicite : une remise hypothétique de 1 centime sur 60 € rétablit
390 centimes de port ; total relais 6389 au lieu de 6000, soit **389 centimes de
plus malgré la remise**. La future prévisualisation doit afficher le port et le
total actualisés avant confirmation. Aucun code promotionnel réel n'est créé.

## Publication et suites nécessaires

Toutes les décisions non confirmées, y compris la fiscalité des quatre SKU et du
port, figurent en `pending_validation`. La fiche fiscale distingue hypothèse
accessoire à la vente et TVA de la facture du transporteur ; aucune ventilation
HT/TVA ou règle fiscale de production n'est calculée.

L'adaptateur 21J n'accepte **que** `publication_state: draft` et
`commercial_checkout_enabled: false`. Changer l'un de ces champs fait échouer le
chargement. `assert_checkout_enabled!` refuse systématiquement ; aucune variable
Stripe ni variable d'environnement ne l'active. Cela protège cette configuration
préparatoire ; ce n'est pas un nouveau verrou posé sur l'ancien checkout.

Après validations documentées, une activation distincte et volontaire du futur
checkout commercial devra être implémentée après 21K–21O, conformément à 21I.
Elle devra contrôler une version approuvée, les états fiscaux/contractuels et les
intégrations terminées, indépendamment de la présence des clés Stripe. Aucun de
ces tickets n'est commencé ici : pas de calculateur commercial global, snapshot
supplémentaire, réservation de code ou intégration des nouveaux tarifs.

## Vérification

- Tests ciblés : **12 tests, 169 assertions**, aucun échec/erreur/test ignoré.
- `bin/rails test` : **292 tests, 3159 assertions**, aucun échec/erreur/test ignoré.
- RuboCop sur les deux nouveaux fichiers Ruby : aucune infraction.
- `git diff --check` : aucune erreur ; vérification supplémentaire des espaces de
  fin de ligne sur les cinq nouveaux fichiers, non encore suivis par Git.
- Les 314 fichiers préexistants ont conservé exactement leur contenu, vérifié par
  empreintes SHA-256 avant/après ; liens documentaires locaux vérifiés.

Les tests ciblés vérifient 5999/6000/6001, domicile toujours payant, remise sous
seuil, refus des zones exclues et de la Corse désactivée, impossibilité de
publication et présence des quatre hypothèses fiscales. Les suites existantes
contrôlent checkout, idempotence, paiements, annulations et promotions sans appels
financiers réels. L'accès à PostgreSQL des tests a nécessité une exécution hors
bac à sable après refus du socket local. Les tests système navigateur ne sont pas
relancés : aucune interface ni aucun parcours existant n'a changé dans ce ticket.

Arrêt après 21J. Les validations commerciales finales, fiscales et contractuelles
restent à obtenir ; aucune activation ni intégration financière effectuée.
