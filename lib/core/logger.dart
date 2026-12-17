/// Kleiner Log-Verlauf für den Absturzbericht (letzte 150 Zeilen).
class AppLog {
  static final List<String> _lines = [];

  static void add(String message) {
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    _lines.add('${two(t.hour)}:${two(t.minute)}:${two(t.second)} $message');
    if (_lines.length > 150) _lines.removeAt(0);
  }

  static String dump() => _lines.join('\n');
}
