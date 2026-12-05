import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/place_service.dart';
import '../widgets/result_card.dart';
import 'places_screen.dart';

const _answerLabels = {
  Answer.yes: 'Evet',
  Answer.no: 'Hayır',
  Answer.unknown: 'Bilmiyorum',
};

class PlaceDetailScreen extends StatefulWidget {
  final Place place;
  const PlaceDetailScreen({super.key, required this.place});

  @override
  State<PlaceDetailScreen> createState() => _PlaceDetailScreenState();
}

class _PlaceDetailScreenState extends State<PlaceDetailScreen> {
  List<PlaceReview>? _reviews;
  String? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final r =
          await ServicesScope.of(context).places.reviews(widget.place.id);
      if (mounted) {
        setState(() {
          _reviews = r;
          _error = null;
        });
      }
    } on PlaceException catch (e) {
      if (mounted) setState(() => _error = e.userMessage);
    }
  }

  PlaceReview? get _mine =>
      _reviews?.where((r) => r.mine).firstOrNull;

  Future<void> _review() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewFormScreen(place: widget.place, initial: _mine),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _deleteMine() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Değerlendirmeniz silinsin mi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ServicesScope.of(context).places.deleteMyReview(widget.place.id);
      _load();
    } on PlaceException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.userMessage)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviews = _reviews;
    final p = reviews == null ? widget.place : widget.place.withReviews(reviews);

    Widget row(String label, int yes, int no, {bool key = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontWeight: key ? FontWeight.bold : FontWeight.normal)),
              ),
              Text('$yes evet · $no hayır'),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(p.name)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              [
                placeCategoryLabels[p.category]!,
                if (p.city?.isNotEmpty == true) p.city!,
              ].join(' · '),
            ),
            if (p.address?.isNotEmpty == true) Text(p.address!),
            const SizedBox(height: 12),
            Card(
              elevation: 0,
              color: placeColor(p.safety).withValues(alpha: 0.12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.circle, size: 14, color: placeColor(p.safety)),
                        const SizedBox(width: 8),
                        Text(placeSafetyLabel(p.safety),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        const Spacer(),
                        if (p.avgRating != null)
                          Text('★ ${p.avgRating!.toStringAsFixed(1)}'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    row('Ayrı fritöz', p.fryerYes, p.fryerNo, key: true),
                    row('Ayrı tezgah / ekipman', p.prepYes, p.prepNo, key: true),
                    row('Personel bilgili', p.staffYes, p.staffNo),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text('Glutensiz menü var diyen: ${p.gfMenuYes}'),
                    ),
                    if (p.sickCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${p.sickCount} kişi yedikten sonra rahatsızlandığını '
                          'bildirdi.',
                          style: TextStyle(
                              color: Colors.red.shade800,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Bilgiler kullanıcı deneyimlerine dayanır ve değişebilir. '
              'Sipariş verirken çölyak olduğunuzu ve çapraz bulaşmayı '
              'mutlaka belirtin.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.rate_review),
              label: Text(_mine == null
                  ? 'Değerlendirme yaz'
                  : 'Değerlendirmemi düzenle'),
              onPressed: _review,
            ),
            const SizedBox(height: 16),
            Text('Değerlendirmeler (${reviews?.length ?? p.reviewCount})',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_error != null)
              Text(_error!)
            else if (reviews == null)
              const Center(child: CircularProgressIndicator())
            else if (reviews.isEmpty)
              const Text('Henüz değerlendirme yok. İlk siz yazın!')
            else
              for (final r in reviews)
                Card(
                  elevation: 0,
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('★' * r.rating),
                            const Spacer(),
                            Text(formatDate(r.createdAt),
                                style: const TextStyle(fontSize: 12)),
                            if (r.mine)
                              IconButton(
                                tooltip: 'Değerlendirmemi sil',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: _deleteMine,
                              ),
                          ],
                        ),
                        Text('Ayrı fritöz: ${_answerLabels[r.separateFryer]} · '
                            'Ayrı tezgah: ${_answerLabels[r.separatePrep]}'),
                        if (r.gotSick)
                          Text('Yedikten sonra rahatsızlandı',
                              style: TextStyle(color: Colors.red.shade800)),
                        if (r.comment?.isNotEmpty == true) ...[
                          const SizedBox(height: 4),
                          Text(r.comment!),
                        ],
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class ReviewFormScreen extends StatefulWidget {
  final Place place;
  final PlaceReview? initial;

  const ReviewFormScreen({super.key, required this.place, this.initial});

  @override
  State<ReviewFormScreen> createState() => _ReviewFormScreenState();
}

class _ReviewFormScreenState extends State<ReviewFormScreen> {
  late int _rating = widget.initial?.rating ?? 0;
  late Answer _fryer = widget.initial?.separateFryer ?? Answer.unknown;
  late Answer _prep = widget.initial?.separatePrep ?? Answer.unknown;
  late Answer _staff = widget.initial?.staffAware ?? Answer.unknown;
  late Answer _menu = widget.initial?.gfMenu ?? Answer.unknown;
  late bool _sick = widget.initial?.gotSick ?? false;
  late final _comment =
      TextEditingController(text: widget.initial?.comment ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ServicesScope.of(context).places.saveReview(
            widget.place.id,
            ReviewDraft(
              rating: _rating,
              separateFryer: _fryer,
              separatePrep: _prep,
              staffAware: _staff,
              gfMenu: _menu,
              gotSick: _sick,
              comment: _comment.text,
            ),
          );
      if (mounted) Navigator.pop(context, true);
    } on PlaceException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.userMessage)));
    }
  }

  Widget _question(String text, Answer value, ValueChanged<Answer> onChanged,
          {String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
            if (hint != null)
              Text(hint, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final a in Answer.values)
                  ChoiceChip(
                    label: Text(_answerLabels[a]!),
                    selected: value == a,
                    onSelected: (_) => setState(() => onChanged(a)),
                  ),
              ],
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.place.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _question('Glutensiz kızartmalar ayrı fritözde mi yapılıyor?', _fryer,
              (a) => _fryer = a,
              hint: 'Ortak yağda kızartılan patates bile glüten bulaştırır.'),
          _question('Glutensiz yemekler ayrı tezgah ve ekipmanla mı '
              'hazırlanıyor?', _prep, (a) => _prep = a),
          _question('Personel çölyak ve çapraz bulaşmayı biliyor mu?', _staff,
              (a) => _staff = a),
          _question('Glutensiz menü veya işaretli yemek var mı?', _menu,
              (a) => _menu = a),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Yedikten sonra rahatsızlandım'),
            value: _sick,
            onChanged: (v) => setState(() => _sick = v),
          ),
          const SizedBox(height: 8),
          const Text('Genel puan',
              style: TextStyle(fontWeight: FontWeight.bold)),
          Row(
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i yıldız',
                  icon: Icon(i <= _rating ? Icons.star : Icons.star_border,
                      color: Colors.amber.shade700),
                  onPressed: () => setState(() => _rating = i),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _comment,
            maxLength: 1000,
            maxLines: 4,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Yorum (isteğe bağlı)',
              hintText: 'Ne yediniz, garsona ne söylediniz?',
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _rating > 0 && !_saving ? _save : null,
            child: Text(_saving ? 'Gönderiliyor…' : 'Gönder'),
          ),
        ],
      ),
    );
  }
}
