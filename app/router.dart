import 'package:dogearpage/app/shell/app_shell.dart';
import 'package:dogearpage/features/settings/about_page.dart';
import 'package:dogearpage/features/settings/appearance_page.dart';
import 'package:dogearpage/features/settings/backup_page.dart';
import 'package:dogearpage/features/settings/help_pages.dart';
import 'package:dogearpage/features/settings/language_page.dart';
import 'package:dogearpage/features/settings/reader_settings_page.dart';
import 'package:dogearpage/features/settings/resource_packs_page.dart';
import 'package:dogearpage/features/settings/review_settings_page.dart';
import 'package:dogearpage/features/settings/stats_page.dart';
import 'package:dogearpage/features/settings/translate_page.dart';
import 'package:material_ui/material_ui.dart';

/// 路由表。
///
/// 数量少、层级浅，使用 Navigator 1.0 的命名路由即可，不额外引入路由框架。
class AppRoutes {
  const AppRoutes._();

  static const String shell = '/';
  static const String appearance = '/settings/appearance';
  static const String language = '/settings/language';
  static const String translate = '/settings/translate';
  static const String review = '/settings/review';
  static const String reader = '/settings/reader';
  static const String packs = '/settings/packs';
  static const String backup = '/settings/backup';
  static const String usage = '/settings/usage';
  static const String licenses = '/settings/licenses';
  static const String stats = '/settings/stats';
  static const String about = '/settings/about';
}

/// 路由生成器。
class AppRouter {
  const AppRouter._();

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    return switch (settings.name) {
      AppRoutes.shell => _page(const AppShell(), settings),
      AppRoutes.appearance => _page(const AppearancePage(), settings),
      AppRoutes.language => _page(const LanguagePage(), settings),
      AppRoutes.translate => _page(const TranslatePage(), settings),
      AppRoutes.review => _page(const ReviewSettingsPage(), settings),
      AppRoutes.reader => _page(const ReaderSettingsPage(), settings),
      AppRoutes.packs => _page(const ResourcePacksPage(), settings),
      AppRoutes.backup => _page(const BackupPage(), settings),
      AppRoutes.usage => _page(const UsageManualPage(), settings),
      AppRoutes.licenses => _page(const LicensesPage(), settings),
      AppRoutes.stats => _page(const StatsPage(), settings),
      AppRoutes.about => _page(const AboutPage(), settings),
      _ => null,
    };
  }

  static MaterialPageRoute<void> _page(Widget child, RouteSettings settings) {
    return MaterialPageRoute<void>(builder: (_) => child, settings: settings);
  }
}
