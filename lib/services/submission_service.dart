import 'dart:io';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'gluten_analyzer.dart';

enum SubmissionKind { missing, correction }

class Submission {
  final String id;
  final String barcode;
  final SubmissionKind kind;
  final String? productName;
  final String? note;
  final String? ocrText;
  final String? frontPhotoPath;
  final String ingredientsPhotoPath;
  final DateTime createdAt;

  const Submission({
    required this.id,
    required this.barcode,
    required this.kind,
    required this.ingredientsPhotoPath,
    required this.createdAt,
    this.productName,
    this.note,
    this.ocrText,
    this.frontPhotoPath,
  });

  factory Submission.fromRow(Map<String, dynamic> row) => Submission(
        id: row['id'] as String,
        barcode: row['barcode'] as String,
        kind: row['kind'] == 'correction'
            ? SubmissionKind.correction
            : SubmissionKind.missing,
        productName: row['product_name'] as String?,
        note: row['note'] as String?,
        ocrText: row['ocr_text'] as String?,
        frontPhotoPath: row['front_photo_path'] as String?,
        ingredientsPhotoPath: row['ingredients_photo_path'] as String,
        createdAt: DateTime.tryParse('${row['created_at']}') ?? DateTime.now(),
      );
}

enum SubmissionError {
  // supabase yapılandırılmamış veya anonim oturum kapalı
  unavailable,
  // kullanıcı/saat veya günlük sınır aşıldı
  rateLimited,
  // bu barkod için çok fazla bekleyen bildirim var
  queueFull,
  // sunucu isteği reddetti (yol/izin)
  rejected,
  network,
}

class SubmissionException implements Exception {
  final SubmissionError error;
  final Object? cause;
  const SubmissionException(this.error, [this.cause]);

  String get userMessage => switch (error) {
        SubmissionError.unavailable =>
          'Bildirim servisi şu anda kullanılamıyor.',
        SubmissionError.rateLimited =>
          'Kısa sürede çok fazla bildirim gönderdiniz. Lütfen daha sonra '
              'tekrar deneyin.',
        SubmissionError.queueFull =>
          'Bu ürün için zaten incelenmeyi bekleyen bildirimler var. '
              'Teşekkürler!',
        SubmissionError.rejected => 'Bildirim kabul edilmedi.',
        SubmissionError.network =>
          'Bildirim gönderilemedi. İnternet bağlantınızı kontrol edin.',
      };

  @override
  String toString() => 'SubmissionException($error, $cause)';
}

typedef SupabaseClientProvider = SupabaseClient Function();

SupabaseClient _defaultClient() => Supabase.instance.client;

class SubmissionService {
  static const bucket = 'submissions';

  final SupabaseClientProvider _client;
  final bool _enabled;

  SubmissionService({SupabaseClientProvider? client, bool? enabled})
      : _client = client ?? _defaultClient,
        _enabled = enabled ?? AppConfig.hasSupabase;

  // sunucudaki yol kuralıyla aynı: <uid>/<barkod>/<24 hex>/<dosya>.jpg
  static String photoKey({
    required String userId,
    required String barcode,
    required String folderId,
    required String file,
  }) {
    final safeBarcode = barcode.replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
    return '$userId/$safeBarcode/$folderId/$file.jpg';
  }

  Future<void> submit({
    required String barcode,
    required SubmissionKind kind,
    required String ingredientsPhotoPath,
    String? frontPhotoPath,
    String? productName,
    String? note,
    String? ocrText,
  }) async {
    if (!_enabled) {
      throw const SubmissionException(SubmissionError.unavailable);
    }
    try {
      final db = _client();
      final userId = await _ensureSession(db);
      final folderId = randomId();

      final ingredientsKey = photoKey(
        userId: userId,
        barcode: barcode,
        folderId: folderId,
        file: 'ingredients',
      );
      await _upload(db, ingredientsKey, ingredientsPhotoPath);

      String? frontKey;
      if (frontPhotoPath != null) {
        frontKey = photoKey(
          userId: userId,
          barcode: barcode,
          folderId: folderId,
          file: 'front',
        );
        await _upload(db, frontKey, frontPhotoPath);
      }

      await db.from('submissions').insert({
        'barcode': barcode,
        'kind': kind.name,
        'product_name': clip(productName, 200),
        'note': clip(note, 1000),
        'ocr_text': clip(ocrText, 8000),
        'front_photo_path': frontKey,
        'ingredients_photo_path': ingredientsKey,
      });
    } on SubmissionException {
      rethrow;
    } on PostgrestException catch (e) {
      throw SubmissionException(mapPostgrestError(e), e);
    } on StorageException catch (e) {
      // yükleme politikası reddi: büyük olasılıkla saatlik dosya sınırı
      final denied = e.statusCode == '403' || e.statusCode == '400';
      throw SubmissionException(
          denied ? SubmissionError.rateLimited : SubmissionError.network, e);
    } on AuthException catch (e) {
      throw SubmissionException(SubmissionError.unavailable, e);
    } catch (e) {
      throw SubmissionException(SubmissionError.network, e);
    }
  }

