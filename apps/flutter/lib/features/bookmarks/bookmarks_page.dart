import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../core/bookmarks/bookmarks.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_controls.dart';
import '../../core/widgets/pixel_panel.dart';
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
    if (added == null) {
      _toast('链接无效，已跳过');
    }
  }

  Future<String?> _askText({
    required String title,
    required String label,
    required String hint,
    TextInputType? keyboardType,
    String initial = '',
  }) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final t = dialogContext.tokens;
        return Dialog(
          backgroundColor: t.colors.panel,
          insetPadding: EdgeInsets.all(t.metrics.lg),
          child: PixelPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.type.heading),
                SizedBox(height: t.metrics.md),
                Text(label, style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelTextField(
                  controller: controller,
                  hint: hint,
                  keyboardType: keyboardType,
                ),
                SizedBox(height: t.metrics.lg),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        label: '取消',
                        expanded: true,
                        onTap: () => Navigator.of(dialogContext).pop(),
                      ),
                    ),
                    SizedBox(width: t.metrics.md),
                    Expanded(
                      child: PixelButton(
                        label: '确定',
                        primary: true,
                        expanded: true,
                        onTap: () =>
                            Navigator.of(dialogContext)
                                .pop(controller.text.trim()),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(controller.dispose);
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
    if (!widget.store.move(node.id, target)) {
      _toast('不能移动到自身或子文件夹');
    }
  }

  Future<void> _batchMove() async {
    if (_selected.isEmpty) return;
    final target = await _pickFolder(title: '移动 ${_selected.length} 项');
    if (target == null) return;
    final moved = widget.store.moveMany(_selected, target);
    setState(() {
      _selected.clear();
      _managing = false;
    });
    _toast('已移动 $moved 项');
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
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final t = dialogContext.tokens;
        return Dialog(
          backgroundColor: t.colors.panel,
          insetPadding: EdgeInsets.all(t.metrics.lg),
          child: PixelPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.type.heading),
                SizedBox(height: t.metrics.md),
                if (options.isEmpty) Text('没有可选的目标文件夹。', style: t.type.caption),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final option in options)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () =>
                              Navigator.of(dialogContext).pop(option.id),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: t.metrics.md - 2,
                            ),
                            child: Text(option.label, style: t.type.body),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: PixelButton(
                    label: '取消',
                    onTap: () => Navigator.of(dialogContext).pop(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _delete(BookmarkNode node) async {
    final ok = await _confirm('删除「${node.title}」？', '会先移到回收站，可以在回收站恢复。');
    if (!ok) return;
    widget.store.remove(node.id);
  }

  Future<void> _batchDelete() async {
    if (_selected.isEmpty) return;
    final ok = await _confirm('删除 ${_selected.length} 项？', '会先移到回收站，可以在回收站恢复。');
    if (!ok) return;
    final removed = widget.store.removeMany(_selected);
    setState(() {
      _selected.clear();
      _managing = false;
    });
    _toast('已删除 $removed 项');
  }

  Future<bool> _confirm(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final t = dialogContext.tokens;
        return Dialog(
          backgroundColor: t.colors.panel,
          insetPadding: EdgeInsets.all(t.metrics.lg),
          child: PixelPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.type.heading),
                SizedBox(height: t.metrics.sm),
                Text(message, style: t.type.caption),
                SizedBox(height: t.metrics.lg),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        label: '取消',
                        expanded: true,
                        onTap: () => Navigator.of(dialogContext).pop(false),
                      ),
                    ),
                    SizedBox(width: t.metrics.md),
                    Expanded(
                      child: PixelButton(
                        label: '删除',
                        primary: true,
                        expanded: true,
                        onTap: () => Navigator.of(dialogContext).pop(true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    return result == true;
  }

  Future<void> _copyLink(BookmarkLink link) async {
    await Clipboard.setData(ClipboardData(text: link.url));
    _toast('已复制链接');
  }

  Future<void> _import() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.tokens.colors.panel,
      builder: (sheetContext) {
        final t = sheetContext.tokens;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in const [
                  ('paste', '粘贴 HTML', Icons.content_paste),
                  ('file', '选择 HTML 文件', Icons.file_open_outlined),
                ])
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(sheetContext).pop(entry.$1),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: t.metrics.lg,
                        vertical: t.metrics.md - 2,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            entry.$3,
                            size: t.metrics.icon,
                            color: t.colors.label,
                          ),
                          SizedBox(width: t.metrics.md),
                          Text(entry.$2, style: t.type.body),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    String? html;
    if (source == 'file') {
      final bytes = await _files.pickFile();
      if (bytes == null) return;
      html = utf8.decode(bytes, allowMalformed: true);
    } else if (source == 'paste') {
      html = await _askMultiline(
        title: '导入书签',
        label: '粘贴浏览器导出的 HTML',
        hint: '<!DOCTYPE NETSCAPE-Bookmark-file-1>…',
      );
    }
    if (html == null || html.trim().isEmpty) return;
    final outcome = widget.store.importHtml(html);
    if (outcome == null) {
      _toast('没有找到书签，请确认是浏览器导出的 HTML');
      return;
    }
    _toast(
      '导入 ${outcome.added} 条，跳过重复 ${outcome.duplicates} 条'
      '（共 ${outcome.bookmarks} 条书签 / ${outcome.folders} 个文件夹）',
    );
  }

  Future<String?> _askMultiline({
    required String title,
    required String label,
    required String hint,
  }) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final t = dialogContext.tokens;
        return Dialog(
          backgroundColor: t.colors.panel,
          insetPadding: EdgeInsets.all(t.metrics.lg),
          child: PixelPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.type.heading),
                SizedBox(height: t.metrics.sm),
                Text(label, style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelTextField(
                  controller: controller,
                  hint: hint,
                  minLines: 6,
                  maxLines: 10,
                ),
                SizedBox(height: t.metrics.lg),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        label: '取消',
                        expanded: true,
                        onTap: () => Navigator.of(dialogContext).pop(),
                      ),
                    ),
                    SizedBox(width: t.metrics.md),
                    Expanded(
                      child: PixelButton(
                        label: '导入',
                        primary: true,
                        expanded: true,
                        onTap: () =>
                            Navigator.of(dialogContext).pop(controller.text),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(controller.dispose);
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
      _toast('已复制并保存到 $saved');
    } catch (error) {
      _toast('已复制到剪贴板；保存失败：$error');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    final t = context.tokens;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: t.type.body.copyWith(color: t.colors.page),
        ),
        backgroundColor: t.colors.accentDark,
        duration: const Duration(seconds: 3),
      ),
    );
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
          child: Row(
            children: [
              Text('书签', style: t.type.display),
              const Spacer(),
              _icon(t, Icons.search, '搜索', () {
                setState(() {
                  _searching = !_searching;
                  if (!_searching) {
                    _query = '';
                    _search.clear();
                  }
                });
              }),
              SizedBox(width: t.metrics.sm),
              _icon(t, Icons.create_new_folder_outlined, '新建文件夹', _addFolder),
              SizedBox(width: t.metrics.sm),
              _icon(t, Icons.add_link, '添加书签', _addBookmark),
              SizedBox(width: t.metrics.sm),
              _icon(t, Icons.more_horiz, '更多', () => _showMore()),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.lg),
          child: Column(
            children: [
              if (_searching) ...[
                PixelWell(
                  padding: EdgeInsets.symmetric(
                    horizontal: t.metrics.md - 2,
                    vertical: t.metrics.xs,
                  ),
                  child: TextField(
                    controller: _search,
                    autofocus: true,
                    onChanged: (value) => setState(() => _query = value),
                    style: t.type.body,
                    cursorColor: t.colors.accent,
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: '搜索文件夹、书签名或链接',
                      hintStyle: t.type.caption,
                    ),
                  ),
                ),
                SizedBox(height: t.metrics.sm),
              ],
              if (!_searching && _query.isEmpty) ...[
                PixelSegmented(
                  options: const [
                    (icon: Icons.schedule, label: '最新'),
                    (icon: Icons.history_toggle_off, label: '最早'),
                    (icon: Icons.sort_by_alpha, label: '名称'),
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
                        primary: true,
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
        return _empty(t, '没有匹配的书签。');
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
            child: _Row(
              icon: isFolder ? Icons.folder_outlined : Icons.bookmark_border,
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
              trailing: _menuButton(result.node, result.parentId),
            ),
          );
        },
      );
    }

    final children = widget.store.childrenOf(_folderId);
    if (children.isEmpty) {
      return _empty(
        t,
        _folderId == 'root' ? '还没有书签。点右上角新建文件夹或添加书签。' : '这个文件夹是空的。',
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
        itemCount: children.length,
        itemBuilder: (context, index) {
          final node = children[index];
          return Padding(
            padding: EdgeInsets.only(bottom: t.metrics.sm),
            child: _Row(
              leading: PixelCheckbox(
                checked: _selected.contains(node.id),
                label: '',
                onChanged: (_) => _toggleSelected(node.id),
              ),
              icon: node is BookmarkFolder
                  ? Icons.folder_outlined
                  : Icons.bookmark_border,
              title: node.title,
              subtitle: node is BookmarkFolder
                  ? '${node.children.length} 项'
                  : (node as BookmarkLink).url,
              onTap: () => _toggleSelected(node.id),
              trailing: const SizedBox.shrink(),
            ),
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
      itemCount: children.length,
      onReorderItem: (oldIndex, newIndex) {
        final ids = children.map((node) => node.id).toList(growable: true);
        final moved = ids.removeAt(oldIndex);
        ids.insert(newIndex, moved);
        widget.store.setOrder(_folderId, ids);
      },
      itemBuilder: (context, index) {
        final node = children[index];
        final isFolder = node is BookmarkFolder;
        return Padding(
          key: ValueKey(node.id),
          padding: EdgeInsets.only(bottom: t.metrics.sm),
          child: _Row(
            icon: isFolder ? Icons.folder_outlined : Icons.bookmark_border,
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
            trailing: _menuButton(node, _folderId),
          ),
        );
      },
    );
  }

  Widget _empty(ThemeTokens t, String message) => Center(
    child: Padding(
      padding: EdgeInsets.all(t.metrics.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.bookmarks_outlined,
            size: t.metrics.icon + 8,
            color: t.colors.muted,
          ),
          SizedBox(height: t.metrics.md),
          Text(message, style: t.type.caption, textAlign: TextAlign.center),
        ],
      ),
    ),
  );

  Widget _icon(ThemeTokens t, IconData icon, String label, VoidCallback onTap) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: t.metrics.buttonHeight,
          height: t.metrics.buttonHeight,
          decoration: BoxDecoration(
            color: t.colors.sunk,
            border: Border.all(color: t.colors.frame, width: t.metrics.border),
          ),
          child: Icon(icon, size: t.metrics.icon, color: t.colors.accent),
        ),
      ),
    );
  }

  Widget _menuButton(BookmarkNode node, String parentId) {
    final t = context.tokens;
    return GestureDetector(
      onTap: () => _showActions(node),
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: t.metrics.buttonHeight,
        height: t.metrics.buttonHeight,
        alignment: Alignment.center,
        child: Icon(
          Icons.more_vert,
          size: t.metrics.iconSmall + 2,
          color: t.colors.muted,
        ),
      ),
    );
  }

  Future<void> _showActions(BookmarkNode node) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.tokens.colors.panel,
      builder: (sheetContext) {
        final t = sheetContext.tokens;
        final entries = <(String, String, IconData)>[
          if (node is BookmarkFolder) ('open', '打开', Icons.folder_open),
          if (node is BookmarkLink) ('copy', '复制链接', Icons.link),
          ('rename', '重命名', Icons.edit_outlined),
          ('move', '移动到…', Icons.drive_file_move_outline),
          ('delete', '删除', Icons.delete_outline),
        ];
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in entries)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(sheetContext).pop(entry.$1),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: t.metrics.lg,
                        vertical: t.metrics.md - 2,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            entry.$3,
                            size: t.metrics.icon,
                            color: t.colors.label,
                          ),
                          SizedBox(width: t.metrics.md),
                          Text(entry.$2, style: t.type.body),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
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
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.tokens.colors.panel,
      builder: (sheetContext) {
        final t = sheetContext.tokens;
        final entries = <(String, String, IconData)>[
          ('import', '导入 HTML 书签', Icons.file_upload_outlined),
          ('export', '导出 HTML 书签', Icons.file_download_outlined),
          ('trash', '回收站', Icons.delete_sweep_outlined),
        ];
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in entries)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(sheetContext).pop(entry.$1),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: t.metrics.lg,
                        vertical: t.metrics.md - 2,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            entry.$3,
                            size: t.metrics.icon,
                            color: t.colors.label,
                          ),
                          SizedBox(width: t.metrics.md),
                          Text(entry.$2, style: t.type.body),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    if (action == 'import') await _import();
    if (action == 'export') await _export();
    if (action == 'trash') {
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BookmarkTrashPage(store: widget.store),
        ),
      );
    }
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.trailing,
    this.leading,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Widget trailing;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: PixelPanel(
        padding: EdgeInsets.symmetric(
          horizontal: t.metrics.md,
          vertical: t.metrics.sm,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              SizedBox(width: t.metrics.buttonHeight, child: leading),
              SizedBox(width: t.metrics.xs),
            ],
            Icon(icon, size: t.metrics.icon, color: t.colors.accent),
            SizedBox(width: t.metrics.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: t.type.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle.isNotEmpty) ...[
                    SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: t.type.caption.copyWith(color: t.colors.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            trailing,
          ],
        ),
      ),
    );
  }
}

