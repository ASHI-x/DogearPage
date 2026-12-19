import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// 四个导航入口，两端统一：书架 / 笔记 / 复习 / 设置。
enum AppDestination { library, notebook, review, settings }

/// 导航项定义：图标与文案。
extension AppDestinationX on AppDestination {
  /// 线性图标。lucide 未提供完全同名图标时取同源线性图标，不使用 emoji 替代。
  IconData get icon => switch (this) {
    AppDestination.library => LucideIcons.library,
    AppDestination.notebook => LucideIcons.highlighter,
    AppDestination.review => LucideIcons.checkCircle,
    AppDestination.settings => LucideIcons.settings,
  };

  String label(AppLocalizations l10n) => switch (this) {
    AppDestination.library => l10n.navLibrary,
    AppDestination.notebook => l10n.navNotebook,
    AppDestination.review => l10n.navReview,
    AppDestination.settings => l10n.navSettings,
  };
}