  static SubmissionError mapPostgrestError(PostgrestException e) =>
      switch (e.hint) {
        'rate_limited' => SubmissionError.rateLimited,
        'barcode_queue_full' => SubmissionError.queueFull,
        _ => e.code == '42501'
            ? SubmissionError.rejected
            : SubmissionError.network,
      };

  // giriş yapmış yönetici varsa onu, yoksa cihaza özel anonim oturumu kullan
  Future<String> _ensureSession(SupabaseClient db) async {
    final current = db.auth.currentUser;
    if (current != null) return current.id;
    final response = await db.auth.signInAnonymously();
    final user = response.user;
    if (user == null) {
      throw const SubmissionException(SubmissionError.unavailable);
    }
    return user.id;
  }

  Future<void> _upload(SupabaseClient db, String key, String localPath) async {
    final bytes = await File(localPath).readAsBytes();
    await db.storage.from(bucket).uploadBinary(
          key,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
  }

  static String? clip(String? s, int max) {
    final t = s?.trim();
    if (t == null || t.isEmpty) return null;
    return t.length <= max ? t : t.substring(0, max);
  }

  static String randomId() {
    final r = Random.secure();
    return List.generate(
        12, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }
}

class AdminService {
  final SupabaseClientProvider _client;

  AdminService({SupabaseClientProvider? client})
      : _client = client ?? _defaultClient;

  SupabaseClient get _db => _client();

  // anonim bildirim oturumu yönetici girişi sayılmaz
  User? get currentUser {
    final user = _db.auth.currentUser;
    return (user == null || user.isAnonymous) ? null : user;
  }

  Future<void> signIn(String email, String password) =>
      _db.auth.signInWithPassword(email: email.trim(), password: password);

  Future<void> signOut() => _db.auth.signOut();

  Future<bool> isAdmin() async {
    final user = currentUser;
    if (user == null) return false;
    final row = await _db
        .from('admins')
        .select('user_id')
        .eq('user_id', user.id)
        .maybeSingle();
    return row != null;
  }

  Future<List<Submission>> pending() async {
    final rows = await _db
        .from('submissions')
        .select()
        .eq('status', 'pending')
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map(Submission.fromRow).toList();
  }

  Future<String> photoUrl(String key) =>
      _db.storage.from(SubmissionService.bucket).createSignedUrl(key, 3600);

  Future<Map<String, dynamic>?> existingProduct(String barcode) =>
      _db.from('products').select().eq('barcode', barcode).maybeSingle();

  // ürün kaydı ve bildirim durumu sunucuda tek işlemde güncellenir
  Future<void> approve({
    required Submission submission,
    required String name,
    required String ingredientsText,
    String? brand,
    String? tracesText,
    required bool glutenFreeClaim,
  }) =>
      _db.rpc('approve_submission', params: {
        'p_submission_id': submission.id,
        'p_name': name.trim(),
        'p_ingredients_text': ingredientsText.trim(),
        'p_brand': brand?.trim(),
        'p_traces_text': tracesText?.trim(),
        'p_gluten_free_claim': glutenFreeClaim,
      });

  Future<void> reject(Submission submission) => _db.rpc(
        'reject_submission',
        params: {'p_submission_id': submission.id},
      );

  static bool isAlreadyReviewed(Object error) =>
      error is PostgrestException && error.hint == 'already_reviewed';

  // onay öncesi önizleme
  AnalysisResult preview({
    required String ingredientsText,
    String tracesText = '',
    required bool glutenFreeClaim,
  }) =>
      GlutenAnalyzer.analyze(
        ingredientsText: ingredientsText,
        tracesText: tracesText,
        source: AnalysisSource.verified,
        glutenFreeClaim: glutenFreeClaim,
      );
}
