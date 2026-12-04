import 'package:material_ui/material_ui.dart';

import '../data/first_30_days.dart';
import '../services/app_services.dart';
import 'chef_card_screen.dart';
import 'flour_converter_screen.dart';
import 'profile_screen.dart';

class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      ServicesScope.of(context).guide.start();
    }
  }

  void _open(GuideLink link) {
    final Widget? screen = switch (link) {
      GuideLink.chefCard => const ChefCardScreen(),
      GuideLink.flourConverter => const FlourConverterScreen(),
      GuideLink.profile => const ProfileScreen(),
      GuideLink.scanner => null,
    };
    if (screen == null) {
      Navigator.pop(context);
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  static String _linkLabel(GuideLink link) => switch (link) {
        GuideLink.chefCard => 'Şef kartını aç',
        GuideLink.flourConverter => 'Un dönüştürücüyü aç',
        GuideLink.profile => 'Profili aç',
        GuideLink.scanner => 'Taramaya git',
      };

  Future<void> _confirmReset() async {
    final guide = ServicesScope.of(context).guide;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('İlerleme sıfırlansın mı?'),
        content: const Text('İşaretlediğiniz tüm adımlar temizlenir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sıfırla'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await guide.reset();
      await guide.start();
      // gün sayacı done setine bağlı değil, elle yenilenir
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final guide = ServicesScope.of(context).guide;
    return Scaffold(
      appBar: AppBar(
        title: const Text('İlk 30 Gün'),
        actions: [
          IconButton(
            tooltip: 'İlerlemeyi sıfırla',
            icon: const Icon(Icons.restart_alt),
            onPressed: _confirmReset,
          ),
        ],
      ),
      body: ValueListenableBuilder<Set<String>>(
        valueListenable: guide.done,
        builder: (context, done, _) {
          final total = guide.total;
          final day = guide.currentDay;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Text(
                'Yeni tanı aldıysanız bu rehber ilk ayınızı adım adım '
                'planlamanıza yardım eder. Adımları kendi hızınızda '
                'işaretleyin.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${done.length} / $total adım tamamlandı',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (day != null) Text('$day. gün'),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: total == 0 ? 0 : done.length / total,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              if (done.length >= total) ...[
                const SizedBox(height: 12),
                const Text(
                  'Tebrikler, ilk ayın temel adımlarını tamamladınız!',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
              const SizedBox(height: 8),
              for (final week in first30Days)
                _WeekTile(
                  week: week,
                  done: done,
                  onChanged: guide.setDone,
                  linkLabel: _linkLabel,
                  onLink: _open,
                ),
              const SizedBox(height: 16),
              const Text(
                'Bu rehber genel bilgilendirme amaçlıdır; tedaviniz için '
                'doktorunuzun ve diyetisyeninizin önerilerini esas alın.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WeekTile extends StatelessWidget {
  final GuideWeek week;
  final Set<String> done;
  final Future<void> Function(String id, bool value) onChanged;
  final String Function(GuideLink) linkLabel;
  final void Function(GuideLink) onLink;

  const _WeekTile({
    required this.week,
    required this.done,
    required this.onChanged,
    required this.linkLabel,
    required this.onLink,
  });

  @override
  Widget build(BuildContext context) {
    final count = week.steps.where((s) => done.contains(s.id)).length;
    final complete = count == week.steps.length;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(top: 12),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: !complete,
        leading: Icon(complete ? Icons.check_circle : Icons.calendar_month),
        title: Text('${week.title} · ${week.subtitle}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text('$count / ${week.steps.length}'),
        children: [
          for (final step in week.steps)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    value: done.contains(step.id),
                    onChanged: (v) => onChanged(step.id, v ?? false),
                    title: Text(step.title,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(step.body),
                  ),
                  if (step.link case final link?)
                    Padding(
                      padding: const EdgeInsets.only(left: 56),
                      child: TextButton.icon(
                        icon: const Icon(Icons.arrow_forward, size: 18),
                        label: Text(linkLabel(link)),
                        onPressed: () => onLink(link),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
