import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/first_30_days.dart';

// ilk 30 gün rehberinde tamamlanan adımlar
class GuideService {
  static const _doneKey = 'guide_done_v1';
  static const _startedKey = 'guide_started_at_v1';

  final Future<SharedPreferences> Function() _prefs;
  final DateTime Function() _now;

  final ValueNotifier<Set<String>> done = ValueNotifier(const {});
  DateTime? _startedAt;

  GuideService({
    Future<SharedPreferences> Function()? prefs,
    DateTime Function()? now,
  })  : _prefs = prefs ?? SharedPreferences.getInstance,
        _now = now ?? DateTime.now;

  DateTime? get startedAt => _startedAt;

  int get total => first30DaysStepCount;
  bool get isComplete => done.value.length >= total;

  // rehbere başlandıysa kaçıncı gündeyiz (1-30)
  int? get currentDay {
    final start = _startedAt;
    if (start == null) return null;
    final days = _now().difference(start).inDays + 1;
    return days.clamp(1, 30);
  }

  Future<void> load() async {
    try {
      final prefs = await _prefs();
      final valid = {
        for (final w in first30Days)
          for (final s in w.steps) s.id,
      };
      done.value = Set.unmodifiable(
        (prefs.getStringList(_doneKey) ?? const []).where(valid.contains),
      );
      _startedAt = DateTime.tryParse(prefs.getString(_startedKey) ?? '');
    } catch (e) {
      debugPrint('Rehber ilerlemesi okunamadı: $e');
    }
  }

  Future<void> start() async {
    if (_startedAt != null) return;
    _startedAt = _now();
    try {
      await (await _prefs())
          .setString(_startedKey, _startedAt!.toIso8601String());
    } catch (e) {
      debugPrint('Rehber başlangıcı kaydedilemedi: $e');
    }
  }

  Future<void> setDone(String id, bool value) async {
    final next = {...done.value};
    value ? next.add(id) : next.remove(id);
    done.value = Set.unmodifiable(next);
    try {
      await (await _prefs()).setStringList(_doneKey, next.toList());
    } catch (e) {
      debugPrint('Rehber ilerlemesi kaydedilemedi: $e');
    }
  }

  void dispose() => done.dispose();

  Future<void> reset() async {
    done.value = const {};
    _startedAt = null;
    try {
      final prefs = await _prefs();
      await prefs.remove(_doneKey);
      await prefs.remove(_startedKey);
    } catch (e) {
      debugPrint('Rehber sıfırlanamadı: $e');
    }
  }
}
