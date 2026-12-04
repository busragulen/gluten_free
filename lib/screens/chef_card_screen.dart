import 'package:material_ui/material_ui.dart';

import '../data/chef_card_texts.dart';
import '../services/app_services.dart';

class ChefCardScreen extends StatefulWidget {
  const ChefCardScreen({super.key});

  @override
  State<ChefCardScreen> createState() => _ChefCardScreenState();
}

class _ChefCardScreenState extends State<ChefCardScreen> {
  String? _code;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _code ??= ServicesScope.of(context).profile.chefCardLanguage ?? 'tr';
  }

  void _select(String code) {
    setState(() => _code = code);
    ServicesScope.of(context).profile.setChefCardLanguage(code);
  }

  @override
  Widget build(BuildContext context) {
    final text = ChefCardText.byCode(_code);
    final turkish = ChefCardText.byCode('tr');
    return Scaffold(
      backgroundColor: const Color(0xFF1B5E20),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        title: const Text('Şef Kartı'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final t in chefCardTexts)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(t.language),
                        selected: t.code == text.code,
                        onSelected: (_) => _select(t.code),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _CardBody(text: text),
                  if (text.code != turkish.code)
                    Theme(
                      data: Theme.of(context).copyWith(
                        dividerColor: Colors.transparent,
                      ),
                      child: ExpansionTile(
                        iconColor: Colors.white,
                        collapsedIconColor: Colors.white70,
                        title: const Text(
                          'Türkçesini göster',
                          style: TextStyle(color: Colors.white),
                        ),
                        children: [_CardBody(text: turkish, compact: true)],
                      ),
                    ),
                  const SizedBox(height: 8),
                  const Text(
                    'Bu kartı restoranda garsona veya şefe gösterin. '
                    'İnternet bağlantısı gerekmez.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardBody extends StatelessWidget {
  final ChefCardText text;
  final bool compact;

  const _CardBody({required this.text, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final scale = compact ? 0.85 : 1.0;
    TextStyle style(double size, {FontWeight? weight}) => TextStyle(
          fontSize: size * scale,
          fontWeight: weight,
          color: Colors.black87,
          height: 1.3,
        );

    Widget section(String title, List<String> lines, IconData icon,
            Color color) =>
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 22 * scale),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title,
                        style: style(18, weight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(left: 30, bottom: 4),
                  child: Text('• $line', style: style(16)),
                ),
            ],
          ),
        );

    return Card(
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.no_food, color: Colors.red.shade700, size: 34 * scale),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(text.title,
                      style: style(26, weight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(text.intro, style: style(17)),
            section(text.cannotEatTitle, text.cannotEat, Icons.block,
                Colors.red.shade700),
            section(text.crossTitle, text.cross, Icons.warning_amber_rounded,
                Colors.orange.shade800),
            section(text.canEatTitle, [text.canEat], Icons.check_circle,
                Colors.green.shade700),
            const SizedBox(height: 16),
            Text(text.askMe, style: style(17, weight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(text.thanks, style: style(17)),
          ],
        ),
      ),
    );
  }
}
