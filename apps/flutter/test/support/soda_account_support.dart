import 'dart:math';

import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/soda/soda_car_credential.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/soda/soda_identity.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_car_crypto.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';

import 'fake_music_feed.dart';

const String testSodaCarDeviceId = '1234567890123456789';
final DateTime testSodaAccountNow = DateTime(2026, 12, 21, 12);

SodaCarCredential testSodaCredential({
  String ticket = 'ticket-1',
  String userId = '123456',
  String openId = 'open-1',
}) {
  final guard = generateSodaCarGuard(random: Random(7));
  return SodaCarCredential(
    deviceId: testSodaCarDeviceId,
    ticket: ticket,
    guardKey: guard.privateKeyB64,
    guardCert: 'cert',
    guardTsSign: 'ts-sign',
    accessCode: 'access-1',
    openId: openId,
    userId: userId,
    expiresAt: testSodaAccountNow
        .add(const Duration(hours: 6))
        .millisecondsSinceEpoch,
  );
}

Future<PlatformLoginController> loggedInSodaLoginController({
  SodaCarCredential? credential,
  MusicFeedTransport? transport,
}) async {
  final value = credential ?? testSodaCredential();
  final controller = PlatformLoginController(
    vault: MemoryCredentialVault(),
    providers: [
      SodaLoginProvider(
        transport:
            transport ??
            FakeMusicFeedTransport(
              (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
            ),
        identityStore: MemorySodaIdentityStore(
          const SodaAnonymousIdentity(
            deviceId: '1000000000000001',
            installId: '1000000000000002',
            fp: '1000000000000001',
            carDeviceId: testSodaCarDeviceId,
          ),
        ),
        now: () => testSodaAccountNow,
      ),
    ],
  );
  await controller.init();
  await controller.completeLogin(
    'soda',
    PlatformLoginResult(
      credential: value.toJsonString(),
      profile: const PlatformAccountProfile(id: '123456', nickname: '测试用户'),
    ),
  );
  return controller;
}
