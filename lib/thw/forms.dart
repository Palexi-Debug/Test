import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'models.dart';

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

String _tidyLabel(String s) {
  var t = _clean(s);
  while (t.endsWith(':') || t.endsWith('*')) {
    t = t.substring(0, t.length - 1).trim();
  }
  return t;
}

class FormFieldSpec {
  final String name;
  final String label;
  final String type; // text, email, tel, password, number, textarea, select, checkbox, hidden
  final String section;
  final List<StatusOption> options;
  final String? placeholder;
  String value;
  bool checked;

  FormFieldSpec({
    required this.name,
    required this.label,
    required this.type,
    this.section = '',
    this.options = const [],
    this.placeholder,
    this.value = '',
    this.checked = false,
  });

  bool get visible => type != 'hidden';
}

class FormSpec {
  final Uri action;
  final List<FormFieldSpec> fields;
  final String? submitName;
  final String? submitValue;
  final List<String> errors;

  FormSpec({
    required this.action,
    required this.fields,
    this.submitName,
    this.submitValue,
    this.errors = const [],
  });

  /// Was die Webseite beim Absenden mitschicken würde.
  Map<String, String> toPost() {
    final out = <String, String>{};
    for (final f in fields) {
      switch (f.type) {
        case 'checkbox':
          if (f.checked) out[f.name] = f.value.isEmpty ? 'on' : f.value;
          break;
        case 'password':
          // Leeres Passwortfeld = nicht ändern
          if (f.value.isNotEmpty) out[f.name] = f.value;
          break;
        default:
          out[f.name] = f.value;
      }
    }
    if (submitName != null && submitName!.isNotEmpty) {
      out[submitName!] = submitValue ?? '';
    }
    return out;
  }
}

/// Meldungen wie "Dieses Feld ist zwingend erforderlich" aus einer Seite.
List<String> parseFormErrors(String body) {
  final doc = html_parser.parse(body);
  final out = <String>[];
  for (final e in doc.querySelectorAll('.errorlist li, .errors li, .error')) {
    final t = _clean(e.text);
    if (t.isNotEmpty && !out.contains(t)) out.add(t);
  }
  return out;
}

String _labelFor(Element el, Document doc) {
  final id = el.attributes['id'];
  if (id != null && id.isNotEmpty) {
    for (final l in doc.querySelectorAll('label')) {
      if (l.attributes['for'] == id) {
        final t = _tidyLabel(l.text);
        if (t.isNotEmpty) return t;
      }
    }
  }
  // Tabellenlayout: Zelle links vom Feld
  Element? p = el.parent;
  for (var i = 0; i < 5 && p != null; i++, p = p.parent) {
    final n = p.localName;
    if (n == 'td' || n == 'th') {
      final prev = p.previousElementSibling;
      if (prev != null) {
        final t = _tidyLabel(prev.text);
        if (t.isNotEmpty) return t;
      }
    }
  }
  final ph = el.attributes['placeholder'];
  if (ph != null && ph.isNotEmpty) return ph;
  return el.attributes['name'] ?? '';
}

bool _isField(Element e) {
  final n = e.localName;
  if (n == 'select' || n == 'textarea') return true;
  if (n != 'input') return false;
  final t = (e.attributes['type'] ?? 'text').toLowerCase();
  return !{'submit', 'button', 'reset', 'image', 'file'}.contains(t);
}

/// Liest das größte Formular der Seite (das mit den meisten sichtbaren Feldern)
/// generisch aus. So braucht es keine festen Feldnamen.
FormSpec? parseMainForm(String body, Uri pageUrl) {
  final doc = html_parser.parse(body);
  Element? best;
  var bestCount = 0;
  for (final f in doc.querySelectorAll('form')) {
    var c = 0;
    for (final e in f.querySelectorAll('input,select,textarea')) {
      if (!_isField(e)) continue;
      final t = (e.attributes['type'] ?? '').toLowerCase();
      if (t != 'hidden') c++;
    }
    if (c > bestCount) {
      bestCount = c;
      best = f;
    }
  }
  if (best == null || bestCount == 0) return null;

  final fields = <FormFieldSpec>[];
  String? submitName;
  String? submitValue;
  var section = '';
  final formEls = best.querySelectorAll('input,select,textarea').toSet();

  for (final e in doc.querySelectorAll('h2,h3,h4,legend,input,select,textarea')) {
    final n = e.localName;
    if (n == 'h2' || n == 'h3' || n == 'h4' || n == 'legend') {
      final t = _clean(e.text);
      if (t.isNotEmpty) section = t;
      continue;
    }
    if (!formEls.contains(e)) continue;
    final type = (e.attributes['type'] ?? (n == 'input' ? 'text' : n!)).toLowerCase();
    if (n == 'input' && (type == 'submit') && submitName == null) {
      final nm = e.attributes['name'];
      if (nm != null && nm.isNotEmpty) {
        submitName = nm;
        submitValue = e.attributes['value'] ?? '';
      }
      continue;
    }
    if (!_isField(e)) continue;
    final name = e.attributes['name'];
    if (name == null || name.isEmpty) continue;

    if (type == 'hidden') {
      fields.add(FormFieldSpec(
          name: name,
          label: '',
          type: 'hidden',
          value: e.attributes['value'] ?? ''));
      continue;
    }
    final label = _labelFor(e, doc);
    if (n == 'select') {
      final opts = <StatusOption>[];
      String cur = '';
      for (final o in e.querySelectorAll('option')) {
        final v = o.attributes['value'] ?? _clean(o.text);
        opts.add(StatusOption(v, _clean(o.text)));
        if (o.attributes.containsKey('selected')) cur = v;
      }
      if (cur.isEmpty && opts.isNotEmpty) cur = opts.first.value;
      fields.add(FormFieldSpec(
          name: name,
          label: label,
          type: 'select',
          section: section,
          options: opts,
          value: cur));
    } else if (n == 'textarea') {
      fields.add(FormFieldSpec(
          name: name,
          label: label,
          type: 'textarea',
          section: section,
          value: e.text.trim()));
    } else if (type == 'checkbox') {
      fields.add(FormFieldSpec(
          name: name,
          label: label,
          type: 'checkbox',
          section: section,
          value: e.attributes['value'] ?? 'on',
          checked: e.attributes.containsKey('checked')));
    } else if (type == 'radio') {
      continue; // unüblich im Profil, bleibt unverändert
    } else {
      fields.add(FormFieldSpec(
          name: name,
          label: label,
          type: type,
          section: section,
          placeholder: e.attributes['placeholder'],
          value: e.attributes['value'] ?? ''));
    }
  }

  final action = best.attributes['action'];
  final target = (action == null || action.isEmpty || action == '.')
      ? pageUrl
      : pageUrl.resolve(action);
  return FormSpec(
    action: target,
    fields: fields,
    submitName: submitName,
    submitValue: submitValue,
    errors: parseFormErrors(body),
  );
}
