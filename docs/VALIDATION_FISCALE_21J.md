# Fiche de validation fiscale 21J

État global : **`pending_validation`**. À faire valider par le comptable avec le
propriétaire avant publication. Les montants catalogue sont TTC ; aucune TVA
supplémentaire ne doit leur être ajoutée. Aucun calcul fiscal n'est implémenté ici.

| Référence | Prix TTC | Taux annoncé, hypothèse | État / justificatif attendu |
| --- | ---: | ---: | --- |
| `SVL-PAIL-S100` — sachet paillettes 100 g | 17,50 € | 5,5 % | `pending_validation` : qualification fiscale et fiche produit |
| `SVL-PAIL-P250` — pot PEHD paillettes 250 g | 39,50 € | 5,5 % | `pending_validation` : qualification fiscale et fiche produit |
| `SVL-COMP-100` — comprimés 100 g | 22,50 € | 5,5 % | `pending_validation` : qualification et présentation du produit |
| `SVL-SPIRATHLON-110` — sachet 110 g | 25,00 € | 5,5 % | `pending_validation` : examiner notamment la présence d'acérola, la composition et la catégorie fiscale |

Le Duo correspond à deux unités de `SVL-PAIL-P250`, 79 € TTC, sans SKU ni taux
indépendant. L'annonce de 5,5 % ne prouve pas l'éligibilité de chaque référence.
BOI-TVA-LIQ-10 distingue les taux selon les caractéristiques de l'opération et
le territoire ; son §50 traite de l'extraction du HT depuis un prix TTC.
[BOI-TVA-LIQ-10, version du 14 mai 2025](https://bofip.impots.gouv.fr/bofip/1380-PGP.html/identifiant=BOI-TVA-LIQ-10-20250514).

| Décision à valider | Hypothèse ou question | État |
| --- | --- | --- |
| Régime fiscal du vendeur | Assujettissement, franchise éventuelle, identification TVA et obligations applicables à confirmer | `pending_validation` |
| Qualification du port vendu | Frais accessoires à la vente ou prestation distincte selon les conditions réelles de vente/livraison | `pending_validation` |
| Taux du port | Hypothèse 5,5 % si accessoire à des marchandises éligibles à 5,5 % ; aucune application automatique | `pending_validation` |
| Ventes mixtes | Déterminer opération unique ou opérations distinctes, taux et ventilation du port/remises ; ne pas répartir automatiquement au prorata sans validation | `pending_validation` |
| Arrondis | Proposition 21I : centimes entiers, remise répartie avec conservation du total, HT arrondi sur la ligne après remise, TVA = TTC − HT ; faire valider précision, demi-centimes et regroupement par taux | `pending_validation` |
| Corse | Vérifier régime territorial, taux éventuels sur les produits et le port, ainsi que conditions de la vente ; ne pas recopier les taux continentaux | `pending_validation` |
| Informations de facturation | Faire confirmer identité/adresse vendeur et acheteur, identifiants légaux/TVA selon régime, numéro et date, désignations/quantités, prix et remises, HT/TVA par taux, TTC et port, mentions particulières et conditions de règlement applicables | `pending_validation` |

Les frais de transport facturés par le vendeur peuvent faire partie de la base de
la vente ; les conditions d'une prestation distincte doivent être examinées. Une
ligne séparée sur la facture ne suffit pas à trancher. La TVA de la facture du
transporteur ne détermine pas celle du port revendu au client.
[BOI-TVA-BASE-10-20-10, §140 et suivants, version du 29 juin 2022](https://bofip.impots.gouv.fr/bofip/705-PGP.html/identifiant=BOI-TVA-BASE-10-20-10-20220629).

Ces références ont été consultées pour cadrer les questions, pas pour déclarer
la conformité des quatre produits. Les taux en configuration sont des hypothèses
en points de base (`550` = 5,5 %), jamais des taux publiés ni des taux Stripe.

Validation attendue : nom du validateur, date, pièces examinées, conclusion par
référence/territoire, méthode d'arrondi et mentions de facture retenues. Conserver
cette décision avec une nouvelle version de politique avant activation explicite.
