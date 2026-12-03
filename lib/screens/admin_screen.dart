import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../services/app_services.dart';
import '../services/submission_service.dart';
import '../widgets/result_card.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool? _isAdmin;
  List<Submission> _items = const [];
  String? _error;
  bool _started = false;

  AdminService get _admin => ServicesScope.of(context).admin;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppConfig.hasSupabase && _admin.currentUser != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refresh();
      });
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _admin.signIn(_email.text, _password.text);
      _password.clear();
      await _refresh();
    } on AuthException catch (e) {
      setState(() {
        _loading = false;
        _error = 'Giriş başarısız: ${e.message}';
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'Giriş başarısız.';
      });
    }
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final admin = await _admin.isAdmin();
      final items = admin ? await _admin.pending() : <Submission>[];
      if (!mounted) return;
      setState(() {
        _isAdmin = admin;
        _items = items;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Yönetim verisi alınamadı: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Veriler alınamadı.';
      });
    }
  }

  Future<void> _signOut() async {
    await _admin.signOut();
    if (!mounted) return;
    setState(() {
      _isAdmin = null;
      _items = const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final signedIn =
        AppConfig.hasSupabase && _admin.currentUser != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Yönetim'),
        actions: [
          if (signedIn) ...[
            IconButton(
              tooltip: 'Yenile',
              icon: const Icon(Icons.refresh),
              onPressed: _loading ? null : _refresh,
            ),
            IconButton(
              tooltip: 'Çıkış',
              icon: const Icon(Icons.logout),
              onPressed: _signOut,
            ),
          ],
        ],
      ),
      body: !AppConfig.hasSupabase
          ? const Center(child: Text('Supabase yapılandırılmadı.'))
          : !signedIn
              ? _loginForm()
              : _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _isAdmin != true
                      ? Center(
                          child: Text(_error ?? 'Bu hesabın yönetici yetkisi yok.'),
                        )
                      : _list(),
    );
  }

  Widget _loginForm() => ListView(
        padding: const EdgeInsets.all(24),
        children: [
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
                labelText: 'E-posta', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(
                labelText: 'Şifre', border: OutlineInputBorder()),
            onSubmitted: (_) => _signIn(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loading ? null : _signIn,
            child: Text(_loading ? 'Giriş yapılıyor…' : 'Giriş Yap'),
          ),
        ],
      );

  Widget _list() {
    if (_items.isEmpty) {
      return const Center(child: Text('Bekleyen bildirim yok.'));
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        itemCount: _items.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final s = _items[i];
          return ListTile(
            leading: Icon(s.kind == SubmissionKind.correction
                ? Icons.report_problem_outlined
                : Icons.add_box_outlined),
            title: Text(s.productName?.isNotEmpty == true
                ? s.productName!
                : 'Barkod ${s.barcode}'),
            subtitle: Text(
              '${s.kind == SubmissionKind.correction ? 'Hata bildirimi' : 'Yeni ürün'}'
              ' · ${s.barcode} · ${formatDate(s.createdAt)}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final changed = await Navigator.push<bool>(
                context,
                MaterialPageRoute(builder: (_) => AdminReviewScreen(submission: s)),
              );
              if (changed == true) _refresh();
            },
          );
        },
      ),
    );
  }
}

class AdminReviewScreen extends StatefulWidget {
  final Submission submission;
  const AdminReviewScreen({super.key, required this.submission});

  @override
  State<AdminReviewScreen> createState() => _AdminReviewScreenState();
}

class _AdminReviewScreenState extends State<AdminReviewScreen> {
  late final _name =
      TextEditingController(text: widget.submission.productName ?? '');
  final _brand = TextEditingController();
  late final _ingredients =
      TextEditingController(text: widget.submission.ocrText ?? '');
  final _traces = TextEditingController();
  bool _claim = false;
  bool _busy = false;
  final Map<String, Future<String>> _urls = {};

  AdminService get _admin => ServicesScope.of(context).admin;

