"""Writes the seed of Belgian public holidays and school days off (holidays package).

Run from the repository root (the package computes the holidays from rules):
    uv run --with holidays python scripts/belgian_calendar.py
"""

import csv

import holidays

YEARS = range(2026, 2041)
SEED = "sncb_dbt/seeds/belgian_calendar.csv"

public = holidays.BE(years=YEARS, language="fr")
school = {
    community: holidays.BE(
        years=YEARS, subdiv=community, categories=("school",), language="fr"
    )
    for community in ("French", "Flemish")
}

with open(SEED, "w", newline="", encoding="utf-8") as f:
    writer = csv.writer(f)
    writer.writerow(["jour", "nom_ferie", "conge_scolaire_fr", "conge_scolaire_nl"])
    for day in sorted(set(public) | set(school["French"]) | set(school["Flemish"])):
        writer.writerow(
            [
                day.isoformat(),
                public.get(day, ""),
                day in school["French"],
                day in school["Flemish"],
            ]
        )
