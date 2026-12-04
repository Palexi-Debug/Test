# Übergabe – Branch `ios`

Dieser Branch enthält nur die native iOS-App (`ios-swift/`), den Workflow `.github/workflows/ios.yml`,
`LICENSE`, `README.md` und diese Datei. Die Flutter-Ordner (lib, android, packages, assets, fonts) wurden
am 2026-11-28 entfernt; sie liegen weiter auf `main`.

## Stand 2026-11-28
- Tabs: Stundenplan, Vertretungen, Einstellungen (Login per Schulportal-Protokoll, Parser aus der Dart-App portiert).
- Design: "Liquid Glass". `GlassCard` nutzt `glassEffect` mit dem iOS-26-SDK (`#if compiler(>=6.2)` + `#available`),
  sonst `.ultraThinMaterial` mit Lichtkante und Schatten. Pulsierendes `NowBadge` für die laufende Stunde,
  rote Karten für Entfall, blaue für Raumwechsel, orange für sonstige Änderungen.
- Workflow wählt das neueste (Nicht-Beta-)Xcode des Runners; Deployment-Ziel bleibt iOS 16.
- Updater (`Updater.swift`): fragt `/releases` ab, nimmt das neueste Release mit Tag `ios-N` und `.ipa`-Asset.
- Build-Status: nach dem Push in GitHub Actions prüfen (Workflow "iOS App (SwiftUI)").

