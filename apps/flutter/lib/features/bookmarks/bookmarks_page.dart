import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../core/bookmarks/bookmarks.dart';
import '../../ui/ui.dart';
import 'bookmark_import.dart';
import 'bookmark_store.dart';

/// 书签页：文件夹导航、搜索、排序、批量管理与回收站。
class BookmarksPage extends StatefulWidget {
  const BookmarksPage({
    super.key,
    required this.store,
    this.files,
    this.showBack = false,
    this.onBack,
  });

  final BookmarkStore store;
  final AppFiles? files;

  /// 作为二级页面打开时显示返回键（底部 tab 里由外壳承担导航）。
  final bool showBack;

  /// 返回键与系统返回的统一处理：先退搜索 / 批量管理 / 上一级文件夹，
  /// 由外层决定是否真的关闭页面。
  final VoidCallback? onBack;

  @override
  State<BookmarksPage> createState() => BookmarksPageState();
}

class BookmarksPageState extends State<BookmarksPage> {
  final GlobalKey _headerKey = GlobalKey();
  final GlobalKey _moreAnchorKey = GlobalKey();
  final GlobalKey _manageRowKey = GlobalKey();
  final Map<String, GlobalKey> _rowKeys = {};
  final Map<String, GlobalKey> _actionAnchorKeys = {};
  late final AppFiles _files;
  final _search = TextEditingController();
  String _folderId = 'root';
  String _query = '';
  bool _searching = false;
  bool _managing = false;
  final Set<String> _selected = {};

  /// 已从数据里删除、正在播放退场动画的条目：id → 删除前的位置与快照。
  final Map<String, ({int index, BookmarkNode node, String? path})> _leaving =
      {};

  /// 新出现、正在播放入场动画的条目。
  final Set<String> _entering = {};

  /// 当前文件夹上次见到的 id 集合；用来判断哪些条目是“新加入”的。
  Set<String>? _knownIds;

  /// 拖拽落下后每个条目累计的落位次数：变化时触发 reorderSettle。
  final Map<String, int> _settleTicks = {};

  @override
  void initState() {
    super.initState();
    _files = widget.files ?? createAppFiles();
    widget.store.addListener(_onStoreChanged);
    _knownIds = widget.store
        .childrenOf(_folderId)
        .map((node) => node.id)
        .toSet();
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _search.dispose();
    super.dispose();
  }

  GlobalKey _rowKey(String id) => _rowKeys.putIfAbsent(id, GlobalKey.new);

  GlobalKey _actionAnchorKey(String id) =>
      _actionAnchorKeys.putIfAbsent(id, GlobalKey.new);

