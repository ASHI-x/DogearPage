import 'package:dogearpage/core/utils/external_link.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 单项开源许可的详情：说明、随包原文与官方原文链接。
class LicenseDetailPage extends StatefulWidget {
  const LicenseDetailPage({
    super.key,
    required this.title,
    required this.description,
    this.assetPath,
    this.externalLink,
  });

  /// 条目名，同时作为页面标题。
  final String title;

  /// 条目说明，直接用 `licenseXxxBody` 文案。
  final String description;

  /// 随包分发的许可原文；为空时页内不展示原文。
  final String? assetPath;

  /// 官方原文地址；为空时不显示「打开原文链接」。
  final String? externalLink;

  @override
  State<LicenseDetailPage> createState() => _LicenseDetailPageState();
}

class _LicenseDetailPageState extends State<LicenseDetailPage> {
  late final Future<String?> _licenseText = _loadText();

  Future<String?> _loadText() async {
    final String? path = widget.assetPath;
    if (path == null) {
      return null;
    }
    try {
      return await rootBundle.loadString(path);
    } catch (_) {
      return null;
    }
  }

  Future<void> _openSource() async {
    final String? link = widget.externalLink;
    if (link == null) {
      return;
    }
    final bool opened = await openExternalLink(link);
    if (!mounted || opened) {
      return;
    }
    showMessage(context, AppLocalizations.of(context).linkOpenFailed);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final double horizontal = AppSpacing.pageHorizontal(
      isDesktop: tokens.isDesktop,
    );
    final bool hasAsset = widget.assetPath != null;
    final bool hasLink = widget.externalLink != null;

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            horizontal,
            AppSpacing.x4,
            horizontal,
            AppSpacing.sectionLarge,
          ),
          children: <Widget>[
            Text(
              widget.description,
              style: tokens.typography.body.copyWith(height: 1.6),
            ),
            if (hasAsset) ...<Widget>[
              const SizedBox(height: AppSpacing.section),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      l10n.licensesView,
                      style: tokens.typography.caption.copyWith(
                        color: tokens.colors.textTertiary,
                      ),
                    ),
                  ),
                  if (hasLink)
                    TextButton.icon(
                      onPressed: _openSource,
                      icon: const Icon(
                        LucideIcons.externalLink,
                        size: AppSizes.iconVisual,
                      ),
                      label: Text(l10n.licensesOpenSource),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.x2),
              _LicenseBody(
                text: _licenseText,
                missingText: l10n.licensesSourceMissing,
              ),
            ] else if (hasLink)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.x4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _openSource,
                    icon: const Icon(
                      LucideIcons.externalLink,
                      size: AppSizes.iconVisual,
                    ),
                    label: Text(l10n.licensesOpenSource),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 许可原文：读取完成前占位，失败时显示缺失提示。
class _LicenseBody extends StatelessWidget {
  const _LicenseBody({required this.text, required this.missingText});

  final Future<String?> text;
  final String missingText;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return FutureBuilder<String?>(
      future: text,
      builder: (BuildContext context, AsyncSnapshot<String?> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: AppSpacing.sectionLarge,
            child: Center(
              child: SizedBox(
                width: AppSpacing.x4,
                height: AppSpacing.x4,
                child: CircularProgressIndicator(
                  strokeWidth: AppStroke.focused,
                ),
              ),
            ),
          );
        }
        final String? content = snapshot.data;
        if (content == null) {
          return Text(
            missingText,
            style: tokens.typography.caption.copyWith(
              color: tokens.colors.textSecondary,
              height: 1.6,
            ),
          );
        }
        return SelectableText(
          content,
          style: tokens.typography.body.copyWith(height: 1.6),
        );
      },
    );
  }
}