  @override
  void initState() {
    super.initState();
    _ingredients.addListener(_onChanged);
    _traces.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadExisting();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _ingredients.dispose();
    _traces.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  Future<void> _loadExisting() async {
    try {
      final row = await _admin.existingProduct(widget.submission.barcode);
      if (row == null || !mounted) return;
      setState(() {
        if (_name.text.isEmpty) _name.text = '${row['name'] ?? ''}';
        _brand.text = '${row['brand'] ?? ''}';
        _traces.text = '${row['traces_text'] ?? ''}';
        _claim = row['gluten_free_claim'] == true;
        // düzeltme bildiriminde eski metin değil yeni ocr metni esas
        if (_ingredients.text.trim().isEmpty) {
          _ingredients.text = '${row['ingredients_text'] ?? ''}';
        }
      });
    } catch (e) {
      debugPrint('Mevcut ürün alınamadı: $e');
    }
  }

  Future<String> _url(String key) =>
      _urls.putIfAbsent(key, () => _admin.photoUrl(key));

  Future<void> _approve() async {
    if (_name.text.trim().isEmpty || _ingredients.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ürün adı ve içindekiler zorunlu.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await _admin.approve(
        submission: widget.submission,
        name: _name.text,
        brand: _brand.text,
        ingredientsText: _ingredients.text,
        tracesText: _traces.text,
        glutenFreeClaim: _claim,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Onaylanamadı: $e');
      _onReviewError(e, 'Kaydedilemedi.');
    }
  }

  Future<void> _reject() async {
    setState(() => _busy = true);
    try {
      await _admin.reject(widget.submission);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Reddedilemedi: $e');
      _onReviewError(e, 'Reddedilemedi.');
    }
  }

  // başka bir yönetici önce davrandıysa listeye dön
  void _onReviewError(Object error, String fallback) {
    if (!mounted) return;
    if (AdminService.isAlreadyReviewed(error)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bu bildirim zaten incelenmiş.')),
      );
      Navigator.pop(context, true);
      return;
    }
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(fallback)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.submission;
    final preview = _admin.preview(
      ingredientsText: _ingredients.text,
      tracesText: _traces.text,
      glutenFreeClaim: _claim,
    );

    return Scaffold(
      appBar: AppBar(title: Text('Barkod ${s.barcode}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (s.note != null && s.note!.isNotEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.comment_outlined),
                title: Text(s.note!),
              ),
            ),
          SizedBox(
            height: 240,
            child: Row(
              children: [
                Expanded(child: _photo('İçindekiler', s.ingredientsPhotoPath)),
                if (s.frontPhotoPath != null) ...[
                  const SizedBox(width: 8),
                  Expanded(child: _photo('Ön yüz', s.frontPhotoPath!)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            decoration: const InputDecoration(
                labelText: 'Ürün adı *', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _brand,
            decoration: const InputDecoration(
                labelText: 'Marka', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ingredients,
            minLines: 4,
            maxLines: 12,
            decoration: const InputDecoration(
              labelText: 'İçindekiler (fotoğraftan kontrol ederek düzeltin) *',
              border: OutlineInputBorder(),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _traces,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Çapraz bulaşma / iz uyarısı',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Ambalajda glutensiz beyanı / sertifikası var'),
            value: _claim,
            onChanged: (v) => setState(() => _claim = v),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: statusColor(preview.status),
              borderRadius: BorderRadius.circular(16),
            ),
            child: ResultCard(
              result: preview,
              productName: 'Önizleme: kullanıcılar bunu görecek',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.close),
                  label: const Text('Reddet'),
                  onPressed: _busy ? null : _reject,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: const Text('Onayla ve Kaydet'),
                  onPressed: _busy ? null : _approve,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _photo(String label, String key) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: FutureBuilder<String>(
          future: _url(key),
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('$label yüklenemedi'));
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(label)),
                    backgroundColor: Colors.black,
                    body: InteractiveViewer(
                      maxScale: 6,
                      child: Center(child: Image.network(snap.data!)),
                    ),
                  ),
                ),
              ),
              child: Image.network(snap.data!, fit: BoxFit.cover),
            );
          },
        ),
      );
}
