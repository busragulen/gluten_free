import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../services/app_services.dart';
import '../services/place_service.dart';
import 'place_detail_screen.dart';

typedef Locate = Future<LatLng?> Function();

// konum izni verilmezse null döner, harita varsayılan şehirde açılır
Future<LatLng?> deviceLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 8),
      ),
    );
    return LatLng(p.latitude, p.longitude);
  } catch (e) {
    debugPrint('Konum alınamadı: $e');
    return null;
  }
}

Color placeColor(PlaceSafety s) => switch (s) {
      PlaceSafety.good => Colors.green.shade700,
      PlaceSafety.caution => Colors.orange.shade800,
      PlaceSafety.risk => Colors.red.shade700,
      PlaceSafety.unknown => Colors.blueGrey.shade500,
    };

String placeSafetyLabel(PlaceSafety s) => switch (s) {
      PlaceSafety.good => 'Ayrı fritöz ve tezgah',
      PlaceSafety.caution => 'Çapraz bulaşma riski',
      PlaceSafety.risk => 'Rahatsızlanan var',
      PlaceSafety.unknown => 'Bilgi yetersiz',
    };

IconData placeCategoryIcon(PlaceCategory c) => switch (c) {
      PlaceCategory.restaurant => Icons.restaurant,
      PlaceCategory.cafe => Icons.local_cafe,
      PlaceCategory.bakery => Icons.bakery_dining,
      PlaceCategory.market => Icons.local_grocery_store,
      PlaceCategory.other => Icons.storefront,
    };

class PlacesScreen extends StatefulWidget {
  final Locate locate;
  // testlerde harita karoları indirilmez
  final bool showTiles;

  const PlacesScreen({
    super.key,
    this.locate = deviceLocation,
    this.showTiles = true,
  });

  @override
  State<PlacesScreen> createState() => _PlacesScreenState();
}

class _PlacesScreenState extends State<PlacesScreen> {
  static const _istanbul = LatLng(41.0082, 28.9784);
  static const _distance = Distance();

  final _map = MapController();
  Timer? _debounce;
  List<Place> _places = const [];
  bool _loading = false;
  String? _error;
  bool _onlyFryer = false;
  bool _onlyPrep = false;
  bool _picking = false;
  LatLng _center = _istanbul;
  int _request = 0;

  PlaceRepository get _repo => ServicesScope.of(context).places;

  @override
  void dispose() {
    _debounce?.cancel();
    _map.dispose();
    super.dispose();
  }

  Future<void> _onReady() async {
    _load();
    final here = await widget.locate();
    if (here != null && mounted) {
      _map.move(here, 14);
      _center = here;
      _load();
    }
  }

