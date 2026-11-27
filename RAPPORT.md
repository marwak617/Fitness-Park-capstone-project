# Capstone Data Engineering : Fitness Park Maroc

**Collect, Land, Transform** : ingestion de fichiers CSV de 13 clubs, chargement dans BigQuery, modélisation avec dbt, orchestration avec Airflow (Cloud Composer) et déploiement avec Terraform.

**Auteure :** Marwa Kharbichi
**Formation :** Data Maroc Bootcamps, projet de fin de bootcamp
**Stack :** Python, Google Cloud Storage, Cloud Functions gen2, BigQuery, dbt, Airflow (Cloud Composer 3), Terraform

> **Comment utiliser ce document :** chaque emplacement de capture est repéré par un bloc **📸 CAPTURE n°X à insérer ici**, juste au-dessus de la ligne d'image. Enregistre ta capture dans un dossier `screenshots/` placé à côté de ce fichier, avec **exactement** le nom indiqué : l'image s'affichera toute seule. Seule l'image d'architecture (n°0) est déjà fournie. Le tableau complet est dans l'[Annexe](#annexe--liste-des-captures-à-prendre). Les données sont **synthétiques** (générées), elles ne reflètent pas l'activité réelle de Fitness Park.

---

## Sommaire

1. [Contexte et objectif](#1-contexte-et-objectif)
2. [Architecture](#2-architecture)
3. [Structure du dépôt](#3-structure-du-dépôt)
4. [Modèle de données](#4-modèle-de-données)
5. [Étape 1 : préparer l'environnement](#5-étape-1--préparer-lenvironnement)
6. [Étape 2 : générer les données](#6-étape-2--générer-les-données)
7. [Étape 3 : déployer l'infrastructure avec Terraform](#7-étape-3--déployer-linfrastructure-avec-terraform)
8. [Étape 4 : ingérer les fichiers (Collect et Land)](#8-étape-4--ingérer-les-fichiers-collect-et-land)
9. [Étape 5 : transformer avec dbt (Transform)](#9-étape-5--transformer-avec-dbt-transform)
10. [Les 5 questions métier](#10-les-5-questions-métier)
11. [Étape 6 : historisation SCD2](#11-étape-6--historisation-scd2)
12. [Étape 7 : orchestration avec Composer](#12-étape-7--orchestration-avec-composer)
13. [Coûts, sécurité et destruction](#13-coûts-sécurité-et-destruction)
14. [Difficultés rencontrées et solutions](#14-difficultés-rencontrées-et-solutions)
15. [Pistes d'amélioration](#15-pistes-damélioration)


---

## 1. Contexte et objectif

Le projet reprend l'architecture du capstone e-commerce du bootcamp (collecter, atterrir, transformer, orchestrer, déployer), mais la source n'est plus un site web scrapé avec un LLM : ce sont **des fichiers CSV de 13 clubs Fitness Park au Maroc**, du même type que ceux d'un export Resamania (membres, abonnements, factures, paiements, passages, prospects, résiliations).

**Objectif :** disposer, pour chaque club, de données nettoyées, historisées et prêtes pour l'analyse, avec un déploiement reproductible (`terraform apply`) et une exécution quotidienne automatique.

**Ce qui change par rapport au capstone e-commerce :**

| Capstone e-commerce | Version Fitness Park |
|---|---|
| Source : webscraper.io | CSV déposés dans GCS (simulation d'un dépôt SFTP) |
| Scraper + Gemini | Ingestion avec détection du type de fichier et validation de schéma |
| Secret Manager (clé Gemini) | Supprimé, plus de secret |
| Incrémental par hash du HTML | Incrémental par **hash SHA-256 du fichier** |
| `WRITE_TRUNCATE` sur une table | `WRITE_APPEND` avec traçabilité (`club_code`, `source_file`, `file_hash`, `loaded_at`) |
| 1 table de faits | 3 tables de faits qui partagent 4 dimensions (constellation) |

---

## 2. Architecture

```
PARTIE 1 : COLLECT
CSV (générés)  ->  GCS fitness-landing-raw  ->  Cloud Function ingest-fitness-files  ->  BigQuery
                   <club>/<table>/<date>.csv    (hash, validation, APPEND)                fitness_landing.*
                                                                                          monitoring.file_log

PARTIE 2 : TRANSFORM
Cloud Composer 3 : DAG fitness_pipeline (@daily)
    trigger_ingest  >>  dbt_build
                           |-- fitness_curated    (nettoyé, typé, dédupliqué)
                           |-- fitness_snapshots  (SCD2 : abonnements, membres)
                           `-- fitness_marts      (4 dimensions, 3 faits, vues q1 à q5)
```

> 

![Schéma d'architecture](screenshots/01_architecture.png)

**Principes de conception :**

- **Contrat partagé** : `config/tables.yaml` décrit les colonnes de chaque fichier. Terraform crée les tables avec, Python valide et charge avec. Infra et code ne peuvent pas diverger.
- **Rien en dur** : projet, région et URL de la fonction sont des variables d'environnement posées par Terraform.
- **Fonction privée** : aucun accès public, Composer prouve son identité avec un jeton d'identité (ID token).
- **Moindre privilège** : un compte de service pour la fonction, un autre pour Composer, avec uniquement les rôles nécessaires.
- **Les datasets sont créés par Terraform, les tables par dbt.**

---

## 3. Structure du dépôt

```
fitness-capstone/
├── config/tables.yaml                  # contrat : colonnes des 7 types de fichiers
├── mock/
│   ├── generate_mock.py                # générateur de données cohérentes
│   ├── upload_mock.py                  # dépôt des CSV dans GCS
│   └── MOCKAROO.md                     # réglage des schémas Mockaroo
├── ingest/                             # Cloud Function
│   ├── main.py
│   ├── file_detect.py
│   └── requirements.txt
├── transformation/
│   ├── dags/fitness_pipeline_dag.py    # DAG Airflow
│   └── dbt/                            # modèles, snapshots, tests, seeds, macros
└── terraform/                          # une seule racine pour tout déployer
```

---

## 4. Modèle de données

### 4.1 Fichiers source (landing)

Chaque club dépose 7 types de fichiers. **Le club est déduit du chemin** `<club>/<table>/<date>.csv`, il n'est pas dans le contenu. Les identifiants sont donc **uniques par club seulement**.

| Table | Colonnes |
|---|---|
| `membres` | membre_id, civilite, nom, prenom, date_naissance, email, telephone, ville, date_inscription, statut |
| `abonnements` | abonnement_id, membre_id, formule_id, date_debut, date_fin, statut, canal_vente |
| `factures` | facture_id, abonnement_id, type_document, date_facture, montant_ht, tva, montant_ttc |
| `paiements` | paiement_id, facture_id, date_paiement, montant, mode_paiement, type_mouvement, statut |
| `passages` | passage_id, membre_id, date_passage, heure_entree, heure_sortie |
| `prospects` | prospect_id, nom, prenom, email, telephone, source, date_creation, statut |
| `resiliations` | resiliation_id, abonnement_id, date_resiliation, motif |

La landing charge tout en `STRING` et ajoute 4 colonnes de traçabilité : `club_code`, `source_file`, `file_hash`, `loaded_at`.

### 4.2 Schéma en étoile (constellation de faits)

| Table | Grain | Clé |
|---|---|---|
| `dim_club` | 1 club (13 lignes) | `club_key` |
| `dim_formule` | 1 formule | `formule_key` |
| `dim_membre` | 1 membre | `membre_key` = hash(club_code, membre_id) |
| `dim_date` | 1 jour | `date_key` |
| `fct_abonnements` | 1 abonnement | FK : membre, club, formule, date de début |
| `fct_paiements` | 1 paiement ou remboursement | FK : membre, club, date |
| `fct_passages` | 1 passage | FK : membre, club, date |

**Pourquoi une clé de substitution sur (club_code, id) ?** Le `membre_id` n° 42 existe dans plusieurs clubs. Sans le `club_code`, deux membres de clubs différents auraient la même clé et les jointures seraient fausses.


## 5. Étape 1 : préparer l'environnement

**Prérequis :** Python 3.10 ou plus, `gcloud`, `terraform` 1.5 ou plus, un projet GCP avec facturation activée.

```powershell
cd C:\dev\fitness-capstone
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install pyyaml pandas google-cloud-storage google-cloud-bigquery pyarrow
```

Édition de `transformation\dbt\seeds\clubs.csv` : les 13 clubs, avec un `club_code` sans espace ni accent (c'est le nom des dossiers dans GCS).

Authentification Google Cloud :

```powershell
$PROJECT = "<ton-project-id>"
gcloud auth login
gcloud config set project $PROJECT
gcloud auth application-default login
```

Création du bucket qui stocke l'état Terraform (une seule fois, à la main) :

```powershell
gcloud storage buckets create "gs://$PROJECT-tfstate" --location=europe-west1 --uniform-bucket-level-access
gcloud storage buckets update "gs://$PROJECT-tfstate" --versioning
```

---

![Schéma de configuration](screenshots/config_gcp.png)

## 6. Étape 2 : générer les données

### Option A : générateur Python (cohérence garantie)

```powershell
python mock\generate_mock.py
```

Il produit `mock\out\<club>\<table>\<date>.csv` pour les 13 clubs, soit 91 fichiers, avec des références cohérentes (abonnement vers membre, facture vers abonnement, paiement vers facture).

### Option B : Mockaroo

Les 7 schémas sont décrits champ par champ dans `mock/MOCKAROO.md`. Mockaroo génère chaque champ indépendamment : il peut produire des dates de fin antérieures aux dates de début ou des remboursements positifs. Les tests dbt le détectent, c'est utile pour montrer leur intérêt.

### Validation locale, sans cloud

```powershell
cd ingest
python main.py --dry-run --src ..\mock\out --club sale
```

Chaque fichier valide affiche `OK`. Un fichier avec une colonne manquante ou en trop affiche `REJETE` et la liste des colonnes en cause.

> 📸 **CAPTURE n°2 à insérer ici** : Test à blanc de l'ingestion → fichier `screenshots/03_dry_run.png`

![Test à blanc de l'ingestion](screenshots/03_dry_run.png)

---

## 7. Étape 3 : déployer l'infrastructure avec Terraform

```powershell
cd terraform
"project_id = `"$PROJECT`"" | Out-File -Encoding ascii terraform.tfvars
terraform init "-backend-config=bucket=$PROJECT-tfstate"
terraform apply
```

Avec `enable_composer = false` (valeur par défaut), Terraform crée environ 40 ressources :

| Fichier | Ressources |
|---|---|
| `main.tf` | APIs, rôle Cloud Build, lecture du contrat YAML |
| `ingest.tf` | buckets, datasets `fitness_landing` et `monitoring`, 7 tables landing, table `file_log`, compte de service, fonction |
| `transformation.tf` | datasets `fitness_curated`, `fitness_snapshots`, `fitness_marts`, compte de service Composer, droits, environnement Composer (conditionnel) |
| `outputs.tf` | URL de la fonction, bucket, dataset, URL Airflow |

```powershell
terraform output
```

> 📸 **CAPTURE n°3 à insérer ici** : Résultat de terraform apply → fichier `screenshots/04_terraform_apply.png`

![Résultat de terraform apply](screenshots/04_terraform_apply.png)
> 📸 **CAPTURE n°4 à insérer ici** : Sorties Terraform → fichier `screenshots/04_terraform_apply.png`

![Sorties Terraform](screenshots/04_terraform_apply.png)

---

## 8. Étape 4 : ingérer les fichiers (Collect et Land)

### 8.1 Dépôt des fichiers dans GCS

```powershell
python mock\upload_mock.py --bucket "$PROJECT-fitness-landing-raw"
```

> 📸 **CAPTURE n°5 à insérer ici** : Fichiers dans le bucket GCS → fichier `screenshots/06_bucket_gcs.png`

![Fichiers dans le bucket GCS](screenshots/06_bucket_gcs.png)

### 8.2 Appel de la fonction

```powershell
$URL   = (terraform -chdir=terraform output -raw ingest_function_url)
$TOKEN = (gcloud auth print-identity-token)
Invoke-RestMethod -Headers @{Authorization="Bearer $TOKEN"} -Uri "$URL`?club=FPKSALE&max_files=7"
```

**Fonctionnement de la fonction :**

1. Elle liste les CSV du bucket.
2. Pour chaque fichier, elle calcule le **hash SHA-256** et ignore les fichiers déjà traités (statut `CHARGE` ou `REJETE` dans `monitoring.file_log`).
3. Elle déduit le type de fichier (chemin, sinon colonnes) et **valide les colonnes** par rapport à `tables.yaml`.
4. Elle ajoute les colonnes de traçabilité et charge en `WRITE_APPEND`.
5. Elle écrit une ligne de journal par fichier (`CHARGE`, `REJETE` ou `ERREUR`).

**Test de l'incrémental :** en relançant exactement la même commande, le résultat doit être `charges = 0` et `ignores = 7`. Aucun fichier n'est retraité.

> 📸 **CAPTURE n°6 à insérer ici** : Premier appel : chargement → fichier `screenshots/07_ingest_premier_appel.png`

![Premier appel : chargement](screenshots/07_ingest_premier_appel.png)
> 📸 **CAPTURE n°7 à insérer ici** : Second appel : fichiers ignorés → fichier `screenshots/08_ingest_second_appel.png`



### 8.3 Vérification dans BigQuery

```powershell
bq query --use_legacy_sql=false "SELECT status, COUNT(*) n FROM monitoring.file_log GROUP BY 1"
bq query --use_legacy_sql=false "SELECT club_code, COUNT(*) n FROM fitness_landing.membres GROUP BY 1 ORDER BY 1"
```

> 📸 **CAPTURE n°8 à insérer ici** : Journal des fichiers (file_log) → fichier `screenshots/09_file_log.png`

![Journal des fichiers (file_log)](screenshots/09_file_log.png)


---

## 9. Étape 5 : transformer avec dbt (Transform)

```powershell
pip install "dbt-bigquery~=1.9"
$env:CAPSTONE_PROJECT_ID = $PROJECT
cd transformation\dbt
dbt seed  --profiles-dir .
dbt build --profiles-dir . --project-dir .
dbt source freshness --profiles-dir .
```

### 9.1 Couches

**Curated** (`fitness_curated`) : 7 modèles qui typent les colonnes (`safe_cast`), normalisent les textes, remplacent les valeurs inattendues par `inconnu` (normalisation défensive) et **dédupliquent** par `(club_code, id)` en gardant la ligne la plus récente (`loaded_at`).

**Snapshots** (`fitness_snapshots`) : `snap_abonnements` et `snap_membres`, en SCD Type 2 (voir [section 11](#11-étape-6--historisation-scd2)).

**Marts** (`fitness_marts`) : 4 dimensions, 3 faits et 5 vues d'analyse.

### 9.2 Tests

| Type | Exemples |
|---|---|
| `unique` et `not_null` | toutes les clés de substitution |
| `relationships` | chaque clé étrangère des faits pointe vers sa dimension |
| `accepted_values` | `statut`, `type_document` |
| Tests singuliers | `assert_dates_coherentes` (date de fin ≥ date de début), `assert_montants_paiements_coherents` (remboursement négatif, paiement positif), `assert_13_clubs` |
| Fraîcheur de la source | alerte si la landing n'a pas été alimentée depuis 2 jours |

### 9.3 Résultat

Un premier `dbt build` a détecté **un `club_code` du seed différent de celui des données** : les tests `relationships` ont échoué et dbt a sauté les vues d'analyse, au lieu de publier des chiffres faux. Après correction de `clubs.csv` et `dbt seed --full-refresh`, le build complet passe :

```
Found 19 models, 2 snapshots, 31 data tests, 2 seeds, 7 sources
Done. PASS=54 WARN=0 ERROR=0 SKIP=0 NO-OP=0 REUSED=0 TOTAL=54
```

Volumes obtenus : environ 7,3 k membres, 8,0 k abonnements, 15,9 k factures et paiements, 87,1 k passages, 2,2 k prospects et 779 résiliations.



![dbt build final : PASS=54](screenshots/12_dbt_build_ok.png)
> 📸 **CAPTURE n°12 à insérer ici** : `screenshots/dbt_build.png`



---

## 10. Les 5 questions métier

Les 5 questions sont des **vues** dans le dataset `fitness_marts`. Leur simplicité (jointures sur des clés propres, pas de nettoyage) est la preuve que la modélisation est bonne.

### Q1 : Quel chiffre d'affaires net par club et par mois ?

**Intérêt métier :** suivre la performance financière de chaque club et repérer les tendances ou les mois creux. Le chiffre est **net** : les remboursements (montants négatifs) sont déduits, et seuls les paiements réussis comptent.

**Tables utilisées :** `fct_paiements`, `dim_club`.

```sql
select c.club_nom,
       date_trunc(p.date_key, month) as mois,
       sum(p.montant)                as ca_net_mad
from fct_paiements p
join dim_club c using (club_key)
where p.statut = 'reussi'
group by 1, 2
order by 1, 2
```

> 📸 **CAPTURE n°13 à insérer ici** : Résultat Q1 → fichier `screenshots/q1.png`

![Résultat Q1](screenshots/q1.png)



### Q2 : Quel est le taux de résiliation par club et par formule ?

**Intérêt métier :** identifier les clubs et les formules qui perdent le plus d'abonnés, pour cibler les actions de fidélisation. La colonne `pct_du_total` donne le poids de chaque combinaison dans l'ensemble des abonnements (fonction de fenêtre sur un agrégat).

**Tables utilisées :** `fct_abonnements`, `dim_club`, `dim_formule`.

```sql
select c.club_nom, f.libelle,
       count(*)                                                             as nb_abonnements,
       countif(a.statut = 'resilie')                                        as nb_resilies,
       round(100 * safe_divide(countif(a.statut = 'resilie'), count(*)), 1) as pct_resiliation,
       round(100 * count(*) / sum(count(*)) over (), 1)                     as pct_du_total
from fct_abonnements a
join dim_club c using (club_key)
join dim_formule f using (formule_key)
group by 1, 2
order by pct_resiliation desc
```

> 📸 **CAPTURE n°14 à insérer ici** : Résultat Q2 → fichier `screenshots/q2.png`

![Résultat Q2](screenshots/q2.png)



### Q3 : Quelle est la fréquentation par club, jour de semaine et tranche horaire ?

**Intérêt métier :** dimensionner les équipes et les cours collectifs selon les heures de pointe, et repérer les créneaux sous-utilisés. La durée moyenne de séance complète l'analyse.

**Tables utilisées :** `fct_passages`, `dim_club`, `dim_date`.

```sql
select c.club_nom, d.jour_semaine,
       case when extract(hour from p.heure_entree) < 12 then 'matin'
            when extract(hour from p.heure_entree) < 18 then 'apres-midi'
            else 'soir' end            as tranche,
       count(*)                        as nb_passages,
       round(avg(p.duree_minutes), 0)  as duree_moyenne_min
from fct_passages p
join dim_club c using (club_key)
join dim_date d using (date_key)
group by 1, 2, 3
order by 1, nb_passages desc
```

> 📸 **CAPTURE n°15 à insérer ici** : Résultat Q3 → fichier `screenshots/q3.png`

![Résultat Q3](screenshots/q3.png)



### Q4 : Quels sont les 10 clubs avec le plus fort revenu récurrent mensuel (MRR) ?

**Intérêt métier :** classer les clubs par revenu récurrent, indicateur central pour un modèle par abonnement. Le MRR est la somme des prix mensuels des abonnements **actifs**.

**Tables utilisées :** `fct_abonnements`, `dim_club`.

```sql
select c.club_nom,
       countif(a.is_active)                    as abonnements_actifs,
       sum(if(a.is_active, a.prix_mensuel, 0)) as mrr_mad
from fct_abonnements a
join dim_club c using (club_key)
group by 1
order by mrr_mad desc
limit 10
```

> 📸 **CAPTURE n°16 à insérer ici** : Résultat Q4 → fichier `screenshots/q4.png`

![Résultat Q4](screenshots/q4.png)



### Q5 : Quelle est la conversion des prospects par source ?

**Intérêt métier :** savoir quels canaux d'acquisition (Facebook, Instagram, passage en salle, site web) transforment le mieux les prospects en adhérents, pour orienter le budget marketing.

**Table utilisée :** `curated_prospects`.

```sql
select source,
       count(*)                                                            as nb_prospects,
       countif(statut = 'converti')                                        as nb_convertis,
       round(100 * safe_divide(countif(statut = 'converti'), count(*)), 1) as pct_conversion
from curated_prospects
group by 1
order by pct_conversion desc
```

> 📸 **CAPTURE n°17 à insérer ici** : Résultat Q5 → fichier `screenshots/q5.png`

![Résultat Q5](screenshots/q5.png)





---

## 11. Étape 6 : historisation SCD2

La landing est alimentée par ajout, mais le curated ne garde que la dernière version de chaque ligne. Sans historique, un changement de statut écraserait l'ancien. Les snapshots dbt (`strategy = 'check'`) comparent chaque jour la ligne courante à la dernière version stockée : si `statut`, `formule_id` ou `date_fin` changent (pour les abonnements), l'ancienne ligne est fermée (`dbt_valid_to` rempli) et une nouvelle est ouverte.

### Démonstration

1. Création d'un nouveau fichier d'abonnements avec 20 statuts passés de `actif` à `resilie`, sous un nouveau nom de date :

```powershell
$club = "<club>"
$src = "mock\out\$club\abonnements\<date-existante>.csv"
$dst = "mock\out\$club\abonnements\2026-11-23.csv"
$rows = Import-Csv $src
$rows | Where-Object { $_.statut -eq "actif" } | Select-Object -First 20 | ForEach-Object { $_.statut = "resilie" }
$rows | Export-Csv $dst -NoTypeInformation -Encoding utf8
```

2. Envoi dans GCS, appel de la fonction (`charges = 1`), puis `dbt build`.

3. Vérification des versions fermées :

```powershell
bq query --use_legacy_sql=false "SELECT COUNT(*) AS versions_fermees FROM fitness_snapshots.snap_abonnements WHERE dbt_valid_to IS NOT NULL"
bq query --use_legacy_sql=false "SELECT snap_id, statut, dbt_valid_from, dbt_valid_to FROM fitness_snapshots.snap_abonnements WHERE snap_id IN (SELECT snap_id FROM fitness_snapshots.snap_abonnements WHERE dbt_valid_to IS NOT NULL) ORDER BY snap_id, dbt_valid_from LIMIT 20"
```

Pour chaque abonnement modifié, on voit deux lignes : l'ancienne (`actif`, `dbt_valid_to` rempli) et la nouvelle (`resilie`, `dbt_valid_to` vide).

> 📸 **CAPTURE n°18 à insérer ici** : Versions fermées dans le snapshot → fichier `screenshots/14_snapshot_scd2.png`

![Versions fermées dans le snapshot](screenshots/14_snapshot_scd2.png)

---

## 12. Étape 7 : orchestration avec Composer

Jusqu'ici, ingestion et dbt étaient lancés à la main. Composer les enchaîne **chaque jour** de façon automatique.

### 12.1 Le DAG

```python
trigger_ingest_task >> dbt_build_task      # @daily
```

- **`trigger_ingest`** appelle la fonction privée avec un jeton d'identité ; une réponse différente de 2xx fait échouer la tâche.
- **`dbt_build`** crée un environnement Python jetable (les versions de dbt entrent en conflit avec celles d'Airflow dans Composer), copie le projet dbt en local (le montage GCS est lent) et lance `dbt build`.

### 12.2 Déploiement

```powershell
cd terraform
terraform apply -var enable_composer=true
terraform output airflow_uri
```

La création de l'environnement prend 25 à 30 minutes. Terraform envoie aussi le DAG et le projet dbt dans le bucket de Composer.

> 📸 **CAPTURE n°19 à insérer ici** : Environnement Composer dans la console GCP → fichier `screenshots/15_composer_environnement.png`

![Environnement Composer dans la console GCP](screenshots/15_composer_environnement.png)

### 12.3 Exécution

Dans l'interface Airflow : activer le DAG `fitness_pipeline`, puis le déclencher manuellement. Les deux tâches passent au vert (`trigger_ingest` en moins d'une minute, `dbt_build` en 4 à 6 minutes).





## 13. Coûts, sécurité et destruction

| Ressource | Coût |
|---|---|
| Cloud Function, GCS, BigQuery | quelques centimes |
| **Cloud Composer 3 (small)** | **plusieurs centaines de dollars par mois**, facturé à l'heure tant qu'il existe, même au repos |

**Bonnes pratiques appliquées :**

- Composer désactivé par défaut (`enable_composer = false`) : développement et tests sans Composer, activation une seule fois pour la démonstration.
- Aucun secret dans le dépôt ; `terraform.tfvars`, `*.tfstate` et `.env` sont ignorés par Git.
- Fonction privée, comptes de service dédiés, rôles limités au strict nécessaire.

**Après la démonstration**, suppression de Composer uniquement (les données BigQuery sont conservées) :

```powershell
terraform apply -var enable_composer=false
gcloud composer environments list --locations europe-west1   # la liste doit être vide
```

**À la fin du projet**, suppression de toute l'infrastructure (y compris les données) :

```powershell
terraform destroy
```

Le bucket de l'état Terraform n'est pas supprimé : il a été créé à la main et sert de backend.

---

## 14. Difficultés rencontrées et solutions

| Problème | Cause | Solution |
|---|---|---|
| `--dry-run` n'affichait rien | Aucun fichier trouvé : dossier `mock\out` absent ou club mal nommé | Générer les données ; vérifier l'arborescence `<club>\<table>\<date>.csv` et le nom du club |
| `ImportError: cannot import name 'storage'` | Environnement virtuel non activé : les paquets étaient installés dans un autre Python | Réactiver le venv et utiliser `python -m pip install ...` |
| 3 tests `relationships` en échec sur `club_key` | Un `club_code` de `clubs.csv` ne correspondait pas au nom du dossier des données | Corriger `clubs.csv`, puis `dbt seed --full-refresh` et relancer `dbt build` |
| Nouveau fichier ignoré par l'ingestion | Le hash du contenu était déjà connu | Un fichier doit avoir un contenu et un nom de date différents |

**Point important :** corriger le nom d'un dossier dans GCS et renvoyer le même fichier ne fonctionne pas, car son hash est déjà enregistré dans `file_log` et il serait ignoré. Il vaut mieux corriger côté seed.

---

## 15. Pistes d'amélioration

- **CI/CD** : `terraform plan` à chaque pull request, `dbt build` sur un dataset jetable, déploiement au merge (Workload Identity Federation plutôt que des clés JSON).
- **Environnements séparés** : dev et prod avec états, datasets et approbations distincts.
- **Observabilité** : alertes sur l'échec du DAG, sur la fraîcheur de la source et sur les fichiers rejetés.
- **Capteur de fichiers** dans le DAG (attendre l'arrivée des fichiers avant d'ingérer), comme dans un vrai flux SFTP.
- **Vraies données** : remplacer le générateur par les exports Resamania de chaque club.
- **Streaming** : reprendre le même raisonnement en temps réel (Kafka) pour les passages.

---

