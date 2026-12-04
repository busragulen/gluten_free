import 'package:material_ui/material_ui.dart';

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

  const AppServices({
    required this.products,
    required this.history,
    required this.submissions,
    required this.admin,
    required this.profile,
  });

  factory AppServices.live() => AppServices(
        products: ProductRepository(),
        history: HistoryService(),
        submissions: SubmissionService(),
        admin: AdminService(),
        profile: ProfileService(),
      );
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
