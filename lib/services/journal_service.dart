import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gluten_analyzer.dart';
import 'history_service.dart';

enum Symptom {
  bloating,
  abdominalPain,
  diarrhea,
  constipation,
  nausea,
  fatigue,
  brainFog,
  headache,
  rash,
  jointPain,
  mouthUlcer,
  other,
}

const symptomLabels = {
  Symptom.bloating: 'Şişkinlik',
  Symptom.abdominalPain: 'Karın ağrısı',
  Symptom.diarrhea: 'İshal',
  Symptom.constipation: 'Kabızlık',
  Symptom.nausea: 'Bulantı',
  Symptom.fatigue: 'Yorgunluk',
  Symptom.brainFog: 'Beyin sisi',
  Symptom.headache: 'Baş ağrısı',
  Symptom.rash: 'Cilt döküntüsü',
  Symptom.jointPain: 'Eklem ağrısı',
  Symptom.mouthUlcer: 'Ağız yarası',
  Symptom.other: 'Diğer',
};

const severityLabels = {1: 'Hafif', 2: 'Orta', 3: 'Şiddetli'};

enum JournalKind { symptom, meal }

class JournalEntry {
  final String id;
  final JournalKind kind;
  final DateTime at;
  final Set<Symptom> symptoms;
  final int severity;
  // belirtide not, öğünde ne yenildiği
  final String note;
  // öğünde nerede yenildiği
  final String? place;
  // belirtide kullanıcının şüphelendiği tetikleyici
  final String? suspect;

  const JournalEntry({
    required this.id,
    required this.kind,
    required this.at,
    this.symptoms = const {},
    this.severity = 2,
    this.note = '',
    this.place,
    this.suspect,
  });

  bool get isSymptom => kind == JournalKind.symptom;

  String get title => isSymptom
      ? symptoms.map((s) => symptomLabels[s]!).join(', ')
      : (place?.isNotEmpty == true ? place! : 'Dışarıda yemek');

  JournalEntry withSuspect(String? value) => JournalEntry(
        id: id,
        kind: kind,
        at: at,
        symptoms: symptoms,
        severity: severity,
        note: note,
        place: place,
        suspect: value,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'at': at.toIso8601String(),
        if (symptoms.isNotEmpty) 'symptoms': [for (final s in symptoms) s.name],
        'severity': severity,
        if (note.isNotEmpty) 'note': note,
        if (place != null) 'place': place,
        if (suspect != null) 'suspect': suspect,
      };

  factory JournalEntry.fromJson(Map<String, dynamic> json) => JournalEntry(
        id: json['id'] as String,
        kind: JournalKind.values.byName(json['kind'] as String),
        at: DateTime.parse(json['at'] as String),
        symptoms: {
          for (final s in (json['symptoms'] as List? ?? const []))
            ...Symptom.values.where((v) => v.name == s),
        },
        severity: ((json['severity'] as num?)?.toInt() ?? 2).clamp(1, 3),
        note: json['note'] as String? ?? '',
        place: json['place'] as String?,
        suspect: json['suspect'] as String?,
      );
}

enum CandidateKind { scan, meal }

// belirtiden önceki 24 saatte taranan ürün veya dışarıda yenen öğün
class TriggerCandidate {
  final CandidateKind kind;
  final String label;
  final String? detail;
  final DateTime at;
  final SafetyStatus? status;
  final Duration before;

  const TriggerCandidate({
    required this.kind,
    required this.label,
    required this.at,
    required this.before,
    this.detail,
    this.status,
  });

  // gizli glüten tepkileri çoğunlukla 6-24 saat sonra başlar
  bool get inTypicalWindow => before.inHours >= 6 && before.inHours < 24;

  bool get risky =>
      status == SafetyStatus.warning || status == SafetyStatus.danger;
}

class JournalService {
  static const _storageKey = 'journal_v1';
  static const int maxItems = 500;
  static const window = Duration(hours: 24);

  final Future<SharedPreferences> Function() _prefs;
  final DateTime Function() _now;
  int _seq = 0;

  final ValueNotifier<List<JournalEntry>> entries = ValueNotifier(const []);

  JournalService({
    Future<SharedPreferences> Function()? prefs,
    DateTime Function()? now,
  })  : _prefs = prefs ?? SharedPreferences.getInstance,
        _now = now ?? DateTime.now;

  DateTime now() => _now();

  String newId() => '${_now().microsecondsSinceEpoch}-${_seq++}';

  Future<void> load() async {
    try {
      final raw = (await _prefs()).getStringList(_storageKey) ?? const [];
      final list = <JournalEntry>[];
      for (final r in raw) {
        try {
          list.add(JournalEntry.fromJson(json.decode(r)));
        } catch (_) {
          // bozuk kayıt atlanır
        }
      }
      entries.value = List.unmodifiable(_sorted(list));
    } catch (e) {
      debugPrint('Günlük okunamadı: $e');
    }
  }

  Future<void> add(JournalEntry entry) => _save([
        entry,
        ...entries.value.where((e) => e.id != entry.id),
      ]);

  Future<void> remove(String id) =>
      _save(entries.value.where((e) => e.id != id).toList());

  Future<void> setSuspect(String id, String? suspect) => _save([
        for (final e in entries.value) e.id == id ? e.withSuspect(suspect) : e,
      ]);

