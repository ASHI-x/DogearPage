import 'package:dogearpage/app/app_scope.dart';
import 'package:dogearpage/app/app_services.dart';
import 'package:dogearpage/app/localizations.dart';
import 'package:dogearpage/app/router.dart';
import 'package:dogearpage/core/storage/settings_keys.dart';
import 'package:dogearpage/core/storage/settings_repository.dart';
import 'package:dogearpage/design/theme/app_theme.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// 应用根。
///
/// 职责：主题注入（昼 / 夜 / 跟随系统 + 高对比）、界面语言、路由。
/// 设置变化时只重建这一层，页面通过 InheritedWidget 取新主题。
class DogearApp extends StatefulWidget {
  const DogearApp({super.key, required this.services});

  final AppServices services;

  @override
  State<DogearApp> createState() => _DogearAppState();
}

class _DogearAppState extends State<DogearApp> {
  late SettingsRepository _settings;

  /// 根节点唯一的 SnackBar 宿主：设置写失败时从任何页面都能弹一条。
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _settings = widget.services.settings;
    _settings.addListener(_handleSettingsChanged);
    _settings.writeError.addListener(_handleWriteError);
  }

  @override
  void didUpdateWidget(DogearApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.services.settings != _settings) {
      _settings.removeListener(_handleSettingsChanged);
      _settings.writeError.removeListener(_handleWriteError);
      _settings = widget.services.settings;
      _settings.addListener(_handleSettingsChanged);
      _settings.writeError.addListener(_handleWriteError);
    }
  }

  @override
  void dispose() {
    _settings.removeListener(_handleSettingsChanged);
    _settings.writeError.removeListener(_handleWriteError);
    super.dispose();
  }

  void _handleSettingsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// 写库失败：读一次原因并立即置空（同一条错误只提示一次），再交给
  /// 根 ScaffoldMessenger 显示。文案复用现有的「备份操作失败」键，
  /// 不新增 ARB 条目。
  void _handleWriteError() {
    final String? reason = _settings.writeError.value;
    if (reason == null) {
      return;
    }
    _settings.writeError.value = null;
    final ScaffoldMessengerState? messenger = _messengerKey.currentState;
    final BuildContext? messengerContext = _messengerKey.currentContext;
    if (!mounted || messenger == null || messengerContext == null) {
      return;
    }
    final AppLocalizations l10n = AppLocalizations.of(messengerContext);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l10n.settingsWriteFailed),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final bool highContrast = _settings.get(SettingsKeys.highContrast);
    // 与数据库实现保持一致：桌面三平台共用桌面字号与悬停态。
    final bool isDesktop = switch (defaultTargetPlatform) {
      TargetPlatform.windows ||
      TargetPlatform.linux ||
      TargetPlatform.macOS => true,
      _ => false,
    };
    final AppTokens lightTokens = AppTokens.resolve(
      brightness: Brightness.light,
      highContrast: highContrast,
      isDesktop: isDesktop,
    );
    final AppTokens darkTokens = AppTokens.resolve(
      brightness: Brightness.dark,
      highContrast: highContrast,
      isDesktop: isDesktop,
    );

    return AppScope(
      services: widget.services,
      child: MaterialApp(
        scaffoldMessengerKey: _messengerKey,
        onGenerateTitle: (BuildContext context) =>
            AppLocalizations.of(context).appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(lightTokens),
        darkTheme: AppTheme.build(darkTokens),
        themeMode: resolveThemeMode(_settings.get(SettingsKeys.themeMode)),
        themeAnimationDuration: AppMotion.base,
        locale: resolveLocale(_settings.get(SettingsKeys.interfaceLanguage)),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        onGenerateRoute: AppRouter.onGenerateRoute,
        builder: (BuildContext context, Widget? child) {
          // 正文与界面字号以 token 为准；系统字号放大最多到 1.3，避免布局失真。
          final MediaQueryData media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              textScaler: media.textScaler.clamp(
                minScaleFactor: 1,
                maxScaleFactor: 1.3,
              ),
            ),
            child: child ?? const SizedBox.shrink(),
          );
        },
      ),
    );
  }
}

/// 主题模式映射。
ThemeMode resolveThemeMode(ThemeModeSetting setting) {
  return switch (setting) {
    ThemeModeSetting.system => ThemeMode.system,
    ThemeModeSetting.light => ThemeMode.light,
    ThemeModeSetting.dark => ThemeMode.dark,
  };
}

/// 界面语言映射；跟随系统时返回 null，由框架按系统语言匹配。
Locale? resolveLocale(InterfaceLanguage language) {
  final String? code = language.languageCode;
  return code == null ? null : Locale(code);
}
