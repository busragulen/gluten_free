import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/history_service.dart';
import '../services/journal_service.dart';
import '../widgets/result_card.dart';

String _two(int n) => n.toString().padLeft(2, '0');
String _time(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
String _dateTime(DateTime d) => '${formatDate(d)} ${_time(d)}';

String _ago(Duration d) {
  if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
  return '${d.inHours} saat önce';
}

class JournalScreen extends StatelessWidget {
  const JournalScreen({super.key});

  Future<void> _add(BuildContext context, JournalKind kind) async {
    final journal = ServicesScope.of(context).journal;
    final entry = await Navigator.push<JournalEntry>(
      context,
      MaterialPageRoute(builder: (_) => JournalEntryForm(kind: kind)),
    );
    if (entry == null) return;
    await journal.add(entry);
    // belirti kaydından hemen sonra olası tetikleyicilere bakılır
    if (entry.isSymptom && context.mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TriggerScreen(entryId: entry.id)),
      );
    }
  }

  void _remove(BuildContext context, JournalEntry e) {
    final journal = ServicesScope.of(context).journal;
    journal.remove(e.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('Kayıt silindi.'),
        action: SnackBarAction(
          label: 'Geri al',
          onPressed: () => journal.add(e),
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final journal = ServicesScope.of(context).journal;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Belirti Günlüğü'),
        actions: [
          IconButton(
            tooltip: 'Doktor özeti',
            icon: const Icon(Icons.summarize),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const JournalSummaryScreen()),
            ),
          ),
        ],
      ),
      body: ValueListenableBuilder<List<JournalEntry>>(
        valueListenable: journal.entries,
        builder: (context, entries, _) {
          final children = <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Gizli glütene tepki çoğu zaman 6–24 saat sonra çıkar. '
                'Belirtiyi kaydedin; son 24 saatte taradığınız ürünlerle ve '
                'dışarıda yediklerinizle eşleştirelim.',
              ),
            ),
          ];
          if (entries.isEmpty) {
            children.add(const Padding(
              padding: EdgeInsets.all(32),
              child: Text('Henüz kayıt yok.', textAlign: TextAlign.center),
            ));
          }
          DateTime? day;
          for (final e in entries) {
            final d = DateTime(e.at.year, e.at.month, e.at.day);
            if (d != day) {
              day = d;
              children.add(Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Text(formatDate(d),
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ));
            }
            children.add(Dismissible(
              key: ValueKey(e.id),
              direction: DismissDirection.endToStart,
              background: Container(
                color: Colors.red.shade700,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: const Icon(Icons.delete, color: Colors.white),
              ),
              onDismissed: (_) => _remove(context, e),
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(e.isSymptom ? Icons.sick : Icons.restaurant),
                ),
                title: Text(e.title),
                subtitle: Text([
                  _time(e.at),
                  if (e.isSymptom) severityLabels[e.severity]!,
                  if (e.note.isNotEmpty) e.note,
                  if (e.suspect != null) 'Şüphe: ${e.suspect}',
                ].join(' · ')),
                trailing:
                    e.isSymptom ? const Icon(Icons.chevron_right) : null,
                onTap: e.isSymptom
                    ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => TriggerScreen(entryId: e.id)),
                        )
                    : null,
              ),
            ));
          }
          children.add(const SizedBox(height: 96));
          return ListView(children: children);
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.sick),
                  label: const Text('Belirti ekle'),
                  onPressed: () => _add(context, JournalKind.symptom),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.restaurant),
                  label: const Text('Dışarıda yedim'),
                  onPressed: () => _add(context, JournalKind.meal),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class JournalEntryForm extends StatefulWidget {
  final JournalKind kind;
  const JournalEntryForm({super.key, required this.kind});

  @override
  State<JournalEntryForm> createState() => _JournalEntryFormState();
}

class _JournalEntryFormState extends State<JournalEntryForm> {
  final _symptoms = <Symptom>{};
  int _severity = 2;
  final _note = TextEditingController();
  final _place = TextEditingController();
  DateTime? _at;

  bool get _isSymptom => widget.kind == JournalKind.symptom;

  @override
  void dispose() {
    _note.dispose();
    _place.dispose();
    super.dispose();
  }