  void _onStoreChanged() {
    if (!mounted) return;
    if (findFolder(widget.store.root, _folderId) == null) {
      _folderId = 'root';
      _knownIds = null;
      _leaving.clear();
    }
    final ids = widget.store
        .childrenOf(_folderId)
        .map((node) => node.id)
        .toSet();
    final known = _knownIds;
    if (known == null) {
      _knownIds = ids;
    } else {
      final added = ids.difference(known);
      if (added.isNotEmpty && _query.trim().isEmpty) {
        _entering.addAll(added);
      }
      _entering.removeWhere((id) => !ids.contains(id));
      _knownIds = ids;
    }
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
      _entering.clear();
      _settleTicks.clear();
      _knownIds = widget.store.childrenOf(id).map((node) => node.id).toSet();
    });
  }

  /// 处理系统返回：搜索 → 批量管理 → 返回上一级文件夹。
  ///
  /// 返回 false 表示已到书签根目录，交由外层继续处理。
  bool handleSystemBack() {
    if (!mounted) return false;
    if (_searching || _query.trim().isNotEmpty) {
      setState(() {
        _searching = false;
        _query = '';
        _search.clear();
        _leaving.clear();
      });
      return true;
    }
    if (_managing) {
      setState(() {
        _managing = false;
        _selected.clear();
      });
      return true;
    }
    if (_folderId != 'root') {
      final parent = findParent(widget.store.root, _folderId);
      _openFolder(parent?.id ?? 'root');
      return true;
    }
    return false;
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
      showPixelToast(context, '链接无效，已跳过', anchorKey: _headerKey);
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
      showPixelToast(context, '不能移动到自身或子文件夹', anchorKey: _rowKey(node.id));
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
    showPixelToast(context, '已移动 $moved 项', anchorKey: _manageRowKey);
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
    showPixelToast(context, '已删除 $removed 项', anchorKey: _manageRowKey);
  }

  /// 立即从数据里删除，同时把删除前的行留作“退场快照”，
  /// 让列表按当前主题的 itemRemoved 配方播完再真正消失。
  int _removeNodes(Set<String> ids) {
    final query = _query.trim();
    final ghosts = <String, ({int index, BookmarkNode node, String? path})>{};
    if (query.isNotEmpty) {
      final results = searchBookmarks(widget.store.root, query);
      for (var i = 0; i < results.length; i += 1) {
        final result = results[i];
        if (ids.contains(result.node.id)) {
          ghosts[result.node.id] = (
            index: i,
            node: result.node,
            path: result.path.join(' / '),
          );
        }
      }
    } else {
      final children = widget.store.childrenOf(_folderId);
      for (var i = 0; i < children.length; i += 1) {
        final node = children[i];
        if (ids.contains(node.id)) {
          ghosts[node.id] = (index: i, node: node, path: null);
        }
      }
    }
    if (ghosts.isNotEmpty) {
      setState(() {
        _leaving.addAll(ghosts);
        _entering.removeAll(ghosts.keys);
      });
    }
    return widget.store.removeMany(ids);
  }

  void _onExitDone(String id) {
    if (!mounted || !_leaving.containsKey(id)) return;
    setState(() => _leaving.remove(id));
  }

  void _onEnterDone(String id) {
    if (!mounted || !_entering.contains(id)) return;
    setState(() => _entering.remove(id));
  }

  List<({BookmarkNode node, bool leaving, String? path})> _displayWithLeaving(
    List<BookmarkNode> children,
  ) {
    final existing = {for (final node in children) node.id};
    final ghosts =
        _leaving.entries
            .where((entry) => !existing.contains(entry.key))
            .toList()
          ..sort((a, b) => a.value.index.compareTo(b.value.index));
    final result = <({BookmarkNode node, bool leaving, String? path})>[
      for (final node in children) (node: node, leaving: false, path: null),
    ];
    for (final ghost in ghosts) {
      final at = ghost.value.index.clamp(0, result.length);
      result.insert(at, (
        node: ghost.value.node,
        leaving: true,
        path: ghost.value.path,
      ));
    }
    return result;
  }

  List<({BookmarkNode node, bool leaving, String? path})> _displaySearch(
    List<BookmarkSearchResult> results,
  ) {
    final existing = {for (final result in results) result.node.id};
    final ghosts =
        _leaving.entries
            .where((entry) => !existing.contains(entry.key))
            .toList()
          ..sort((a, b) => a.value.index.compareTo(b.value.index));
    final list = <({BookmarkNode node, bool leaving, String? path})>[
      for (final result in results)
        (node: result.node, leaving: false, path: result.path.join(' / ')),
    ];
    for (final ghost in ghosts) {
      final at = ghost.value.index.clamp(0, list.length);
      list.insert(at, (
        node: ghost.value.node,
        leaving: true,
        path: ghost.value.path ?? '',
      ));
    }
    return list;
  }

  Widget _withAnimations(String id, bool leaving, Widget row) {
    var current = row;
    if (_entering.contains(id)) {
      current = MotionReplay(
        key: ValueKey('enter-$id'),
        playOnMount: true,
        trigger: MotionTriggerKind.itemAdd,
        signal: id,
        target: const MotionTarget(roleId: MotionAnchorIds.listItemRole),
        onCompleted: () => _onEnterDone(id),
        child: current,
      );
    }
    current = MotionReplay(
      key: ValueKey('settle-$id'),
      trigger: MotionTriggerKind.reorderSettle,
      signal: _settleTicks[id] ?? 0,
      target: const MotionTarget(roleId: MotionAnchorIds.listItemRole),
      child: current,
    );
    if (leaving) {
      current = PixelMotionExit(
        key: ValueKey('exit-$id'),
        onDone: () => _onExitDone(id),
        child: current,
      );
    }
    return current;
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

  Future<void> _copyLink(BookmarkLink link, {GlobalKey? anchorKey}) async {
    await Clipboard.setData(ClipboardData(text: link.url));
    if (!mounted) return;
    showPixelToast(context, '已复制链接', anchorKey: anchorKey ?? _headerKey);
  }

  Future<void> _import() async {
    final source = await showPixelPopoverMenu<String>(
      context: context,
      anchorKey: _moreAnchorKey,
      barrierLabel: '导入书签',
      actions: [
        PixelPopoverAction(
          icon: context.tokens.icons.contentPaste,
          label: '粘贴 HTML',
          value: 'paste',
        ),
        PixelPopoverAction(
          icon: context.tokens.icons.fileOpen,
          label: '选择 HTML 文件（可多选）',
          value: 'file',
        ),
      ],
    );
    if (source == 'file') {
      final files = await _pickImportFiles();
      if (!mounted || files.isEmpty) return;
      final result = importBookmarkFiles(widget.store, files);
      if (!mounted) return;
      await showBookmarkImportResult(context, result, anchorKey: _headerKey);
      return;
    }
    String? html;
    if (source == 'paste') {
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
      showPixelToast(context, '没有找到书签，请确认是浏览器导出的 HTML', anchorKey: _headerKey);
      return;
    }
    showPixelToast(
      context,
      '导入 ${outcome.added} 条，跳过重复 ${outcome.duplicates} 条'
      '（共 ${outcome.bookmarks} 条书签 / ${outcome.folders} 个文件夹）',
      anchorKey: _headerKey,
    );
  }

  Future<List<PickedFile>> _pickImportFiles() async {
    final files = _files;
    if (files is MultiFilePicker) {
      try {
        return await (files as MultiFilePicker).pickFiles();
      } on PickedFilesException catch (error) {
        if (mounted) {
          showPixelToast(context, error.message, anchorKey: _headerKey);
        }
        return const [];
      }
    }
    final bytes = await files.pickFile();
    if (bytes == null) return const [];
    return [PickedFile(name: 'HTML 文件', bytes: bytes)];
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
      showPixelToast(context, '已复制并保存到 $saved', anchorKey: _headerKey);
    } catch (error) {
      if (!mounted) return;
      showPixelToast(context, '已复制到剪贴板；保存失败：$error', anchorKey: _headerKey);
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
          child: Row(
            children: [
              if (widget.showBack) ...[
                PixelIconButton(
                  icon: t.icons.arrowBack,
                  label: '返回',
                  onTap: widget.onBack ?? () => Navigator.of(context).pop(),
                ),
                SizedBox(width: t.metrics.sm),
              ],
              Expanded(
                child: PixelPageHeader(
                  key: _headerKey,
                  title: '书签',
                  display: true,
                  actions: [
                    PixelHeaderAction(
                      icon: context.tokens.icons.search,
                      label: '搜索',
                      onTap: () {
                        setState(() {
                          _searching = !_searching;
                          _leaving.clear();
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
                      anchorKey: _moreAnchorKey,
                      onTap: _showMore,
                    ),
                  ],
                ),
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
                  onChanged: (value) => setState(() {
                    _query = value;
                    _leaving.clear();
                  }),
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
                    key: _manageRowKey,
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
        Expanded(
          child: MotionReplay(
            trigger: MotionTriggerKind.contentSwap,
            signal:
                '$_folderId|${_query.trim()}|$_managing|${widget.store.sortMode.name}',
            child: _content(t),
          ),
        ),
      ],
    );
  }

  Widget _content(ThemeTokens t) {
    if (_query.trim().isNotEmpty) {
      final results = searchBookmarks(widget.store.root, _query);
      final displaySearch = _displaySearch(results);
      if (displaySearch.isEmpty) {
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
        itemCount: displaySearch.length,
        itemBuilder: (context, index) {
          final item = displaySearch[index];
          final node = item.node;
          final isFolder = node is BookmarkFolder;
          final row = _row(
            key: _rowKey(node.id),
            icon: isFolder
                ? context.tokens.icons.folder
                : context.tokens.icons.bookmark,
            title: node.title,
            subtitle: isFolder ? (item.path ?? '') : (node as BookmarkLink).url,
            onTap: () {
              if (item.leaving) return;
              if (isFolder) {
                _openFolder(node.id);
              } else {
                _copyLink(node as BookmarkLink, anchorKey: _rowKey(node.id));
              }
            },
            trailing: _menuButton(node),
          );
          return PixelListReveal(
            key: ValueKey(node.id),
            index: index,
            child: _withAnimations(
              node.id,
              item.leaving,
              Padding(
                padding: EdgeInsets.only(bottom: t.metrics.sm),
                child: row,
              ),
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
            key: _rowKey(node.id),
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
          return PixelListReveal(
            key: ValueKey(node.id),
            index: index,
            child: _withAnimations(
              node.id,
              entry.leaving,
              Padding(
                padding: EdgeInsets.only(bottom: t.metrics.sm),
                child: row,
              ),
            ),
          );
        },
      );
    }
    return ReorderableListView.builder(
      proxyDecorator: buildMotionReorderLift(context),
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
        setState(() {
          _settleTicks[moved] = (_settleTicks[moved] ?? 0) + 1;
        });
        widget.store.setOrder(_folderId, ids);
      },
      itemBuilder: (context, index) {
        final entry = display[index];
        final node = entry.node;
        final isFolder = node is BookmarkFolder;
        final row = _row(
          key: _rowKey(node.id),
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
              _copyLink(node as BookmarkLink, anchorKey: _rowKey(node.id));
            }
          },
          trailing: _menuButton(node),
        );
        return PixelListReveal(
          key: ValueKey(node.id),
          index: index,
          child: _withAnimations(
            node.id,
            entry.leaving,
            Padding(
              padding: EdgeInsets.only(bottom: t.metrics.sm),
              child: row,
            ),
          ),
        );
      },
    );
  }

  Widget _row({
    Key? key,
    required ThemeIcon icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
    Widget? leading,
  }) {
    final t = context.tokens;
    return PixelPanel(
      key: key,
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
    return KeyedSubtree(
      key: _actionAnchorKey(node.id),
      child: PixelIconButton(
        icon: context.tokens.icons.more,
        label: '更多操作',
        accent: false,
        flat: true,
        onTap: () => _showActions(node),
      ),
    );
  }

  Future<void> _showActions(BookmarkNode node) async {
    final action = await showPixelPopoverMenu<String>(
      context: context,
      anchorKey: _actionAnchorKey(node.id),
      barrierLabel: '更多操作',
      actions: [
        if (node is BookmarkFolder)
          PixelPopoverAction(
            icon: context.tokens.icons.folderOpen,
            label: '打开',
            value: 'open',
          ),
        if (node is BookmarkLink)
          PixelPopoverAction(
            icon: context.tokens.icons.link,
            label: '复制链接',
            value: 'copy',
          ),
        PixelPopoverAction(
          icon: context.tokens.icons.edit,
          label: '重命名',
          value: 'rename',
        ),
        PixelPopoverAction(
          icon: context.tokens.icons.move,
          label: '移动到…',
          value: 'move',
        ),
        PixelPopoverAction(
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
        if (node is BookmarkLink) {
          await _copyLink(node, anchorKey: _rowKey(node.id));
        }
      case 'rename':
        await _rename(node);
      case 'move':
        await _move(node);
      case 'delete':
        await _delete(node);
    }
  }

  Future<void> _showMore() async {
    final action = await showPixelPopoverMenu<String>(
      context: context,
      anchorKey: _moreAnchorKey,
      barrierLabel: '更多',
      actions: [
        PixelPopoverAction(
          icon: context.tokens.icons.fileUpload,
          label: '导入 HTML 书签',
          value: 'import',
        ),
        PixelPopoverAction(
          icon: context.tokens.icons.fileDownload,
          label: '导出 HTML 书签',
          value: 'export',
        ),
        PixelPopoverAction(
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

/// 展示一次批量导入 / 分享导入的结果。
///
/// 单文件成功沿用页内轻提示；多文件或存在失败文件时弹出汇总；
/// [preferDialog] 为 true（分享导入）时无论文件数都弹窗确认结果。
Future<void> showBookmarkImportResult(
  BuildContext context,
  BookmarkImportBatchResult result, {
  GlobalKey? anchorKey,
  bool preferDialog = false,
}) async {
  if (result.fileCount == 0) return;
  if (!result.hasImported) {
    const message = '没有找到书签，请确认是浏览器导出的 HTML';
    if (!preferDialog && result.fileCount == 1) {
      showPixelToast(context, message, anchorKey: anchorKey);
      return;
    }
    await showPixelDialog<void>(
      context: context,
      title: '导入失败',
      subtitle: message,
      body: result.failedFiles.isEmpty
          ? null
          : (dialogContext) {
              final t = dialogContext.tokens;
              return ListView(
                shrinkWrap: true,
                children: [
                  for (final name in result.failedFiles)
                    Padding(
                      padding: EdgeInsets.only(bottom: t.metrics.xs),
                      child: Text(name, style: t.type.caption),
                    ),
                ],
              );
            },
      actions: const [PixelDialogAction<void>(label: '知道了', primary: true)],
    );
    return;
  }
  final single = result.singleOutcome;
  if (!preferDialog &&
      result.fileCount == 1 &&
      !result.hasFailures &&
      single != null) {
    showPixelToast(
      context,
      '导入 ${single.added} 条，跳过重复 ${single.duplicates} 条'
      '（共 ${single.bookmarks} 条书签 / ${single.folders} 个文件夹）',
      anchorKey: anchorKey,
    );
    return;
  }
  await showPixelDialog<void>(
    context: context,
    title: '导入结果',
    body: (dialogContext) {
      final t = dialogContext.tokens;
      return ListView(
        shrinkWrap: true,
        children: [
          Text(
            '共 ${result.fileCount} 个文件，新增 ${result.added} 条，跳过重复 ${result.duplicates} 条。',
            style: t.type.body,
          ),
          if (result.hasFailures) ...[
            SizedBox(height: t.metrics.md),
            Text('未导入的文件：', style: t.type.body),
            SizedBox(height: t.metrics.xs),
            for (final name in result.failedFiles)
              Padding(
                padding: EdgeInsets.only(bottom: t.metrics.xs),
                child: Text(name, style: t.type.caption),
              ),
          ],
        ],
      );
    },
    actions: const [PixelDialogAction<void>(label: '知道了', primary: true)],
  );
}

/// 回收站：恢复、永久删除、清空；过期条目在打开时清理。
class BookmarkTrashPage extends StatefulWidget {
  const BookmarkTrashPage({super.key, required this.store});

  final BookmarkStore store;

  @override
  State<BookmarkTrashPage> createState() => _BookmarkTrashPageState();
}

class _BookmarkTrashPageState extends State<BookmarkTrashPage> {
  int _nextGhostId = 0;
  final List<({int id, int index, BookmarkTrashEntry entry})> _leaving = [];

  BookmarkStore get store => widget.store;

  void _removeEntry(BookmarkTrashEntry entry) {
    final index = store.trash.indexWhere((item) => item.id == entry.id);
    if (index >= 0) {
      setState(() {
        _leaving.add((id: _nextGhostId++, index: index, entry: entry));
      });
    }
    store.removeTrash(entry.id);
  }

  void _emptyTrash() {
    final entries = store.trash;
    final ghosts = <({int id, int index, BookmarkTrashEntry entry})>[
      for (var index = 0; index < entries.length; index += 1)
        (id: _nextGhostId++, index: index, entry: entries[index]),
    ];
    setState(() {
      _leaving
        ..clear()
        ..addAll(ghosts);
    });
    store.emptyTrash();
  }

  void _onGhostDone(int id) {
    if (!mounted) return;
    setState(() => _leaving.removeWhere((ghost) => ghost.id == id));
  }

  List<({BookmarkTrashEntry entry, int? ghostId})> _display() {
    final entries = store.trash;
    final existing = {for (final entry in entries) entry.id};
    final ghosts =
        _leaving.where((ghost) => !existing.contains(ghost.entry.id)).toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    final result = <({BookmarkTrashEntry entry, int? ghostId})>[
      for (final entry in entries) (entry: entry, ghostId: null),
    ];
    for (final ghost in ghosts) {
      final at = ghost.index.clamp(0, result.length);
      result.insert(at, (entry: ghost.entry, ghostId: ghost.id));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          store.purgeExpiredTrash();
          final display = _display();
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: '回收站',
                showBack: true,
                subtitle: '删除的书签和文件夹会保留 ${store.trashDays} 天，到期自动清理。',
                trailing: PixelButton(
                  label: '清空',
                  onTap: display.isEmpty ? null : _emptyTrash,
                ),
              ),
              SizedBox(height: t.metrics.lg),
              MotionReplay(
                trigger: MotionTriggerKind.contentSwap,
                signal: display.isEmpty,
                child: display.isEmpty
                    ? PixelEmptyState(
                        icon: context.tokens.icons.deleteSweep,
                        message: '回收站是空的。',
                      )
                    : Column(
                        children: [
                          for (
                            var index = 0;
                            index < display.length;
                            index += 1
                          )
                            ..._entryWidgets(t, display[index]),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _entryWidgets(
    ThemeTokens t,
    ({BookmarkTrashEntry entry, int? ghostId}) item,
  ) {
    final entry = item.entry;
    final ghostId = item.ghostId;
    final row = PixelPanel(
      child: PixelListRow(
        icon: entry.node['type'] == 'folder'
            ? t.icons.folder
            : t.icons.bookmark,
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
              onTap: ghostId != null
                  ? null
                  : () => store.restoreTrash(entry.id),
            ),
            SizedBox(width: t.metrics.xs),
            PixelButton(
              label: '删除',
              danger: true,
              onTap: ghostId != null ? null : () => _removeEntry(entry),
            ),
          ],
        ),
      ),
    );
    final widget = ghostId == null
        ? row
        : PixelMotionExit(
            key: ValueKey('trash-exit-$ghostId'),
            onDone: () => _onGhostDone(ghostId),
            child: row,
          );
    return [widget, SizedBox(height: t.metrics.sm)];
  }
}

/// 从首页磁贴 / 工具页 / 分享导入打开书签页：包一层返回键与文件夹返回处理。
Future<void> openBookmarksPage(
  BuildContext context, {
  required BookmarkStore store,
  AppFiles? files,
}) {
  return Navigator.of(context).push(
    pixelRoute<void>(
      context,
      (_) => _BookmarksRoutePage(store: store, files: files),
    ),
  );
}

class _BookmarksRoutePage extends StatefulWidget {
  const _BookmarksRoutePage({required this.store, this.files});

  final BookmarkStore store;
  final AppFiles? files;

  @override
  State<_BookmarksRoutePage> createState() => _BookmarksRoutePageState();
}

class _BookmarksRoutePageState extends State<_BookmarksRoutePage> {
  final GlobalKey<BookmarksPageState> _key = GlobalKey<BookmarksPageState>();

  void _handleBack() {
    final state = _key.currentState;
    if (state != null && state.handleSystemBack()) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PixelPage(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _handleBack();
        },
        child: BookmarksPage(
          key: _key,
          store: widget.store,
          files: widget.files,
          showBack: true,
          onBack: _handleBack,
        ),
      ),
    );
  }
}