/// 回收站：恢复、永久删除、清空；过期条目在打开时清理。
class BookmarkTrashPage extends StatelessWidget {
  const BookmarkTrashPage({super.key, required this.store});

  final BookmarkStore store;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      backgroundColor: t.colors.page,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            store.purgeExpiredTrash();
            return ListView(
              padding: t.metrics.pagePadding,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: t.metrics.buttonHeight,
                        height: t.metrics.buttonHeight,
                        decoration: BoxDecoration(
                          color: t.colors.sunk,
                          border: Border.all(
                            color: t.colors.frame,
                            width: t.metrics.border,
                          ),
                        ),
                        child: Icon(
                          Icons.arrow_back,
                          size: t.metrics.icon,
                          color: t.colors.accent,
                        ),
                      ),
                    ),
                    SizedBox(width: t.metrics.md),
                    Expanded(child: Text('回收站', style: t.type.heading)),
                    PixelButton(
                      label: '清空',
                      onTap: store.trash.isEmpty ? null : store.emptyTrash,
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.sm),
                Text(
                  '删除的书签和文件夹会保留 ${store.trashDays} 天，到期自动清理。',
                  style: t.type.caption,
                ),
                SizedBox(height: t.metrics.lg),
                if (store.trash.isEmpty)
                  Text('回收站是空的。', style: t.type.caption)
                else
                  for (final entry in store.trash) ...[
                    PixelPanel(
                      child: Row(
                        children: [
                          Icon(
                            entry.node['type'] == 'folder'
                                ? Icons.folder_outlined
                                : Icons.bookmark_border,
                            size: t.metrics.icon,
                            color: t.colors.label,
                          ),
                          SizedBox(width: t.metrics.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${entry.node['title'] ?? '未命名'}',
                                  style: t.type.body,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  entry.deletedAt
                                      .toLocal()
                                      .toIso8601String()
                                      .replaceFirst('T', ' ')
                                      .substring(0, 16),
                                  style: t.type.caption,
                                ),
                              ],
                            ),
                          ),
                          PixelButton(
                            label: '恢复',
                            onTap: () => store.restoreTrash(entry.id),
                          ),
                          SizedBox(width: t.metrics.xs),
                          PixelButton(
                            label: '删除',
                            onTap: () => store.removeTrash(entry.id),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: t.metrics.sm),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}
