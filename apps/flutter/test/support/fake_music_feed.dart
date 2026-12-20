import 'dart:convert';

import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

class FakeMusicFeedTransport implements MusicFeedTransport {
  FakeMusicFeedTransport(this.handler);

  MusicFeedHttpResponse Function(MusicFeedHttpRequest request) handler;
  final List<MusicFeedHttpRequest> requests = [];
  bool closed = false;

  @override
  Future<MusicFeedHttpResponse> send(MusicFeedHttpRequest request) async {
    requests.add(request);
    return handler(request);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

MusicFeedHttpResponse fakeFeedJson(Object body, {int status = 200}) =>
    MusicFeedHttpResponse(status: status, body: jsonEncode(body));

Map<String, dynamic> fakeFeedItemJson(
  String id, {
  String? title,
  String? artist,
  String? album,
  String? source = '汽水音乐',
  String? coverUrl,
  String? streamUrl,
}) => {
  'id': id,
  'title': title ?? '推荐$id',
  'artist': artist ?? '作者$id',
  'album': ?album,
  'durationMs': 60000,
  'streamUrl': streamUrl ?? 'https://cdn.example.com/$id.mp3',
  'coverUrl': ?coverUrl,
  'source': source,
};

class MemoryMediaSettingsSink implements MediaSettingsSink {
  MediaSettings settings = const MediaSettings();

  @override
  Future<MediaSettings> load() async => settings;

  @override
  Future<void> save(MediaSettings value) async {
    settings = value;
  }
}

class MemoryCredentialVault implements CredentialVault {
  final Map<String, String> values = {};

  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => Map.of(values);

  @override
  Future<void> save(String platform, String value) async {
    values[platform] = value;
  }

  @override
  Future<void> remove(String platform) async {
    values.remove(platform);
  }
}

Future<MediaSettingsStore> configuredFeedStore({
  String url = 'https://feed.example.com',
  String token = 'feed-token',
  bool enabled = true,
  String source = 'custom',
}) async {
  final store = MediaSettingsStore(
    sink: MemoryMediaSettingsSink(),
    vault: MemoryCredentialVault(),
  );
  await store.init();
  if (url.isNotEmpty || token.isNotEmpty) {
    await store.setMusicFeed(enabled: enabled, url: url, token: token);
  }
  await store.setMusicFeedSource(source);
  return store;
}

MusicFeedSource Function(MusicFeedSourceInfo, MediaSettings) fakeSourceFactory(
  FakeMusicFeedTransport transport,
) =>
    (descriptor, settings) => MusicFeedRegistry.create(
      descriptor.id,
      baseUrl: settings.musicFeedUrl,
      token: settings.musicFeedToken,
      transport: transport,
    );
