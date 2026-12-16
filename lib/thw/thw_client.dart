import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

import 'models.dart';

const thwBase = 'https://jugend.thw-friedberg.de';

class ThwException implements Exception {
  final String message;
  const ThwException(this.message);
  @override
  String toString() => message;
}

/// Falsche Zugangsdaten (kein Netzwerkproblem).
class ThwLoginException extends ThwException {
  const ThwLoginException(super.message);
}

/// Kein Netz / Server nicht erreichbar.
class ThwOfflineException extends ThwException {
  const ThwOfflineException(super.message);
}

/// Spricht mit dem internen Bereich von jugend.thw-friedberg.de (Django-Seite,
/// Anmeldung per Formular + Session-Cookie, kein API).
class ThwClient {
  ThwClient()
      : _jar = CookieJar(),
        _dio = Dio(BaseOptions(
          baseUrl: thwBase,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 30),
          followRedirects: false,
          validateStatus: (s) => s != null && s < 500,
          responseType: ResponseType.plain,
          headers: {'User-Agent': 'THW-Jugend-App (Android)'},
        )) {
    _dio.interceptors.add(CookieManager(_jar));
  }

  final CookieJar _jar;
  final Dio _dio;

  String? _user;
  String? _password;
  String? userName;

  bool get hasCredentials => _user != null && _password != null;

  /// Gespeicherte Zugangsdaten setzen; die Anmeldung passiert dann bei der
  /// ersten Anfrage automatisch (siehe [fetchDienstplan]).
  void setCredentials(String user, String password) {
    _user = user;
    _password = password;
  }

  /// Anfrage mit manuell verfolgten Weiterleitungen (POST -> GET bei 301/302/303).
  Future<({Uri url, String body})> _send(
    String method,
    Uri url, {
    Map<String, String>? form,
    Uri? referer,
  }) async {
    var m = method;
    var data = form;
    var current = url;
    for (var i = 0; i < 8; i++) {
      final Response<String> res;
      try {
        res = await _dio.requestUri<String>(
          current,
          data: data,
          options: Options(
            method: m,
            contentType: data == null ? null : Headers.formUrlEncodedContentType,
            headers: {
              if (referer != null) 'Referer': referer.toString(),
              if (data != null) 'Origin': thwBase,
            },
          ),
        );
      } on DioException catch (e) {
        throw _mapDio(e);
      }
      final status = res.statusCode ?? 0;
      if (status >= 300 && status < 400) {
        final loc = res.headers.value('location');
        if (loc == null) {
          throw const ThwException('Ungültige Weiterleitung vom Server.');
        }
        referer = current;
        current = current.resolve(loc);
        if (status != 307 && status != 308) {
          m = 'GET';
          data = null;
        }
        continue;
      }
      if (status == 403 && data != null) {
        throw const ThwException(
            'Der Server hat die Anfrage abgelehnt (403). Bitte neu laden und erneut versuchen.');
      }
      if (status >= 400) {
        throw ThwException('Serverfehler ($status).');
      }
      return (url: current, body: res.data ?? '');
    }
    throw const ThwException('Zu viele Weiterleitungen.');
  }

  ThwException _mapDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.connectionError:
        return const ThwOfflineException(
            'Keine Verbindung zum THW-Portal. Bitte Internet prüfen.');
      default:
        return ThwException('Netzwerkfehler: ${e.message ?? e.type.name}');
    }
  }

  bool _isLoggedIn(String body) => body.contains('/intern/logout/');

  String? _parseUserName(String body) {
    final m = RegExp(r'angemeldet als\s*<i>(.*?)</i>', dotAll: true)
        .firstMatch(body);
    if (m == null) return null;
    final raw = html_parser.parseFragment(m.group(1)!).text?.trim();
    return (raw == null || raw.isEmpty) ? null : raw;
  }

  /// Meldet sich an. Das Formular wird aus der Seite gelesen (Felder, versteckte
  /// Felder wie csrfmiddlewaretoken, Ziel-Adresse), damit es keine festen
  /// Feldnamen braucht.
  Future<void> login(String user, String password) async {
    _user = user;
    _password = password;
    await _jar.deleteAll();
    final page = await _send('GET', Uri.parse('$thwBase/intern/'));
    if (_isLoggedIn(page.body)) {
      userName = _parseUserName(page.body);
      return;
    }
    final doc = html_parser.parse(page.body);
    Element? form;
    for (final f in doc.querySelectorAll('form')) {
      if (f.querySelector('input[type=password]') != null) {
        form = f;
        break;
      }
    }
    if (form == null) {
      throw const ThwException(
          'Anmeldeformular nicht gefunden. Hat sich die Seite geändert?');
    }
    final fields = <String, String>{};
    var userSet = false;
    for (final input in form.querySelectorAll('input')) {
      final name = input.attributes['name'];
      if (name == null || name.isEmpty) continue;
      final type = (input.attributes['type'] ?? 'text').toLowerCase();
      if (type == 'hidden') {
        fields[name] = input.attributes['value'] ?? '';
      } else if (type == 'password') {
        fields[name] = password;
      } else if (!userSet &&
          (type == 'text' || type == 'email' || type == 'username')) {
        fields[name] = user;
        userSet = true;
      } else if (type == 'submit' && name.isNotEmpty) {
        fields[name] = input.attributes['value'] ?? '';
      }
    }
    if (!userSet) {
      throw const ThwException('Benutzernamen-Feld im Formular nicht gefunden.');
    }
    final action = form.attributes['action'];
    final target = (action == null || action.isEmpty || action == '.')
        ? page.url
        : page.url.resolve(action);
    final res = await _send('POST', target, form: fields, referer: page.url);
    if (!_isLoggedIn(res.body)) {
      throw const ThwLoginException('Benutzername oder Passwort falsch.');
    }
    userName = _parseUserName(res.body);
  }

  Future<void> logout() async {
    try {
      await _send('GET', Uri.parse('$thwBase/intern/logout/'));
    } catch (_) {}
    await _jar.deleteAll();
    _user = null;
    _password = null;
    userName = null;
  }

  static final dienstplanUrl = Uri.parse('$thwBase/intern/dienstplan/persoenlich/');

  /// Link "Alben der letzten 3 Monate" aus der Seitenleiste (ändert sich).
  String? albumUrl;

  void _scanNav(String body) {
    final m = RegExp(r'href="(https?://[^"]+)"[^>]*>[^<]*Alben', caseSensitive: false)
        .firstMatch(body);
    if (m != null) albumUrl = html_parser.parseFragment(m.group(1)!).text;
  }

  /// Seite des internen Bereichs laden. Bei abgelaufener Sitzung einmal mit den
  /// gespeicherten Zugangsdaten neu anmelden.
  Future<({Uri url, String body})> fetchPage(Uri url) async {
    var res = await _send('GET', url);
    if (!_isLoggedIn(res.body)) {
      if (!hasCredentials) {
        throw const ThwLoginException('Bitte neu anmelden.');
      }
      await login(_user!, _password!);
      res = await _send('GET', url);
      if (!_isLoggedIn(res.body)) {
        throw const ThwLoginException('Bitte neu anmelden.');
      }
    }
    _scanNav(res.body);
    return res;
  }

  /// Beliebige Datei (z. B. iCal oder JSON) laden. Ist stattdessen die
  /// Anmeldeseite gekommen, wird einmal neu angemeldet.
  Future<String> fetchRaw(Uri url) async {
    var res = await _send('GET', url);
    bool looksLikeLogin(String b) =>
        b.contains('type="password"') || b.contains("type='password'");
    if (looksLikeLogin(res.body) && hasCredentials) {
      await login(_user!, _password!);
      res = await _send('GET', url);
    }
    return res.body;
  }

  /// Formular abschicken, gibt die Antwortseite zurück.
  Future<({Uri url, String body})> postForm(
      Uri action, Map<String, String> fields, Uri referer) async {
    final res = await _send('POST', action, form: fields, referer: referer);
    if (!_isLoggedIn(res.body)) {
      throw const ThwLoginException('Sitzung abgelaufen. Bitte erneut versuchen.');
    }
    _scanNav(res.body);
    return res;
  }

  /// Lädt den persönlichen Dienstplan.
  Future<Dienstplan> fetchDienstplan() async {
    final res = await fetchPage(dienstplanUrl);
    return parseDienstplan(res.body, userName: _parseUserName(res.body) ?? userName);
  }

  /// Schickt alle Zu-/Absagen und Bemerkungen ab (wie der "Senden"-Knopf der
  /// Webseite, die immer alle Zeilen des Formulars überträgt) und gibt den
  /// frisch geladenen Plan zurück.
  Future<Dienstplan> saveDienstplan(Dienstplan plan) async {
    final fields = <String, String>{
      if (plan.csrfToken != null) 'csrfmiddlewaretoken': plan.csrfToken!,
    };
    for (final t in plan.termine) {
      if (!t.editable) continue;
      fields['termin_status[${t.id}][status]'] = t.status ?? '';
      fields['termin_status[${t.id}][status_bemerkung]'] = t.bemerkung;
    }
    final res = await _send('POST', dienstplanUrl,
        form: fields, referer: dienstplanUrl);
    if (!_isLoggedIn(res.body)) {
      throw const ThwLoginException('Sitzung abgelaufen. Bitte erneut versuchen.');
    }
    // Nach dem Speichern sicherheitshalber frisch laden, damit der Stand
    // wirklich der des Servers ist.
    return fetchDienstplan();
  }
}

