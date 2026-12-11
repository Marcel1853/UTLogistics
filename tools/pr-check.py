#!/usr/bin/env python3
"""Grundprüfungen ohne Factorio: Lua-Syntax, JSON, Übersetzungen, Changelog, README, Version.

Läuft auf GitHub bei jedem Pull-Request (.github/workflows/pr-check.yml) und lokal: tools/pr-check.py
Fehler → Exit 1. Warnungen halten nichts auf. Mit BASE=<Commit> wird auch geprüft, ob sich die Version ändert.
"""
import json
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(ROOT)
ON_GITHUB = os.environ.get("GITHUB_ACTIONS") == "true"
README_LIMIT = 35000  # Grenze der Beschreibung auf dem Mod-Portal
OWN_LANGUAGES = ("de", "en")  # Pflicht; die übrigen Sprachen darf Marcel nachziehen
CATEGORIES = {"Major Features", "Features", "Minor Features", "Graphics", "Sounds", "Optimizations", "Balancing",
              "Combat Balancing", "Circuit Network", "Changes", "Bugfixes", "Modding", "Scripting", "Gui", "Control",
              "Translation", "Debug", "Ease of use", "Info", "Locale", "Compatibility"}

results = []  # (Name, Fehler, Warnungen)
errors, warnings = [], []


def escape(text):
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def report(kind, text, file=None, line=None):
    (errors if kind == "error" else warnings).append((f"{file}:{line or 1}: " if file else "") + text)
    if ON_GITHUB:
        place = f" file={escape(file)},line={line or 1}" if file else ""
        print(f"::{kind}{place}::{escape(text)}")
    else:
        print(("FEHLER  " if kind == "error" else "Warnung ") + (errors if kind == "error" else warnings)[-1])


def tracked(*patterns):
    out = subprocess.run(["git", "ls-files", "-z", "--", *patterns], capture_output=True, text=True, check=True).stdout
    return [f for f in out.split("\0") if f and os.path.isfile(f)]


def check_lua():
    luac = shutil.which("luac5.2") or shutil.which("luac")
    if not luac:
        report("warning", "luac5.2 fehlt, Lua-Syntax nicht geprüft")
        return
    for file in tracked("*.lua"):
        run = subprocess.run([luac, "-p", "--", file], capture_output=True, text=True)
        if run.returncode:
            found = re.search(r":(\d+): (.*)", run.stderr)
            report("error", "Lua-Syntax: " + (found.group(2) if found else run.stderr.strip()), file,
                   int(found.group(1)) if found else 1)


def check_json():
    for file in tracked("*.json"):
        if file.startswith(".vscode/"):
            continue  # VS Code erlaubt dort Kommentare
        try:
            with open(file, encoding="utf-8") as handle:
                json.load(handle)
        except ValueError as problem:
            report("error", f"JSON ungültig: {problem}", file, getattr(problem, "lineno", 1))


def read_locale(file):
    entries, section = {}, ""
    with open(file, encoding="utf-8") as handle:
        for number, line in enumerate(handle, 1):
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip()[0] in ";#":
                continue
            if re.match(r"^\[[^\]=]+\]\s*$", line):
                section = line.strip()[1:-1]
                continue
            key, found, value = line.partition("=")
            if not found:
                report("error", f"Zeile ohne „=“: {line[:60]}", file, number)
                continue
            name = f"[{section}] {key}"
            if name in entries:
                report("error", f"Schlüssel doppelt: {name}", file, number)
            entries[name] = (number, value)
    return entries


def placeholders(text):
    return sorted(set(re.findall(r"__\d+__|__[A-Z_]+__[\w-]+?__", text)))


def check_locale():
    folders = sorted({os.path.dirname(os.path.dirname(f)) for f in tracked("*.cfg") if "/en/" in f})
    for folder in folders:
        files = {}
        for file in tracked(folder + "/*.cfg"):
            files.setdefault(file[len(folder) + 1:].split("/")[0], []).append(file)
        texts = {lang: {k: (f, *v) for f in found for k, v in read_locale(f).items()} for lang, found in files.items()}
        english = texts["en"]
        for lang, entries in sorted(texts.items()):
            if lang == "en":
                continue
            kind = "error" if lang in OWN_LANGUAGES else "warning"
            for key, (file, number, _) in entries.items():
                if key not in english:
                    report("error", f"Schlüssel fehlt auf Englisch: {key}", file, number)
            missing = [key for key in english if key not in entries]
            for key in missing[:10]:
                report(kind, f"Text fehlt in „{lang}“: {key}", files[lang][0])
            if len(missing) > 10:
                report(kind, f"… und {len(missing) - 10} weitere Texte in „{lang}“", files[lang][0])
            for key, (file, number, value) in entries.items():
                if key in english and placeholders(value) != placeholders(english[key][2]):
                    report("error", f"Platzhalter anders als auf Englisch: {key}", file, number)


