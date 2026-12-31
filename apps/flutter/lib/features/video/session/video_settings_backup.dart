import 'dart:convert';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/playback/playback_types.dart';
import '../../../capabilities/video_remote/video_remote_types.dart';
import 'video_models.dart';

const String videoSettingsBackupSchema = 'chengyu.video-player.settings';
const int videoSettingsBackupVersion = 1;
const int _maxBackupBytes = 2 * 1024 * 1024;

class VideoSettingsBackupResult {
  const VideoSettingsBackupResult({
    required this.ok,
    required this.message,
    this.path,
    this.prefs,
  });

  final bool ok;
  final String message;
  final String? path;
  final VideoPrefs? prefs;
}

/// 播放器设置备份：只导出偏好、HUD / 手势 / 字幕样式 / 预设，不含凭据与媒体。
class VideoSettingsBackup {
  static Map<String, Object?> encode(VideoPrefs prefs) {
    return {
      'schema': videoSettingsBackupSchema,
      'version': videoSettingsBackupVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'prefs': {
        'sourceId': prefs.sourceId,
        'speed': prefs.speed,
        'fit': prefs.fit.name,
        'sleepTimerMinutes': prefs.sleepTimerMinutes,
        'muted': prefs.muted,
        'mirror': prefs.mirror,
        'ambientMode': prefs.ambientMode,
        'subtitleSize': prefs.subtitleSize.name,
        'subtitleStyle': prefs.subtitleStyle.name,
        'subtitleOptions': prefs.subtitleOptions.toJson(),
        'videoFilter': prefs.videoFilter.toJson(),
        'equalizer': prefs.equalizer.toJson(),
        'decoderPreference': prefs.decoderPreference.name,
        'gesture': prefs.gesture.toJson(),
        'hud': prefs.hud.toJson(),
        'playbackMode': prefs.playbackMode.name,
        'backgroundPlayback': prefs.backgroundPlayback,
        'customFilterPresets': [
          for (final preset in prefs.customFilterPresets) preset.toJson(),
        ],
        'customEqualizerPresets': [
          for (final preset in prefs.customEqualizerPresets) preset.toJson(),
        ],
        'onlineSubtitles': prefs.onlineSubtitles.toJson(),
        'moreToolsTab': prefs.moreToolsTab.name,
        'videoCacheLimitMb': prefs.videoCacheLimitMb,
      },
    };
  }

  static String encodeString(VideoPrefs prefs) =>
      const JsonEncoder.withIndent('  ').convert(encode(prefs));

  /// 解析并校验备份；损坏或含密钥字段时返回失败，不修改当前设置。
  static VideoSettingsBackupResult parse(String raw) {
    try {
      if (utf8.encode(raw).length > _maxBackupBytes) {
        return const VideoSettingsBackupResult(ok: false, message: '备份文件过大');
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return const VideoSettingsBackupResult(ok: false, message: '备份格式无效');
      }
      final root = decoded.cast<String, Object?>();
      if (_containsSecretKey(root)) {
        return const VideoSettingsBackupResult(
          ok: false,
          message: '备份中包含不应导入的凭据字段',
        );
      }
      if (root['schema'] != videoSettingsBackupSchema) {
        return const VideoSettingsBackupResult(
          ok: false,
          message: '不是播放器设置备份文件',
        );
      }
      final version = root['version'];
      if (version is! num ||
          version.toInt() < 1 ||
          version.toInt() > videoSettingsBackupVersion) {
        return const VideoSettingsBackupResult(ok: false, message: '备份版本不受支持');
      }
      final prefsRaw = root['prefs'];
      if (prefsRaw is! Map) {
        return const VideoSettingsBackupResult(ok: false, message: '备份内容缺失');
      }
      final prefsMap = prefsRaw.cast<String, Object?>();
      final error = _validatePrefs(prefsMap);
      if (error != null) {
        return VideoSettingsBackupResult(ok: false, message: error);
      }
      final prefs = VideoPrefs.fromJson({
        ...prefsMap,
        'version': VideoPrefs.currentVersion,
      });
      return VideoSettingsBackupResult(
        ok: true,
        message: '已恢复播放器设置',
        prefs: prefs,
      );
    } catch (_) {
      return const VideoSettingsBackupResult(ok: false, message: '备份文件损坏');
    }
  }

