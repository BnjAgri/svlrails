# Ticket 21P-E1-bis — Recette réelle Orders API v3 / Point Relais

Branche `sendcloud-orders`, 22 octobre 2026. Diagnostic ponctuel après lecture
de [21P-E1](TICKET_21P_E1.md), de la [référence Orders](https://sendcloud.dev/api/v3/orders/create-update-orders-in-batch)
et de son [schéma officiel](https://sendcloud.dev/.openapi/v3/orders/openapi.yaml).
**Un seul import fictif effectué, aucun achat d’étiquette ni annonce d’expédition.**

## Résultats vérifiés

| Contrôle | Résultat |
| --- | --- |
| Intégration réelle | GET authentifié `integrations` : une seule intégration, type `api`, ID masqué `***7229`, sans pagination. Livraison Point Relais et Mondial Relay activés ; webhook inactif. ID intégral repris de cette réponse, sans invention. |
| Destinataire autorisé | Coordonnées exactes de l’unique expéditeur français actif du compte déjà configuré, complètes avec email/mobile. Aucun client Rails utilisé. Coordonnées personnelles exclues de Git. |
| Référence | `SVL-TEST-ORDERS-POINT-RELAIS`, identique dans `order_id` et `order_number`. GET préalable filtré : aucune commande existante. |
| Relais réel | **NAWMARKET, 84200**, ID Sendcloud **`18779621`**. Recherche limitée aux transporteurs de l’intégration, puis GET de détail : Mondial Relay, `servicepoint`, non expiré, ouvert demain. Aucune disponibilité de transport facturable n’est déduite de ces lectures. |
| Colis fictif | Un article fictif, quantité 1 ; enveloppe E/5, **620 g, 24 × 28 × 5 cm**. Prix fictif 1 EUR et état de paiement explicitement marqué comme fictif, sans transaction réelle. |
| Import | **Un POST `/api/v3/orders`**, tableau d’une seule commande, réponse **201**, ID Sendcloud **`891253850`**. Mention explicite de test et consigne de ne rien expédier. Aucun `ship_with`, contrat ou champ de création d’étiquette. |
| Conservation du relais | **Oui** : GET `orders/891253850` et GET `orders` filtré par intégration/référence répondent 200 et restituent exactement **`service_point_details.id: "18779621"`**. |
| Conservation des autres données | Quantité 1, poids 620 g, dimensions 24/28/5 cm et email de l’exploitant retrouvés ; identité d’intégration concordante. |
| Commandes entrantes | Une seule commande retrouvée par la liste Orders. Cette liste correspond à l’aperçu selon la documentation, mais sa présence **visuelle** dans le tableau de bord n’a pas été contrôlée. |
| Préparation manuelle Sendcloud | **Non examinée** : aucune session Sendcloud authentifiée accessible à l’inspection dans cet environnement. Aucune étiquette confirmée. |

Les sources de lecture sont les endpoints officiels
[Intégrations](https://sendcloud.dev/api/v3/integrations/retrieve-a-list-of-integrations),
[Expéditeurs](https://sendcloud.dev/api/v3/sender-addresses/retrieve-a-list-of-sender-addresses),
[Service points](https://sendcloud.dev/api/v3/service-points/retrieve-a-list-of-service-points),
[détail d’un point](https://sendcloud.dev/api/v3/service-points/retrieve-a-service-point),
[détail Orders](https://sendcloud.dev/api/v3/orders/retrieve-an-order) et
[liste Orders](https://sendcloud.dev/api/v3/orders/retrieve-a-list-of-orders).
Les valeurs constatées ci-dessus proviennent des réponses réelles de cette recette.

## Manipulation restant au propriétaire

Dans les commandes entrantes Sendcloud, rechercher
**`SVL-TEST-ORDERS-POINT-RELAIS`** et ouvrir sa préparation manuelle :

1. Vérifier la présence de la commande et les coordonnées de test de l’exploitant.
2. Vérifier que le mode proposé est bien Mondial Relay Point Relais.
3. Vérifier que le point déjà sélectionné correspond à **NAWMARKET**, ID
   **18779621** ; relever une absence, un remplacement ou une sélection à refaire.
4. Fermer le parcours **sans cliquer sur la création ou l’achat d’étiquette**.

L’API conserve le point, mais cela ne démontre pas que l’écran manuel l’utilise.
L’avertissement officiel de 21P-E1 sur `service_point_details` non reflété dans
l’Incoming Order View reste donc pertinent pour cette vérification visuelle.
Aucun nettoyage distant n’est effectué ; la commande fictive reste dans Sendcloud.

## Sécurité et conclusion

Bilan du journal : **7 GET authentifiés réussis, 1 POST Orders réussi** ; aucun
autre POST, PATCH, PUT ou DELETE. Une première lecture a été bloquée par le DNS
du sandbox avant toute réponse HTTP ; seules les lectures ont ensuite été
relancées avec accès autorisé. Le POST a été exécuté une seule fois, sans retry.
Un marqueur local exclusif a été enregistré avant émission pour interdire sa
répétition, même après résultat incertain.

Les runners temporaires ont été supprimés. Payload, réponses et journal sans
Authorization restent privés dans `/tmp/svl-ticket21pe1-bis/` (dossier 0700,
fichiers 0600), avec le marqueur anti-répétition. HTTPS fixe, TLS vérifié, proxy
implicite désactivé, délais et taille bornés, aucune redirection ni retry réseau.

Aucun code Rails, migration, ENV, donnée métier Rails, checkout public ou réglage
Sendcloud modifié. Aucun accès à Stripe, achat, annonce, téléchargement PDF,
nettoyage distant ou déploiement. Aucune suite applicative relancée pour ce
rapport ; journal et contrôles documentaires/diff vérifiés. Le rapport E1 existant
est conservé sans modification. Aucun développement 21P-E2.

**Orders API convient au transfert technique de la commande et de son Point
Relais : cela est vérifié. Son adéquation complète au workflow manuel reste à
valider par le propriétaire dans l’interface, avant toute implémentation.**

Arrêt après 21P-E1-bis.
