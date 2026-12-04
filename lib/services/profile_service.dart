import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gluten_analyzer.dart';

// hassasiyet profili ve şef kartı dili cihazda saklanır
class ProfileService {
  static const _profileKey = 'sensitivity_profile_v1';
  static const _consentKey = 'flexible_consent_at_v1';
  static const _cardLanguageKey = 'chef_card_language_v1';

  final Future<SharedPreferences> Function() _prefs;

  final ValueNotifier<SensitivityProfile> profile =
      ValueNotifier(SensitivityProfile.strictCeliac);

  DateTime? _flexibleConsentAt;
  String? _cardLanguage;

  ProfileService({Future<SharedPreferences> Function()? prefs})
      : _prefs = prefs ?? SharedPreferences.getInstance;

  SensitivityProfile get current => profile.value;
  DateTime? get flexibleConsentAt => _flexibleConsentAt;
  String? get chefCardLanguage => _cardLanguage;

  Future<void> load() async {
    try {
      final prefs = await _prefs();
      final consentAt =
          DateTime.tryParse(prefs.getString(_consentKey) ?? '');
      // onay kaydı yoksa esnek profil açılmaz
      final flexible = prefs.getString(_profileKey) ==
              SensitivityProfile.flexible.name &&
          consentAt != null;
      _flexibleConsentAt = flexible ? consentAt : null;
      profile.value = flexible
          ? SensitivityProfile.flexible
          : SensitivityProfile.strictCeliac;
      _cardLanguage = prefs.getString(_cardLanguageKey);
    } catch (e) {
      debugPrint('Profil okunamadı: $e');
      profile.value = SensitivityProfile.strictCeliac;
    }
  }

  // esnek profile geçiş yalnızca kullanıcının açık onayıyla yapılır
  Future<void> enableFlexible({required bool consented, DateTime? now}) async {
    if (!consented) {
      throw StateError('Esnek profil için açık onay gerekli');
    }
    final at = now ?? DateTime.now();
    final prefs = await _prefs();
    await prefs.setString(_consentKey, at.toIso8601String());
    await prefs.setString(_profileKey, SensitivityProfile.flexible.name);
    _flexibleConsentAt = at;
    profile.value = SensitivityProfile.flexible;
  }

  Future<void> useStrict() async {
    final prefs = await _prefs();
    await prefs.setString(_profileKey, SensitivityProfile.strictCeliac.name);
    await prefs.remove(_consentKey);
    _flexibleConsentAt = null;
    profile.value = SensitivityProfile.strictCeliac;
  }

  void dispose() => profile.dispose();

  Future<void> setChefCardLanguage(String code) async {
    _cardLanguage = code;
    try {
      await (await _prefs()).setString(_cardLanguageKey, code);
    } catch (e) {
      debugPrint('Kart dili kaydedilemedi: $e');
    }
  }
}