  Future<void> _pickTime(DateTime now) async {
    final current = _at ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null) return;
    final picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() => _at = picked.isAfter(now) ? now : picked);
  }

  void _save(JournalService journal) {
    final entry = JournalEntry(
      id: journal.newId(),
      kind: widget.kind,
      at: _at ?? journal.now(),
      symptoms: _isSymptom ? {..._symptoms} : const {},
      severity: _severity,
      note: _note.text.trim(),
      place: _isSymptom ? null : _place.text.trim(),
    );
    Navigator.pop(context, entry);
  }

  @override
  Widget build(BuildContext context) {
    final journal = ServicesScope.of(context).journal;
    final now = journal.now();
    final canSave = _isSymptom
        ? _symptoms.isNotEmpty
        : _place.text.trim().isNotEmpty || _note.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
          title: Text(_isSymptom ? 'Belirti ekle' : 'Dışarıda yediğim öğün')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (_isSymptom) ...[
            const Text('Ne hissediyorsunuz?',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final s in Symptom.values)
                  FilterChip(
                    label: Text(symptomLabels[s]!),
                    selected: _symptoms.contains(s),
                    onSelected: (v) => setState(
                        () => v ? _symptoms.add(s) : _symptoms.remove(s)),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Şiddet', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final e in severityLabels.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _severity == e.key,
                    onSelected: (_) => setState(() => _severity = e.key),
                  ),
              ],
            ),
          ] else ...[
            TextField(
              key: const Key('meal_place'),
              controller: _place,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Nerede? (restoran, arkadaş evi…)',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            key: const Key('journal_note'),
            controller: _note,
            maxLines: 3,
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: _isSymptom ? 'Not (isteğe bağlı)' : 'Ne yediniz?',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: Text(_at == null ? 'Şimdi' : _dateTime(_at!)),
            subtitle: Text(_isSymptom
                ? 'Belirti ne zaman başladı?'
                : 'Ne zaman yediniz?'),
            trailing: TextButton(
              onPressed: () => _pickTime(now),
              child: const Text('Değiştir'),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: canSave ? () => _save(journal) : null,
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
  }
}

class TriggerScreen extends StatefulWidget {
  final String entryId;
  const TriggerScreen({super.key, required this.entryId});

  @override
  State<TriggerScreen> createState() => _TriggerScreenState();
}

class _TriggerScreenState extends State<TriggerScreen> {
  List<ScanHistoryItem> _history = const [];
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loading) return;
    _loading = true;
    ServicesScope.of(context).history.getHistory().then((h) {
      if (mounted) setState(() => _history = h);
    }, onError: (Object e) => debugPrint('Geçmiş okunamadı: $e'));
  }

  Future<void> _customSuspect(JournalService journal, JournalEntry e) async {
    final controller = TextEditingController(text: e.suspect ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Neden şüpheleniyorsunuz?'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Örn. arkadaşımın keki'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null) {
      await journal.setSuspect(e.id, value.isEmpty ? null : value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final journal = ServicesScope.of(context).journal;
    return Scaffold(
      appBar: AppBar(title: const Text('Olası tetikleyiciler')),
      body: ValueListenableBuilder<List<JournalEntry>>(
        valueListenable: journal.entries,
        builder: (context, _, _) {
          final e = journal.find(widget.entryId);
          if (e == null) return const Center(child: Text('Kayıt bulunamadı.'));
          final candidates = journal.candidatesFor(e, _history);
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.sick)),
                title: Text(e.title),
                subtitle: Text(
                    '${_dateTime(e.at)} · ${severityLabels[e.severity]}'),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'Belirtiden önceki 24 saat. 6–24 saat öncesi tipik süredir. '
                  'Taradığınız her ürünü yemiş olmayabilirsiniz; şüphelendiğiniz '
                  'kaydı seçin.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
              const Divider(height: 1),
              if (candidates.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Bu sürede tarama veya dışarıda yemek kaydı yok.',
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final c in candidates)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        c.status == null ? null : statusColor(c.status!),
                    child: Icon(
                      c.kind == CandidateKind.meal
                          ? Icons.restaurant
                          : statusIcon(c.status!),
                      color: c.status == null ? null : Colors.white,
                    ),
                  ),
                  title: Text(c.label),
                  subtitle: Text([
                    _ago(c.before),
                    if (c.inTypicalWindow) 'tipik süre',
                    if (c.detail != null) c.detail!,
                  ].join(' · ')),
                  trailing: Icon(
                    e.suspect == c.label
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: e.suspect == c.label ? Colors.red.shade700 : null,
                  ),
                  onTap: () => journal.setSuspect(
                      e.id, e.suspect == c.label ? null : c.label),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.edit),
                  label: Text(e.suspect != null &&
                          !candidates.any((c) => c.label == e.suspect)
                      ? 'Şüphe: ${e.suspect}'
                      : 'Listede yok, kendim yazayım'),
                  onPressed: () => _customSuspect(journal, e),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class JournalSummaryScreen extends StatefulWidget {
  const JournalSummaryScreen({super.key});

  @override
  State<JournalSummaryScreen> createState() => _JournalSummaryScreenState();
}

class _JournalSummaryScreenState extends State<JournalSummaryScreen> {
  int _days = 30;

  @override
  Widget build(BuildContext context) {
    final journal = ServicesScope.of(context).journal;
    final summary = JournalSummary.build(journal.entries.value,
        now: journal.now(), days: _days);
    final text = summary.toText();
    Widget stat(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(label)),
              Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        );
    final avg = summary.averageSeverity;

    return Scaffold(
      appBar: AppBar(title: const Text('Doktor özeti')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final d in const [7, 30, 90])
                ChoiceChip(
                  label: Text('Son $d gün'),
                  selected: _days == d,
                  onSelected: (_) => setState(() => _days = d),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  stat('Belirti görülen gün', '${summary.symptomDays}'),
                  stat('Belirti kaydı', '${summary.symptoms.length}'),
                  if (avg != null)
                    stat('Ortalama şiddet', JournalSummary.severityText(avg)),
                  stat('Dışarıda yenen öğün', '${summary.meals.length}'),
                  if (summary.frequency.isNotEmpty) ...[
                    const Divider(),
                    const Text('En sık belirtiler',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    for (final f in summary.frequency.take(5))
                      stat(symptomLabels[f.key]!, '${f.value}'),
                  ],
                  if (summary.suspects.isNotEmpty) ...[
                    const Divider(),
                    const Text('Şüphelenilen tetikleyiciler',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    for (final s in summary.suspects.take(5))
                      stat(s.key, '${s.value}'),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Özeti kopyala'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Özet kopyalandı. Mesaja veya e-postaya '
                      'yapıştırabilirsiniz.')));
            },
          ),
          const SizedBox(height: 16),
          const Text('Önizleme', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SelectableText(text, style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 16),
          const Text(
            'Bu özet tanı koymaz; yalnızca doktorunuz veya diyetisyeninizle '
            'konuşurken hatırlatıcı olarak kullanın.',
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }
}
