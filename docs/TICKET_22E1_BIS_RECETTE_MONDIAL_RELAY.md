# Ticket 22E1-bis — Qualification réelle Mondial Relay

28 octobre 2026 — branche `preproduction`, base `21241ae`.

**Home est qualifié au niveau de la consultation réelle Shipping Options v3
pour le passage à 22E2**, pour le Duo et les trois destinations testées
(continent, 2A, 2B). Les codes raccordés dans 22E1 sont effectivement renvoyés,
avec un contrat broker France identifiable. Cela ne valide ni l’achat d’une
étiquette, ni un numéro mobile réel, ni toutes les adresses françaises.
22E2 n’est pas lancé ; le checkout public reste fermé.

## Périmètre et données

Contexte lu : [22E1](TICKET_22E1_LIVRAISONS.md),
[décisions propriétaire](DECISIONS_PROPRIETAIRE_22E1.md),
[21P-E4-bis](TICKET_21P_E4_BIS.md). Recette uniquement, sans code métier modifié.

- Expéditeur : unique expéditeur français relu dans le compte authentifié,
  avec rue, numéro lorsqu’il est séparé, code postal et commune.
- Home continental : adresse de cet expéditeur, réutilisée comme destination
  de recette selon le précédent E4-bis ; aucune commande client consultée.
