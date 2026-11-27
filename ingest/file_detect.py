"""Détection du type de fichier + validation du schéma (remplace le hashes.json)."""
import csv
import io
import os

import yaml


def load_tables(path=None):
    here = os.path.dirname(os.path.abspath(__file__))
    candidates = [path] if path else [
        os.path.join(here, "tables.yaml"),                      # dans la fonction déployée
        os.path.join(here, "..", "config", "tables.yaml"),      # en local
    ]
    for p in candidates:
        if p and os.path.exists(p):
            with open(p, encoding="utf-8") as f:
                return yaml.safe_load(f)["tables"]
    raise FileNotFoundError("tables.yaml introuvable")


def parse_name(blob_name):
    """<club>/<table>/<date>.csv -> (club, table_from_path)."""
    parts = blob_name.split("/")
    if len(parts) >= 3:
        return parts[0], parts[1]
    return None, None


def read_header(data: bytes):
    text = data.decode("utf-8-sig", errors="replace")
    first = next(csv.reader(io.StringIO(text)), [])
    return [c.strip() for c in first]


def detect_type(table_from_path, header, tables):
    if table_from_path in tables:
        return table_from_path
    for name, spec in tables.items():          # repli : reconnaissance par les colonnes
        if set(spec["columns"]) == set(header):
            return name
    return None


def validate_columns(header, expected):
    errors = []
    missing = [c for c in expected if c not in header]
    extra = [c for c in header if c not in expected]
    if missing:
        errors.append(f"colonnes manquantes: {missing}")
    if extra:
        errors.append(f"colonnes en trop: {extra}")
    return errors
