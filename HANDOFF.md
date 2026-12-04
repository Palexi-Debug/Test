# Übergabe – Branch `macos`

Dieser Branch enthält nur die native macOS-App (`macos-swift/`, SwiftUI), den Workflow `.github/workflows/macos.yml`,
`LICENSE`, `README.md` und diese Datei. Die Flutter-Ordner wurden am 2026-11-29 entfernt; sie liegen weiter auf `main`
(und auf `windows`, das weiter Flutter bleibt).

Gebaut wird NUR per GitHub Actions (kein lokaler Swift-Compiler; CI ist der Compiler). Release-Tag `macos-N` (N = Commit-Anzahl),
Datei `Schulportal-macOS-buildN.zip`. Ad-hoc signiert, universal (arm64 + x86_64), macOS 13+.

## Stand 2026-11-29 (ungebaut, ungetestet)
- Datenschicht aus der iOS-App übernommen (`Models`, `Parsers`, `PortalClient`, `Crypto`, `Extras`, `LearnParsers`). Keine Widget-/UIKit-Teile.
- Seitenleiste: Heute, Stundenplan, Vertretungen, Nachrichten (lesen), Termine, Unterricht (Hausaufgaben/Lerngruppen/Klausuren), Einstellungen.
- **Bearbeitbare Startseite** (`Dashboard.swift`): Kacheln Jetzt, Heutige Stunden, Vertretungen heute, Nächste Termine, Hausaufgaben,
  Klausuren, Nachrichten, Woche. Größe je Kachel Breite×Höhe (1–4), Raster mit 2/3/4 Spalten je Fensterbreite, Platzierung "höchste freie Stelle".
  "Bearbeiten": grüne Umrandung, Ziehen zum Sortieren, Pfeile, B/H ±, Eck-Griff zum Größenziehen mit Vorschau, Ausblenden/Einblenden, Zurücksetzen.
  Gespeichert in UserDefaults (`dashboard.tiles.v1`).
- Stundenplan: Wochenraster (Mein Plan/Alle), Vertretungen eingesetzt, Entfall abgedunkelt, "Als Bild teilen" (Speichern oder Zwischenablage, `ImageRenderer`, 3-fach).
- Erinnerungen (`Reminders.swift`): lokale Mitteilungen am Vortag 16 Uhr und am Tag 6 Uhr für Klausuren und Termine mit Klausur/Arbeit/Test/Prüfung …;
  Schalter "auch normale Termine". Wird bei jeder Aktualisierung neu geplant (keine Hintergrund-Aufgabe).
- Einstellungen: Akzentfarbe, Hell/Dunkel/System, Animationen (Aus/Dezent/Lebendig), Vertretungen im Plan, Entfall abdunkeln, Erinnerungen,
  App-Sperre (Touch ID/Passwort), Update-Suche (Tag `macos-`, öffnet die Release-Seite), Fehler melden.
- Schlüsselbund: klassischer macOS-Schlüsselbund; schlägt er fehl, bleiben die Zugangsdaten nur bis zum App-Ende im Speicher.
- Aktualisierung: beim Aktivieren der App, alle 15 Min. und per ⌘R.

## Nicht enthalten (gegenüber main)
- Kein Uhren-Sync (Wear OS/Garmin) – bewusst.
- Kein Desktop-Widget, kein Nachrichten-Antworten, keine Hintergrund-Erinnerungen bei geschlossener App.

## Risiken beim ersten Build / Test
- Erster CI-Lauf kann Compilerfehler zeigen (nie kompiliert). Verdächtig: `Dashboard.swift` (DropDelegate, Overlays), `Sections.swift` (`ImageRenderer`), `Theme.swift` (`glassEffect` nur mit macOS-26-SDK).
- Gatekeeper: Zip entpacken, App nach Programme, beim ersten Start Rechtsklick → Öffnen (oder `xattr -dr com.apple.quarantine`).
- Mitteilungen: ad-hoc signierte Apps brauchen evtl. die Freigabe in den Systemeinstellungen.
- UA-String in `PortalClient` ist wie auf iOS (iPhone) – Parser sind damit auf iOS bestätigt.

## Offen
- Erst bauen und testen, dann: Nachrichten antworten, Hintergrund-Aktualisierung (LaunchAgent/Login-Item), Menüleisten-Item, Desktop-Widget.