/// Liest die Dienstplan-Tabelle aus dem HTML.
Dienstplan parseDienstplan(String body, {String? userName}) {
  final doc = html_parser.parse(body);
  final token = doc
      .querySelector('input[name=csrfmiddlewaretoken]')
      ?.attributes['value'];
  final termine = <Termin>[];
  for (final row in doc.querySelectorAll('table tbody tr')) {
    final cells = row.children.where((c) => c.localName == 'td').toList();
    if (cells.length < 4) continue;
    final link = cells[3].querySelector('a');
    final href = link?.attributes['href'] ?? '';
    final idMatch = RegExp(r'/dienstplan/(\d+)').firstMatch(href);
    final select = row.querySelector('select');
    final selName = select?.attributes['name'] ?? '';
    final selId = RegExp(r'termin_status\[(\d+)\]').firstMatch(selName)?.group(1);
    final id = idMatch?.group(1) ?? selId;
    if (id == null) continue;

    final options = <StatusOption>[];
    String? current;
    if (select != null) {
      for (final o in select.querySelectorAll('option')) {
        final v = o.attributes['value'] ?? '';
        options.add(StatusOption(v, o.text.trim()));
        if (o.attributes.containsKey('selected')) current = v;
      }
      current ??= options.isNotEmpty ? options.first.value : null;
    }
    final note =
        row.querySelector('input[type=text]')?.attributes['value'] ?? '';
    final star = cells[0].querySelector('img')?.attributes['src'] ?? '';
    termine.add(Termin(
      id: id,
      datum: _clean(cells[1].text),
      uhrzeit: _clean(cells[2].text),
      titel: _clean(cells[3].text),
      link: href.isEmpty ? null : Uri.parse(thwBase).resolve(href).toString(),
      markiert: star.contains('star.png'),
      options: options,
      status: current,
      bemerkung: note,
    ));
  }
  return Dienstplan(
    termine: termine,
    csrfToken: token,
    userName: userName,
    stand: DateTime.now(),
  );
}

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

String encodeDienstplan(Dienstplan p) => jsonEncode(p.toJson());
Dienstplan decodeDienstplan(String s) =>
    Dienstplan.fromJson(jsonDecode(s) as Map<String, dynamic>);
