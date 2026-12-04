# Schulportal-App (Philipp-Reis-Schule, ID 6110) – Übergabe

Repo `Palexi-Debug/Test`. Gebaut wird NUR per GitHub Actions (kein Flutter lokal; "Analyze" ca. 2 Min, APK ca. 10 Min).
Branches/Kanäle: siehe README. Ungetestet auf Geräten, sofern nicht anders vermerkt.

## Architektur (main)
- Flutter (Riverpod, go_router), Portal-Anbindung im vendored Paket `packages/liblanis` (Basis Lanis Mobile, eigene Anpassungen).
- Auth: `lib/features/auth/auth_controller.dart` (Offline-Start mit Cache, Retry alle 20 s; Kontoprobleme wie Passwortwechsel/Sperre → Fehlerseite mit deutscher Meldung, `lib/utils/login_errors.dart`).
- Session (`liblanis/session/session.dart`): aus Upstream 0.3.6 übernommen (503 = Portal down, Re-Login ohne Doppelanmeldung, robuste Menü-/Benutzerdaten), Timeouts bewusst 15 s/30 s.
- Stundenplan-Modell: Mo–Fr bleiben auch ohne Stunden erhalten (Index = Wochentag, `weekdayIndices`).
- Uhr-Sync: `lib/utils/watch_sync.dart` (Wear OS), `garmin_sync.dart` (Garmin, Payload mit Vertretungen + Woche `wk`).

## UI-Struktur
- Startseite: `lib/view/dashboard/` – Raster-Modell in `dashboard_layout.dart` (Größe je Kachel Breite×Höhe, gespeichert in `dashboard-tile-spans`; altes `dashboard-tile-sizes` wird migriert). Zieh-Stück liegt über den Kacheln (`_ResizeHandle`, Eager-Gesten, kein Scrollen beim Ziehen), grüne Umrandung der Kachel nur, solange der Zieh-Pfeil gedrückt ist, Layout-Menü per "Layout"-Knopf.
- Einstellungen: `lib/view/settings/settings.dart`, Gruppen Darstellung / Bereiche / Geräte & Sicherheit / Speicher & App. Eigene Seite Vertretungsplan: `applets/substitutions/substitutions_settings.dart` (Vertretungen im Stundenplan, Ausfall grau, Filter).
- Gemeinsame Bausteine: `lib/widgets/settings_widgets.dart` (Abschnittstitel, Schalter, Auswahlleiste).
- Aussehen: Navigationsleiste wird direkt in der Vorschau per Halten+Ziehen sortiert (`AnimatedBottomBar.onReorder`). Einstellung "Animationen" (Aus/Dezent/Lebendig) steuert Übergänge, Leiste und Logo (`AppLook`).
- Wear OS (`lib/view/wear/`): Seiten Jetzt/Heute/Vertretungen/Update, Einstellungen (Text, Scroll-Tempo, Animationen + Tempo, Startseite, Vertretungen im Plan), Cache vom Handy, ABI-getrennte Updates.

## Andere Plattformen
- Windows/macOS: Branches `windows`/`macos`, Flutter-Test-Apps, Release `windows-N`/`macos-N` (zip, Vorabversion). Updater öffnet die Release-Seite.
- iOS: Branch `ios`, native SwiftUI (`ios-swift/`, XcodeGen + SwiftSoup, Login/Stundenplan/Vertretungen/Update-Prüfung), unsigniertes IPA (AltStore/Sideloadly), Tag `ios-N`.
- Garmin: Branch `garmin`, eigene Doku `garmin/HANDOFF.md`.

