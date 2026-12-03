import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'gluten_analyzer.dart';

class ScanHistoryItem {
  final String productName;
  final SafetyStatus status;
  final String title;
  final List<String> detectedItems;
  final DateTime scannedAt;

  ScanHistoryItem({
    required this.productName,
    required this.status,
    required this.title,
    required this.detectedItems,
    required this.scannedAt,
  });

  Map<String, dynamic> toJson() => {
        'productName': productName,
        'status': status.name,
        'title': title,
        'detectedItems': detectedItems,
        'scannedAt': scannedAt.toIso8601String(),
      };

  factory ScanHistoryItem.fromJson(Map<String, dynamic> json) {
    return ScanHistoryItem(
      productName: json['productName'] ?? 'İsimsiz Ürün',
      status: SafetyStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => SafetyStatus.warning,
      ),
      title: json['title'] ?? '',
      detectedItems: List<String>.from(json['detectedItems'] ?? []),
      scannedAt: DateTime.tryParse(json['scannedAt'] ?? '') ?? DateTime.now(),
    );
  }
}

class HistoryService {
  static const String _storageKey = 'scan_history_v1';

  static Future<List<ScanHistoryItem>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> rawList = prefs.getStringList(_storageKey) ?? [];
    return rawList
        .map((item) => ScanHistoryItem.fromJson(json.decode(item)))
        .toList();
  }

  static Future<void> addRecord(ScanHistoryItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> rawList = prefs.getStringList(_storageKey) ?? [];
    rawList.insert(0, json.encode(item.toJson())); // En yeni en üstte
    if (rawList.length > 50) rawList.removeLast(); // Son 50 taramayı tut
    await prefs.setStringList(_storageKey, rawList);
  }

  static Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }
}