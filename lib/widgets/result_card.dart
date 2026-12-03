import 'package:material_ui/material_ui.dart';

import '../services/gluten_analyzer.dart';

const String kDisclaimer =
    'Bu uygulama alışverişinizi kolaylaştırmak için bilgilendirme amaçlıdır; '
    'tıbbi tavsiye yerine geçmez. Tüketim öncesi son kontrolü ambalaj '
    'üzerinden yapınız.';

Color statusColor(SafetyStatus status) => switch (status) {
      SafetyStatus.safe => Colors.green.shade800,
      SafetyStatus.likelySafe => const Color(0xFF558B2F),
      SafetyStatus.warning => Colors.amber.shade800,
      SafetyStatus.danger => Colors.red.shade700,
    };

IconData statusIcon(SafetyStatus status) => switch (status) {
      SafetyStatus.safe => Icons.verified,
      SafetyStatus.likelySafe => Icons.check,
      SafetyStatus.warning => Icons.warning_amber,
      SafetyStatus.danger => Icons.close,
    };

String formatDate(DateTime d) {
  final local = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year}';
}

class ResultAction {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;

  const ResultAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
  });
}

class ResultCard extends StatelessWidget {
  final AnalysisResult result;
  final String productName;
  final String? sourceLine;
  final List<ResultAction> actions;

  const ResultCard({
    super.key,
    required this.result,
    required this.productName,
    this.sourceLine,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    const white = TextStyle(color: Colors.white);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(statusIcon(result.status), color: Colors.white, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                result.title,
                style: white.copyWith(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          productName,
          style: const TextStyle(
              color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600),
        ),
        if (sourceLine != null) ...[
          const SizedBox(height: 4),
          Text(sourceLine!,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ],
        const SizedBox(height: 12),
        Text(result.summary, style: white.copyWith(fontSize: 15)),
        if (result.detectedItems.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Tespit Edilenler:',
              style: white.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          ...result.detectedItems.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $item', style: white.copyWith(fontSize: 14)),
            ),
          ),
        ],
        if (result.notes.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Bilgi Notları:',
              style: white.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          ...result.notes.map(
            (note) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('ⓘ $note', style: white.copyWith(fontSize: 13)),
            ),
          ),
        ],
        const SizedBox(height: 20),
        for (final a in actions) ...[
          SizedBox(
            width: double.infinity,
            child: a.primary
                ? ElevatedButton.icon(
                    icon: Icon(a.icon),
                    label: Text(a.label),
                    onPressed: a.onPressed,
                  )
                : OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white),
                    ),
                    icon: Icon(a.icon),
                    label: Text(a.label),
                    onPressed: a.onPressed,
                  ),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        const Text(kDisclaimer,
            style: TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }
}
