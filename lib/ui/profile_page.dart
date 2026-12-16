import 'package:flutter/material.dart';

import '../thw/forms.dart';
import '../thw/thw_client.dart';
import 'common.dart';

class ProfilePage extends StatefulWidget {
  final ThwClient client;
  final LogoutFn onLogout;

  const ProfilePage({super.key, required this.client, required this.onLogout});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  FormSpec? _form;
  Uri? _pageUrl;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _error;
  List<String> _formErrors = const [];
  int _gen = 0;

  static final _url = Uri.parse('$thwBase/intern/profil/');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.client.fetchPage(_url);
      if (!mounted) return;
      final f = parseMainForm(res.body, res.url);
      setState(() {
        _form = f;
        _pageUrl = res.url;
        _formErrors = const [];
        _dirty = false;
        _gen++;
        _loading = false;
        if (f == null) _error = 'Das Profilformular wurde nicht gefunden.';
      });
    } on ThwLoginException catch (e) {
      if (!mounted) return;
      await widget.onLogout(message: e.message);
    } on ThwException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Unerwarteter Fehler: $e';
      });
    }
  }

  void _snack(String t) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _save() async {
    final f = _form;
    if (f == null || _saving) return;
    setState(() {
      _saving = true;
      _formErrors = const [];
    });
    try {
      final res = await widget.client.postForm(f.action, f.toPost(), _pageUrl ?? _url);
      if (!mounted) return;
      final errors = parseFormErrors(res.body);
      if (errors.isNotEmpty) {
        setState(() {
          _saving = false;
          _formErrors = errors;
        });
        return;
      }
      // Frisch laden, damit der Stand der des Servers ist (Passwortfelder leer).
      setState(() => _saving = false);
      await _load();
      if (mounted) _snack('Profil gespeichert');
    } on ThwLoginException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await widget.onLogout(message: e.message);
    } on ThwException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Speichern fehlgeschlagen: ${e.message}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Speichern fehlgeschlagen: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Benutzerprofil'),
        actions: [
          IconButton(
              tooltip: 'Neu laden',
              onPressed: _loading || _saving ? null : _load,
              icon: const Icon(Icons.refresh)),
          ThwMenu(client: widget.client, onLogout: widget.onLogout),
        ],
        bottom: _loading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(minHeight: 3))
            : null,
      ),
      body: _body(),
      bottomNavigationBar: _dirty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  OutlinedButton(
                      onPressed: _saving ? null : _load,
                      child: const Text('Verwerfen')),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Speichern'),
                    ),
                  ),
                ]),
              ),
            )
          : null,
    );
  }

  Widget _body() {
    final f = _form;
    if (f == null) {
      if (_error != null) {
        return RefreshIndicator(
            onRefresh: _load, child: ErrorView(message: _error!, onRetry: _load));
      }
      return const SizedBox.shrink();
    }
    final children = <Widget>[];
    if (_formErrors.isNotEmpty) {
      children.add(Card(
        color: Theme.of(context).colorScheme.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final e in _formErrors) Text(e)],
          ),
        ),
      ));
      children.add(const SizedBox(height: 12));
    }
    String? section;
    for (final field in f.fields) {
      if (!field.visible) continue;
      if (field.section != section) {
        section = field.section;
        if (section.isNotEmpty) {
          children.add(Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Text(section,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary)),
          ));
        }
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _fieldWidget(field),
      ));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        key: ValueKey(_gen),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: children,
      ),
    );
  }

  void _changed() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Widget _fieldWidget(FormFieldSpec field) {
    switch (field.type) {
      case 'select':
        return DropdownButtonFormField<String>(
          initialValue: field.options.any((o) => o.value == field.value)
              ? field.value
              : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: field.label),
          items: [
            for (final o in field.options)
              DropdownMenuItem(value: o.value, child: Text(o.label)),
          ],
          onChanged: _saving
              ? null
              : (v) {
                  if (v == null) return;
                  field.value = v;
                  _changed();
                },
        );
      case 'checkbox':
        return StatefulBuilder(
          builder: (context, set) => CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(field.label.isEmpty ? field.name : field.label),
            value: field.checked,
            onChanged: _saving
                ? null
                : (v) {
                    set(() => field.checked = v ?? false);
                    _changed();
                  },
          ),
        );
      default:
        final pw = field.type == 'password';
        return TextFormField(
          initialValue: field.value,
          enabled: !_saving,
          obscureText: pw,
          autocorrect: false,
          enableSuggestions: !pw,
          maxLines: field.type == 'textarea' ? 4 : 1,
          keyboardType: switch (field.type) {
            'email' => TextInputType.emailAddress,
            'tel' => TextInputType.phone,
            'number' => TextInputType.number,
            'textarea' => TextInputType.multiline,
            _ => TextInputType.text,
          },
          decoration: InputDecoration(
            labelText: field.label.isEmpty ? field.name : field.label,
            helperText: pw ? 'Leer lassen, um das Passwort nicht zu ändern' : null,
          ),
          onChanged: (v) {
            field.value = v;
            _changed();
          },
        );
    }
  }
}
