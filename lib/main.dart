import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const CallerIdApp());

class CallerIdApp extends StatelessWidget {
  const CallerIdApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Numer dzwoniącego',
    theme: ThemeData(colorSchemeSeed: const Color(0xff126358)),
    darkTheme: ThemeData(
      colorSchemeSeed: const Color(0xff126358),
      brightness: Brightness.dark,
    ),
    home: const DirectoryScreen(),
  );
}

class DirectoryScreen extends StatefulWidget {
  const DirectoryScreen({super.key});

  @override
  State<DirectoryScreen> createState() => _DirectoryScreenState();
}

class _DirectoryScreenState extends State<DirectoryScreen>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('pl.marek.caller_id/calls');
  Map<String, String>? _directory;
  bool? _enabled;
  bool _busy = false;
  bool _loadFailed = false;
  bool _checkingStatus = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDirectory();
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _loadDirectory() async {
    setState(() => _loadFailed = false);
    try {
      final directory = await _channel.invokeMapMethod<String, String>(
        'loadDirectory',
      );
      if (!mounted) return;
      setState(() {
        _directory = directory;
        _loadFailed = directory == null;
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() => _loadFailed = true);
      _showMessage(error.message ?? 'Nie udało się odczytać listy numerów.');
    }
  }

  Future<void> _refreshStatus() async {
    if (_checkingStatus) return;
    setState(() => _checkingStatus = true);
    bool? enabled;
    try {
      enabled = await _channel.invokeMethod<bool>('isEnabled');
    } on PlatformException {
      enabled = null;
    }
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _checkingStatus = false;
    });
  }

  Future<void> _openSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on PlatformException {
      if (mounted) _showMessage('Nie udało się otworzyć ustawień iPhone’a.');
    }
  }

  Future<void> _edit([MapEntry<String, String>? entry]) async {
    final directory = _directory!;
    final updated = await showDialog<MapEntry<String, String>>(
      context: context,
      builder: (context) =>
          _EntryDialog(entry: entry, numbers: directory.keys.toSet()),
    );
    if (!mounted || updated == null) return;

    final next = Map<String, String>.of(directory);
    if (entry != null) next.remove(entry.key);
    next[updated.key] = updated.value;
    await _save(next);
  }

  Future<void> _delete(MapEntry<String, String> entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Usuń numer'),
        content: Text('Usunąć „${entry.value}” (+${entry.key})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _save(Map<String, String>.of(_directory!)..remove(entry.key));
  }

  Future<void> _save(Map<String, String> directory) async {
    setState(() => _busy = true);
    try {
      await _channel.invokeMethod<void>('saveDirectory', directory);
      if (!mounted) return;
      setState(() => _directory = directory);
      await _reload();
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage(error.message ?? 'Nie udało się zapisać listy numerów.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reload({bool manual = false}) async {
    if (manual) setState(() => _busy = true);
    try {
      final enabled = await _channel.invokeMethod<bool>('reloadIfEnabled');
      if (!mounted) return;
      setState(() => _enabled = enabled);
      if (manual && enabled == true) {
        _showMessage('Lista identyfikacji została odświeżona.');
      }
    } on PlatformException {
      if (!mounted) return;
      _showMessage('Nie udało się odświeżyć identyfikacji. Spróbuj ponownie.');
      await _refreshStatus();
    } finally {
      if (manual && mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final entries = _directory?.entries.toList()
      ?..sort((left, right) => left.value.compareTo(right.value));
    final status = switch (_enabled) {
      true => 'Identyfikacja połączeń włączona',
      false => 'Identyfikacja połączeń wyłączona',
      null =>
        _checkingStatus
            ? 'Sprawdzanie stanu identyfikacji…'
            : 'Nie udało się sprawdzić stanu identyfikacji.',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Numer dzwoniącego')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(status, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              'iPhone wyświetla etykietę podczas połączenia, jeśli numer '
              'pasuje do wpisu na liście. Kontakty telefonu mają pierwszeństwo.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _busy ? null : _openSettings,
                  child: const Text('Ustawienia identyfikacji'),
                ),
                if (_enabled == true)
                  OutlinedButton(
                    onPressed: _busy || entries == null
                        ? null
                        : () => _reload(manual: true),
                    child: const Text('Odśwież identyfikację'),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            if (_loadFailed)
              OutlinedButton(
                onPressed: _loadDirectory,
                child: const Text('Wczytaj listę ponownie'),
              )
            else if (entries == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Numery',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _edit(),
                    icon: const Icon(Icons.add),
                    label: const Text('Dodaj'),
                  ),
                ],
              ),
              if (_busy) const LinearProgressIndicator(),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Brak numerów na liście.'),
                ),
              for (final entry in entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.value),
                  subtitle: Text('+${entry.key}'),
                  onTap: _busy ? null : () => _edit(entry),
                  trailing: IconButton(
                    onPressed: _busy ? null : () => _delete(entry),
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Usuń numer',
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({required this.entry, required this.numbers});

  final MapEntry<String, String>? entry;
  final Set<String> numbers;

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  static final _phonePattern = RegExp(r'^\+[1-9][0-9]{1,14}$');
  static final _separators = RegExp(r'[\s().-]');

  final _form = GlobalKey<FormState>();
  late final _phone = TextEditingController(
    text: widget.entry == null ? '' : '+${widget.entry!.key}',
  );
  late final _label = TextEditingController(text: widget.entry?.value);

  String _normalizedPhone(String input) => input.replaceAll(_separators, '');

  String? _validatePhone(String? input) {
    final phone = _normalizedPhone(input ?? '');
    if (!_phonePattern.hasMatch(phone)) {
      return 'Wpisz numer z kodem kraju, np. +48.';
    }
    final digits = phone.substring(1);
    if (digits != widget.entry?.key && widget.numbers.contains(digits)) {
      return 'Ten numer jest już na liście.';
    }
    return null;
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      MapEntry(_normalizedPhone(_phone.text).substring(1), _label.text.trim()),
    );
  }

  @override
  void dispose() {
    _phone.dispose();
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.entry == null ? 'Dodaj numer' : 'Edytuj numer'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Numer z kodem kraju',
              ),
              validator: _validatePhone,
            ),
            TextFormField(
              controller: _label,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Etykieta'),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Wpisz etykietę.' : null,
              onFieldSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Anuluj'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Zapisz')),
    ],
  );
}
