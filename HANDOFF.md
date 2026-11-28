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
