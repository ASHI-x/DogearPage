import 'package:dogearpage/core/library/annotation.dart';
import 'package:dogearpage/core/library/annotation_repository.dart';
import 'package:dogearpage/design/tokens/app_metrics.dart';
import 'package:dogearpage/design/tokens/app_tokens.dart';
import 'package:dogearpage/design/widgets/app_loading.dart';
import 'package:dogearpage/design/widgets/app_snack.dart';
import 'package:dogearpage/l10n/generated/app_localizations.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// [showNotebookPicker] 的三种选择结果。
enum NotebookPickKind {
  /// 不加入笔记本：只保存标注本身。
  none,

  /// 选了一个已有笔记本。
  existing,

  /// 在面板里输入名称新建的笔记本（已落库）。
  created,
}

/// 选择笔记本的结果。
///
/// - [NotebookPickResult.none]：不加入笔记本，[notebookId] 与 [name] 都是 null；
/// - [NotebookPickResult.existing]：已有笔记本，[notebookId] 非空；
/// - [NotebookPickResult.created]：面板里已经通过
///   [AnnotationRepository.createNotebook] 建好，[notebookId] 与 [name] 都非空。
///
/// 拿到结果后，调用方直接把 [notebookId] 交给
/// `AnnotationRepository.createAnnotation(notebookId: ...)` 即可；新建的本在
/// 面板里已经落库，不需要、也不应该再建一次。
@immutable
class NotebookPickResult {
  const NotebookPickResult.none()
    : kind = NotebookPickKind.none,
      notebookId = null,
      name = null;

  const NotebookPickResult.existing(String this.notebookId, {this.name})
    : kind = NotebookPickKind.existing;

  const NotebookPickResult.created(String this.notebookId, String this.name)
    : kind = NotebookPickKind.created;

  final NotebookPickKind kind;

  /// 选中 / 新建的笔记本 id；[kind] 为 [NotebookPickKind.none] 时为 null。
  final String? notebookId;

  /// 选中 / 新建的笔记本名；[kind] 为 [NotebookPickKind.none] 时为 null。
  final String? name;

  bool get isNone => kind == NotebookPickKind.none;

  bool get isExisting => kind == NotebookPickKind.existing;

  bool get isCreated => kind == NotebookPickKind.created;
}

/// 弹出笔记本选择面板：选已有、新建、或不加入。
///
/// 返回用户的选择；用户点遮罩 / 返回键取消时返回 null。
///
/// [preferredId] 是当前默认高亮的笔记本 id（例如这条划线已归属的笔记本）；
/// 不传或不在列表里时，按 [bookId] 找本书关联的笔记本，优先自动同名本
/// （`autoNamed && bookId == bookId`），其次任意挂在这本书下的本。两者都
/// 没有合适候选时不高亮任何一本。列表始终展示全部未删除的笔记本。
Future<NotebookPickResult?> showNotebookPicker(
  BuildContext context,
  AnnotationRepository repository, {
  String? preferredId,
  String? bookId,
}) {
  return showModalBottomSheet<NotebookPickResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.tokens.colors.bgElev,
    builder: (BuildContext sheetContext) => NotebookPicker(
      repository: repository,
      preferredId: preferredId,
      bookId: bookId,
    ),
  );
}

/// 选择笔记本的面板本体（通常通过 [showNotebookPicker] 弹出）。
///
/// 选中一行 / 点「不加入笔记本」/ 新建成功后，用 `Navigator.pop` 回传
/// [NotebookPickResult]；直接点遮罩或返回键则回传 null。
class NotebookPicker extends StatefulWidget {
  const NotebookPicker({
    super.key,
    required this.repository,
    this.preferredId,
    this.bookId,
  });

  final AnnotationRepository repository;
  final String? preferredId;
  final String? bookId;

  @override
  State<NotebookPicker> createState() => _NotebookPickerState();
}

