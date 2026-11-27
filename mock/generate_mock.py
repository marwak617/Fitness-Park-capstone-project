"""Générateur de secours (stdlib) : mêmes fichiers que les schémas Mockaroo,
avec cohérence référentielle garantie (abonnement -> membre, facture -> abonnement...).

  python mock/generate_mock.py            -> mock/out/<club>/<table>/<date>.csv
"""
import argparse
import csv
import os
import random
from datetime import date, datetime, time, timedelta

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
TODAY = date(2026, 11, 22)
FORMULES = {1: (12, 199), 2: (12, 279), 3: (12, 349), 4: (1, 249)}
PRENOMS = ["Youssef", "Fatima", "Mohamed", "Salma", "Omar", "Imane", "Hamza", "Khadija",
           "Anas", "Meryem", "Yassine", "Sara", "Mehdi", "Hajar", "Ayoub", "Nada"]
NOMS = ["Benali", "El Amrani", "Alaoui", "Bennani", "Idrissi", "Tazi", "Chraibi", "Lahlou",
        "Berrada", "Fassi", "Skalli", "Mansouri", "Ouazzani", "Cherkaoui", "Kabbaj", "Rifi"]
VILLES = ["Casablanca", "Rabat", "Salé", "Marrakech", "Tanger", "Fès", "Agadir", "Meknès"]


def rd(a, b):
    return a + timedelta(days=random.randint(0, max((b - a).days, 0)))


def write(out, club, table, rows, cols, day):
    d = os.path.join(out, club, table)
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, f"{day}.csv"), "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(cols)
        w.writerows(rows)


def gen_club(club, out, day, tables):
    n_m = random.randint(300, 900)
    m = [(i, random.choice(["M", "Mme"]), random.choice(NOMS), random.choice(PRENOMS),
          rd(date(1960, 1, 1), date(2007, 12, 31)), "", "", random.choice(VILLES),
          rd(date(2022, 1, 1), TODAY)) for i in range(1, n_m + 1)]
    membres = []
    for (i, civ, nom, pre, dn, _, _, ville, di) in m:
        email = f"{pre}.{nom}{i}@example.ma".lower().replace(" ", "")
        tel = f"+2126{random.randint(10000000, 99999999)}"
        st = random.choices(["actif", "inactif", "resilie"], [70, 20, 10])[0]
        membres.append([i, civ, nom, pre, dn, email, tel, ville, di, st])
    write(out, club, "membres", membres, tables["membres"]["columns"], day)

    abos, resil, factures, paiements = [], [], [], []
    fid = pid = rid = 0
    for aid in range(1, int(n_m * 1.1) + 1):
        f = random.choice([1, 2, 3, 4])
        dur, prix = FORMULES[f]
        debut = rd(date(2023, 1, 1), date(2026, 10, 31))
        fin = debut + timedelta(days=30 * dur)
        if random.random() < 0.10:
            statut = "resilie"
            rid += 1
            resil.append([rid, aid, rd(debut, min(fin, TODAY)),
                          random.choice(["demenagement", "prix", "blessure", "insatisfaction"])])
        else:
            statut = "expire" if fin < TODAY else "actif"
        abos.append([aid, random.randint(1, n_m), f, debut, fin, statut,
                     random.choice(["accueil", "web", "parrainage"])])
        for k in range(random.randint(1, 3)):
            fid += 1
            d_f = min(debut + timedelta(days=30 * k), TODAY)
            avoir = random.random() < 0.02
            ttc = round(prix * (-1 if avoir else 1), 2)
            ht = round(ttc / 1.2, 2)
            factures.append([fid, aid, "avoir" if avoir else "facture", d_f, ht,
                             round(ttc - ht, 2), ttc])
            pid += 1
            paiements.append([pid, fid, min(d_f + timedelta(days=random.randint(0, 5)), TODAY),
                              ttc, random.choice(["carte", "especes", "virement", "prelevement"]),
                              "remboursement" if avoir else "paiement",
                              "reussi" if avoir else random.choices(
                                  ["reussi", "echoue", "en_attente"], [92, 5, 3])[0]])
    write(out, club, "abonnements", abos, tables["abonnements"]["columns"], day)
    write(out, club, "resiliations", resil, tables["resiliations"]["columns"], day)
    write(out, club, "factures", factures, tables["factures"]["columns"], day)
    write(out, club, "paiements", paiements, tables["paiements"]["columns"], day)

    passages = []
    for p in range(1, n_m * 12 + 1):
        h = random.randint(6, 21)
        t_in = datetime.combine(TODAY, time(h, random.randint(0, 59)))
        t_out = t_in + timedelta(minutes=random.randint(45, 120))
        passages.append([p, random.randint(1, n_m), rd(date(2025, 1, 1), TODAY),
                         t_in.time(), t_out.time()])
    write(out, club, "passages", passages, tables["passages"]["columns"], day)

    prospects = [[i, random.choice(NOMS), random.choice(PRENOMS), f"prospect{i}@example.ma",
                  f"+2126{random.randint(10000000, 99999999)}",
                  random.choice(["facebook", "instagram", "passage_salle", "site_web"]),
                  rd(date(2025, 1, 1), TODAY),
                  random.choices(["nouveau", "contacte", "converti", "perdu"], [20, 30, 25, 25])[0]]
                 for i in range(1, int(n_m * 0.3) + 1)]
    write(out, club, "prospects", prospects, tables["prospects"]["columns"], day)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(HERE, "out"))
    ap.add_argument("--day", default=TODAY.isoformat())
    ap.add_argument("--clubs", nargs="*")
    a = ap.parse_args()
    random.seed(42)
    with open(os.path.join(HERE, "..", "config", "tables.yaml"), encoding="utf-8") as f:
        tables = yaml.safe_load(f)["tables"]
    with open(os.path.join(HERE, "..", "transformation", "dbt", "seeds", "clubs.csv"),
              encoding="utf-8") as f:
        clubs = [r["club_code"] for r in csv.DictReader(f)]
    for c in (a.clubs or clubs):
        gen_club(c, a.out, a.day, tables)
        print("généré:", c)
