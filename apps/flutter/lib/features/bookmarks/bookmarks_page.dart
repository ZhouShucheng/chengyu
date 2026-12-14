import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../core/bookmarks/bookmarks.dart';
import '../../ui/ui.dart';
import 'bookmark_store.dart';

/// 书签页：文件夹导航、搜索、排序、批量管理与回收站。
class BookmarksPage extends StatefulWidget {
  const BookmarksPage({super.key, required this.store, this.files});

  final BookmarkStore store;
  final AppFiles? files;

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  late final AppFiles _files;
  final _search = TextEditingController();
  String _folderId = 'root';
  String _query = '';
  bool _searching = false;
  bool _managing = false;
  final Set<String> _selected = {};

  /// 已从数据里删除、正在播放退场动画的条目：id → 删除前的位置与快照。
  final Map<String, ({int index, BookmarkNode node})> _leaving = {};

  @override
  void initState() {
    super.initState();
    _files = widget.files ?? createAppFiles();
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _search.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) return;
    if (findFolder(widget.store.root, _folderId) == null) {
      _folderId = 'root';
    }
    final ids = widget.store
        .childrenOf(_folderId)
        .map((node) => node.id)
        .toSet();
    _selected.removeWhere((id) => !ids.contains(id));
    setState(() {});
  }

  void _openFolder(String id) {
    setState(() {
      _folderId = id;
      _searching = false;
      _query = '';
      _search.clear();
      _selected.clear();
      _managing = false;
      _leaving.clear();
    });
  }

  Future<void> _addFolder() async {
    final title = await _askText(title: '新建文件夹', label: '文件夹名称', hint: '例如：开发');
    if (title == null) return;
    widget.store.addFolder(_folderId, title);
  }

  Future<void> _addBookmark() async {
    final title = await _askText(title: '添加书签', label: '标题', hint: '留空则使用链接');
    if (title == null) return;
    final url = await _askText(
      title: '添加书签',
      label: '链接',
      hint: 'https://example.com',
      keyboardType: TextInputType.url,
    );
    if (url == null) return;
    final added = widget.store.addBookmark(_folderId, title, url);
    if (added == null && mounted) {
      showPixelToast(context, '链接无效，已跳过');
    }
  }

  Future<String?> _askText({
    required String title,
    required String label,
    required String hint,
    TextInputType? keyboardType,
    String initial = '',
  }) {
    return showPixelTextInputDialog(
      context: context,
      title: title,
      label: label,
      hint: hint,
      initial: initial,
      keyboardType: keyboardType,
    );
  }

  Future<void> _rename(BookmarkNode node) async {
    final title = await _askText(
      title: '重命名',
      label: '名称',
      hint: node.title,
      initial: node.title,
    );
    if (title == null || title.isEmpty) return;
    widget.store.rename(node.id, title);
  }

  Future<void> _move(BookmarkNode node) async {
    final target = await _pickFolder(
      title: '移动到…',
      exclude: node is BookmarkFolder ? node : null,
    );
    if (target == null) return;
    if (!widget.store.move(node.id, target) && mounted) {
      showPixelToast(context, '不能移动到自身或子文件夹');
    }
  }

  Future<void> _batchMove() async {
    if (_selected.isEmpty) return;
    final target = await _pickFolder(title: '移动 ${_selected.length} 项');
    if (target == null) return;
    final moved = widget.store.moveMany(_selected, target);
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _managing = false;
    });
    showPixelToast(context, '已移动 $moved 项');
  }

  Future<String?> _pickFolder({required String title, BookmarkNode? exclude}) {
    final all = listBookmarkFolderOptions(widget.store.root);
    final options = all
        .where((option) {
          if (option.id == _folderId) return false;
          if (exclude is BookmarkFolder &&
              findFolder(exclude, option.id) != null) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
    return showPixelDialog<String>(
      context: context,
      title: title,
      body: (dialogContext) {
        final t = dialogContext.tokens;
        if (options.isEmpty) {
          return Text('没有可选的目标文件夹。', style: t.type.caption);
        }
        return ListView(
          shrinkWrap: true,
          children: [
            for (final option in options)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.md - 2),
                child: PixelListRow(
                  icon: context.tokens.icons.folder,
                  title: option.label,
                  onTap: () => Navigator.of(dialogContext).pop(option.id),
                ),
              ),
          ],
        );
      },
      actions: [PixelDialogAction<String>(label: '取消')],
    );
  }

  Future<void> _delete(BookmarkNode node) async {
    final ok = await _confirm('删除「${node.title}」？', '会先移到回收站，可以在回收站恢复。');
    if (!ok || !mounted) return;
    _removeNodes({node.id});
  }

  Future<void> _batchDelete() async {
    if (_selected.isEmpty) return;
    final ok = await _confirm('删除 ${_selected.length} 项？', '会先移到回收站，可以在回收站恢复。');
    if (!ok || !mounted) return;
    final removed = _removeNodes({..._selected});
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _managing = false;
    });
    showPixelToast(context, '已删除 $removed 项');
  }

  /// 立即从数据里删除，同时把删除前的行留作“退场快照”，
  /// 让列表按当前主题的 itemRemoved 配方播完再真正消失。
  int _removeNodes(Set<String> ids) {
    final children = widget.store.childrenOf(_folderId);
    final indexOf = <String, int>{
      for (var i = 0; i < children.length; i += 1) children[i].id: i,
    };
    final ghosts = <String, ({int index, BookmarkNode node})>{};
    for (final id in ids) {
      final index = indexOf[id];
      if (index != null) ghosts[id] = (index: index, node: children[index]);
    }
    if (ghosts.isNotEmpty) {
      setState(() => _leaving.addAll(ghosts));
    }
    return widget.store.removeMany(ids);
  }

  void _onExitDone(String id) {
    if (!mounted || !_leaving.containsKey(id)) return;
    setState(() => _leaving.remove(id));
  }

  List<({BookmarkNode node, bool leaving})> _displayWithLeaving(
    List<BookmarkNode> children,
  ) {
    final existing = {for (final node in children) node.id};
    final ghosts =
        _leaving.entries
            .where((entry) => !existing.contains(entry.key))
            .toList()
          ..sort((a, b) => a.value.index.compareTo(b.value.index));
    final result = <({BookmarkNode node, bool leaving})>[
      for (final node in children) (node: node, leaving: false),
    ];
    for (final ghost in ghosts) {
      final at = ghost.value.index.clamp(0, result.length);
      result.insert(at, (node: ghost.value.node, leaving: true));
    }
    return result;
  }

  Widget _withExitAnimation(String id, bool leaving, Widget row) {
    if (!leaving) return row;
    return PixelMotionExit(
      key: ValueKey('exit-$id'),
      event: MotionEvent.itemRemoved,
      onDone: () => _onExitDone(id),
      child: row,
    );
  }

  Future<bool> _confirm(String title, String message) async {
    final result = await showPixelDialog<bool>(
      context: context,
      title: title,
      subtitle: message,
      actions: [
        PixelDialogAction<bool>(label: '取消', value: false),
        PixelDialogAction<bool>(label: '删除', value: true, primary: true),
      ],
    );
    return result == true;
  }

  Future<void> _copyLink(BookmarkLink link) async {
    await Clipboard.setData(ClipboardData(text: link.url));
    if (!mounted) return;
    showPixelToast(context, '已复制链接');
  }

  Future<void> _import() async {
    final source = await showPixelActionSheet<String>(
      context: context,
      actions: [
        PixelSheetAction(
          icon: context.tokens.icons.contentPaste,
          label: '粘贴 HTML',
          value: 'paste',
        ),
        PixelSheetAction(
          icon: context.tokens.icons.fileOpen,
          label: '选择 HTML 文件',
          value: 'file',
        ),
      ],
    );
    String? html;
    if (source == 'file') {
      final bytes = await _files.pickFile();
      if (bytes == null) return;
      html = utf8.decode(bytes, allowMalformed: true);
    } else if (source == 'paste') {
      if (!mounted) return;
      html = await _askMultiline(
        title: '导入书签',
        label: '粘贴浏览器导出的 HTML',
        hint: '<!DOCTYPE NETSCAPE-Bookmark-file-1>…',
      );
    }
    if (html == null || html.trim().isEmpty) return;
    final outcome = widget.store.importHtml(html);
    if (!mounted) return;
    if (outcome == null) {
      showPixelToast(context, '没有找到书签，请确认是浏览器导出的 HTML');
      return;
    }
    showPixelToast(
      context,
      '导入 ${outcome.added} 条，跳过重复 ${outcome.duplicates} 条'
      '（共 ${outcome.bookmarks} 条书签 / ${outcome.folders} 个文件夹）',
    );
  }

  Future<String?> _askMultiline({
    required String title,
    required String label,
    required String hint,
  }) {
    return showPixelTextInputDialog(
      context: context,
      title: title,
      subtitle: label,
      hint: hint,
      minLines: 6,
      maxLines: 10,
      confirmLabel: '导入',
    );
  }

  Future<void> _export() async {
    final html = widget.store.exportHtml();
    await Clipboard.setData(ClipboardData(text: html));
    try {
      final root = await _files.supportDir();
      final temp = '$root/export-bookmarks.html';
      await _files.writeText(temp, html);
      final saved = await _files.saveToDownloads(
        temp,
        'bookmarks-${DateTime.now().toIso8601String().substring(0, 10)}.html',
      );
      await _files.deleteFile(temp);
      if (!mounted) return;
      showPixelToast(context, '已复制并保存到 $saved');
    } catch (error) {
      if (!mounted) return;
      showPixelToast(context, '已复制到剪贴板；保存失败：$error');
    }
  }

  void _toggleManage() {
    setState(() {
      _managing = !_managing;
      _selected.clear();
    });
  }

  void _toggleSelected(String id) {
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  void _toggleAll() {
    final ids = widget.store
        .childrenOf(_folderId)
        .map((node) => node.id)
        .toSet();
    setState(() {
      if (_selected.length == ids.length) {
        _selected.clear();
      } else {
        _selected
          ..clear()
          ..addAll(ids);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final path = folderPath(widget.store.root, _folderId);
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            t.metrics.lg,
            t.metrics.lg + 4,
            t.metrics.lg,
            t.metrics.sm,
          ),
          child: PixelPageHeader(
            title: '书签',
            display: true,
            actions: [
              PixelHeaderAction(
                icon: context.tokens.icons.search,
                label: '搜索',
                onTap: () {
                  setState(() {
                    _searching = !_searching;
                    if (!_searching) {
                      _query = '';
                      _search.clear();
                    }
                  });
                },
              ),
              PixelHeaderAction(
                icon: context.tokens.icons.createFolder,
                label: '新建文件夹',
                onTap: _addFolder,
              ),
              PixelHeaderAction(
                icon: context.tokens.icons.addLink,
                label: '添加书签',
                onTap: _addBookmark,
              ),
              PixelHeaderAction(
                icon: context.tokens.icons.moreHorizontal,
                label: '更多',
                onTap: _showMore,
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.lg),
          child: Column(
            children: [
              if (_searching) ...[
                PixelTextField(
                  controller: _search,
                  autofocus: true,
                  hint: '搜索文件夹、书签名或链接',
                  onChanged: (value) => setState(() => _query = value),
                ),
                SizedBox(height: t.metrics.sm),
              ],
              if (!_searching && _query.isEmpty) ...[
                PixelSegmented(
                  options: [
                    (icon: context.tokens.icons.schedule, label: '最新'),
                    (icon: context.tokens.icons.historyOld, label: '最早'),
                    (icon: context.tokens.icons.sort, label: '名称'),
                  ],
                  selected: BookmarkSortMode.values.indexOf(
                    widget.store.sortMode,
                  ),
                  onChanged: (index) =>
                      widget.store.setSortMode(BookmarkSortMode.values[index]),
                ),
                SizedBox(height: t.metrics.sm),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (var i = 0; i < path.length; i += 1) ...[
                              if (i > 0)
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: t.metrics.xs,
                                  ),
                                  child: Text('/', style: t.type.caption),
                                ),
                              GestureDetector(
                                onTap: () => _openFolder(path[i].id),
                                child: Text(
                                  path[i].title,
                                  style: i == path.length - 1
                                      ? t.type.body
                                      : t.type.caption.copyWith(
                                          color: t.colors.accent,
                                        ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: t.metrics.sm),
                    PixelButton(
                      label: _managing ? '完成' : '管理',
                      onTap: _toggleManage,
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.sm),
                if (_managing)
                  Row(
                    children: [
                      PixelButton(
                        label:
                            _selected.length ==
                                    widget.store.childrenOf(_folderId).length &&
                                _selected.isNotEmpty
                            ? '全不选'
                            : '全选',
                        onTap: _toggleAll,
                      ),
                      SizedBox(width: t.metrics.sm),
                      PixelButton(
                        label: '移动',
                        onTap: _selected.isEmpty ? null : _batchMove,
                      ),
                      SizedBox(width: t.metrics.sm),
                      PixelButton(
                        label: '删除',
                        danger: true,
                        onTap: _selected.isEmpty ? null : _batchDelete,
                      ),
                      const Spacer(),
                      Text('已选 ${_selected.length}', style: t.type.caption),
                    ],
                  ),
                SizedBox(height: t.metrics.sm),
              ],
            ],
          ),
        ),
        Expanded(child: _content(t)),
      ],
    );
  }

  Widget _content(ThemeTokens t) {
    if (_query.trim().isNotEmpty) {
      final results = searchBookmarks(widget.store.root, _query);
      if (results.isEmpty) {
        return PixelEmptyState(
          icon: context.tokens.icons.bookmarks,
          message: '没有匹配的书签。',
          slot: AppSlot.emptyStateActions,
        );
      }
      return ListView.builder(
        padding: EdgeInsets.fromLTRB(
          t.metrics.lg,
          t.metrics.sm,
          t.metrics.lg,
          t.metrics.lg,
        ),
        itemCount: results.length,
        itemBuilder: (context, index) {
          final result = results[index];
          final isFolder = result.isFolder;
          return Padding(
            padding: EdgeInsets.only(bottom: t.metrics.sm),
            child: _row(
              icon: isFolder
                  ? context.tokens.icons.folder
                  : context.tokens.icons.bookmark,
              title: result.node.title,
              subtitle: isFolder
                  ? result.path.join(' / ')
                  : (result.node as BookmarkLink).url,
              onTap: () {
                if (isFolder) {
                  _openFolder(result.node.id);
                } else {
                  _copyLink(result.node as BookmarkLink);
                }
              },
              trailing: _menuButton(result.node),
            ),
          );
        },
      );
    }

    final children = widget.store.childrenOf(_folderId);
    final display = _displayWithLeaving(children);
    if (display.isEmpty) {
      return PixelEmptyState(
        icon: context.tokens.icons.bookmarks,
        message: _folderId == 'root' ? '还没有书签。点右上角新建文件夹或添加书签。' : '这个文件夹是空的。',
        slot: AppSlot.emptyStateActions,
      );
    }
    if (_managing) {
      return ListView.builder(
        padding: EdgeInsets.fromLTRB(
          t.metrics.lg,
          t.metrics.sm,
          t.metrics.lg,
          t.metrics.lg,
        ),
        itemCount: display.length,
        itemBuilder: (context, index) {
          final entry = display[index];
          final node = entry.node;
          final row = _row(
            leading: PixelCheckbox(
              checked: _selected.contains(node.id),
              onChanged: (_) => _toggleSelected(node.id),
            ),
            icon: node is BookmarkFolder
                ? context.tokens.icons.folder
                : context.tokens.icons.bookmark,
            title: node.title,
            subtitle: node is BookmarkFolder
                ? '${node.children.length} 项'
                : (node as BookmarkLink).url,
            onTap: () => _toggleSelected(node.id),
          );
          return Padding(
            padding: EdgeInsets.only(bottom: t.metrics.sm),
            child: _withExitAnimation(node.id, entry.leaving, row),
          );
        },
      );
    }
    return ReorderableListView.builder(
      padding: EdgeInsets.fromLTRB(
        t.metrics.lg,
        t.metrics.sm,
        t.metrics.lg,
        t.metrics.lg,
      ),
      itemCount: display.length,
      onReorderItem: (oldIndex, newIndex) {
        if (_leaving.isNotEmpty) return;
        final ids = children.map((node) => node.id).toList(growable: true);
        final moved = ids.removeAt(oldIndex);
        ids.insert(newIndex, moved);
        widget.store.setOrder(_folderId, ids);
      },
      itemBuilder: (context, index) {
        final entry = display[index];
        final node = entry.node;
        final isFolder = node is BookmarkFolder;
        final row = _row(
          icon: isFolder
              ? context.tokens.icons.folder
              : context.tokens.icons.bookmark,
          title: node.title,
          subtitle: isFolder
              ? '${node.children.length} 项'
              : (node as BookmarkLink).url,
          onTap: () {
            if (isFolder) {
              _openFolder(node.id);
            } else {
              _copyLink(node as BookmarkLink);
            }
          },
          trailing: _menuButton(node),
        );
        return Padding(
          key: ValueKey(node.id),
          padding: EdgeInsets.only(bottom: t.metrics.sm),
          child: _withExitAnimation(node.id, entry.leaving, row),
        );
      },
    );
  }

  Widget _row({
    required ThemeIcon icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
    Widget? leading,
  }) {
    final t = context.tokens;
    return PixelPanel(
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.md,
        vertical: t.metrics.sm,
      ),
      child: PixelListRow(
        leading: leading,
        icon: icon,
        title: title,
        subtitle: subtitle,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }

  Widget _menuButton(BookmarkNode node) {
    return PixelIconButton(
      icon: context.tokens.icons.more,
      label: '更多操作',
      accent: false,
      flat: true,
      onTap: () => _showActions(node),
    );
  }

  Future<void> _showActions(BookmarkNode node) async {
    final action = await showPixelActionSheet<String>(
      context: context,
      actions: [
        if (node is BookmarkFolder)
          PixelSheetAction(
            icon: context.tokens.icons.folderOpen,
            label: '打开',
            value: 'open',
          ),
        if (node is BookmarkLink)
          PixelSheetAction(
            icon: context.tokens.icons.link,
            label: '复制链接',
            value: 'copy',
          ),
        PixelSheetAction(
          icon: context.tokens.icons.edit,
          label: '重命名',
          value: 'rename',
        ),
        PixelSheetAction(
          icon: context.tokens.icons.move,
          label: '移动到…',
          value: 'move',
        ),
        PixelSheetAction(
          icon: context.tokens.icons.delete,
          label: '删除',
          value: 'delete',
          danger: true,
        ),
      ],
    );
    switch (action) {
      case 'open':
        if (node is BookmarkFolder) _openFolder(node.id);
      case 'copy':
        if (node is BookmarkLink) await _copyLink(node);
      case 'rename':
        await _rename(node);
      case 'move':
        await _move(node);
      case 'delete':
        await _delete(node);
    }
  }

  Future<void> _showMore() async {
    final action = await showPixelActionSheet<String>(
      context: context,
      actions: [
        PixelSheetAction(
          icon: context.tokens.icons.fileUpload,
          label: '导入 HTML 书签',
          value: 'import',
        ),
        PixelSheetAction(
          icon: context.tokens.icons.fileDownload,
          label: '导出 HTML 书签',
          value: 'export',
        ),
        PixelSheetAction(
          icon: context.tokens.icons.deleteSweep,
          label: '回收站',
          value: 'trash',
        ),
      ],
    );
    if (!mounted) return;
    if (action == 'import') await _import();
    if (action == 'export') await _export();
    if (action == 'trash') {
      if (!mounted) return;
      await Navigator.of(context).push(
        pixelRoute<void>(
          context,
          (_) => BookmarkTrashPage(store: widget.store),
        ),
      );
    }
  }
}

/// 回收站：恢复、永久删除、清空；过期条目在打开时清理。
class BookmarkTrashPage extends StatelessWidget {
  const BookmarkTrashPage({super.key, required this.store});

  final BookmarkStore store;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          store.purgeExpiredTrash();
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: '回收站',
                showBack: true,
                subtitle: '删除的书签和文件夹会保留 ${store.trashDays} 天，到期自动清理。',
                trailing: PixelButton(
                  label: '清空',
                  onTap: store.trash.isEmpty ? null : store.emptyTrash,
                ),
              ),
              SizedBox(height: t.metrics.lg),
              if (store.trash.isEmpty)
                PixelEmptyState(
                  icon: context.tokens.icons.deleteSweep,
                  message: '回收站是空的。',
                )
              else
                for (final entry in store.trash) ...[
                  PixelPanel(
                    child: PixelListRow(
                      icon: entry.node['type'] == 'folder'
                          ? context.tokens.icons.folder
                          : context.tokens.icons.bookmark,
                      iconColor: t.colors.icon,
                      title: '${entry.node['title'] ?? '未命名'}',
                      subtitle: entry.deletedAt
                          .toLocal()
                          .toIso8601String()
                          .replaceFirst('T', ' ')
                          .substring(0, 16),
                      trailing: Row(
                        children: [
                          PixelButton(
                            label: '恢复',
                            onTap: () => store.restoreTrash(entry.id),
                          ),
                          SizedBox(width: t.metrics.xs),
                          PixelButton(
                            label: '删除',
                            danger: true,
                            onTap: () => store.removeTrash(entry.id),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: t.metrics.sm),
                ],
            ],
          );
        },
      ),
    );
  }
}
