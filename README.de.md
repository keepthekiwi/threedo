# ThreeDo

**Drei Dinge am Tag, mit Absicht.**

[Webseite](https://keepthekiwi.github.io/threedo/?lang=de) | [Download](https://github.com/keepthekiwi/threedo/releases/latest) | [English](README.md)

Die meisten haben viel zu viele Todos. Es reicht, sich auf drei zu konzentrieren. ThreeDo ist keine Todo-Liste, sondern ein kleines Fokus-Tool für den Mac: Du wählst drei Dinge für heute, und das ist der Tag.

<img src="docs/img/projekte-ruhe-de.webp" width="340" alt="ThreeDo aufgeklappt: ein Todo erledigt, zwei offen, ein Zusatz"> <img src="docs/img/finale-de.webp" width="340" alt="Animation: Kleine Dreiecke bauen ein großes">

## Die Regel

- Du planst drei Todos am Tag. Keine Einstellung hebt diese Grenze auf.
- Eins erledigt? Dann ist Platz für genau ein neues. Es steht als Zusatz darunter.
- Um Mitternacht beginnt die Liste leer, nur was im Fokus ist, bleibt stehen. Was sonst offen blieb, wartet unter „Vortage“.

## Was es kann

- **Dreiecke oben am Bildschirm**, neben der Kamera: Ein grauer Rahmen ist noch frei, ein blauer ist offen, grün gefüllt ist erledigt. Fährst du mit der Maus hin, klappt die Liste auf. Klick auf den Kreis hakt ab, Klick auf den Text bearbeitet, Ziehen sortiert um.
- **Untertodos:** Jedes der drei kann bis zu drei kleine Schritte haben. Fahr über das Todo und klick auf das kleine Dreieck rechts. Zu sehen sind sie nur, solange die Maus dort ist, jeder Schritt ist eine Seite seines Dreiecks, pink für offen, grün für erledigt. Ziehen sortiert auch sie um. In den Einstellungen abschaltbar.
- **Fokus:** Ein Rechtsklick auf den Kreis färbt ihn lila, ein zweiter heftet das Todo unter die Dreiecke, ein dritter schaltet den Fokus wieder aus. Das geht auch beim Dreieck eines Untertodos. Was im Fokus ist, steht am nächsten Tag wieder in der Liste. Erledigte Untertodos kommen nicht mit, dort ist dann Platz für neue.
- **„Fokus?“:** Nach 45 bis 90 Minuten schaut ThreeDo nach. Ist eins der drei noch offen und hast du seit dem letzten Mal nichts abgehakt, fragt es. Klickst du die Frage weg, schaut es nach 40 bis 60 Minuten wieder nach. Die Zeiten kannst du ändern oder die Frage abschalten.
- **Rückblick:** die letzten sieben Tage als Liste, oder Woche, Monat, Quartal und Jahr als Dreiecke. Später Erledigtes kannst du nachtragen, es wird lila.
- **Projekte & Next:** eine Liste für das, was als Nächstes kommt. Die Projekte selbst hakt man nicht ab. Jedes Projekt kann bis zu drei Untertodos haben, sie funktionieren wie oben. Bis zu drei Projekte lassen sich mit Rechtsklick markieren: Sie werden lila, rücken nach oben und stehen an jedem neuen Tag auf deinen freien Todo-Plätzen.
- **Themen-Widgets:** Das (+) neben dem Zahnrad legt ein eigenes Widget für ein Thema an. Gib ihm eine Überschrift und trag Projekte ein. Sie sehen aus wie unter „Projekte & Next“, kommen aber nicht auf deine Todo-Plätze. Ab dem sechsten Projekt zeigt das Widget nur die ersten fünf und klappt auf, wenn du mit der Maus darauf stehst, ab dem elften kannst du rollen. Es gibt höchstens drei, in den Einstellungen einzeln abschaltbar.
- **Zuletzt gelöscht:** Gelöschte Todos, Untertodos, Projekte und Themen lassen sich 30 Tage lang zurückholen, per Rechtsklick auf ein Widget oder in den Einstellungen.
- **Töne** beim Abhaken, mit Finale, wenn alle drei geschafft sind. In den Einstellungen wählst du einen von fünf Klängen oder schaltest sie ab. Sie sind so laut wie die Warntöne deines Mac.
- **Zwei weitere Schreibtisch-Widgets** für deine Todos und die Dreiecke, verschiebbar und abschaltbar.
- **Fragen** über der leeren Liste helfen beim Auswählen. Du kannst eigene ergänzen und jede entfernen.
- **Englisch und Deutsch**, umschaltbar in den Einstellungen. Beim ersten Start ist es Englisch.

## Voraussetzungen

- Ein Mac mit macOS 14 (Sonoma) oder neuer. Getestet auf macOS 27 mit Apple-Chip.
- Der Download enthält auch eine Fassung für Intel-Macs. Sie ist nicht getestet.
- Zum Selberbauen: Xcode 26 oder neuer (Swift 6.2). Xcode 26.0 läuft ab macOS 15.6, neuere Fassungen brauchen ein neueres macOS.

## Installieren

1. `ThreeDo.zip` aus der [neuesten Version](https://github.com/keepthekiwi/threedo/releases/latest) laden, entpacken und ThreeDo in den Ordner „Programme“ ziehen.
2. Öffnen. macOS meldet, dass es die App nicht prüfen kann. Klick auf „Fertig“.
3. Innerhalb etwa einer Stunde in den Systemeinstellungen „Datenschutz & Sicherheit“ öffnen, nach unten scrollen und „Dennoch öffnen“ klicken. Bestätigen und das Anmeldepasswort eingeben. Das ist nur einmal je Version nötig.

Die Warnung kommt, weil ThreeDo keine Apple-Entwicklerkennung (Developer ID) hat und nicht von Apple notarisiert ist. Dafür bräuchte es ein bezahltes Entwicklerkonto. Öffne es nur, wenn du der Quelle vertraust, oder bau es selbst:

```bash
git clone https://github.com/keepthekiwi/threedo.git
cd threedo
scripts/install.sh
```

`scripts/uninstall.sh` entfernt die selbst gebaute App wieder. Deine Todos bleiben.

Nach einem Update fragt macOS vielleicht, ob ThreeDo auf Daten anderer Apps zugreifen darf. Gemeint sind seine eigenen Daten aus der Version davor, also „Erlauben“ wählen, wenn du der installierten Fassung vertraust.

## Datenschutz

ThreeDo läuft in der macOS-Sandbox ohne weitere Berechtigung: kein Netzwerk, kein Zugriff auf deine anderen Dateien. Es gibt kein Konto, kein Tracking und keine Update-Abfrage. Todos und Projekte sind, auch 30 Tage nach dem Löschen, lesbare JSON-Dateien in `~/Library/Containers/local.threedo/Data/Library/Application Support/ThreeDo/`. Kann ThreeDo eine davon nicht lesen, beginnt es leer und lässt die alte Datei mit „defekt“ im Namen daneben liegen. Die Einstellungen liegen im selben Container. Um alle Daten zu entfernen, beende ThreeDo und lösche den Ordner `~/Library/Containers/local.threedo`.

## Für Entwickler

Swift und AppKit, keine Abhängigkeiten. `scripts/check.sh` prüft alles: Regeln, Bedienung, Sandbox, Speicher, Speicherlecks und Rechenzeit. Dabei übernimmt eine Testfassung kurz die Tastatur. Die Kommentare im Code und die Ausgaben der Prüfung sind deutsch.

## Danke sagen

ThreeDo kostet nichts, und du bist mir nichts schuldig. Wenn es deine Tage etwas ruhiger macht und du magst, kannst du mir über PayPal [einen Kaffee spendieren](https://paypal.me/keepthekiwi). Auch über einen Stern hier auf GitHub freue ich mich. Die App ist für alle gleich. Es ist ein persönliches Dankeschön.

## Lizenz

Copyright (C) 2026 keepthekiwi

[GPL-3.0](LICENSE). Du darfst ThreeDo nutzen, ansehen, ändern und weitergeben. Gibst du es weiter, verändert oder nicht, muss der Quellcode unter derselben Lizenz verfügbar sein. Es gibt keine Gewährleistung, soweit das Gesetz es zulässt.
