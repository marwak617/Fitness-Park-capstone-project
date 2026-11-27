# Schémas Mockaroo (7 fichiers par club)

`clubs` et `formules` ne passent pas par Mockaroo : ce sont des **seeds dbt**
(`transformation/dbt/seeds/`). Modifie `clubs.csv` pour mettre tes 13 clubs réels.

Règles communes
- Format : **CSV**, séparateur `,`, en-tête **oui**, fin de ligne Unix (LF), encodage UTF-8.
- Noms de colonnes **exactement** ceux de `config/tables.yaml` (la validation rejette tout écart).
- **Un fichier par club et par table**, nommé `mock/out/<club_code>/<table>/<YYYY-MM-DD>.csv`
  (les `club_code` sont ceux de `clubs.csv`). Pas de colonne `club_id` : le club vient du chemin.
- Les IDs sont **par club** (chacun repart de 1) : c'est volontaire, la clé de substitution
  dbt est (club_code, id).
- Cohérence : génère `membres` (N lignes), puis `abonnements` (~1,1 x N), puis `factures`
  (~2 x abonnements), puis `paiements` (= nb de factures). Les FK utilisent `Number` dans
  la plage 1..N de la table parente (pas besoin de `Dataset Column`).

| Table | Champ | Type Mockaroo / réglage |
|---|---|---|
| **membres** | membre_id | Row Number |
| | civilite | Custom List : M, Mme |
| | nom, prenom | Last Name, First Name |
| | date_naissance | Date 1960-01-01 → 2007-12-31, format `%Y-%m-%d` |
| | email | Email Address |
| | telephone | Regular Expression `\+2126[0-9]{8}` |
| | ville | Custom List : Casablanca, Rabat, Salé, Marrakech, Tanger, Fès, Agadir, Meknès |
| | date_inscription | Date 2022-01-01 → 2026-11-22 |
| | statut | Custom List pondérée : actif 70, inactif 20, resilie 10 |
| **abonnements** | abonnement_id | Row Number |
| | membre_id | Number 1 → N (nb de membres du club) |
| | formule_id | Custom List : 1, 2, 3, 4 |
| | date_debut | Date 2023-01-01 → 2026-10-31 |
| | date_fin | Date, **après** date_debut (Formula Ruby si ça marche, sinon voir note) |
| | statut | Custom List : actif 70, expire 20, resilie 10 |
| | canal_vente | Custom List : accueil, web, parrainage |
| **factures** | facture_id | Row Number |
| | abonnement_id | Number 1 → nb d'abonnements |
| | type_document | Custom List : facture 98, avoir 2 |
| | date_facture | Date 2023-01-01 → 2026-11-22 |
| | montant_ht | Number 160 → 290, 2 décimales (négatif pour les avoirs : étape SQL/Excel) |
| | tva | Formula `montant_ht * 0.2` arrondi 2 décimales |
| | montant_ttc | Formula `montant_ht * 1.2` arrondi 2 décimales |
| **paiements** | paiement_id | Row Number |
| | facture_id | Number 1 → nb de factures |
| | date_paiement | Date 2023-01-01 → 2026-11-22 |
| | montant | Number 199 → 349, 2 décimales |
| | mode_paiement | Custom List : carte, especes, virement, prelevement |
| | type_mouvement | Custom List : paiement 97, remboursement 3 |
| | statut | Custom List : reussi 92, echoue 5, en_attente 3 |
| **passages** | passage_id | Row Number |
| | membre_id | Number 1 → N |
| | date_passage | Date 2025-01-01 → 2026-11-22 |
| | heure_entree | Time 06:00 → 21:59, format `%H:%M:%S` |
| | heure_sortie | Time **après** heure_entree (45 à 120 min) |
| **prospects** | prospect_id | Row Number |
| | nom, prenom, email, telephone | comme membres |
| | source | Custom List : facebook, instagram, passage_salle, site_web |
| | date_creation | Date 2025-01-01 → 2026-11-22 |
| | statut | Custom List : nouveau 20, contacte 30, converti 25, perdu 25 |
| **resiliations** | resiliation_id | Row Number |
| | abonnement_id | Number 1 → nb d'abonnements |
| | date_resiliation | Date 2023-06-01 → 2026-11-22 |
| | motif | Custom List : demenagement, prix, blessure, insatisfaction |

## Note : les incohérences que Mockaroo ne sait pas éviter
Mockaroo génère chaque champ indépendamment. Tu auras donc des `date_fin < date_debut`,
`heure_sortie < heure_entree`, des avoirs positifs, des remboursements positifs... C'est utile :
le curated rejette les sorties avant entrées, et les tests dbt
(`assert_dates_coherentes`, `assert_montants_paiements_coherents`) échoueront tant que
tu n'as pas corrigé la source ou assoupli la règle. Pour une démo propre sans bricolage,
utilise le **générateur de secours** qui garantit la cohérence :

    python mock/generate_mock.py
