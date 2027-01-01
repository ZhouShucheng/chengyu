import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/media/clip.dart';
import '../../core/media/plan.dart';
import '../../ui/ui.dart';

/// 「只下载其中一段」弹窗：输入开始 / 结束时间，返回毫秒片段。
Future<MediaClip?> showMediaClipDialog(
  BuildContext context, {
  required int? durationMs,
  required List<MediaAsset> media,
}) {
  return showPixelDialog<MediaClip>(
    context: context,
    title: '只下载其中一段',
    body: (_) => _MediaClipForm(durationMs: durationMs, media: media),
  );
}

class _MediaClipForm extends StatefulWidget {
  const _MediaClipForm({required this.durationMs, required this.media});

  final int? durationMs;
  final List<MediaAsset> media;

  @override
  State<_MediaClipForm> createState() => _MediaClipFormState();
}

class _MediaClipFormState extends State<_MediaClipForm> {
  late final bool _known;
  late final bool _showHours;
  late final int _totalSeconds;
  late final TextEditingController _startH;
  late final TextEditingController _startM;
  late final TextEditingController _startS;
  late final TextEditingController _endH;
  late final TextEditingController _endM;
  late final TextEditingController _endS;

  @override
  void initState() {
    super.initState();
    final ms = widget.durationMs ?? 0;
    _known = ms > 0;
    _totalSeconds = _known ? (ms / 1000).round() : 0;
    _showHours = !_known || _totalSeconds >= 3600;
    final end = _totalSeconds < 0 ? 0 : _totalSeconds;
    final endH = end ~/ 3600;
    final endM = (end % 3600) ~/ 60;
    final endS = end % 60;
    _startH = TextEditingController(text: '00');
    _startM = TextEditingController(text: '00');
    _startS = TextEditingController(text: '00');
    _endH = TextEditingController(text: _two(endH));
    _endM = TextEditingController(text: _two(endM));
    _endS = TextEditingController(text: _two(endS));
  }

  @override
  void dispose() {
    _startH.dispose();
    _startM.dispose();
    _startS.dispose();
    _endH.dispose();
    _endM.dispose();
    _endS.dispose();
    super.dispose();
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  int? _part(TextEditingController controller, int max) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    if (value == null || value < 0 || value > max) return null;
    return value;
  }

  ({MediaClip? clip, String? error}) _evaluate() {
    final startH = _showHours ? _part(_startH, 99) : 0;
    final startM = _part(_startM, 59);
    final startS = _part(_startS, 59);
    final endH = _showHours ? _part(_endH, 99) : 0;
    final endM = _part(_endM, 59);
    final endS = _part(_endS, 59);
    if (startH == null ||
        startM == null ||
        startS == null ||
        endH == null ||
        endM == null ||
        endS == null) {
      return (clip: null, error: '请填完整开始和结束的时间，分和秒填 0–59');
    }
    final start = startH * 3600 + startM * 60 + startS;
    final end = endH * 3600 + endM * 60 + endS;
    if (end - start < 1) {
      return (clip: null, error: '结束时间要比开始时间晚至少 1 秒');
    }
    if (_known && end > _totalSeconds) {
      return (
        clip: null,
        error: '结束时间超过了视频总长 ${clipClockSeconds(_totalSeconds)}',
      );
    }
    return (
      clip: MediaClip(startMs: start * 1000, endMs: end * 1000),
      error: null,
    );
  }

  Widget _field(Key key, TextEditingController controller) {
    return SizedBox(
      width: 46,
      child: PixelTextField(
        key: key,
        controller: controller,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ],
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Widget _timeRow({
    required String label,
    required String prefix,
    required TextEditingController hour,
    required TextEditingController minute,
    required TextEditingController second,
  }) {
    final t = context.tokens;
    Widget unit(String text) => Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.xs),
      child: Text(text, style: t.type.caption),
    );
    return Row(
      children: [
        SizedBox(width: 34, child: Text(label, style: t.type.body)),
        if (_showHours) ...[
          _field(ValueKey('clip-$prefix-hour'), hour),
          unit('时'),
        ],
        _field(ValueKey('clip-$prefix-minute'), minute),
        unit('分'),
        _field(ValueKey('clip-$prefix-second'), second),
        unit('秒'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final result = _evaluate();
    final clip = result.clip;
    final error = result.error;
    final videos = widget.media
        .where((asset) => asset.role == MediaAssetRole.video)
        .toList(growable: false);
    final qualityLabel = videos.isNotEmpty
        ? '清晰度：${videos.map((asset) => asset.label).join(' / ')}（在卡片上改）'
        : '作用于已选的音频下载项';
    final summary = clip == null
        ? error!
        : '将下载 ${clipClock(clip.startMs)} ~ ${clipClock(clip.endMs)}，'
              '共 ${clipClock(clip.durationMs)}';
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _known
                ? '视频总长 ${clipClockSeconds(_totalSeconds)}，填开始和结束的时间：'
                : '填开始和结束的时间：',
            style: t.type.body,
          ),
          SizedBox(height: t.metrics.md),
          _timeRow(
            label: '开始',
            prefix: 'start',
            hour: _startH,
            minute: _startM,
            second: _startS,
          ),
          SizedBox(height: t.metrics.sm),
          _timeRow(
            label: '结束',
            prefix: 'end',
            hour: _endH,
            minute: _endM,
            second: _endS,
          ),
          SizedBox(height: t.metrics.md),
          MotionReplay(
            playOnMount: true,
            trigger: MotionTriggerKind.actionFail,
            signal: error,
            child: Text(
              summary,
              style: clip == null
                  ? t.type.caption.copyWith(color: t.colors.danger)
                  : t.type.body,
            ),
          ),
          SizedBox(height: t.metrics.sm),
          Text(qualityLabel, style: t.type.caption),
          SizedBox(height: t.metrics.sm),
          Text('只下载这一段，不用下完整个视频。画质不变，开头可能比填的时间早几秒。', style: t.type.caption),
          SizedBox(height: t.metrics.md),
          Row(
            children: [
              Expanded(
                child: PixelButton(
                  label: '取消',
                  expanded: true,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              SizedBox(width: t.metrics.md),
              Expanded(
                child: PixelButton(
                  label: '下载这一段',
                  primary: true,
                  expanded: true,
                  onTap: clip == null
                      ? null
                      : () => Navigator.of(context).pop(clip),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
