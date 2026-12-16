import 'package:flutter_test/flutter_test.dart';
import 'package:thw_jugend/thw/calendar.dart';
import 'package:thw_jugend/thw/forms.dart';
import 'package:thw_jugend/thw/tables.dart';

const _profile = '''
<div id="content"><h1>Benutzerprofil bearbeiten</h1>
<form action="." method="post" enctype="multipart/form-data">
<input type='hidden' name='csrfmiddlewaretoken' value='tok' />
<h2>Adresse</h2>
<table>
<tr><td>Straße:</td><td><input type="text" name="strasse" value="Neue Straße" /></td></tr>
<tr><td>PLZ:</td><td><input type="text" name="plz" value="61191" /></td></tr>
</table>
<h2>Kontakt</h2>
<table><tr><td>E-Mail:</td><td><input type="text" name="email" value="a@b.de" /></td></tr></table>
<h2>Neues Passwort setzen</h2>
<table><tr><td>Passwort:</td><td><input type="password" name="pw1" /></td></tr></table>
<h2>Einstellungen</h2>
<table><tr><td>Ernährung*:</td><td><select name="ernaehrung"><option value="egal" selected>egal (alles)</option><option value="veg">vegetarisch</option></select></td></tr></table>
<input type="file" name="bild" />
<input type="submit" name="save" value="Speichern" />
</form></div>
''';

const _addr = '''
<div id="content"><table>
<thead><tr><th>Name</th><th>Vorname</th><th>Mobil</th></tr></thead>
<tbody><tr><td>Muster</td><td>Max</td><td>+49 151 2345678 <a href="mailto:m@x.de">m</a></td></tr></tbody>
</table></div>
''';

void main() {
  test('Profilformular wird generisch gelesen', () {
    final f = parseMainForm(_profile, Uri.parse('https://x.de/intern/profil/'))!;
    final vis = f.fields.where((e) => e.visible).toList();
    expect(vis.map((e) => e.label), ['Straße', 'PLZ', 'E-Mail', 'Passwort', 'Ernährung']);
    expect(vis.first.section, 'Adresse');
    expect(vis.last.type, 'select');
    expect(f.action.toString(), 'https://x.de/intern/profil/');
    final post = f.toPost();
    expect(post['csrfmiddlewaretoken'], 'tok');
    expect(post['strasse'], 'Neue Straße');
    expect(post.containsKey('pw1'), isFalse); // leeres Passwort wird nicht gesendet
    expect(post['ernaehrung'], 'egal');
    expect(post['save'], 'Speichern');
    expect(post.containsKey('bild'), isFalse);
  });

  test('Adressliste: Tabelle und Kontaktlinks', () {
    final t = parseMainTable(_addr)!;
    expect(t.headers, ['Name', 'Vorname', 'Mobil']);
    expect(t.rows.single.cells.first, 'Muster');
    expect(t.rows.single.links, ['mailto:m@x.de']);
  });

  test('iCal wird gelesen', () {
    const ics = 'BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:Jugenddienst\r\n Allgemein\r\n'
        'DTSTART:20261216T160000Z\r\nDTEND:20261216T183000Z\r\nLOCATION:Unterkunft\\, Friedberg\r\n'
        'END:VEVENT\r\nBEGIN:VEVENT\r\nSUMMARY:Ausflug\r\nDTSTART;VALUE=DATE:20261220\r\n'
        'DTEND;VALUE=DATE:20261222\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
    final e = parseIcs(ics);
    expect(e, hasLength(2));
    expect(e[0].title, 'JugenddienstAllgemein');
    expect(e[0].start.isUtc, isFalse);
    expect(e[0].location, 'Unterkunft, Friedberg');
    expect(e[1].allDay, isTrue);
    expect(e[1].start, DateTime(2026, 12, 20));
    expect(e[1].end, DateTime(2026, 12, 21));
  });

  test('FullCalendar-JSON wird gelesen', () {
    final e = parseEventJson('[{"title":"Übung","start":"2026-12-16T17:00:00","end":"2026-12-16T19:30:00","url":"/termin/1/"}]');
    expect(e.single.title, 'Übung');
    expect(e.single.allDay, isFalse);
    expect(e.single.url, '/termin/1/');
  });
}
