import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/favorites_service.dart';
import '../services/gluten_analyzer.dart';
import '../widgets/result_card.dart';

// seçilen ürünün barkodunu geri döner, ana ekran güncel bilgiyle yeniden sorgular
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  bool _onlySafe = false;

  static bool _isSafe(SafetyStatus s) =>
      s == SafetyStatus.safe || s == SafetyStatus.likelySafe;

  Future<void> _remove(FavoritesService favorites, FavoriteProduct f) async {
    final index =
        favorites.items.value.indexWhere((e) => e.barcode == f.barcode);
    await favorites.remove(f.barcode);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${f.product.name} favorilerden çıkarıldı.'),
        action: SnackBarAction(
          label: 'Geri al',
          onPressed: () => favorites.restore(f, index: index),
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final services = ServicesScope.of(context);
    final favorites = services.favorites;
    final profile = services.profile.current;

    return Scaffold(
      appBar: AppBar(title: const Text('Favoriler & Güvenli Ürünler')),
      body: ValueListenableBuilder<List<FavoriteProduct>>(
        valueListenable: favorites.items,
        builder: (context, items, _) {
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Henüz favori ürün yok.\n\nBir ürünü taradıktan sonra '
                  '"Favorilere Ekle" ile buraya kaydedebilirsiniz. '
                  'Favoriler internet olmadan da açılır.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final rows = [
            for (final f in items) (f, f.product.analyze(profile: profile)),
          ].where((r) => !_onlySafe || _isSafe(r.$2.status)).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('Yalnızca güvenli'),
                      selected: _onlySafe,
                      onSelected: (v) => setState(() => _onlySafe = v),
                    ),
                    const Spacer(),
                    Text('${items.length} ürün',
                        style: const TextStyle(fontSize: 13)),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'Üreticiler tarifleri değiştirebilir. Ürüne dokunarak güncel '
                  'bilgiyi kontrol edin, alırken ambalajı yine okuyun.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: rows.isEmpty
                    ? const Center(
                        child: Text('Bu filtreye uyan ürün yok.'))
                    : ListView.separated(
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final (f, result) = rows[i];
                          return Dismissible(
                            key: ValueKey(f.barcode),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: Colors.red.shade700,
                              alignment: Alignment.centerRight,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 20),
                              child: const Icon(Icons.delete,
                                  color: Colors.white),
                            ),
                            onDismissed: (_) => _remove(favorites, f),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: statusColor(result.status),
                                child: Icon(statusIcon(result.status),
                                    color: Colors.white),
                              ),
                              title: Text(
                                f.product.brand == null
                                    ? f.product.name
                                    : '${f.product.name} · ${f.product.brand}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${result.title}\n'
                                    'Son kontrol: ${formatDate(f.checkedAt)}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (f.changedAt != null)
                                    Text(
                                      'İçerik değişti: '
                                      '${formatDate(f.changedAt!)}',
                                      style: TextStyle(
                                        color: Colors.orange.shade900,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              isThreeLine: true,
                              trailing: IconButton(
                                tooltip: 'Favorilerden çıkar',
                                icon: const Icon(Icons.star),
                                onPressed: () => _remove(favorites, f),
                              ),
                              onTap: () => Navigator.pop(context, f.barcode),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
