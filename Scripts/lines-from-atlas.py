#!/usr/bin/env python3
"""Régénère tpgNextFunc/Stops Database/Lines.json depuis le registre national (ATLAS).

Deux jeux de données publics, sans clé, sur https://data.opentransportdata.swiss :
- « line-v2 » : toutes les versions des lignes (« full-line.csv ») ;
- « business-organisation-v2 » : celles des transporteurs (« full-business-organisation.csv »).

On garde les versions valables à la date de référence (Scripts/timetable.py) : aujourd'hui, ou en
décembre le changement d'horaire qui arrive. Le 13.12.2026, la ligne tpg A (101 dans ATLAS)
devient 36, E devient 30, G 35 et L 76.

Les adresses des fichiers changent : elles sont relevées sur la page de chaque jeu de données.
À relancer avec les autres scripts (Scripts/update-data.sh), à chaque horaire annuel ou quand une
ligne change :

    python3 Scripts/lines-from-atlas.py [--date AAAA-MM-JJ]
"""
import argparse
import csv
import io
import json
import pathlib
import re
import urllib.request

from timetable import reference_date

SITE = "https://data.opentransportdata.swiss"
OUTPUT = pathlib.Path(__file__).resolve().parent.parent / "tpgNextFunc" / "Stops Database" / "Lines.json"

# Les catégories d'offre gardées. Sans catégorie : des remontées mécaniques (téléskis) ;
# EV : bus de remplacement ; ATZ : ferroutage.
CATEGORIES = {
    "B", "BN", "RUB", "T", "M",
    "S", "SN", "R", "RE", "IR", "IRE", "IC", "ICE", "EC", "TGV", "EN", "RJ", "TER", "PE", "RB", "EXT", "ES",
    "BAT", "FAE", "FUN", "PB", "GB", "SL", "ASC",
}


def fetch(url):
    # Sans User-Agent, le serveur répond 403.
    request = urllib.request.Request(url, headers={"User-Agent": "tpg-next-lines/2.0"})
    with urllib.request.urlopen(request) as response:
        return response.read().decode("utf-8-sig")


def csv_rows(dataset, filename):
    page = fetch(f"{SITE}/de/dataset/{dataset}")
    match = re.search(r'https://[^"]+/download/' + re.escape(filename), page)
    if not match:
        raise SystemExit(f"{filename} introuvable sur la page de {dataset}")
    return list(csv.DictReader(io.StringIO(fetch(match.group(0))), delimiter=";"))


def valid_on(rows, date):
    """Les versions en vigueur le `date` (validFrom et validTo inclus, « 2026-12-13 »)."""
    day = date.isoformat()
    return [row for row in rows if row["validFrom"] <= day <= row["validTo"]]


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--date", help="les lignes valables ce jour-là (AAAA-MM-JJ)")
    date = reference_date(parser.parse_args().date)
    print(f"Lignes au {date:%d.%m.%Y}")
    organisations = {row["sboid"]: row for row in valid_on(csv_rows("business-organisation-v2",
                                                                     "full-business-organisation.csv"), date)}
    lines = []
    used = set()
    for row in valid_on(csv_rows("line-v2", "full-line.csv"), date):
        organisation = organisations.get(row["businessOrganisation"])
        number = (row["number"] or "").strip()
        # « 91-92 » : une concession de zone, pas une ligne (91 et 92 figurent à part).
        if (not organisation or not number or "-" in number or row["status"] != "VALIDATED"
                or row["lineType"] != "ORDERLY" or row["offerCategory"] not in CATEGORIES):
            continue
        used.add(organisation["sboid"])
        lines.append({
            "slnid": row["slnid"],
            "number": number,
            "category": row["offerCategory"],
            "description": " ".join(row["description"].split()),
            "operator": organisation["said"],
        })
    operators = []
    for sboid in used:
        organisation = organisations[sboid]
        operators.append({
            "id": organisation["said"],
            # Le nom affiché, en français.
            "name": organisation["descriptionFr"] or organisation["descriptionDe"],
            "shortName": organisation["abbreviationFr"] or organisation["abbreviationDe"],
            # Le nom allemand est celui qu'OJP 1.0 donnait, et qui indexe `LineColors`.
            "colorName": organisation["descriptionDe"],
            # OJP 2.0 désigne l'exploitant par son numéro d'organisation.
            "ojpRef": f"ojp:{organisation['organisationNumber']}",
        })
    lines.sort(key=lambda line: (line["operator"], line["number"]))
    operators.sort(key=lambda operator: (operator["name"].lower(), operator["id"]))
    before = json.loads(OUTPUT.read_text(encoding="utf-8")) if OUTPUT.exists() else {"lines": []}
    # Un registre qui fond d'un coup trahit un jeu de données incomplet : on ne l'écrit pas.
    if len(lines) < 0.95 * len(before["lines"]):
        raise SystemExit(f"{len(lines)} lignes contre {len(before['lines'])} avant, {OUTPUT.name} conservé")

    # Une entrée par ligne de texte : le diff d'une mise à jour se relit.
    def entries(items):
        return ",\n".join(json.dumps(item, ensure_ascii=False, separators=(",", ":")) for item in items)

    OUTPUT.write_text(f'{{"operators":[\n{entries(operators)}\n],"lines":[\n{entries(lines)}\n]}}\n',
                      encoding="utf-8")
    print(f"{len(lines)} lignes, {len(operators)} transporteurs → {OUTPUT}")


if __name__ == "__main__":
    main()
