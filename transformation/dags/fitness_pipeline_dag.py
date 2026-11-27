"""DAG @daily : ingest (Cloud Function privée) puis dbt build."""
import os
from datetime import datetime, timedelta

import google.auth.transport.requests
import google.oauth2.id_token
import requests
from airflow import DAG
from airflow.operators.bash import BashOperator
from airflow.operators.python import PythonOperator

# posées par Terraform (env_variables de Composer) : rien en dur
INGEST_FUNCTION_URL = os.environ.get("INGEST_FUNCTION_URL", "")


def trigger_ingest(**_):
    auth_req = google.auth.transport.requests.Request()
    id_token = google.oauth2.id_token.fetch_id_token(auth_req, INGEST_FUNCTION_URL)
    response = requests.post(
        INGEST_FUNCTION_URL,
        headers={"Authorization": f"Bearer {id_token}"},
        timeout=900,
    )
    response.raise_for_status()          # non-2xx = tâche rouge
    print(response.text)


# dbt dans un venv jetable (conflits de versions avec l'Airflow de Composer),
# sur une copie locale du projet (data/ est un montage GCS, lent).
DBT_CMD = """
set -e
python -m venv /tmp/dbt_venv
/tmp/dbt_venv/bin/pip install --quiet "dbt-bigquery~=1.9"
rm -rf /tmp/dbt && cp -r /home/airflow/gcs/data/dbt /tmp/dbt && cd /tmp/dbt
/tmp/dbt_venv/bin/dbt build --profiles-dir . --project-dir . \
  --target-path /tmp/dbt_target --log-path /tmp/dbt_logs
"""

with DAG(
    dag_id="fitness_pipeline",
    start_date=datetime(2026, 1, 1),
    schedule="@daily",
    catchup=False,
    default_args={"retries": 1, "retry_delay": timedelta(minutes=5)},
    tags=["fitness", "capstone"],
) as dag:
    trigger_ingest_task = PythonOperator(task_id="trigger_ingest", python_callable=trigger_ingest)
    dbt_build_task = BashOperator(task_id="dbt_build", bash_command=DBT_CMD)

    trigger_ingest_task >> dbt_build_task
