import 'package:flutter_test/flutter_test.dart';
import 'package:thw_jugend/thw/thw_client.dart';

const _html = '''
<div id="login-status">Du bist angemeldet als <i>Solf, Paul</i>.
<a href="/intern/logout/">jetzt abmelden</a></div>
<form action="." method="post"><div style='display:none'><input type='hidden' name='csrfmiddlewaretoken' value='abc123' /></div>
<table class="visible horizontal expand small">
<thead><th>*</th><th>Datum</th><th>Uhrzeit</th><th>Titel</th><th>Zusage</th></thead>
<tbody>
<tr><td><img src="/media/icons/star.png" alt="*" /></td><td>Mittwoch, 16.12.2026

        </td><td>
                17:00–19:30
        </td><td><a href="/intern/dienstplan/507">Jugenddienst Allgemein</a></td><td class="termin_status_zusage"><select name="termin_status[507][status]"><option selected="selected" value="zusage">Zusage</option><option  value="absage">Absage</option></select><input placeholder="Bemerkung (optional)" type="text" name="termin_status[507][status_bemerkung]" value="" /></td></tr>
</tbody></table></form>
''';

void main() {
  test('Dienstplan wird gelesen', () {
    final p = parseDienstplan(_html, userName: 'Solf, Paul');
    expect(p.csrfToken, 'abc123');
    expect(p.termine, hasLength(1));
    final t = p.termine.single;
    expect(t.id, '507');
    expect(t.datum, 'Mittwoch, 16.12.2026');
    expect(t.uhrzeit, '17:00–19:30');
    expect(t.titel, 'Jugenddienst Allgemein');
    expect(t.markiert, isTrue);
    expect(t.status, 'zusage');
    expect(t.options.map((o) => o.value), ['zusage', 'absage']);
    expect(t.bemerkung, '');
    expect(t.editable, isTrue);
  });

  test('Modell übersteht JSON', () {
    final p = parseDienstplan(_html);
    final again = decodeDienstplan(encodeDienstplan(p));
    expect(again.termine.single.titel, 'Jugenddienst Allgemein');
    expect(again.csrfToken, 'abc123');
  });
}
