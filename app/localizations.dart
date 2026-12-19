import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

/// 本地化代理。
///
/// Flutter 3.50 起 Material 组件由 material_ui 单独发版，`flutter_localizations`
/// 提供的 GlobalMaterialLocalizations 仍是旧库的实现，类型对不上会导致
/// "No MaterialLocalizations found"。这里显式使用 material_ui / cupertino_ui 中的代理。
const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    <LocalizationsDelegate<dynamic>>[
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ];

/// 应用支持的语言。与 ARB 文件一一对应。
List<Locale> get appSupportedLocales => AppLocalizations.supportedLocales;
