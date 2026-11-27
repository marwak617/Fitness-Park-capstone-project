# Capstone Fitness Park : Collect, Land, Transform

Même architecture que le capstone e-commerce, avec des CSV Fitness Park (13 clubs) comme source.

    mock/out/<club>/<table>/<date>.csv ──► GCS fitness-landing-raw
                                              │  Cloud Run function ingest-fitness-files
                                              ▼  (hash fichier, validation schéma, APPEND)
                                    BigQuery fitness_landing.*  +  monitoring.file_log
                                              │  Composer : trigger_ingest >> dbt_build
                                              ▼
              fitness_curated ─► fitness_snapshots (SCD2) ─► fitness_marts (dims, faits, q1..q5)

## 0. Avant de commencer
- Édite `transformation/dbt/seeds/clubs.csv` (13 clubs ; `club_code` = nom des dossiers).
- Bucket du state, une fois, à la main :

      gcloud storage buckets create gs://<project>-tfstate --location=<region> --uniform-bucket-level-access
      gcloud storage buckets update gs://<project>-tfstate --versioning

## 1. Données
    pip install pyyaml google-cloud-storage
    python mock/generate_mock.py            # ou tes CSV Mockaroo (voir mock/MOCKAROO.md)

## 2. Tester chaque couche
**2a. Ingestion en local, sans cloud**

    cd ingest && python main.py --dry-run --src ../mock/out --club sale --max-files 7

**2b. Déployer l'infra (sans Composer)**

    cd terraform
    terraform init -backend-config="bucket=<project>-tfstate"
    terraform apply -var project_id=<project>          # enable_composer=false par défaut
    python ../mock/upload_mock.py --bucket <project>-fitness-landing-raw

**2c. Fonction déployée, petit périmètre**

    TOKEN=$(gcloud auth print-identity-token)
    curl -H "Authorization: Bearer $TOKEN" "<ingest_function_url>?club=sale&max_files=7"
    # relance : "charges": 0, "ignores": 7  (le hash évite tout retraitement)

    SELECT club_code, COUNT(*) FROM `fitness_landing.membres` GROUP BY 1;
    SELECT * FROM `monitoring.file_log` ORDER BY processed_at DESC;

**2d. dbt en local**

    export CAPSTONE_PROJECT_ID=<project>
    cd transformation/dbt
    dbt seed --profiles-dir . && dbt build --profiles-dir . --project-dir .
    dbt source freshness --profiles-dir .

**2e. Tout, avec Composer (≈ 25-30 min de création, coûteux)**

    terraform apply -var project_id=<project> -var enable_composer=true

## 3. Démo puis destruction
    terraform destroy -var project_id=<project> -var enable_composer=true
(le bucket du state n'est pas touché)

## Notes
- Windows : si dbt échoue avec `FileNotFoundError`, copie `transformation/dbt` vers `C:\dbt_fitness`.
- `composer_image_version` : alias `composer-3-airflow-2` ; si Google le refuse, mets une version exacte.
- Les 5 questions métier sont des vues dans `fitness_marts` (`q1..q5`).
