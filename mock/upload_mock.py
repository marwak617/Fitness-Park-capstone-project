"""Dépose mock/out/<club>/<table>/<date>.csv dans le bucket landing (simule le SFTP)."""
import argparse
import os

from google.cloud import storage

ap = argparse.ArgumentParser()
ap.add_argument("--bucket", required=True, help="ex: <project>-fitness-landing-raw")
ap.add_argument("--src", default=os.path.join(os.path.dirname(__file__), "out"))
a = ap.parse_args()

bucket = storage.Client().bucket(a.bucket)
n = 0
for root, _, files in os.walk(a.src):
    for f in files:
        path = os.path.join(root, f)
        rel = os.path.relpath(path, a.src).replace(os.sep, "/")
        bucket.blob(rel).upload_from_filename(path)
        n += 1
print(f"{n} fichiers déposés dans gs://{a.bucket}")
