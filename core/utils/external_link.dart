import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// 打开外部链接；失败返回 false，由调用方决定提示。
Future<bool> openExternalLink(String url) async {
  final String target = url.trim();
  if (target.isEmpty) {
    return false;
  }
  try {
    return await launchUrl(
      Uri.parse(target),
      mode: LaunchMode.externalApplication,
    );
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  } on FormatException {
    return false;
  }
}