- Home 2A/2B : adresses institutionnelles publiques d’Ajaccio et Bastia,
  explicitement autorisées par le propriétaire pendant cette recette.
  Avenue Antoine Serafini, 20000 Ajaccio ; avenue Pierre Giudicelli,
  20200 Bastia. Références : [collectivités, Ajaccio](https://www.banatic.interieur.gouv.fr/commune/2a004-ajaccio)
  et [établissement de la mairie de Bastia](https://annuaire-entreprises.data.gouv.fr/entreprise/21200033500019).
  Aucun nom de personne, email ou téléphone transmis à Shipping Options.
- A/B : Point Relais et Locker Mondial Relay proches de l’expéditeur, relus
  individuellement et retrouvés dans le périmètre de l’intégration authentifiée.
- Colis identique dans les cinq cas : **deux pots de 250 g, E/5, 620 g,
  24 × 28 × 5 cm**, somme 57 cm. Référence :
  `config/packaging_profiles.yml`, essai Duo existant. Le diagnostic historique
  provisoire à 700 g n’est pas utilisé. Aucun changement de profil nécessaire.

Les coordonnées privées de l’expéditeur, identifiants de compte/contrat et
secrets ne sont pas reproduits ici. Les champs expéditeur de la configuration
Rails locale étaient incomplets ; les valeurs du compte ont été utilisées
uniquement en mémoire pour cette recette. Aucun ENV persistant ou credential
n’a été modifié. Cette configuration d’exploitation reste à renseigner avant
usage du parcours ; la recette ne prouve pas celle d’un environnement déployé.

## Sécurité des deux catégories de POST

Documentation officielle et schémas OpenAPI lus **avant les appels** :

| Endpoint | Nature vérifiée et payload retenu |
| --- | --- |
| `POST /api/v3/shipping-options` | [Consultation des options](https://sendcloud.dev/api/v3/shipping-options/return-a-list-of-available-shipping-options), [schéma officiel](https://sendcloud.dev/.openapi/v3/shipping-options/openapi.yaml). Retour d’options, sans création ni annonce. Adresses `from_address`/`to_address` (pays, code postal, commune, rue), un seul `parcels` avec poids/dimensions et unités, `carrier_code: mondial_relay`, code d’option exact, `calculate_quotes: false`. `to_service_point: {id: "…"}` uniquement pour A/B. Aucun contrat direct imposé, assurance ou donnée destinataire personnelle. |
| `POST /api/v3/service-points/{id}/check-availability` | [Consultation de disponibilité](https://sendcloud.dev/api/v3/service-points/check-availability-of-a-service-point), [schéma officiel](https://sendcloud.dev/.openapi/v3/service-points/openapi.yaml). Lecture d’un booléen `data.is_available`, scope documenté `read:service-point`, sans réservation. Identifiant dans le chemin, **aucun corps**, aucun renseignement destinataire. |

Un script temporaire hors dépôt utilise l’authentification existante, HTTPS
avec vérification TLS, une liste fermée de chemins et aucune relance automatique.
Il journalise méthodes, chemins et statuts sans Authorization ni paramètres.
Les deux POST documentés sont non transactionnels ; aucun endpoint ambigu ou
de création n’a été appelé. Les devis tarifés sont désactivés.

## Résultats réels

Codes d’option complets effectivement renvoyés :

- **PR** : `mondial_relay:service_point,dualapi/size=l,c2c`
  — Mondial Relay Point Relais.
- **L** : `mondial_relay:locker_delivery,dualapi`
  — Mondial Relay Locker Delivery.
- **H** : `mondial_relay:home_domestic,dualapi/c2c`
  — Mondial Relay Home Domestic.

Chaque consultation renvoie **exactement une option**, le code demandé et
`carrier.code: mondial_relay`. Son identifiant de contrat correspond exactement
à une unique entrée de la liste complète authentifiée : `type: broker`,
`country_code: FR`, transporteur `mondial_relay`, **`state: validating`**.
`direct_contract_only: false` dans les cinq réponses.

| Scénario | Résultat réel / option | Compatibilité colis et adresse | Contrat | Limites restantes |
| --- | --- | --- | --- | --- |
| A. Point Relais continental | HTTP 200, **PR** ; `check-availability` HTTP 200, `true` | 620 g dans [15 ; 30 001[ g. Point non expiré, ouvert le lendemain, adresse du point et ID transmis ; présence dans l’intégration confirmée. | Broker FR, `validating`, correspondance exacte | Limites v3 : 120 × 0 × 0 cm, donc largeur/hauteur non renseignées ; complément documentaire ci-dessous. Mobile et achat non testés. |
| B. Locker continental | HTTP 200, **L** ; `check-availability` HTTP 200, `true` | 620 g dans [11 ; 25 001[ g ; 24/28/5 ≤ 64/40/38 cm. Locker non expiré, ouvert le lendemain, adresse et ID transmis ; présence dans l’intégration confirmée. | Broker FR, `validating`, correspondance exacte | Disponibilité à l’instant de consultation ; aucun casier réservé. Mobile et achat non testés. |
| C. Home continental | HTTP 200, **H** | 620 g dans [15 ; 25 001[ g ; 24/28/5 ≤ 64/40/38 cm. Adresse réelle de l’expéditeur fournie comme destination ; aucun point requis/transmis. | Broker FR, `validating`, correspondance exacte | Route avec même adresse d’origine/destination ; pas de validation exhaustive de délivrabilité, de mobile ou d’achat. |
| D. Home Corse 2A | HTTP 200, **H** | Même poids et dimensions compatibles ; adresse publique d’Ajaccio fournie avec rue, commune et code postal 20000 ; aucun point requis/transmis. | Broker FR, `validating`, correspondance exacte | Adresse institutionnelle sans numéro de voirie ; aucune preuve pour chaque domicile de 2A, ni validation de mobile ou d’achat. |
| E. Home Corse 2B | HTTP 200, **H** | Même poids et dimensions compatibles ; adresse publique de Bastia fournie avec rue, commune et code postal 20200 ; aucun point requis/transmis. | Broker FR, `validating`, correspondance exacte | Adresse institutionnelle sans numéro de voirie ; aucune preuve pour chaque domicile de 2B, ni validation de mobile ou d’achat. |

Les bornes ci-dessus sont celles des **options v3**, converties de kg en g ;
elles ne remplacent pas les tranches de méthodes du catalogue v2.
PR exige `is_service_point_required: true`, `last_mile: service_point` ;
L exige également un point, `last_mile: locker`. H renvoie
`is_service_point_required: false`, `last_mile: home_delivery`, `returns: false`,
`first_mile: dropoff`. **Aucun refus HTTP, liste vide ou erreur fournisseur**
n’a été observé sur ces requêtes ; aucune cause de refus à corriger.

## Contraintes et portée de la qualification

Les cinq options déclarent seulement **`requirements.fields: ["to_email"]`**.
Cela ne dispense pas du téléphone : les
[conditions officielles Mondial Relay France](https://support.sendcloud.com/hc/fr/articles/360026047471-Envoyez-vos-colis-avec-Mondial-Relay-France)
exigent un **portable valide**, excluent les fixes et les numéros ultramarins.
Le schéma Shipping Options n’offre pas de champ téléphone/email destinataire
pour cette vérification ; aucun numéro fictif n’a été injecté. L’acceptation
d’un mobile réel par le transporteur reste **non testée** pour A à E.

Les mêmes conditions documentent un minimum de 15 × 10 × 1 cm, un maximum de
64 × 40 × 38 cm et une somme ≤ 150 cm pour Home et Point Relais L : le Duo
respecte ces valeurs. Les zéros dimensionnels PR ne sont assimilés ni à une
interdiction ni à une validation matérielle exhaustive. L’acceptation propriétaire
de l’E/5 reste acquise ; aucun nouvel accord d’emballage n’est demandé.
Home se dépose en Point Service Mondial Relay, pas en Locker.

Shipping Options confirme une option proposée **avec le colis et l’adresse
fournis** ; sa réponse ne certifie ni le numéro de voirie, ni l’identité du
destinataire, ni une livraison effective. Aucun endpoint de validation d’adresse
distinct ni géocodage IGN supplémentaire n’a été appelé. La disponibilité des
points peut évoluer ; Sendcloud précise que son contrôle dépend du transporteur
et peut reposer sur une estimation plutôt qu’une interrogation directe.

Pour Home, les quatre niveaux de preuve restent distincts :

1. **Catalogue** : 22E1 a relevé le produit
   `mondial_relay:home_domestic,dualapi` et la méthode **27757**, 501–1001 g.
   Ce catalogue n’a pas été relu ici ; v3 ne renvoie pas cet ID de méthode.
2. **Qualification** : H est réellement retournée en v3 pour 620 g,
   24 × 28 × 5 cm, sur les trois destinations autorisées.
3. **Contrat** : correspondance exacte avec le broker Mondial Relay France,
   toujours `validating`. Cet état n’est interprété ni comme interdiction
   définitive, ni comme garantie d’achat.
4. **Achat d’étiquette** : **NON testé**, prix d’achat et acceptation finale
   du destinataire non prouvés. L’achat reste manuel dans Sendcloud.

## Décompte et vérifications finales

**6 GET et 7 POST Sendcloud authentifiés exécutés, tous HTTP 200** :

| Méthode / catégorie | Nombre |
| --- | ---: |
| GET expéditeurs v3 | 1 |
| GET contrats v3, liste complète sans page suivante | 1 |
| GET Service Points v3 : recherche Mondial Relay, détails PR et Locker, contrôle du périmètre d’intégration | 4 |
| POST Shipping Options v3 : A à E | 5 |
| POST disponibilité du PR et du Locker | 2 |

Ce décompte exclut les lectures publiques de documentation. Aucun autre appel
API métier, aucun retry ni erreur réseau lors des appels Sendcloud.
Les réponses privées et les payloads sans secrets sont conservés hors dépôt
dans `/tmp/svl-ticket22e1bis/` (dossier 0700, fichiers 0600).

Une relecture locale des cinq réponses par `SendcloudRelay#validate_option!`
existant accepte les cinq cas, y compris leurs contrats, poids, dimensions et
champs requis. Elle contrôle aussi l’égalité des payloads de qualification avec
ceux du raccordement, sans nouvel appel HTTP ; elle utilise en mémoire
l’expéditeur réel et le profil Duo. Ce contrôle ne constitue pas une recette
complète de formulaire, d’IGN, d’Orders ou de production.

Aucune incompatibilité réelle nécessitant une correction applicative n’a été
révélée. **Seul ce rapport est ajouté** ; aucune suite Rails complète ou système
n’est relancée pour ce changement documentaire. `git diff --check` vérifié.

Aucune commande locale ou Sendcloud créée, aucun POST Orders/Shipments,
achat d’étiquette, annonce, réservation, expédition, paiement Stripe, email réel,
déploiement Heroku ou fusion. Aucun autre transporteur utilisé. Prix, TVA,
décisions propriétaire et garde du checkout inchangés. **Arrêt après ce rapport.**
