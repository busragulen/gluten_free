import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/flour_converter.dart';

class FlourConverterScreen extends StatefulWidget {
  const FlourConverterScreen({super.key});

  @override
  State<FlourConverterScreen> createState() => _FlourConverterScreenState();
}

class _FlourConverterScreenState extends State<FlourConverterScreen> {
  final _amount = TextEditingController(text: '250');
  FlourUnit _unit = FlourUnit.gram;
  FlourOptions _options = const FlourOptions();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? get _parsedAmount =>
      double.tryParse(_amount.text.trim().replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) {
    final amount = _parsedAmount;
    final conversion = amount == null || amount <= 0 || amount > 10000
        ? null
        : FlourConverter.convert(
            FlourConverter.toGrams(amount, _unit),
            _options.type,
            source: _options.source,
            single: _options.single,
            readyMixHasXanthan: _options.mixHasXanthan,
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Glutensiz Un Dönüştürücü')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Tarifteki buğday unu',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('flour_amount'),
                  controller: _amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: 'Miktar',
                    errorText: amount == null || amount <= 0
                        ? 'Bir miktar girin'
                        : amount > 10000
                            ? 'Miktar çok büyük'
                            : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<FlourUnit>(
                value: _unit,
                items: [
                  for (final u in FlourUnit.values)
                    DropdownMenuItem(
                        value: u, child: Text(FlourConverter.unitLabels[u]!)),
                ],
                onChanged: (u) => setState(() => _unit = u ?? _unit),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FlourOptionsPicker(
            options: _options,
            onChanged: (o) => setState(() => _options = o),
          ),
          const SizedBox(height: 12),
          if (conversion != null) _ResultView(conversion: conversion),
        ],
      ),
    );
  }
}

class FlourOptions {
  final RecipeType type;
  final FlourSource source;
  final SingleFlour single;
  final bool mixHasXanthan;

  const FlourOptions({
    this.type = RecipeType.cake,
    this.source = FlourSource.blend,
    this.single = SingleFlour.rice,
    this.mixHasXanthan = true,
  });

  FlourOptions copyWith({
    RecipeType? type,
    FlourSource? source,
    SingleFlour? single,
    bool? mixHasXanthan,
  }) =>
      FlourOptions(
        type: type ?? this.type,
        source: source ?? this.source,
        single: single ?? this.single,
        mixHasXanthan: mixHasXanthan ?? this.mixHasXanthan,
      );
}

// tarif türü ve kullanılacak un; un ve tarif dönüştürücüde ortak
class FlourOptionsPicker extends StatelessWidget {
  final FlourOptions options;
  final ValueChanged<FlourOptions> onChanged;
  final bool showSauce;

  const FlourOptionsPicker({
    super.key,
    required this.options,
    required this.onChanged,
    this.showSauce = true,
  });

  @override
  Widget build(BuildContext context) {
    final o = options;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Ne yapıyorsunuz?',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final t in RecipeType.values)
              if (showSauce || t != RecipeType.sauce)
                ChoiceChip(
                  label: Text(FlourConverter.recipeLabels[t]!),
                  selected: o.type == t,
                  onSelected: (_) => onChanged(o.copyWith(type: t)),
                ),
          ],
        ),
        if (o.type != RecipeType.sauce) ...[
          const SizedBox(height: 16),
          const Text('Hangi unu kullanacaksınız?',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final s in FlourSource.values)
                ChoiceChip(
                  label: Text(FlourConverter.sourceLabels[s]!),
                  selected: o.source == s,
                  onSelected: (_) => onChanged(o.copyWith(source: s)),
                ),
            ],
          ),
          if (o.source == FlourSource.single) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final f in SingleFlour.values)
                  ChoiceChip(
                    label: Text(FlourConverter.singleLabels[f]!),
                    selected: o.single == f,
                    onSelected: (_) => onChanged(o.copyWith(single: f)),
                  ),
              ],
            ),
          ],
          if (o.source == FlourSource.readyMix)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title:
                  const Text('Karışımın içindekilerde ksantan (E415) yazıyor'),
              value: o.mixHasXanthan,
              onChanged: (v) =>
                  onChanged(o.copyWith(mixHasXanthan: v ?? true)),
            ),
        ],
      ],
    );
  }
}

class _ResultView extends StatelessWidget {
  final FlourConversion conversion;
  const _ResultView({required this.conversion});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget line(FlourLine l) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Expanded(child: Text(l.name)),
              Text(FlourConverter.formatGrams(l.grams),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        );

    return Card(
      elevation: 0,
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${FlourConverter.formatGrams(conversion.wheatGrams)} buğday unu yerine',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...conversion.flours.map(line),
            if (conversion.additives.isNotEmpty) ...[
              const Divider(),
              ...conversion.additives.map(line),
              const SizedBox(height: 4),
              const Text('1 çay kaşığı ksantan ≈ 3 g',
                  style: TextStyle(fontSize: 12)),
            ],
            const SizedBox(height: 12),
            for (final tip in conversion.tips)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $tip', style: const TextStyle(fontSize: 13)),
              ),
            const SizedBox(height: 4),
            const Text(
              'Oranlar başlangıç içindir; un markasına göre sıvıyı biraz '
              'ayarlamanız gerekebilir. Su bardağı ölçüsü yaklaşık 110 g '
              'kabul edilir.',
              style: TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