  void _onMoved(MapCamera camera, bool hasGesture) {
    _center = camera.center;
    if (_picking) setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), _load);
  }

  Future<void> _load() async {
    if (!mounted) return;
    final b = _map.camera.visibleBounds;
    final id = ++_request;
    setState(() => _loading = true);
    try {
      final places = await _repo.inBounds(
        minLat: b.south,
        minLng: b.west,
        maxLat: b.north,
        maxLng: b.east,
      );
      if (!mounted || id != _request) return;
      setState(() {
        _places = places;
        _error = null;
      });
    } on PlaceException catch (e) {
      if (mounted && id == _request) setState(() => _error = e.userMessage);
    } finally {
      if (mounted && id == _request) setState(() => _loading = false);
    }
  }

  List<Place> get _visible {
    final list = _places
        .where((p) =>
            (!_onlyFryer || p.hasSeparateFryer) &&
            (!_onlyPrep || p.hasSeparatePrep))
        .toList();
    double d(Place p) =>
        _distance.as(LengthUnit.Meter, _center, LatLng(p.lat, p.lng));
    list.sort((a, b) => d(a).compareTo(d(b)));
    return list;
  }

  String _distanceText(Place p) {
    final m = _distance.as(LengthUnit.Meter, _center, LatLng(p.lat, p.lng));
    return m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1)} km';
  }

  Future<void> _open(Place p) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlaceDetailScreen(place: p)),
    );
    _load();
  }

  Future<void> _addHere() async {
    final c = _map.camera.center;
    setState(() => _picking = false);
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => AddPlaceScreen(lat: c.latitude, lng: c.longitude,
            nearby: _places),
      ),
    );
    if (id != null) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!_repo.available) {
      return Scaffold(
        appBar: AppBar(title: const Text('Glutensiz Mekânlar')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Mekân haritası için sunucu bağlantısı gerekiyor. Uygulama '
              'sunucu ayarlarıyla derlendiğinde burada kullanıcıların '
              'değerlendirdiği mekânlar görünür.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Glutensiz Mekânlar'),
        actions: [
          IconButton(
            tooltip: 'Konumuma git',
            icon: const Icon(Icons.my_location),
            onPressed: () async {
              final here = await widget.locate();
              if (here != null && mounted) _map.move(here, 15);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: _istanbul,
                    initialZoom: 11,
                    onMapReady: _onReady,
                    onPositionChanged: _onMoved,
                  ),
                  children: [
                    if (widget.showTiles)
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.glutenFree',
                      ),
                    MarkerLayer(
                      markers: [
                        for (final p in visible)
                          Marker(
                            point: LatLng(p.lat, p.lng),
                            width: 40,
                            height: 40,
                            alignment: Alignment.topCenter,
                            child: GestureDetector(
                              onTap: () => _open(p),
                              child: Icon(Icons.location_on,
                                  size: 40, color: placeColor(p.safety)),
                            ),
                          ),
                      ],
                    ),
                    if (widget.showTiles)
                      SimpleAttributionLayer(
                        builder: (_) =>
                            const Text('© OpenStreetMap katkıcıları'),
                      ),
                  ],
                ),
                if (_picking) ...[
                  const IgnorePointer(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 44),
                        child: Icon(Icons.add_location_alt,
                            size: 44, color: Colors.deepPurple),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    top: 12,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('Haritayı kaydırıp işareti mekânın '
                                'üzerine getirin.'),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _picking = false),
                                  child: const Text('Vazgeç'),
                                ),
                                FilledButton(
                                  onPressed: _addHere,
                                  child: const Text('Bu konumu kullan'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (_loading)
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Ayrı fritöz'),
                  selected: _onlyFryer,
                  onSelected: (v) => setState(() => _onlyFryer = v),
                ),
                FilterChip(
                  label: const Text('Ayrı tezgah'),
                  selected: _onlyPrep,
                  onSelected: (v) => setState(() => _onlyPrep = v),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: _error != null
                ? Center(child: Text(_error!, textAlign: TextAlign.center))
                : visible.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Bu bölgede kayıtlı mekân yok. Bildiğiniz bir '
                            'yeri ekleyerek başkalarına yardımcı olabilirsiniz.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.separated(
                        // sağ alttaki "Mekân ekle" butonu son satırı örtmesin
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: visible.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final p = visible[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: placeColor(p.safety),
                              child: Icon(placeCategoryIcon(p.category),
                                  color: Colors.white),
                            ),
                            title: Text(p.name),
                            subtitle: Text([
                              placeSafetyLabel(p.safety),
                              '${p.reviewCount} değerlendirme',
                              _distanceText(p),
                            ].join(' · ')),
                            onTap: () => _open(p),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: _picking
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add_location_alt),
              label: const Text('Mekân ekle'),
              onPressed: () => setState(() => _picking = true),
            ),
    );
  }
}

class AddPlaceScreen extends StatefulWidget {
  final double lat;
  final double lng;
  final List<Place> nearby;

  const AddPlaceScreen({
    super.key,
    required this.lat,
    required this.lng,
    this.nearby = const [],
  });

  @override
  State<AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends State<AddPlaceScreen> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  PlaceCategory _category = PlaceCategory.restaurant;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _address.dispose();
    super.dispose();
  }

  Place? get _duplicate {
    final name = _name.text.trim().toLowerCase();
    if (name.isEmpty) return null;
    const d = Distance();
    for (final p in widget.nearby) {
      if (p.name.toLowerCase() == name &&
          d.as(LengthUnit.Meter, LatLng(p.lat, p.lng),
                  LatLng(widget.lat, widget.lng)) <
              150) {
        return p;
      }
    }
    return null;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final id = await ServicesScope.of(context).places.addPlace(PlaceDraft(
            name: _name.text,
            category: _category,
            city: _city.text,
            address: _address.text,
            lat: widget.lat,
            lng: widget.lng,
          ));
      if (mounted) Navigator.pop(context, id);
    } on PlaceException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.userMessage)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final duplicate = _duplicate;
    final valid = _name.text.trim().length >= 2 && duplicate == null;
    return Scaffold(
      appBar: AppBar(title: const Text('Mekân ekle')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('place_name'),
            controller: _name,
            maxLength: 120,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: 'Mekânın adı',
              errorText:
                  duplicate == null ? null : 'Bu mekân haritada zaten var.',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final c in PlaceCategory.values)
                ChoiceChip(
                  label: Text(placeCategoryLabels[c]!),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _city,
            maxLength: 60,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Şehir / ilçe (isteğe bağlı)',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _address,
            maxLength: 300,
            maxLines: 2,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Adres (isteğe bağlı)',
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Mekân herkese açık haritada görünür. Kişisel bilgi yazmayın.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: valid && !_saving ? _save : null,
            child: Text(_saving ? 'Kaydediliyor…' : 'Kaydet'),
          ),
        ],
      ),
    );
  }
}
