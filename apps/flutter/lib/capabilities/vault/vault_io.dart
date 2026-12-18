import 'package:flutter/services.dart';

import 'vault_types.dart';

/// Android 原生保险库通道：`chengyu/vault`。
///
/// 原生侧用 AndroidKeyStore 保管 AES 密钥，密文写进私有 SharedPreferences。
class IoCredentialVault implements CredentialVault {
  const IoCredentialVault();

  static const _channel = MethodChannel('chengyu/vault');

  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async {
    try {
      final raw = await _channel.invokeMapMethod<String, String>('loadAll');
      return raw ?? const {};
    } on MissingPluginException {
      return const {};
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<void> save(String platform, String value) async {
    try {
      await _channel.invokeMethod<void>('save', {
        'platform': platform,
        'value': value,
      });
    } catch (_) {
      // 写入失败不阻断用户操作，由界面提示
      rethrow;
    }
  }

  @override
  Future<void> remove(String platform) async {
    try {
      await _channel.invokeMethod<void>('remove', {'platform': platform});
    } catch (_) {
      // 删除失败时保留旧值，交给界面提示
    }
  }
}

CredentialVault createCredentialVault() => const IoCredentialVault();