## Stand 2026-12-03: Startseite wie auf Android (ungebaut, ungetestet)
- `Dashboard.swift`: neues "Startseite anpassen" (Regler-Symbol oben): Spalten automatisch oder 1–7, Zeilenhöhe flach/mittel/hoch, Stil bunt/einfarbig, Ecken eckig/rund/sehr rund, Begrüßung an/aus. Alles in UserDefaults (`dashboard.*`) im `DashboardLayout`.
- Pro Kachel ein Bearbeiten-Sheet (`TileEditSheet`): eigener Name, Breite 1–7, Höhe 1–4, Farbpalette (Auto = Standardfarbe pro Kachel), sichtbar, verschieben.
- Größe ziehen: Kachel folgt live dem Finger/der Maus, andere Kacheln ordnen sich neu (`place(cols:resizing:)`), Chip mit Größe (z. B. 3 × 2).
- Begrüßung (Guten Morgen/Tag/Abend) plus Datum statt nur Datum. Kein Benutzername, weil `AppModel` keinen hat.
- Risiko beim Build: `Dashboard.swift` komplett neu zusammengesetzt (Sheets mit NavigationStack/Form, Bindings auf `layout`).

## Stand 2026-12-04: Feste Kachel-Positionen, Resize-Griff, Stundenplan, Widget (ungebaut, ungetestet)
- Startseite wie auf iOS: gespeicherte Positionen je Spaltenzahl, nichts verschiebt sich von allein, Kacheln frei ziehen (Platzhalter zeigt Ziel), Resize-Griff mit 72×72 pt Trefferfläche, Stift-Knopf für Name/Farbe/Größe.
- Stundenplan: neues Zeitraster (`Timetable.swift`, gleiche Bausteine wie iOS) mit Woche/Tag-Umschalter, Raster füllt die Fensterhöhe, Pfeiltasten wechseln den Tag, Detail-Sheet, Hover-Effekt. Bild-Export weiter über `WeekGrid`.
- Widget (neu): `Widget/ScheduleWidget.swift` (klein/mittel/groß), `Shared/SharedFeed.swift`, `Sources/WidgetSync.swift`; `project.yml` Target `ScheduleWidget` (Sandbox + App-Gruppe `group.de.palexi.schulportal`), Haupt-App bekommt dieselbe App-Gruppe. `Store.swift` ruft `WidgetSync.push/clear`.
- Unsicher: ad-hoc signierte Apps bekommen auf macOS evtl. keinen App-Gruppen-Ordner, dann zeigt das Widget "App neu starten". Widget erscheint nach dem Start der App in der Widget-Galerie (Rechtsklick auf Desktop > Widgets bearbeiten).
- Kacheln tauschen: auf eine andere Kachel ziehen tauscht beide (orangener Platzhalter zeigt, wohin die andere geht), sonst nächster freier Platz (`swapPlan`).
- Stundenplan-Fehler behoben: überschneidende Stunden liegen nebeneinander (`TimeGrid.lanes`), Stunden lassen sich ausblenden (im Detail: nur diese Stunde / Fach immer; `HiddenLessons` in PlanLogic.swift, Liste in `Appearance.hiddenLessons`, Auge-Knopf in der Leiste öffnet `HiddenLessonsSheet`). Ausgeblendete Stunden fehlen auch in Startseite/Widget, weil sie über `PlanLogic.lessons` laufen.

## Echtes Liquid Glass + schnellere Builds (2026-12-04)
- `GlassCard` nutzt unter iOS/macOS 26 getöntes `glassEffect` (`Glass.regular.tint`), neue Helfer `GlassContainer` (GlassEffectContainer um die Kacheln), `glassPill` (Tag-Chips), `glassButtons` (.glass/.glassProminent); iOS: Tab-Leiste minimiert beim Scrollen (`MinimizeTabBar`). Leisten/Sidebar werden mit dem Xcode-26-SDK vom System als Liquid Glass gezeichnet. Unter 26 bleibt der Material-Fallback.
- CI: `DEBUG_INFORMATION_FORMAT=dwarf`, kein Index-Store, SwiftPM-Cache; macOS-Testläufe (workflow_dispatch) nur arm64, Releases universal.
