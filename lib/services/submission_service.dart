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

class SubmissionService {
  static const _bucket = 'submissions';

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<void> submit({
    required String barcode,
    required SubmissionKind kind,
    required String ingredientsPhotoPath,
    String? frontPhotoPath,
    String? productName,
    String? note,
    String? ocrText,
  }) async {
    if (!AppConfig.hasSupabase) {
      throw StateError('Supabase yapılandırılmamış');
    }
    final safeBarcode = barcode.replaceAll(RegExp(r'[^0-9A-Za-z]'), '');
    final folder = '$safeBarcode/${_randomId()}';

    final ingredientsKey = '$folder/ingredients.jpg';
    await _upload(ingredientsKey, ingredientsPhotoPath);

    String? frontKey;
    if (frontPhotoPath != null) {
      frontKey = '$folder/front.jpg';
      await _upload(frontKey, frontPhotoPath);
    }

    await _db.from('submissions').insert({
      'barcode': barcode,
      'kind': kind.name,
      'product_name': _clip(productName, 200),
      'note': _clip(note, 1000),
      'ocr_text': _clip(ocrText, 8000),
      'front_photo_path': frontKey,
      'ingredients_photo_path': ingredientsKey,
    });
  }

  static Future<void> _upload(String key, String localPath) async {
    final bytes = await File(localPath).readAsBytes();
    await _db.storage.from(_bucket).uploadBinary(
          key,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
  }

  static String? _clip(String? s, int max) {
    final t = s?.trim();
    if (t == null || t.isEmpty) return null;
    return t.length <= max ? t : t.substring(0, max);
  }

  static String _randomId() {
    final r = Random.secure();
    return List.generate(12, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
  }
}

class AdminService {
  static SupabaseClient get _db => Supabase.instance.client;

  static User? get currentUser => _db.auth.currentUser;

  static Future<void> signIn(String email, String password) =>
      _db.auth.signInWithPassword(email: email.trim(), password: password);

  static Future<void> signOut() => _db.auth.signOut();

  static Future<bool> isAdmin() async {
    final user = currentUser;
    if (user == null) return false;
    final row = await _db
        .from('admins')
        .select('user_id')
        .eq('user_id', user.id)
        .maybeSingle();
    return row != null;
  }

  static Future<List<Submission>> pending() async {
    final rows = await _db
        .from('submissions')
        .select()
        .eq('status', 'pending')
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map(Submission.fromRow).toList();
  }

  static Future<String> photoUrl(String key) =>
      _db.storage.from('submissions').createSignedUrl(key, 3600);

  static Future<Map<String, dynamic>?> existingProduct(String barcode) =>
      _db.from('products').select().eq('barcode', barcode).maybeSingle();

  static Future<void> approve({
    required Submission submission,
    required String name,
    required String ingredientsText,
    String? brand,
    String? tracesText,
    required bool glutenFreeClaim,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final reviewer = currentUser?.email;
    await _db.from('products').upsert({
      'barcode': submission.barcode,
      'name': name.trim(),
      'brand': (brand?.trim().isEmpty ?? true) ? null : brand!.trim(),
      'ingredients_text': ingredientsText.trim(),
      'traces_text':
          (tracesText?.trim().isEmpty ?? true) ? null : tracesText!.trim(),
      'gluten_free_claim': glutenFreeClaim,
      'verified_by': reviewer,
      'verified_at': now,
      'updated_at': now,
    });
    await _markReviewed(submission.id, 'approved');
  }

  static Future<void> reject(Submission submission) =>
      _markReviewed(submission.id, 'rejected');

  static Future<void> _markReviewed(String id, String status) =>
      _db.from('submissions').update({
        'status': status,
        'reviewer': currentUser?.email,
        'reviewed_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', id);

  // onay öncesi önizleme
  static AnalysisResult preview({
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
