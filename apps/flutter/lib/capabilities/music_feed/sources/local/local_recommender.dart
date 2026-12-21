import 'dart:math' as math;

import '../../music_feed_types.dart';

/// 本地推荐口味信号：由收藏、歌单与播放统计汇总而来。
class LocalTrackTaste {
  const LocalTrackTaste({
    this.favorite = false,
    this.playlistAdds = 0,
    this.playCount = 0,
    this.completedCount = 0,
    this.skipCount = 0,
    this.lastPlayedAt,
    this.lastSkippedAt,
    this.disliked = false,
  });

  final bool favorite;
  final int playlistAdds;
  final int playCount;
  final int completedCount;
  final int skipCount;
  final DateTime? lastPlayedAt;
  final DateTime? lastSkippedAt;
  final bool disliked;
}

/// 单曲基础权重：收藏 / 歌单 / 播放次数 / 完播 / 跳过 / 最近播放 / 新歌探索。
///
/// 权重不做归一化，后续按 `weight * jitter` 做加权随机排序。
double localRecommendationWeight(
  MusicFeedLocalItem item,
  LocalTrackTaste? taste, {
  required DateTime now,
}) {
  final t = taste ?? const LocalTrackTaste();
  var score = 1.0;
  if (t.favorite) score += 4.5;
  final playlistAdds = t.playlistAdds.clamp(0, 3);
  score += playlistAdds * 1.2;
  final plays = math.max(0, t.playCount);
  if (plays > 0) {
    final playBonus = math.log(plays + 1) / math.ln2;
    score += math.min(playBonus, 4.0);
    final completions = t.completedCount.clamp(0, plays);
    score += 1.5 * (completions / plays);
  }
  final skips = math.max(0, t.skipCount);
  final skipTotal = plays + skips;
  if (skipTotal > 0 && skips > 0) {
    score -= 2.0 * (skips / skipTotal);
  }
  if (t.disliked) score *= 0.08;
  final lastPlayed = t.lastPlayedAt;
  if (lastPlayed != null) {
    final age = now.difference(lastPlayed);
    if (!age.isNegative) {
      if (age < const Duration(hours: 6)) {
        score *= 0.35;
      } else if (age < const Duration(hours: 24)) {
        score *= 0.55;
      } else if (age < const Duration(days: 7)) {
        score *= 0.8;
      }
    }
  }
  if (plays == 0 && !t.favorite) {
    score += 1.2;
  } else if (lastPlayed != null &&
      now.difference(lastPlayed) >= const Duration(days: 30)) {
    score += 0.5;
  }
  return math.max(0.05, score);
}

/// 本地推荐排序：按权重做加权随机排列（无放回）。
///
/// 使用指数竞赛（Efraimidis-Spirakis 的等价形式）：每首歌取 `-ln(U)/weight`
/// 升序排列，权重越高越容易靠前，同时保留随机探索，不是固定榜单。
List<MusicFeedLocalItem> recommendLocalTracks(
  List<MusicFeedLocalItem> catalog, {
  Map<String, LocalTrackTaste> taste = const {},
  DateTime? now,
  math.Random? random,
}) {
  if (catalog.length <= 1) return List<MusicFeedLocalItem>.of(catalog);
  final current = now ?? DateTime.now();
  final rng = random ?? math.Random();
  final scored = <({MusicFeedLocalItem item, double priority})>[];
  for (final item in catalog) {
    final base = localRecommendationWeight(
      item,
      taste[item.progressKey],
      now: current,
    );
    final jitter = 0.6 + rng.nextDouble() * 0.8;
    final weight = math.max(0.01, base * jitter);
    final u = math.max(1e-12, rng.nextDouble());
    scored.add((item: item, priority: -math.log(u) / weight));
  }
  scored.sort((a, b) => a.priority.compareTo(b.priority));
  return [for (final entry in scored) entry.item];
}
