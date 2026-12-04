import 'package:material_ui/material_ui.dart';

import 'favorites_service.dart';
import 'guide_service.dart';
import 'history_service.dart';
import 'product_repository.dart';
import 'profile_service.dart';
import 'submission_service.dart';

// uygulamanın kullandığı servisler; testlerde sahte sürümleri verilebilir
class AppServices {
  final ProductRepository products;
  final HistoryService history;
  final SubmissionService submissions;
  final AdminService admin;
  final ProfileService profile;
  final FavoritesService favorites;
  final GuideService guide;

  const AppServices({
    required this.products,
    required this.history,
    required this.submissions,
    required this.admin,
    required this.profile,
    required this.favorites,
    required this.guide,
  });

  factory AppServices.live() => AppServices(
        products: ProductRepository(),
        history: HistoryService(),
        submissions: SubmissionService(),
        admin: AdminService(),
        profile: ProfileService(),
        favorites: FavoritesService(),
        guide: GuideService(),
      );

  Future<void> load() => Future.wait([
        profile.load(),
        favorites.load(),
        guide.load(),
      ]);

  // ValueNotifier'ları kapatır; testlerde ve uygulama kapanırken kullanılır
  void dispose() {
    profile.dispose();
    favorites.dispose();
    guide.dispose();
  }
}

class ServicesScope extends InheritedWidget {
  final AppServices services;

  const ServicesScope({
    super.key,
    required this.services,
    required super.child,
  });

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ServicesScope>();
    assert(scope != null, 'ServicesScope bulunamadı');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(ServicesScope oldWidget) =>
      services != oldWidget.services;
}