## Offen
- Homescreen-Widget, Klausur-/Termin-Erinnerung, Wochenvorschau, Stundenplan als Bild teilen, Änderungsliste beim Update.
- Garmin: eigene Stunden, Freund-Sync (braucht neue .prg).
- iOS: Nachrichten, Kalender u. a. noch nicht portiert; App-Sperre/Widgets fehlen.
- Test auf Geräten: Kachel-Ziehen (Breite+Höhe), Leiste verschieben, Uhr-Animationen, schlechtes Netz, Nachrichten (äöüß/#), G/U am Wochenende.

## Stand 2026-11-28
- Untere Leiste: Beschriftungen haben seitlichen Abstand und kleinere Schrift (`labelSmall`), damit "Stundenplan"/"Vertretungen" nicht mehr quetschen.
- Aussehen-Einstellungen werden sofort gespeichert (kein "Übernehmen" mehr); Theme-Neuaufbau gebündelt (300 ms). Behebt: Animationen-Auswahl blieb nicht bestehen.
- `lib/core/school_schedule.dart`: gemeinsame Unterrichtszeiten (Dashboard, Wear, Garmin-Sync `idx`).
- Garmin-Sync: Bluetooth-Berechtigungen (Android 12+) im Manifest, `<queries>` für Garmin Connect, Laufzeit-Abfrage von `bluetoothConnect`, deutsche Fehlermeldungen, `idx` im Payload (Garmin-App 0.1.5 scrollt dorthin).
- Updater: fragt `/releases` ab und filtert strikt auf `build-` (Handy und Uhr, Uhr mit arm64/arm32-ABI), Desktop auf `windows-`/`macos-` (öffnet die Release-Seite im Browser). `kIsPlayStore` (`--dart-define=PLAY_STORE=true`) schaltet Update-Suche, Download und die Update-Karte in `version_page.dart` ab. Kein eigenes Play-Store-Manifest (`REQUEST_INSTALL_PACKAGES` bleibt im normalen Manifest).
- Wear-Akku: Applet-Prüfungen im Hintergrund laufen mit `Future.wait` parallel (Fehler einzelner Applets stoppen die anderen nicht); `RepaintBoundary` um Logo und Ringe.
- Namespace und Kotlin-Package: `de.palexi.schulportal` (applicationId war schon so).
- Links auf `Palexi-Debug/Test` (Issues/Releases), Fehlerberichte als GitHub-Issue statt Mail an Upstream; Hinweis "inoffizieller Client" in "Über" und "Version".
- Build-Status: Push 7820334, CI-Ergebnis siehe GitHub Actions (Build APK + Wear OS APK).

## Stand 2026-11-28 (neue Funktionen)
- **Änderungsliste beim Update:** `updater.dart` sammelt die Release-Notizen aller `build-N`-Releases, die neuer sind als der installierte Build (max. 25), und zeigt sie im Update-Dialog.
- **Wochenübersicht + Bild teilen:** `lib/applets/timetable/student/week_preview.dart`, geöffnet über das Wochen-Symbol in der Stundenplan-Leiste. Raster Mo–Fr (Sa/So nur mit Stunden) mit eingesetzten Vertretungen und ausgegrauten Ausfällen; Teilen-Symbol rendert das Raster per `RepaintBoundary` als PNG (3-fach) und teilt es (`share_plus`).
- **Termin-/Klausur-Erinnerung:** `lib/applets/calendar/background.dart` (Hintergrund-Task, an `calendarDefinition.notificationTask` gehängt, deshalb erscheint "Kalender" unter Einstellungen > Benachrichtigungen). Erinnert am Vortag ab 16 Uhr ("Morgen: …") und am Tag ab 6 Uhr ("Heute: …"). Standard nur Titel mit Klausur/Arbeit/Test/Prüfung/…; Schalter "Kalender: auch normale Termine erinnern" (`calendar-remind-all`) schaltet alle ein. Läuft mit dem normalen Hintergrund-Takt, keine exakten Alarme.
- **Homescreen-Widget (Android):** `ScheduleWidgetProvider.kt` + `res/layout/schedule_widget.xml`, `res/xml/schedule_widget_info.xml`, Receiver im Manifest. Die App schickt den Wochenplan als JSON über den Kanal `de.palexi.schulportal/widget` (`lib/utils/schedule_widget.dart`, aufgerufen aus der Stundenplan-Ansicht), das Widget rechnet die laufende/nächste Stunde selbst aus (Aktualisierung alle 30 Min. und bei jedem Öffnen des Stundenplans). Klick öffnet die App. Hinweis: Plan kommt nur, wenn der Stundenplan (aktuelle Woche) geöffnet wurde.
- **Nicht umgesetzt:** Garmin-Freunde-Sync / eigene Stunden auf der Uhr (braucht neue Nachrichtenstruktur + neue .prg).
- Build-Status: nach dem Push in GitHub Actions prüfen.

## Stand 2026-11-29: Startseite wie das iOS-Kontrollzentrum (ungebaut, ungetestet)
- **Größenziehen stufenlos** (`dashboard_page.dart`, `_ResizeHandle`): Die Kachel folgt dem Finger pixelgenau (Live-Größe, `_liveId`/`_liveSize`),
  mit Schatten und über den anderen Kacheln. Das Zieh-Stück meldet nur die Gesamtbewegung (`onDrag(Offset)`, `onEnd(commit)`); die Seite berechnet Live-Größe
  (zwischen 0,85 Zelle und voller Breite/Höhe) und Zielgröße (`TileSpan`, gerundet).
- Die anderen Kacheln ordnen sich dabei **live** nach der Zielgröße neu an (`previewLayout`, animiert 350 ms). Eine Zielumrandung zeigt, wo die Kachel einrastet.
  Ein Chip in der Kachelmitte zeigt die Zielgröße ("2 × 1"). Leichtes Haptik-Klicken (`selectionClick`), wenn die Zielgröße wechselt.
- Beim Loslassen animiert die Kachel von der Live-Größe auf die eingerastete Größe (`AnimatedPositioned`, Dauer 0 während des Ziehens, sonst 350 ms). Abbruch → keine Änderung.
- Gespeichert wird weiter nur das eingerastete `TileSpan` (`dashboard-tile-spans`).
- Auf Gerät testen: Ruckeln beim Neuanordnen, ob die Seite beim Ziehen nicht mitscrollt, kleine Kacheln (Inhalt kann beim Schrumpfen kurz überlaufen).

## Stand 2026-11-29 (später): Startseite wie auf iOS (ungebaut, ungetestet)
- **Ausgeblendete Kacheln** liegen beim Bearbeiten nicht mehr abgedunkelt im Raster, sondern in einer **unteren Leiste** ("Ausgeblendet – zum Einblenden tippen:", Chips mit Symbol und Name,
  `_hiddenBar`). Tippen blendet die Kachel wieder ein, das Auge-Symbol auf der Kachel blendet sie aus. Die Leiste sitzt über der Navigationsleiste (Spalte im Scaffold-Body).
- **Inhalt auf Kacheln (optional, wie iPad):** `_TileContent` zeigt für `substitutions` (heutige Vertretungen), `timetable` (heutige Stunden, G/U-Woche beachtet, ohne eigene/ausgeblendete Stunden),
  `calendar` (nächste Termine), `lessons` (offene Hausaufgaben), `study-groups` (anstehende Klausuren) Zeilen direkt in der Kachel. Daten kommen live aus dem Parser
  (`stream` + `latestResponse`, bei fehlenden Daten wird einmal `fetchData()` angestoßen). Schalter je Kachel ("Inhalt anzeigen" im Kachel-Dialog, setzt eine 1×1-Kachel auf 2×2)
  und global im Layout-Dialog ("Inhalte auf den Kacheln"). Gilt erst ab Größe 2×1; gespeichert in `dashboard-content`.
- Der Zugriff auf die Parser ist bewusst `dynamic` + try/catch, damit eine fehlende/andere Kontoart die Startseite nicht zum Absturz bringt.
- Releases: siehe README (Abschnitt "Releases"): `[no-release]`, manueller Lauf = nur Artifact, Workflow "Releases aufräumen".

## Stand 2026-11-29 (abends): Mein Unterricht (ungebaut, ungetestet)
- Optionales neues UI: Einstellungen → Bereiche → "Neues Unterricht-Design" (nur Schüler, Schalter `new-lessons-ui`, Standard aus). Wenn an, zeigt der Unterricht-Tab `MyLessonsPage` statt `LessonsStudentView` (Weiche: `LessonsStudentHome` in `lib/applets/lessons/student/my_lessons_page.dart`, eingebunden in `definition.dart`).
- 3 Reiter: Übersicht (Kurse mit Thema, offene HA/Fehlstunden-Symbol), Hausaufgaben (Offen/Erledigt/Alle, Checkbox speichert über `setHomework`), Anwesenheit (Quote-Ring, Kacheln je Art, Balken und Chips je Kurs, Filter "Nur mit Fehlstunden").
- Anwesenheits-Arten: Schlüssel kleingeschrieben aus dem Parser (`anwesend`, `entschuldigt`, `fehlend` = unentschuldigt, `anwesenheitspflicht ausgesetzt`); unbekannte Schlüssel werden neutral angezeigt.
- HTML-Reste im Thema (`&quot;`) werden in `_clean` entfernt.
- Altes Anwesenheits-/Unterrichtsmenü bleibt unverändert.
- Secret/Geheimlabor bewusst NICHT geändert (Nutzer: vergessen).

## Stand 2026-11-29 (Nachtrag): Startseite nach Test
- Resize-Test: Der grüne Rahmen folgt jetzt stufenlos dem Finger (Live-Größe), nur die anderen Kacheln ordnen sich nach der Zielgröße neu; eingerastet wird beim Loslassen.
- Optionaler Inhalt auf den Kacheln wieder entfernt (Nutzer: "wie davor"): keine Schalter mehr, `_TileContent` gelöscht.

## Stand 2026-11-30: Experimente-Menü
- Einstellungen → Speicher & App → "Experimente" (`subsettings/experiments.dart`, Route `/common/settings/experiments`). Dort liegt der Schalter "Neues Unterricht-Design" (`new-lessons-ui`, Standard aus). Der alte Tile in "Bereiche" ist weg.
- Kachel-Inhalte bleiben wie vor dem Startseiten-Umbau (nur die Live-Zeile der Vertretungs-Kachel); der Versuch mit Inhalt auf allen Kacheln wurde verworfen.
- Build-Nummern: Android/Wear = höchster `build-N` + 1 (nächster: build-77), iOS/macOS/Windows/Garmin zählen eigene Tags.

## Stand 2026-11-30 (später): Stundenplan anpassen neu
- `student_timetable_settings.dart` neu aufgebaut: Wochentage als Reiter mit Zähler (eigene + ausgeblendete), eigene Stunden als Karten (Uhrzeit, Raum, Lehrkraft, Woche) mit Bearbeiten/Löschen (Rückgängig), Knopf "Stunde hinzufügen".
- Hinzufügen-Fenster: Tag als Chips, Von/Bis nur aus Unterrichtsstunden (ohne Pausen) mit Uhrzeit, Woche als Chips, Zusammenfassung und Fehlermeldung wenn Ende vor Beginn. Speicherformat (`custom-lessons`, `hidden-lessons`) unverändert.
- Ausgeblendete Stunden: Karte mit "Einblenden".
- Bekannter Fehler im alten Code behoben: Dauer wurde beim Vorbelegen falsch (1 statt Zeilenanzahl) gesetzt.
- Das neue Menü ist ein Experiment: Einstellungen > Experimente > "Neues Menü Stundenplan anpassen" (`new-timetable-settings-ui`, Standard aus). Weiche: `TimetableSettingsEntry` in `student_timetable_settings_new.dart`; klassisches Menü bleibt unverändert in `student_timetable_settings.dart`.

## Stand 2026-11-30: Absturz-Detektor (ungebaut, ungetestet)
- `lib/utils/crash_reporter.dart` (Start in `main.dart`, nicht auf der Uhr): fängt unbehandelte Flutter-/Dart-Fehler (ohne Netzwerkfehler/Timeouts; ein Fenster pro Fehlerart alle 5 Min) und zeigt ein Fenster "Log teilen" (Teilen als .txt: Fehler, Stacktrace, Gerät, Build, Log-Verlauf).
- Harte Abstürze: Markierung `session.flag` (running/clean, gesetzt über Lebenszyklus paused/resumed). Steht sie beim Start noch auf "running", kommt das Fenster "Die App ist abgestürzt" mit dem zuletzt gesicherten Log (`session_log.txt`, alle 15 s gespeichert).
- Nicht erfasst: native Abstürze mit Details (nur Hinweis + Dart-Log), Hintergrunddienst-Isolate.

## Stand 2026-11-30 (Mittag): Garmin-Sync abgesichert
- `garmin_sync.dart`: eine gemeinsame, nur einmal initialisierte Garmin-Verbindung, alle Aufträge laufen nacheinander (Timer/Hintergrund/manuell überlappen nicht), Zeitlimit 20 s für Init/isSupported/isReachable/sendMessage, bei Fehler Neuverbindung beim nächsten Mal, `ref` wird vor dem await gelesen (kein "ref after dispose"), Texte werden von Steuerzeichen/HTML-Resten befreit und Emoji-sicher gekürzt, Fehler beim Berechnen des Scroll-Index brechen das Senden nicht mehr ab.
- Uhr (Branch garmin, nur [skip ci], nicht gebaut): Nachrichten-Handler mit try/catch, Listen auf 12 Einträge begrenzt.

## Stand 2026-11-30 (abends): Neuer Dateispeicher + neuer Kalender (Experimente, ungebaut)
- Einstellungen > Experimente: "Neuer Dateispeicher" (`new-storage-ui`) und "Neuer Kalender" (`new-calendar-ui`), Standard aus; klassische Ansichten unverändert.
- Dateispeicher: `data_storage/data_storage_new_view.dart` (`NewStorageView` für Wurzel und Unterordner; Weichen `DataStorageHome` in definition.dart und `DataStorageNodeSwitch` in routes.dart). Ordner/Dateien als Karten, Größe + Datum, Symbol "Auf dem Gerät", Filter im Ordner, Sortierung A–Z/Z–A, Herunterziehen, globale Suche in der Wurzel (bestehende `AsyncSearchAnchor`).
- Kalender: `calendar/calendar_new_view.dart` (`NewCalendarView`, Weiche `CalendarHome` in definition.dart). Reiter "Agenda" (120 Tage ab heute nach Tagen) und "Monat" (TableCalendar + Tagesliste), Suche (fuzzy), "Heute"-Knopf; Termindetails über das bestehende `CalendarEventBottomSheet`.

## Stand 2026-11-30 (spät): Tablet-/DeX-Support (ungebaut)
- Neu `lib/widgets/adaptive_columns.dart`: `AdaptiveColumns` (Spaltenzahl nach Breite, Elemente reihum verteilt) und `DragWithMouseScrollBehavior` (Scrollen per Maus ziehen, in `main.dart` als `scrollBehavior`).
- Startseite: automatische Spalten 2/3/4/5/6/7 ab 0/600/900/1200/1500/1800 px, manuell 1–7.
- Mehrspaltig: Unterricht (klassisch + "Mein Unterricht"-Übersicht, Inhalt ab 1400 px begrenzt), Dateispeicher (klassisch + neu), neuer Kalender (Agenda bis 3 Spalten; Monatsansicht ab 820 px zweigeteilt: Raster links, Tagesliste rechts).
- Manifest: `resizeableActivity="true"` ausdrücklich gesetzt (configChanges waren schon vollständig).
- Vertretungsplan nutzte schon Masonry (Breite/350), Nachrichten/Einstellungen haben Split-View.

## Stand 2026-12-01: Absturz-Detektor – Fehlalarm nach Update behoben (ungebaut)
- Problem: Nach einem Update zeigte die App kurz "abgestürzt" (Update beendet die App ohne "clean"-Markierung) und das Fenster verschwand wieder.
- Fix: `session.flag` enthält jetzt `running:<BUILD_ID>`; nur dieselbe Version gilt als Absturz (altes Format `running` / andere Version = Update, kein Fenster). Wird das Fenster ohne Auswahl des Nutzers entfernt, erscheint es bis zu 3-mal erneut.

## Stand 2026-12-01: Uhr (Wear OS) überarbeitet (ungebaut bis Testlauf)
- Fehler "Animationen aus → Hochscrollen kaputt": Die Seitenwechsel-Sperre war ohne Animationen nur 300 ms, das gleiche Wischen löste danach sofort den nächsten Wechsel aus. Jetzt: `_goPage` (Sprung per `jumpToPage` ohne Animation, sonst `animateToPage`) und `_lockSwitch` (Sperre bis Finger los + mind. 0,8 s).
- Einstellungen der Uhr im Look der App: Abschnitts-Titel (Anzeige / Bedienung / Stundenplan), gruppierte Kacheln mit Symbol (`SettingsSectionHeader`, `SettingsSwitchTile`, `settingsGroupRadius` aus `widgets/settings_widgets.dart`), Auswahl als Chips in der Kachel, "Fertig" als FilledButton.tonal; Textgröße wirkt sofort in der Vorschau.
- Heute-Seite: Zeitraum "08:00–08:45" statt nur Beginn.

## Stand 2026-12-01 (mittags): Fehlermeldung beim Schließen der App im Hintergrund
- Log vom Nutzer (Build 80): `MissingPluginException ... com.transistorsoft/flutter_background_fetch/events` direkt nach "Setting up background task". Ursache: `BackgroundFetch.configure` hört intern auf einen EventChannel; in einer Flutter-Umgebung ohne angebundenes Plugin (App aus den letzten Apps gewischt / Hintergrundstart) schlägt das asynchron fehl und lief am try/catch vorbei.
- Fix: `CrashReporter._ignorable` ignoriert MissingPluginException von background_fetch/transistorsoft (kein Fenster mehr). Der Hintergrunddienst wird beim nächsten normalen Start neu eingerichtet.

## Stand 2026-12-02: Uhr – Einstellungen-Fix und Uhr-Update über das Handy (ungebaut bis Testlauf)
- Uhr-Einstellungen: Ein/Aus-Kacheln waren zu schmal (Text brach pro Buchstabe um). Jetzt wie die Auswahl-Kacheln: Titel oben, darunter Chips "An"/"Aus".
- Uhr-Update vom Handy (`lib/utils/watch_apk_transfer.dart`): Handy (Einstellungen > Sync mit Uhren > Wear OS > "Uhr-Update vom Handy senden") fragt die Uhr per Nachricht nach Prozessor (arm64/arm32) und Build, lädt die passende Uhr-APK aus dem neuesten GitHub-Release, sendet sie in 40-KB-Stücken (Base64 in `sendMessage`, jedes Stück wird einzeln bestätigt, verlorene werden neu gesendet, Uhr meldet das nächste fehlende Stück) und schickt zum Schluss SHA-256. Uhr (`WatchApkReceiver`, angeschlossen in `WearHome._onPhoneData`) setzt die Datei zusammen, prüft Größe und Prüfsumme und öffnet den Installer (Knopf "Build N vom Handy installieren" als Ausweichmöglichkeit). Die Uhr springt beim Empfangsstart zur Update-Seite.
- Bildschirm bleibt während der Übertragung an (MethodChannel `de.palexi.schulportal/screen`, `FLAG_KEEP_SCREEN_ON` in MainActivity.kt).
- `checkForUpdate` hat neue Parameter `abi` und `ignoreInstalled`.
- Offen/ungeprüft: Durchsatz und Nachrichtenlimit der Wear-Verbindung (Stückgröße `_chunkSize` ggf. anpassen); Uhr muss die App geöffnet haben.

## Stand 2026-12-02 (nachmittags): Absturz-Schutz für Garmin-/Uhr-Sync (ungebaut bis Testlauf)
- Log eines Freundes (Build 81, Galaxy A37, Android 17): "Die App wurde unerwartet beendet", Log endet 2 s nach der Anmeldung, kein Dart-Fehler; Zeitpunkt passt zum 8-s-Autosync im Dashboard (`autoSyncGarmin` + `syncCacheToWatch`) → vermutlich nativer Absturz in einem Plugin (Garmin Connect IQ oder watch_connectivity), nicht belegt.
- Neu `lib/utils/crash_guard.dart`: `crashGuard(name, job)` schreibt vor riskanten nativen Aufrufen eine Markierung (`guard_<name>.flag`) und sichert den Log sofort (`CrashReporter.flushLog`); `crashGuardTripped` (einmal pro Start, im Dashboard nach 8 s) findet Markierungen vom letzten Absturz. Bei 'garmin': `garmin-enabled`=0 und `garmin-crashed`=1; bei 'wear': `wear-sync-off`=1 und `wearSyncOff` (watch_sync.dart) ignoriert automatische Sync-Aufrufe (`force: true` bei manuellem Senden).
- Sync-Seite zeigt eine Karte "Automatisches Senden wurde ausgeschaltet" mit "Wieder einschalten".
- Garmin-Aufträge laufen alle über `_serialized` (jetzt mit Schutz), Wear über `syncTimetableToWatch`.
- Nachtrag: Der Freund hat nur die Apps "Garmin Connect IQ" und "Connect IQ Store", nicht "Garmin Connect". Das Connect-IQ-SDK braucht aber die App "Garmin Connect" (com.garmin.android.apps.connectmobile) – fehlt sie, schlägt die Plugin-Initialisierung fehl und das war vermutlich der Absturz. Jetzt prüft `_ensureBluetooth` in garmin_sync.dart vorher per `isAppInstalled` (MethodChannel `de.palexi.schulportal/screen`, Methode `isInstalled`, Manifest-`<queries>` für Garmin Connect war schon da) und zeigt eine klare Meldung statt das Plugin zu starten.
- Nachtrag 2: Der Freund hat auch "Garmin Connect" → die Vermutung "Garmin Connect fehlt" war falsch, Ursache weiter unbekannt. Neu: `CrashReporter` fragt beim Start per `ActivityManager.getHistoricalProcessExitReasons` (MethodChannel `...screen`, Methode `exitInfo`, Android 11+) den Grund des letzten Prozess-Endes ab (nativer Absturz mit Signal, Java-Absturz, Speicher, ANR, …), schreibt ihn ins Log ("Letzte Prozess-Enden") und in den Absturzbericht ("Warum Android die App zuletzt beendet hat").

## Stand 2026-12-03: Leere Pläne nach langer Zeit im Hintergrund (Android, ungebaut)
- Ursache: Nach langer Zeit ist die Sitzung abgelaufen; der Server liefert eine Anmeldeseite statt des Plans. Der Stundenplan-Parser gab dann bei fehlenden Tabellen still einen leeren Plan zurück (und der Vertretungsplan einen leeren Plan, wenn keine Tage gefunden wurden) → "keine Einträge".
- Fix: Stundenplan `getHome`: ohne Tabellen einmal neu anmelden und wiederholen; weiterhin leer + vorher Daten → `UnauthorizedException` (zeigt die alten Daten als veraltet). Vertretungsplan `getHome`: plötzlich ganz leer, obwohl vorher Einträge → einmal neu anmelden und wiederholen. `CombinedAppletBuilder`: nach > 3 Minuten im Hintergrund beim Zurückkehren sofort `fetchData(forceRefresh: true)`.

## Java-Absturzspur (build-83)
- Log des Freundes (build 82, SM-A376B, Android 17): Absturz (Java/Kotlin) ca. 66 s nach "Schutz: garmin startet", also nach Ende des Dart-Auftrags, aus einem Hintergrund-Thread des Garmin-SDKs. Der Bericht hatte keine Spur.
- `MainActivity.kt`: `TraceHandler` (Default-UncaughtExceptionHandler) schreibt `last_java_crash.txt`; Kanal `de.palexi.schulportal/screen` Methode `javaCrash` liest und löscht sie.
- `crash_reporter.dart`: Spur kommt in den Bericht ("--- Java-Absturzspur ---") und ins Log; enthält sie "garmin"/"connectiq" bzw. "wearable", wird die Schutz-Markierung gesetzt, sodass der Teil beim Start abgeschaltet wird (`_blameFromTrace`).

## Garmin-Absturz: Ursache gefunden (build-84)
- Spur aus build 83: `BadParcelableException: ClassNotFoundException when unmarshalling: com.garmin.android.connectiq.IQDevice` im BroadcastReceiver des Connect-IQ-SDKs (Intent `...APPLICATION_INFO` von Garmin Connect). R8 hatte die SDK-Klassen umbenannt (Receiver heißt `j8`), Garmin Connect schickt den Parcelable aber mit dem Originalnamen.
- Fix: `android/app/proguard-rules.pro` mit `-keep class com.garmin.** { *; }`, Parcelable-CREATOR und Flutter-Regeln; `build.gradle` (release) verweist jetzt per `proguardFiles` darauf (vorher wurde die Datei nirgends eingebunden).
- Risiko: Falls die App nach dem Update nicht startet, liegt es an den neuen proguardFiles (Flutter-Standardregeln ersetzt?). Dann in `proguard-rules.pro` ergänzen oder `proguardFiles` wieder entfernen und stattdessen `minifyEnabled false` testen.

## Garmin: mehr Infos für die Vertretungen (build-85)
- `garmin_sync.dart`: Vertretungen schicken zusätzlich `lehrer`, `fachalt`, `raumalt`, `kl` (Klasse) und `hinweis` (Hinweis + Hinweis2, max. 60 Zeichen). Die alte Uhr-App 0.2.0 ignoriert die neuen Felder, ab 0.3.0 zeigt sie sie.