  JournalEntry? find(String id) {
    for (final e in entries.value) {
      if (e.id == id) return e;
    }
    return null;
  }

  void dispose() => entries.dispose();

  // belirtiden önceki 24 saatteki taramalar ve öğünler, en yakından eskiye
  List<TriggerCandidate> candidatesFor(
    JournalEntry symptom,
    List<ScanHistoryItem> history,
  ) {
    final from = symptom.at.subtract(window);
    bool inRange(DateTime t) => !t.isBefore(from) && !t.isAfter(symptom.at);
    final list = <TriggerCandidate>[
      for (final h in history)
        if (inRange(h.scannedAt))
          TriggerCandidate(
            kind: CandidateKind.scan,
            label: h.productName,
            detail: h.title,
            at: h.scannedAt,
            status: h.status,
            before: symptom.at.difference(h.scannedAt),
          ),
      for (final m in entries.value)
        if (!m.isSymptom && inRange(m.at))
          TriggerCandidate(
            kind: CandidateKind.meal,
            label: m.title,
            detail: m.note.isEmpty ? null : m.note,
            at: m.at,
            before: symptom.at.difference(m.at),
          ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return list;
  }

  static List<JournalEntry> _sorted(List<JournalEntry> list) =>
      list..sort((a, b) => b.at.compareTo(a.at));

  Future<void> _save(List<JournalEntry> list) async {
    final sorted = _sorted([...list]).take(maxItems).toList();
    entries.value = List.unmodifiable(sorted);
    try {
      await (await _prefs()).setStringList(
        _storageKey,
        [for (final e in sorted) json.encode(e.toJson())],
      );
    } catch (e) {
      debugPrint('Günlük kaydedilemedi: $e');
    }
  }
}

// doktor / diyetisyen için dönem özeti
class JournalSummary {
  final DateTime from;
  final DateTime to;
  final List<JournalEntry> symptoms;
  final List<JournalEntry> meals;

  JournalSummary._(this.from, this.to, this.symptoms, this.meals);

  factory JournalSummary.build(
    List<JournalEntry> entries, {
    required DateTime now,
    int days = 30,
  }) {
    final from = now.subtract(Duration(days: days));
    final inRange =
        entries.where((e) => !e.at.isBefore(from) && !e.at.isAfter(now));
    return JournalSummary._(
      from,
      now,
      inRange.where((e) => e.isSymptom).toList(),
      inRange.where((e) => !e.isSymptom).toList(),
    );
  }

  int get symptomDays => {
        for (final e in symptoms) DateTime(e.at.year, e.at.month, e.at.day),
      }.length;

  // en sıktan aza
  List<MapEntry<Symptom, int>> get frequency {
    final counts = <Symptom, int>{};
    for (final e in symptoms) {
      for (final s in e.symptoms) {
        counts[s] = (counts[s] ?? 0) + 1;
      }
    }
    return counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
  }

  double? get averageSeverity => symptoms.isEmpty
      ? null
      : symptoms.fold<int>(0, (s, e) => s + e.severity) / symptoms.length;

  List<MapEntry<String, int>> get suspects {
    final counts = <String, int>{};
    for (final e in symptoms) {
      final s = e.suspect;
      if (s != null && s.isNotEmpty) counts[s] = (counts[s] ?? 0) + 1;
    }
    return counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
  }

  static String _date(DateTime d) =>
      '${_two(d.day)}.${_two(d.month)}.${d.year}';
  static String _time(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
  static String _two(int n) => n.toString().padLeft(2, '0');

  static String severityText(double avg) => avg < 1.5
      ? 'Hafif'
      : avg < 2.5
          ? 'Orta'
          : 'Şiddetli';

  String toText() {
    final b = StringBuffer()
      ..writeln('Belirti Özeti (${_date(from)} – ${_date(to)})')
      ..writeln()
      ..writeln('Belirti görülen gün: $symptomDays')
      ..writeln('Belirti kaydı: ${symptoms.length}');
    if (frequency.isNotEmpty) {
      b.writeln('En sık belirtiler: ${frequency.map((e) => '${symptomLabels[e.key]} (${e.value})').join(', ')}');
    }
    final avg = averageSeverity;
    if (avg != null) b.writeln('Ortalama şiddet: ${severityText(avg)}');
    b.writeln('Dışarıda yenen öğün: ${meals.length}');
    if (suspects.isNotEmpty) {
      b.writeln('Şüphelenilen tetikleyiciler: ${suspects.map((e) => '${e.key} (${e.value})').join(', ')}');
    }
    final all = [...symptoms, ...meals]..sort((a, b) => a.at.compareTo(b.at));
    if (all.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Kayıtlar:');
      for (final e in all) {
        final when = '${_date(e.at)} ${_time(e.at)}';
        if (e.isSymptom) {
          b.write('$when – ${e.title} (${severityLabels[e.severity]})');
          if (e.note.isNotEmpty) b.write('. Not: ${e.note}');
          if (e.suspect != null) b.write('. Şüphe: ${e.suspect}');
        } else {
          b.write('$when – Dışarıda: ${e.title}');
          if (e.note.isNotEmpty) b.write(' (${e.note})');
        }
        b.writeln();
      }
    }
    return b.toString().trimRight();
  }
}
