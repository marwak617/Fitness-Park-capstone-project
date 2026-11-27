"""Cloud Function HTTP : CSV Fitness Park (GCS) -> BigQuery landing.

  GET ?club=sale&max_files=1     petit périmètre pour tester
  python main.py --dry-run --src ../mock/out --club sale     test local, sans cloud
"""
import argparse
import hashlib
import io
import os
import sys
from datetime import datetime, timezone

import file_detect as fd

try:
    import functions_framework
    http = functions_framework.http
except ImportError:                      # exécution locale
    def http(f):
        return f

PROJECT = os.environ.get("PROJECT_ID")
RAW_BUCKET = os.environ.get("RAW_BUCKET")
LANDING = os.environ.get("LANDING_DATASET", "fitness_landing")
MONITORING = os.environ.get("MONITORING_DATASET", "monitoring")
TABLES = fd.load_tables()


def check_file(name, data):
    """-> (table, club, errors)"""
    club, type_from_path = fd.parse_name(name)
    if club is None:
        return None, None, ["chemin attendu: <club>/<table>/<date>.csv"]
    header = fd.read_header(data)
    table = fd.detect_type(type_from_path, header, TABLES)
    if table is None:
        return None, club, ["type de fichier inconnu"]
    return table, club, fd.validate_columns(header, TABLES[table]["columns"])


def _known_hashes(bq):
    sql = (f"SELECT DISTINCT file_hash FROM `{PROJECT}.{MONITORING}.file_log` "
           "WHERE status IN ('CHARGE','REJETE')")
    return {r.file_hash for r in bq.query(sql).result()}


def _log(bq, name, club, table, status, message="", rows=0, file_hash=""):
    row = {"file_hash": file_hash, "file_name": name, "club_code": club,
           "table_name": table, "status": status, "message": message[:1000],
           "rows_loaded": rows,
           "processed_at": datetime.now(timezone.utc).isoformat()}
    errs = bq.insert_rows_json(f"{PROJECT}.{MONITORING}.file_log", [row])
    if errs:
        print("erreur file_log:", errs)


def _load(bq, table, data, club, name, file_hash):
    import pandas as pd
    from google.cloud import bigquery
    cols = TABLES[table]["columns"]
    df = pd.read_csv(io.BytesIO(data), dtype=str, encoding="utf-8-sig",
                     keep_default_na=False)[cols]
    df = df.replace({"": None})
    df["club_code"], df["source_file"], df["file_hash"] = club, name, file_hash
    df["loaded_at"] = pd.Timestamp.now(tz="UTC")
    schema = [bigquery.SchemaField(c, "STRING")
              for c in cols + ["club_code", "source_file", "file_hash"]]
    schema.append(bigquery.SchemaField("loaded_at", "TIMESTAMP"))
    cfg = bigquery.LoadJobConfig(schema=schema, write_disposition="WRITE_APPEND")
    bq.load_table_from_dataframe(df, f"{PROJECT}.{LANDING}.{table}", job_config=cfg).result()
    return len(df)


def run(club=None, max_files=1000):
    from google.cloud import bigquery, storage
    bq = bigquery.Client(project=PROJECT)
    known = _known_hashes(bq)
    summary = {"charges": 0, "rejetes": 0, "ignores": 0, "erreurs": 0, "rows": 0}
    blobs = storage.Client().list_blobs(RAW_BUCKET, prefix=f"{club}/" if club else None)
    seen = 0
    for blob in blobs:
        if not blob.name.endswith(".csv"):
            continue
        if seen >= max_files:
            break
        data = blob.download_as_bytes()
        file_hash = hashlib.sha256(data).hexdigest()
        if file_hash in known:                       # déjà traité -> aucun travail
            summary["ignores"] += 1
            continue
        seen += 1
        table, c, errors = check_file(blob.name, data)
        if errors:
            _log(bq, blob.name, c, table, "REJETE", "; ".join(errors), 0, file_hash)
            summary["rejetes"] += 1
            continue
        try:
            n = _load(bq, table, data, c, blob.name, file_hash)
            _log(bq, blob.name, c, table, "CHARGE", "", n, file_hash)
            summary["charges"] += 1
            summary["rows"] += n
        except Exception as exc:                     # noqa: BLE001
            _log(bq, blob.name, c, table, "ERREUR", str(exc), 0, file_hash)
            summary["erreurs"] += 1
    return {"status": "ok", **summary}


@http
def ingest(request):
    club = request.args.get("club")
    max_files = int(request.args.get("max_files", 1000))
    return run(club, max_files)


def _dry_run(src, club, max_files):
    n = 0
    for root, _, files in os.walk(src):
        for f in sorted(files):
            path = os.path.join(root, f)
            rel = os.path.relpath(path, src).replace(os.sep, "/")
            if not rel.endswith(".csv") or (club and not rel.startswith(f"{club}/")):
                continue
            if n >= max_files:
                return
            n += 1
            with open(path, "rb") as fh:
                data = fh.read()
            table, c, errors = check_file(rel, data)
            rows = data.count(b"\n") - 1
            print(f"{'REJETE' if errors else 'OK    '} {rel} -> {table} ({rows} lignes) {errors or ''}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--src", default="../mock/out")
    ap.add_argument("--club")
    ap.add_argument("--max-files", type=int, default=1000)
    a = ap.parse_args()
    if a.dry_run:
        _dry_run(a.src, a.club, a.max_files)
    else:
        print(run(a.club, a.max_files))
        sys.exit(0)
