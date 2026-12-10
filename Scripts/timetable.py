"""La date de référence des données : aujourd'hui, ou le changement d'horaire s'il approche.

L'horaire annuel change dans la nuit du deuxième samedi de décembre au dimanche (13.12.2026,
12.12.2027). Lignes renumérotées, créées ou supprimées : ATLAS les connaît des mois avant. En
décembre, avant le changement, on prend donc l'horaire qui arrive. Une version de l'app publiée
ces jours-là montre quelques jours d'avance plutôt qu'un an de retard.

Utilisé par lines-from-atlas.py et line-colors.py, qui acceptent tous deux --date AAAA-MM-JJ.
"""
import datetime


def timetable_change(year):
    """Le premier jour de l'horaire `year + 1` : le dimanche qui suit le deuxième samedi de décembre."""
    first = datetime.date(year, 12, 1)
    first_saturday = first + datetime.timedelta(days=(5 - first.weekday()) % 7)
    return first_saturday + datetime.timedelta(days=8)


def reference_date(argument=None, today=None):
    """La date demandée (« 2026-12-13 »), sinon aujourd'hui, sinon le changement d'horaire de décembre."""
    if argument:
        return datetime.date.fromisoformat(argument)
    today = today or datetime.date.today()
    change = timetable_change(today.year)
    return change if today.month == 12 and today < change else today


def timetable_year(date):
    """L'année d'horaire d'une date : le 13.12.2026 est dans l'horaire 2027."""
    return date.year + 1 if date >= timetable_change(date.year) else date.year
