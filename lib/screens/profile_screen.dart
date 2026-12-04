import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/gluten_analyzer.dart';
import '../services/profile_service.dart';
import '../widgets/result_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profiles = ServicesScope.of(context).profile;
    return Scaffold(
      appBar: AppBar(title: const Text('Hassasiyet Profili')),
      body: ValueListenableBuilder<SensitivityProfile>(
        valueListenable: profiles.profile,
        builder: (context, current, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _ProfileOption(
              title: 'Sıkı Çölyak (önerilen)',
              description: 'Glüten içeren bileşenler kırmızı, eser miktar ve '
                  'çapraz bulaşma uyarıları sarı gösterilir. Çölyak hastaları '
                  'için tek güvenli seçenek budur.',
              icon: Icons.shield,
              selected: current == SensitivityProfile.strictCeliac,
              onTap: current == SensitivityProfile.strictCeliac
                  ? null
                  : () => _useStrict(context, profiles),
            ),
            const SizedBox(height: 12),
            _ProfileOption(
              title: 'Esnek',
              description: 'Glüten içeren bileşenler yine kırmızı gösterilir. '
                  'Yalnızca "eser miktar içerebilir" ve çapraz bulaşma '
                  'uyarıları sarı yerine not olarak gösterilir.',
              icon: Icons.tune,
              selected: current == SensitivityProfile.flexible,
              footer: current == SensitivityProfile.flexible &&
                      profiles.flexibleConsentAt != null
                  ? 'Onay tarihi: ${formatDate(profiles.flexibleConsentAt!)}'
                  : null,
              onTap: current == SensitivityProfile.flexible
                  ? null
                  : () => _askFlexible(context, profiles),
            ),
            const SizedBox(height: 24),
            const Text(
              'Profil yalnızca bu cihazda saklanır. Şef kartı her iki profilde '
              'de restorana sıkı kuralları anlatır.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _useStrict(BuildContext context, ProfileService profiles) async {
    await profiles.useStrict();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sıkı Çölyak profiline geçildi.')),
    );
  }

  Future<void> _askFlexible(
      BuildContext context, ProfileService profiles) async {
    final consented = await showDialog<bool>(
      context: context,
      builder: (_) => const _FlexibleConsentDialog(),
    );
    if (consented != true) return;
    await profiles.enableFlexible(consented: true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Esnek profil açıldı.')),
    );
  }
}

class _ProfileOption extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;
  final bool selected;
  final String? footer;
  final VoidCallback? onTap;

  const _ProfileOption({
    required this.title,
    required this.description,
    required this.icon,
    required this.selected,
    this.footer,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Text(description),
                    if (footer != null) ...[
                      const SizedBox(height: 6),
                      Text(footer!, style: const TextStyle(fontSize: 12)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? scheme.primary : scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlexibleConsentDialog extends StatefulWidget {
  const _FlexibleConsentDialog();

  @override
  State<_FlexibleConsentDialog> createState() => _FlexibleConsentDialogState();
}

class _FlexibleConsentDialogState extends State<_FlexibleConsentDialog> {
  bool _agreed = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded),
        title: const Text('Esnek profile geçilsin mi?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Esnek profilde "eser miktar glüten içerebilir" ve çapraz '
                'bulaşma uyarıları sarı gösterilmez. Çölyak hastaları için '
                'eser miktar glüten bile bağırsak hasarına yol açabilir.',
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _agreed,
                onChanged: (v) => setState(() => _agreed = v ?? false),
                title: const Text(
                  'Çölyak hastası değilim ya da doktorum eser miktar glütene '
                  'izin verdi. Çapraz bulaşma uyarılarının not olarak '
                  'gösterileceğini anlıyorum.',
                  style: TextStyle(fontSize: 14),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: _agreed ? () => Navigator.pop(context, true) : null,
            child: const Text('Esnek profile geç'),
          ),
        ],
      );
}