  static bool _containsSecretKey(Object? value) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = '${entry.key}'.toLowerCase().replaceAll('_', '');
        if (const [
          'apikey',
          'token',
          'cookie',
          'password',
          'authorization',
        ].contains(key)) {
          return true;
        }
        if (entry.key.toString().toLowerCase().contains('secret')) return true;
        if (_containsSecretKey(entry.value)) return true;
      }
      return false;
    }
    if (value is List) return value.any(_containsSecretKey);
    return false;
  }

  static String? _validatePrefs(Map<String, Object?> prefs) {
    bool validEnum(String key, List<String> names) {
      if (!prefs.containsKey(key)) return true;
      final value = prefs[key];
      return value is String && names.contains(value);
    }

    bool validNum(String key, double min, double max) {
      if (!prefs.containsKey(key)) return true;
      final value = prefs[key];
      return value is num &&
          value.isFinite &&
          value.toDouble() >= min &&
          value.toDouble() <= max;
    }

    bool validBool(String key) {
      if (!prefs.containsKey(key)) return true;
      return prefs[key] is bool;
    }

    if (!validEnum('fit', [
          for (final value in VideoFitMode.values) value.name,
        ]) ||
        !validEnum('subtitleSize', [
          for (final value in VideoSubtitleSize.values) value.name,
        ]) ||
        !validEnum('subtitleStyle', [
          for (final value in VideoSubtitleStyle.values) value.name,
        ]) ||
        !validEnum('decoderPreference', [
          for (final value in VideoDecoderPreference.values) value.name,
        ]) ||
        !validEnum('playbackMode', [
          for (final value in VideoPlaybackMode.values) value.name,
        ]) ||
        !validEnum('moreToolsTab', [
          for (final value in VideoMoreTab.values) value.name,
        ])) {
      return '枚举值无效';
    }
    if (!validNum('speed', 0.5, 3.0) ||
        !validNum('sleepTimerMinutes', 0, 600) ||
        !validNum(
          'videoCacheLimitMb',
          0,
          maxRemoteVideoCacheLimitMb.toDouble(),
        ) ||
        !validBool('muted') ||
        !validBool('mirror') ||
        !validBool('ambientMode') ||
        !validBool('backgroundPlayback')) {
      return '数值超出范围';
    }
    if (prefs.containsKey('gesture')) {
      final gesture = prefs['gesture'];
      if (gesture is! Map) return '手势设置格式无效';
      final map = gesture.cast<String, Object?>();
      for (final key in ['leftAction', 'centerAction', 'rightAction']) {
        if (map.containsKey(key) &&
            (map[key] is! String ||
                !VideoDoubleTapAction.values.any(
                  (value) => value.name == map[key],
                ))) {
          return '手势动作无效';
        }
      }
      final seconds = map['seekSeconds'];
      if (seconds != null && (seconds is! num || seconds < 1 || seconds > 60)) {
        return '手势秒数超出范围';
      }
      for (final key in ['longPressMinSpeed', 'longPressMaxSpeed']) {
        final value = map[key];
        if (value != null && (value is! num || value < 0.2 || value > 4.0)) {
          return '长按倍速超出范围';
        }
      }
    }
    if (prefs.containsKey('hud')) {
      final hud = prefs['hud'];
      if (hud is! Map) return 'HUD 编排格式无效';
      const slotKeys = ['topRight', 'bottomRight', 'menu', 'hidden'];
      for (final key in slotKeys) {
        if (!hud.containsKey(key)) continue;
        final list = hud[key];
        if (list is! List) return 'HUD 槽位格式无效';
        for (final item in list) {
          if (item is! String ||
              !VideoHudControl.values.any((control) => control.name == item)) {
            return 'HUD 控件无效';
          }
        }
      }
    }
    String? validateFilter(Object? raw) {
      if (raw is! Map) return '滤镜设置格式无效';
      for (final key in [
        'brightness',
        'contrast',
        'saturation',
        'hue',
        'gamma',
        'sharpen',
      ]) {
        final value = raw[key];
        if (value != null &&
            (value is! num || !value.isFinite || value < -1 || value > 1)) {
          return '滤镜数值超出范围';
        }
      }
      return null;
    }

    if (prefs.containsKey('videoFilter')) {
      final error = validateFilter(prefs['videoFilter']);
      if (error != null) return error;
    }
    if (prefs.containsKey('equalizer')) {
      final equalizer = prefs['equalizer'];
      if (equalizer is! Map) return '均衡器设置格式无效';
      final bands = equalizer['bands'];
      if (bands != null) {
        if (bands is! List ||
            bands.length != VideoEqualizerSettings.bandCount) {
          return '均衡器频段数量无效';
        }
        for (final band in bands) {
          if (band is! num || band < -1 || band > 1) {
            return '均衡器数值超出范围';
          }
        }
      }
    }
    if (prefs.containsKey('subtitleOptions')) {
      final options = prefs['subtitleOptions'];
      if (options is! Map) return '字幕样式格式无效';
      bool range(String key, double min, double max) {
        final value = options[key];
        return value == null || (value is num && value >= min && value <= max);
      }

      if (!range('outlineWidth', 0, 4) ||
          !range('shadowOpacity', 0, 1) ||
          !range('bottomOffset', 0, 120) ||
          !range('scale', 0.75, 1.5) ||
          !range('speed', 0.5, 1.5)) {
        return '字幕样式数值超出范围';
      }
      final delay = options['delayMs'];
      if (delay != null && (delay is! num || delay < -5000 || delay > 5000)) {
        return '字幕延迟超出范围';
      }
      if (options.containsKey('color') &&
          !VideoSubtitleColor.values.any(
            (value) => value.name == options['color'],
          )) {
        return '字幕颜色无效';
      }
      if (options.containsKey('encoding') &&
          !VideoSubtitleEncoding.values.any(
            (value) => value.name == options['encoding'],
          )) {
        return '字幕编码无效';
      }
    }
    if (prefs.containsKey('customFilterPresets')) {
      final presets = prefs['customFilterPresets'];
      if (presets is! List) return '预设格式无效';
      for (final preset in presets) {
        if (preset is! Map) return '滤镜预设格式无效';
        final id = preset['id'];
        final label = preset['label'];
        if (id is! String ||
            id.trim().isEmpty ||
            label is! String ||
            label.trim().isEmpty) {
          return '滤镜预设缺少名称';
        }
        final error = validateFilter(preset['settings']);
        if (error != null) return error;
      }
    }
    if (prefs.containsKey('customEqualizerPresets')) {
      final presets = prefs['customEqualizerPresets'];
      if (presets is! List) return '预设格式无效';
      for (final preset in presets) {
        if (preset is! Map) return '均衡器预设格式无效';
        final id = preset['id'];
        final label = preset['label'];
        if (id is! String ||
            id.trim().isEmpty ||
            label is! String ||
            label.trim().isEmpty) {
          return '均衡器预设缺少名称';
        }
        final bands = preset['bands'];
        if (bands is! List ||
            bands.length != VideoEqualizerSettings.bandCount) {
          return '均衡器预设频段无效';
        }
        for (final band in bands) {
          if (band is! num || !band.isFinite || band < -1 || band > 1) {
            return '均衡器预设数值超出范围';
          }
        }
      }
    }
    if (prefs.containsKey('onlineSubtitles')) {
      final online = prefs['onlineSubtitles'];
      if (online is! Map) return '在线字幕设置格式无效';
      final url = online['customSourceUrl'];
      if (url is String &&
          url.isNotEmpty &&
          !url.trimLeft().startsWith('https://')) {
        return '自定义字幕源必须是 HTTPS';
      }
    }
    return null;
  }

  static Future<VideoSettingsBackupResult> exportToFile(
    VideoPrefs prefs,
    AppFiles files,
  ) async {
    try {
      final support = await files.supportDir();
      if (support.isEmpty) {
        return const VideoSettingsBackupResult(
          ok: false,
          message: '当前无法保存备份文件',
        );
      }
      final now = DateTime.now();
      final stamp =
          '${now.year}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}-'
          '${now.hour.toString().padLeft(2, '0')}'
          '${now.minute.toString().padLeft(2, '0')}'
          '${now.second.toString().padLeft(2, '0')}';
      final path = '$support/video-settings-backup.json';
      await files.writeText(path, encodeString(prefs));
      final saved = await files.saveToDownloads(
        path,
        'chengyu-video-settings-$stamp.json',
      );
      return VideoSettingsBackupResult(
        ok: true,
        message: '设置备份已导出',
        path: saved,
      );
    } catch (_) {
      return const VideoSettingsBackupResult(ok: false, message: '导出备份失败');
    }
  }

  static Future<VideoSettingsBackupResult> importFromFile(
    AppFiles files,
  ) async {
    try {
      final bytes = await files.pickFile();
      if (bytes == null || bytes.isEmpty) {
        return const VideoSettingsBackupResult(ok: false, message: '未选择备份文件');
      }
      final text = utf8.decode(bytes, allowMalformed: true);
      return parse(text);
    } catch (_) {
      return const VideoSettingsBackupResult(ok: false, message: '读取备份文件失败');
    }
  }
}
