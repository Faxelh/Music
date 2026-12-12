#!/usr/bin/env python3
"""Fabrique la source SideStore / AltStore (source.json) avec une vraie fiche :
description complète, nouveautés de la version, et actualité « Quoi de neuf ».

Utilisation (dans le workflow, après la publication de l'IPA) :
    python3 scripts/sidestore_source.py VERSION BUILD DATE TAILLE URL_IPA URL_ICONE > maj/source.json
La fiche de l'app est dans sidestore.json (à la racine du dépôt) ; les nouveautés viennent
de l'historique affiché dans l'app (android/app/src/main/assets/historique.json).
"""
import json
import sys


def main():
    version, build, date, size, ipa_url, icon_url = sys.argv[1:7]
    with open("sidestore.json", encoding="utf-8") as handle:
        app = json.load(handle)
    try:
        with open("android/app/src/main/assets/historique.json", encoding="utf-8") as handle:
            history = json.load(handle)
    except (OSError, ValueError):
        history = []

    # Nouveautés de cette version : les trois dernières entrées de l'historique.
    lines = []
    for entry in history[:3]:
        lines.append("• " + entry.get("titre", ""))
        for item in entry.get("items", []):
            lines.append("  – " + item.get("texte", ""))
    whats_new = "\n".join(lines) or "Améliorations et corrections."

    news = []
    if history:
        latest = history[0]
        news.append({
            "title": latest.get("titre", "Nouvelle version"),
            "identifier": "%s-%s" % (app["bundleIdentifier"], build),
            "caption": (latest.get("items") or [{}])[0].get("texte", "")[:300],
            "date": date,
            "tintColor": app["tintColor"],
            "appID": app["bundleIdentifier"],
            "notify": False,
        })

    source = {
        "name": app["name"],
        "identifier": app["bundleIdentifier"] + ".source",
        "subtitle": app["subtitle"],
        "description": app["description"],
        "iconURL": icon_url,
        "tintColor": app["tintColor"],
        "apps": [{
            "name": app["name"],
            "bundleIdentifier": app["bundleIdentifier"],
            "developerName": app["developerName"],
            "subtitle": app["subtitle"],
            "localizedDescription": app["description"],
            "iconURL": icon_url,
            "tintColor": app["tintColor"],
            "category": app.get("category", "entertainment"),
            "versions": [{
                "version": version,
                "buildVersion": build,
                "date": date,
                "localizedDescription": whats_new,
                "downloadURL": ipa_url,
                "size": int(size),
                "minOSVersion": "16.0",
            }],
            # Ancien format, encore lu par certaines versions de SideStore / AltStore.
            "version": version,
            "versionDate": date,
            "versionDescription": whats_new,
            "downloadURL": ipa_url,
            "size": int(size),
        }],
        "news": news,
    }
    sys.stdout.reconfigure(encoding="utf-8")
    json.dump(source, sys.stdout, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
