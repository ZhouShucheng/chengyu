import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../core/json/json_tool.dart';
import '../../ui/ui.dart';

/// JSON 工具：校验、格式化、压缩、键排序，草稿只存本机。
class JsonPage extends StatefulWidget {
  const JsonPage({super.key, this.files});

  final AppFiles? files;

  @override
  State<JsonPage> createState() => _JsonPageState();
}

class _JsonPageState extends State<JsonPage> {
  static const _sample =
      '{"name":"成屿","ok":true,"tools":["解析","书签","JSON"],'
      '"meta":{"version":1,"offline":true}}';

  late final AppFiles _files;
  final _input = TextEditingController();
  final _output = TextEditingController();
  Timer? _draftTimer;
  String? _path;
  bool _sortKeys = true;
  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    _files = widget.files ?? createAppFiles();
    unawaited(_loadDraft());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusScope.of(context).unfocus();
    });
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _input.dispose();
    _output.dispose();
    super.dispose();
  }

  Future<String> _draftPath() async =>
      _path ??= '${await _files.supportDir()}/json-draft.json';

  Future<void> _loadDraft() async {
    try {
      final text = await _files.readText(await _draftPath());
      if (text == null || text.isEmpty || !mounted) return;
      final decoded = jsonDecode(text);
      final value = decoded is Map ? decoded['text'] : null;
      if (value is String && value.isNotEmpty) {
        _input.text = value;
        setState(() {});
      }
    } catch (_) {
      // 草稿损坏时从空开始
    }
  }

  void _saveDraftSoon() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), () async {
      try {
        await _files.writeText(
          await _draftPath(),
          jsonEncode({'version': 1, 'text': _input.text}),
        );
      } catch (_) {
        // 草稿写失败不影响当前编辑
      }
    });
  }

  void _apply(JsonResult result, {String? success}) {
    if (!result.ok) {
      final failure = result.failure!;
      final where = failure.line == null
          ? ''
          : '（第 ${failure.line} 行，第 ${failure.column} 列）';
      setState(() {
        _error = '${failure.message}$where';
        _status = null;
      });
      return;
    }
    _output.text = result.text ?? '';
    setState(() {
      _error = null;
      _status = success == null
          ? '${describeJsonValue(result.value)} · '
                '${formatJsonBytes(jsonByteLength(_output.text))}'
          : '$success · ${describeJsonValue(result.value)} · '
                '${formatJsonBytes(jsonByteLength(_output.text))}';
    });
  }

  void _format() =>
      _apply(formatJsonText(_input.text, sortKeys: _sortKeys), success: '已格式化');

  void _minify() => _apply(minifyJsonText(_input.text), success: '已压缩');

  void _validate() {
    final result = parseJsonText(_input.text);
    if (!result.ok) {
      _apply(result);
      return;
    }
    setState(() {
      _error = null;
      _status = '校验通过 · ${describeJsonValue(result.value)}';
    });
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text == null || text.isEmpty || !mounted) return;
      _input.text = text;
      _saveDraftSoon();
      setState(() {});
    } catch (_) {
      // 剪贴板不可用时手动输入
    }
  }

  Future<void> _importFile() async {
    final bytes = await _files.pickFile();
    if (bytes == null) return;
    _input.text = utf8.decode(bytes, allowMalformed: true);
    _saveDraftSoon();
    setState(() {});
  }

  Future<void> _copyOutput() async {
    if (_output.text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _output.text));
    setState(() => _status = '已复制输出');
  }

  void _useOutput() {
    if (_output.text.isEmpty) return;
    _input.text = _output.text;
    _saveDraftSoon();
    setState(() {});
  }

  void _sampleInput() {
    _input.text = _sample;
    _saveDraftSoon();
    setState(() {});
  }

  void _clear() {
    _input.clear();
    _output.clear();
    _saveDraftSoon();
    setState(() {
      _error = null;
      _status = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(
            title: 'JSON 工具',
            showBack: true,
            subtitle: '所有内容只在本机处理；草稿自动保存在本机。',
          ),
          SizedBox(height: t.metrics.lg),
          PixelPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('输入', style: t.type.heading),
                    const Spacer(),
                    PixelChip(label: '${_input.text.length} 字符'),
                  ],
                ),
                SizedBox(height: t.metrics.sm),
                PixelTextField(
                  controller: _input,
                  hint: '粘贴 JSON 文本…',
                  minLines: 8,
                  maxLines: 14,
                  onChanged: (_) {
                    _saveDraftSoon();
                    setState(() {});
                  },
                ),
                SizedBox(height: t.metrics.md),
                Wrap(
                  spacing: t.metrics.sm,
                  runSpacing: t.metrics.sm,
                  children: [
                    PixelButton(label: '格式化', primary: true, onTap: _format),
                    PixelButton(label: '压缩', onTap: _minify),
                    PixelButton(label: '校验', onTap: _validate),
                    PixelButton(label: '粘贴', onTap: _paste),
                    PixelButton(label: '文件', onTap: _importFile),
                    PixelButton(label: '示例', onTap: _sampleInput),
                    PixelButton(label: '清空', onTap: _clear),
                  ],
                ),
                SizedBox(height: t.metrics.md - 2),
                PixelCheckbox(
                  checked: _sortKeys,
                  label: '格式化时递归按字母排序键',
                  labelStyle: t.type.label,
                  onChanged: (value) => setState(() => _sortKeys = value),
                ),
              ],
            ),
          ),
          if (_error != null || _status != null) ...[
            SizedBox(height: t.metrics.md),
            MotionReplay(
              playOnMount: true,
              trigger: _error == null
                  ? MotionTriggerKind.actionSuccess
                  : MotionTriggerKind.actionFail,
              signal: _error ?? _status,
              child: PixelMessageCard(
                kind: _error == null
                    ? PixelMessageKind.success
                    : PixelMessageKind.danger,
                message: _error ?? _status!,
              ),
            ),
          ],
          SizedBox(height: t.metrics.lg),
          PixelPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('输出', style: t.type.heading),
                    const Spacer(),
                    PixelChip(label: _output.text.isEmpty ? '空' : '已生成'),
                  ],
                ),
                SizedBox(height: t.metrics.sm),
                PixelTextField(
                  controller: _output,
                  hint: '结果会显示在这里',
                  minLines: 8,
                  maxLines: 14,
                  readOnly: true,
                ),
                SizedBox(height: t.metrics.md),
                Row(
                  children: [
                    PixelButton(
                      label: '复制',
                      onTap: _output.text.isEmpty ? null : _copyOutput,
                    ),
                    SizedBox(width: t.metrics.sm),
                    PixelButton(
                      label: '移到输入',
                      onTap: _output.text.isEmpty ? null : _useOutput,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