class _NotebookPickerState extends State<NotebookPicker> {
  List<Notebook>? _notebooks;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final List<Notebook> notebooks = await widget.repository.listNotebooks();
      if (!mounted) {
        return;
      }
      setState(() {
        _notebooks = notebooks;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _notebooks = const <Notebook>[];
        _failed = true;
      });
    }
  }

  /// 默认高亮哪一本：preferredId → 本书自动同名本 → 本书的其它本 → 无。
  String? _defaultId(List<Notebook> notebooks) {
    final String? preferred = widget.preferredId;
    if (preferred != null && notebooks.any((Notebook n) => n.id == preferred)) {
      return preferred;
    }
    final String? bookId = widget.bookId;
    if (bookId == null) {
      return null;
    }
    for (final Notebook notebook in notebooks) {
      if (notebook.autoNamed && notebook.bookId == bookId) {
        return notebook.id;
      }
    }
    for (final Notebook notebook in notebooks) {
      if (notebook.bookId == bookId) {
        return notebook.id;
      }
    }
    return null;
  }

  Future<void> _createNotebook() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final TextEditingController controller = TextEditingController();
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(l10n.notebookCreate),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: l10n.notebookRenameHint,
            isDense: true,
          ),
          onSubmitted: (String value) {
            final String clean = value.trim();
            if (clean.isNotEmpty) {
              Navigator.of(dialogContext).pop(clean);
            }
          },
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () {
              final String clean = controller.text.trim();
              if (clean.isEmpty) {
                return;
              }
              Navigator.of(dialogContext).pop(clean);
            },
            child: Text(l10n.commonConfirm),
          ),
        ],
      ),
    );
    // 退场动画期间输入框还在监听，这里不主动 dispose 控制器（与笔记本页
    // 既有的重命名对话框同一处理），避免 used-after-disposed。
    if (name == null || !mounted) {
      return;
    }
    try {
      final Notebook created = await widget.repository.createNotebook(name);
      if (!mounted) {
        return;
      }
      Navigator.of(context)
          .pop(NotebookPickResult.created(created.id, created.name));
    } catch (_) {
      if (mounted) {
        showMessage(context, AppLocalizations.of(context).errorUnknownBody);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final AppTokens tokens = context.tokens;
    final List<Notebook>? notebooks = _notebooks;
    final String? selectedId = notebooks == null ? null : _defaultId(notebooks);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x1,
                AppSpacing.x4,
                AppSpacing.x2,
              ),
              child: Text(
                l10n.notebookPick,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokens.typography.title,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
              child: _PickerRow(
                key: const ValueKey<String>('notebook-pick-create'),
                icon: LucideIcons.plus,
                label: l10n.notebookCreate,
                onTap: _createNotebook,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.x1),
              child: Divider(
                height: AppStroke.regular,
                thickness: AppStroke.regular,
                color: tokens.colors.line,
              ),
            ),
            Flexible(
              child: notebooks == null
                  ? const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: AppSpacing.x4,
                        vertical: AppSpacing.x3,
                      ),
                      child: Center(child: AppLoading.inline()),
                    )
                  : _failed
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.x4,
                        vertical: AppSpacing.x3,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            l10n.errorUnknownBody,
                            textAlign: TextAlign.center,
                            style: tokens.typography.caption.copyWith(
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                          TextButton(
                            onPressed: _load,
                            child: Text(l10n.commonRetry),
                          ),
                        ],
                      ),
                    )
                  : notebooks.isEmpty
                  ? const SizedBox.shrink()
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.x2,
                        vertical: AppSpacing.x1,
                      ),
                      itemCount: notebooks.length,
                      itemBuilder: (BuildContext context, int index) {
                        final Notebook notebook = notebooks[index];
                        final bool selected = notebook.id == selectedId;
                        return _PickerRow(
                          key: ValueKey<String>('notebook-pick-${notebook.id}'),
                          icon: LucideIcons.bookMarked,
                          label: notebook.name,
                          subtitle: l10n.notebookEntryCount(
                            notebook.entryCount,
                          ),
                          selected: selected,
                          onTap: () => Navigator.of(context).pop(
                            NotebookPickResult.existing(
                              notebook.id,
                              name: notebook.name,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Divider(
              height: AppStroke.regular,
              thickness: AppStroke.regular,
              color: tokens.colors.line,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x2,
                AppSpacing.x1,
                AppSpacing.x2,
                AppSpacing.x2,
              ),
              child: _PickerRow(
                key: const ValueKey<String>('notebook-pick-none'),
                icon: LucideIcons.x,
                label: l10n.notebookPickNone,
                onTap: () =>
                    Navigator.of(context).pop(const NotebookPickResult.none()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 选择面板里的一行：图标 + 标题 + 可选副标题，右侧勾表示当前默认。
class _PickerRow extends StatelessWidget {
  const _PickerRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color foreground = selected
        ? tokens.colors.accent
        : tokens.colors.text;
    return Material(
      color: selected ? tokens.colors.accentWeak : tokens.colors.bgElev,
      borderRadius: AppRadius.borderLarge,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.borderLarge,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.buttonLarge),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.x3,
              vertical: AppSpacing.x2,
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  icon,
                  size: AppSizes.iconVisual,
                  color: selected
                      ? tokens.colors.accent
                      : tokens.colors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokens.typography.body.copyWith(
                          color: foreground,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      if (subtitle != null) ...<Widget>[
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokens.typography.caption2.copyWith(
                            color: tokens.colors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected) ...<Widget>[
                  const SizedBox(width: AppSpacing.x2),
                  Icon(
                    LucideIcons.check,
                    size: AppSizes.iconVisual,
                    color: tokens.colors.accent,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