def version_tuple(text):
    return tuple(int(part) for part in text.split("."))


def check_changelog():
    file, seen, previous, expect = "changelog.txt", set(), None, None
    with open(file, encoding="utf-8") as handle:
        lines = handle.read().split("\n")
    for number, line in enumerate(lines, 1):
        if "\t" in line:
            report("error", "Tabulator: Factorio liest das Changelog dann nicht", file, number)
        elif line and line != line.rstrip():
            report("error", "Leerzeichen am Zeilenende", file, number)
        elif line.startswith("---"):
            if len(line) != 99:
                report("error", f"Trennlinie hat {len(line)} statt 99 Striche", file, number)
            expect = "version"
        elif expect == "version":
            found = re.fullmatch(r"Version: (\d+\.\d+\.\d+)", line)
            if not found:
                report("error", "nach der Trennlinie muss „Version: x.y.z“ stehen", file, number)
            else:
                version = version_tuple(found.group(1))
                if version in seen:
                    report("error", f"Version {found.group(1)} steht doppelt", file, number)
                if previous and version >= previous:
                    report("error", "neuere Versionen gehören nach oben", file, number)
                seen.add(version)
                previous = version
            expect = None
        elif not line or line.startswith("Date: "):
            continue
        elif re.fullmatch(r"  \S.*:", line):
            if line.strip()[:-1] not in CATEGORIES:
                report("warning", f"keine Standardkategorie: {line.strip()}", file, number)
        elif not re.match(r"    (- |  )\S", line):
            report("error", "Einträge beginnen mit vier Leerzeichen und „- “", file, number)
    with open("info.json", encoding="utf-8") as handle:
        version = json.load(handle)["version"]
    if version_tuple(version) not in seen:
        report("error", f"kein Abschnitt für die Version {version} aus info.json", file)


def check_readme():
    for file in ("README.md", "README-de.md"):
        with open(file, encoding="utf-8") as handle:
            size = len(handle.read())
        if size > README_LIMIT:
            report("error", f"{size} Zeichen, das Mod-Portal erlaubt {README_LIMIT}", file)


def check_version():
    base = os.environ.get("BASE")
    if not base:
        return
    old = subprocess.run(["git", "show", f"{base}:info.json"], capture_output=True, text=True)
    if old.returncode:
        report("warning", "Ausgangsstand nicht gefunden, Version nicht verglichen")
        return
    with open("info.json", encoding="utf-8") as handle:
        before, now = json.loads(old.stdout)["version"], json.load(handle)["version"]
    if before != now:
        report("warning", f"Version geändert: {before} → {now}. Nach dem Merge auf main veröffentlicht GitHub sie "
               "automatisch auf dem Mod-Portal.", "info.json")


def main():
    checks = (("Lua-Syntax", check_lua), ("JSON-Dateien", check_json), ("Übersetzungen", check_locale),
              ("Changelog", check_changelog), ("README-Länge", check_readme), ("Version", check_version))
    for name, check in checks:
        errors.clear()
        warnings.clear()
        check()
        results.append((name, list(errors), list(warnings)))
    rows = ["| Prüfung | Ergebnis |", "|---|---|"]
    for name, bad, hints in results:
        state = f"❌ {len(bad)} Fehler" if bad else f"⚠️ {len(hints)} Hinweise" if hints else "✅ in Ordnung"
        rows.append(f"| {name} | {state} |")
        print(f"{name}: {len(bad)} Fehler, {len(hints)} Hinweise")
    details = [f"- {'❌' if bad else '⚠️'} {text}" for _, b, h in results for bad, texts in ((True, b), (False, h)) for text in texts]
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as handle:
            handle.write("## Grundprüfungen\n\n" + "\n".join(rows) + "\n\n" + "\n".join(details[:60]) + "\n")
    return 1 if any(bad for _, bad, _ in results) else 0


sys.exit(main())