## Stand 2026-11-28 (später): Basis-Funktionen
- Tabs: Heute, Stundenplan, Vertretungen, Nachrichten, Termine; Einstellungen per Zahnrad auf "Heute" (Sheet).
- Heute: laufende/nächste Stunde mit Fortschritt, heutige Stunden, Vertretungen heute, nächste Termine.
- Termine: Port von `CalendarParser` (kalender.php, Kategorien per Regex, getEvents-JSON), Zeitraum -14 bis +200 Tage.
- Nachrichten (nur lesen): `Crypto.swift` portiert den RSA-Handshake (Public Key -> PKCS#1, `SecKeyCreateEncryptedData`) und AES im
  "Salted__"-Format (MD5-Schlüsselableitung, CommonCrypto). `Extras.swift`: Liste (`a=headers`) und Unterhaltung (`a=read`).
  Der Sitzungsschlüssel gilt pro Login (`PortalClient.cryptoKey`).
- App-Sperre (`AppLock.swift`): Face ID / Touch ID / Gerätecode, sperrt nach 30 s im Hintergrund; Schalter in den Einstellungen.
- Alles ungetestet auf Geräten. Wenn "Nachrichten" einen Fehler zeigt: Text nennt die Stufe (Schlüssel, RSA, Handshake, Nachrichten).

## Stand 2026-11-28 (abends): Unterricht + Widget (ungebaut, ungetestet)
- Tab "Unterricht" (`Learn.swift`): Hausaufgaben (aus `meinunterricht.php`, `tr.printable` mit `.realHomework`, offen/erledigt),
  Lerngruppen (`lerngruppen.php`, `#LGs`) und Klausuren (`#klausuren`). Parser sind Ports aus liblanis; nur lesen.
  Sechs Tabs: iPhone zeigt den sechsten unter "Mehr".
- Widget (`Widget/ScheduleWidget.swift`, Target `ScheduleWidget`): Small, Medium, Sperrbildschirm (rechteckig, Inline). Zeigt Jetzt / Als Nächstes / danach.
  Daten: `WidgetSync.swift` baut wie die Android-App einen Feed (14 Tage, G/U-Woche, eigene Stunden, Vertretungen) und schreibt ihn
  als `feed.json` in die App-Gruppe `group.de.palexi.schulportal` (`Shared/SharedFeed.swift`). Das Widget lädt sich selbst zu jedem Stundenwechsel neu,
  der Feed wird nur beim Öffnen der App aktualisiert (kein Hintergrundabruf).
- Risiko App-Gruppe: Der CI-Build ist unsigniert. Deshalb bettet ein Schritt per `ldid` die Entitlements ein (`continue-on-error`).
  AltStore schreibt die umbenannte Gruppe in `ALTAppGroups` der Info.plist (wird in `SharedStore.groupID` gelesen). Ob das mit
  AltStore/Sideloadly und einer kostenlosen Apple-ID klappt, ist ungetestet. Ohne Gruppe zeigt das Widget einen Hinweis, die Einstellungen ebenfalls.
- Wenn der Build am Widget scheitert: Target `ScheduleWidget` in `project.yml` und der `ldid`-Schritt in `ios.yml` sind die ersten Verdächtigen.

## Noch offen
- Nachrichten schreiben/antworten, Kursmappen-Details, Dateispeicher, Benachrichtigungen im Hintergrund, Widget-Aktualisierung im Hintergrund.
- Aussehen-Einstellungen wie auf Android (Farben, Kachel-Layout) fehlen.
- Alles ungetestet auf Geräten; es gibt keinen lokalen Swift-Compiler (CI ist der Compiler).

## Stand 2026-11-29: Angleichung an main/macOS (ungebaut, ungetestet)
- **Startseite "Heute" ist jetzt bearbeitbar** (`Dashboard.swift`, gleiche Logik wie auf macOS): Kacheln Jetzt, Heutige Stunden, Vertretungen heute, Termine, Hausaufgaben, Klausuren, Nachrichten, Woche.
  Größe Breite×Höhe (1–4), Raster 2/3/4 Spalten je Breite (iPhone 2, iPad bis 4). "Bearbeiten": grüne Umrandung, gedrückt halten + ziehen zum Sortieren,
  Menü ⋯ (vor/zurück, breiter/schmaler, höher/niedriger, ausblenden), grünes Eck-Symbol zum Größenziehen mit Vorschau, Zurücksetzen. Gespeichert in UserDefaults (`dashboard.tiles.v1`).
- **Aussehen** (`Appearance.swift`): Akzentfarbe, System/Hell/Dunkel, Animationen (Aus/Dezent/Lebendig), Vertretungen im Plan, Entfall abdunkeln.
- **Erinnerungen** (`Reminders.swift`): lokale Mitteilungen für Klausuren/Termine (Vortag 16 Uhr, Tag 6 Uhr), Schalter "auch normale Termine". Wird bei jeder Aktualisierung neu geplant.
- **Stundenplan:** gemeinsame Logik (`PlanLogic.swift`), Karten aus `Components.swift` (auch für Vertretungen/Termine/Hausaufgaben/Klausuren), iPad zeigt das Wochenraster,
  Teilen-Symbol erzeugt ein PNG der Woche (`ImageRenderer`) und öffnet das Teilen-Blatt.
- Entfernt/ersetzt: alte `TodayView`, `EventCard`, `Fmt` und `LessonState` in `Views.swift`/`Views2.swift`.
- Weiter offen: Nachrichten antworten, Hintergrund-Aktualisierung, Widget-Update im Hintergrund.
- Risiko beim ersten Build: neue Dateien nie kompiliert (Dashboard: DropDelegate/Overlays; Views: `ImageRenderer.uiImage`). Wenn der Build scheitert, zuerst `Dashboard.swift` und `Views.swift` prüfen.

## Stand 2026-11-29 (abends): Neuer Stundenplan (ungebaut, ungetestet)
- `Timetable.swift`: Zeitraster nach Uhrzeit, Fachfarben (stabiler Hash), Stundenspalte aus den Portal-Zeilen, rote "Jetzt"-Linie, Entfall rot / Änderung orange.
- iPhone: Tagesleiste mit Datum, Wischen zwischen Tagen, Zusammenfassung (Stunden, Zeitraum, Entfall/Änderungen). Knopf oben: Tag/Woche. iPad: Woche standardmäßig.
- Tipp auf eine Stunde öffnet ein Detail-Sheet. Bildexport nutzt weiter `WeekGrid` (Views.swift).

## Stand 2026-12-03: Startseite wie auf Android (ungebaut, ungetestet)
- `Dashboard.swift`: neues "Startseite anpassen" (Regler-Symbol oben): Spalten automatisch oder 1–7, Zeilenhöhe flach/mittel/hoch, Stil bunt/einfarbig, Ecken eckig/rund/sehr rund, Begrüßung an/aus. Alles in UserDefaults (`dashboard.*`) im `DashboardLayout`.
- Pro Kachel ein Bearbeiten-Sheet (`TileEditSheet`): eigener Name, Breite 1–7, Höhe 1–4, Farbpalette (Auto = Standardfarbe pro Kachel), sichtbar, verschieben.
- Größe ziehen: Kachel folgt live dem Finger/der Maus, andere Kacheln ordnen sich neu (`place(cols:resizing:)`), Chip mit Größe (z. B. 3 × 2).
- Begrüßung (Guten Morgen/Tag/Abend) plus Datum statt nur Datum. Kein Benutzername, weil `AppModel` keinen hat.
- Risiko beim Build: `Dashboard.swift` komplett neu zusammengesetzt (Sheets mit NavigationStack/Form, Bindings auf `layout`).

## Stand 2026-12-04: Feste Kachel-Positionen, großer Resize-Griff, Stundenplan iPad (ungebaut, ungetestet)
- Startseite: Kacheln haben gespeicherte Positionen je Spaltenzahl (`TileConfig.pos`). Nichts rutscht mehr von allein: beim ersten Verschieben/Größe-Ändern wird die Anordnung eingefroren (`freeze`). Verschieben per Geste (`MoveGesture`: iPad/iPhone kurz halten + ziehen, Mac sofort ziehen), grüner Platzhalter zeigt das Ziel, belegte Felder werden übersprungen (`nearestFree`). Größe ändern wird auf freie Fläche begrenzt. Im Bearbeiten-Modus sieht man ein Raster und zwei Extra-Zeilen.
- Resize-Griff: Trefferfläche 72×72 pt statt nur dem Symbol.
- Stundenplan iPad: Wochenraster füllt die Höhe (Skalierung aus Fensterhöhe), heutiger Tag getönt, Spaltenlinien, Zeiger-Hover, Pfeiltasten wechseln den Tag in der Tagesansicht.
- Risiko beim Build: `Dashboard.swift` (Gesten, `for … where … { break }` in `place`), `Timetable.swift` (`HoverLift`).
- Kacheln tauschen: auf eine andere Kachel ziehen tauscht beide (orangener Platzhalter zeigt, wohin die andere geht), sonst nächster freier Platz (`swapPlan`).
- Stundenplan-Fehler behoben: überschneidende Stunden liegen nebeneinander (`TimeGrid.lanes`), Stunden lassen sich ausblenden (im Detail: nur diese Stunde / Fach immer; `HiddenLessons` in PlanLogic.swift, Liste in `Appearance.hiddenLessons`, Auge-Knopf in der Leiste öffnet `HiddenLessonsSheet`). Ausgeblendete Stunden fehlen auch in Startseite/Widget, weil sie über `PlanLogic.lessons` laufen.

## Echtes Liquid Glass + schnellere Builds (2026-12-04)
- `GlassCard` nutzt unter iOS/macOS 26 getöntes `glassEffect` (`Glass.regular.tint`), neue Helfer `GlassContainer` (GlassEffectContainer um die Kacheln), `glassPill` (Tag-Chips), `glassButtons` (.glass/.glassProminent); iOS: Tab-Leiste minimiert beim Scrollen (`MinimizeTabBar`). Leisten/Sidebar werden mit dem Xcode-26-SDK vom System als Liquid Glass gezeichnet. Unter 26 bleibt der Material-Fallback.
- CI: `DEBUG_INFORMATION_FORMAT=dwarf`, kein Index-Store, SwiftPM-Cache; macOS-Testläufe (workflow_dispatch) nur arm64, Releases universal.
- Messung: macOS-Testlauf (arm64, singlefile) ca. 2:10 statt 5:30 (universal, WMO); iOS: singlefile war langsamer (4:30 statt 4:00), deshalb dort Whole-Module. Hauptzeit ist die Swift-Kompilierung der App (ca. 3:50).
