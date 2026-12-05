import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/flour_converter.dart';
import '../services/recipe_converter.dart';
import 'flour_converter_screen.dart';

class RecipeConverterScreen extends StatefulWidget {
  const RecipeConverterScreen({super.key});

  @override
  State<RecipeConverterScreen> createState() => _RecipeConverterScreenState();
}

class _RecipeConverterScreenState extends State<RecipeConverterScreen> {
  final _text = TextEditingController();
  FlourOptions _options = const FlourOptions();
  RecipeConversion? _result;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _convert() {
    FocusScope.of(context).unfocus();
    setState(() {
      _result = _text.text.trim().isEmpty
          ? null
          : RecipeConverter.convert(
              _text.text,
              type: _options.type,
              source: _options.source,
              single: _options.single,
              readyMixHasXanthan: _options.mixHasXanthan,
            );
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Tarif Dönüştürücü')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          const Text(
            'Tarifin tamamını yapıştırın. İçindeki buğday unu, irmik, bulgur, '
            'galeta unu gibi glütenli malzemeleri bulup glutensiz '
            'karşılıklarını önerelim.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('recipe_text'),
            controller: _text,
            minLines: 6,
            maxLines: 14,
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '2 su bardağı un\n1 yemek kaşığı irmik\n…',
            ),
          ),
          const SizedBox(height: 16),
          FlourOptionsPicker(
            options: _options,
            showSauce: false,
            onChanged: (o) {
              setState(() => _options = o);
              if (_result != null) _convert();
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.auto_fix_high),
            label: const Text('Dönüştür'),
            onPressed: _convert,
          ),
          if (result != null) ...[
            const SizedBox(height: 16),
            if (result.hits.isEmpty)
              const Card(
                elevation: 0,
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Bu tarifte glüten içeren bir malzeme bulamadık. Hazır '
                    'ürünlerin (baharat karışımı, sos, çikolata) ambalajını '
                    'yine de kontrol edin.',
                  ),
                ),
              )
            else ...[
              Text('${result.hits.length} malzeme değişmeli',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 8),
              for (final h in result.hits) _HitCard(hit: h),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text('Dönüştürülmüş tarif',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.copy),
                    label: const Text('Kopyala'),
                    onPressed: () async {
                      await Clipboard.setData(
                          ClipboardData(text: result.convertedText));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Tarif kopyalandı.')));
                    },
                  ),
                ],
              ),
              Card(
                elevation: 0,
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(result.convertedText),
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Glutensiz unla hamur daha çok sıvı ister ve dinlendirmek '
              'dokuyu iyileştirir. Ayrıntılı oranlar için un dönüştürücüye '
              'bakabilirsiniz.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _HitCard extends StatelessWidget {
  final RecipeHit hit;
  const _HitCard({required this.hit});

  @override
  Widget build(BuildContext context) {
    final flour = hit.flour;
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(hit.original,
                style: const TextStyle(
                    decoration: TextDecoration.lineThrough, fontSize: 13)),
            const SizedBox(height: 4),
            Text(hit.ingredient,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            if (flour == null)
              Text(hit.suggestion)
            else
              for (final l in [...flour.flours, ...flour.additives])
                Row(
                  children: [
                    Expanded(child: Text(l.name)),
                    Text(FlourConverter.formatGrams(l.grams),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
            if (hit.labelCheck)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(Icons.label_important,
                        size: 16, color: Colors.orange.shade900),
                    const SizedBox(width: 4),
                    const Expanded(
                      child: Text('Ambalajında "glutensiz" yazanı seçin.',
                          style: TextStyle(fontSize: 12)),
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
