import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../capabilities/platform_login/platform_login.dart';
import '../../ui/ui.dart';
import 'platform_login_controller.dart';

/// 扫码状态轮询间隔：只查询扫码状态，不重新生成二维码；二维码在有效期
/// （平台返回的 expireAt，通常约 5 分钟）内保持不变，可截图后去平台 App 扫码。
const Duration platformQrPollInterval = Duration(seconds: 2);

/// 通用平台登录入口：只支持手动登录的平台直接打开粘贴凭据弹窗，其余平台
/// 打开扫码弹窗（内部仍可提供手动兜底）。
Future<bool> showPlatformLoginDialog(
  BuildContext context, {
  required PlatformLoginProvider provider,
  required PlatformLoginController controller,
}) {
  if (provider is PlatformManualOnlyLoginProvider) {
    return showPlatformManualLoginDialog(
      context,
      provider: provider,
      controller: controller,
    );
  }
  return showPlatformQrLoginDialog(
    context,
    provider: provider,
    controller: controller,
  );
}

/// 手动粘贴凭据登录弹窗：校验并保存后返回 true；失败时提示错误并返回 false。
Future<bool> showPlatformManualLoginDialog(
  BuildContext context, {
  required PlatformLoginProvider provider,
  required PlatformLoginController controller,
}) async {
  final manual = provider is PlatformManualLoginProvider
      ? provider as PlatformManualLoginProvider
      : null;
  if (manual == null) {
    showPixelToast(context, '${provider.name}暂不支持手动登录');
    return false;
  }
  final input = await showPixelTextInputDialog(
    context: context,
    title: manual.manualLoginLabel,
    subtitle: manual.manualLoginHint,
    hint: manual.manualLoginInputHint,
    obscure: true,
    confirmLabel: '登录',
    validator: (value) => value.trim().isEmpty ? '请粘贴登录凭据' : null,
  );
  if (!context.mounted || input == null) return false;
  try {
    final result = await manual.loginWithManualCredential(input);
    await controller.completeLogin(provider.id, result);
    if (context.mounted) showPixelToast(context, '${provider.name}登录成功');
    return true;
  } on PlatformLoginException catch (failure) {
    if (context.mounted) showPixelToast(context, failure.message);
    return false;
  } catch (_) {
    if (context.mounted) showPixelToast(context, '登录失败，请稍后重试');
    return false;
  }
}

/// 通用平台扫码登录弹窗：二维码创建、状态轮询、过期后手动刷新、确认后保存
/// 登录态；与具体平台、推荐源和音乐播放器解耦。
Future<bool> showPlatformQrLoginDialog(
  BuildContext context, {
  required PlatformLoginProvider provider,
  required PlatformLoginController controller,
}) async {
  final result = await showPixelDialog<bool>(
    context: context,
    title: '${provider.name}扫码登录',
    body: (_) =>
        _PlatformQrLoginBody(provider: provider, controller: controller),
    actions: const [PixelDialogAction<bool>(label: '关闭', value: false)],
  );
  return result == true;
}

class _PlatformQrLoginBody extends StatefulWidget {
  const _PlatformQrLoginBody({
    required this.provider,
    required this.controller,
  });

  final PlatformLoginProvider provider;
  final PlatformLoginController controller;

  @override
  State<_PlatformQrLoginBody> createState() => _PlatformQrLoginBodyState();
}

class _PlatformQrLoginBodyState extends State<_PlatformQrLoginBody>
    with WidgetsBindingObserver {
  PlatformQrLogin? _login;
  Uint8List? _imageBytes;
  Timer? _countdownTimer;
  Timer? _pollTimer;
  bool _loading = true;
  bool _expired = false;
  bool _completing = false;
  String _statusText = '正在获取二维码…';
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadQr());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelTimers();
    final login = _login;
    if (login != null) {
      widget.provider.cancelQrLogin(login);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      if (_login == null || _expired || _loading || _completing) return;
      if (_remaining() <= Duration.zero) {
        _markExpired();
        return;
      }
      _startTimers();
      unawaited(_pollOnce());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _cancelTimers();
    }
  }

  Future<void> _loadQr() async {
    final generation = ++_generation;
    _cancelTimers();
    final previous = _login;
    if (previous != null) widget.provider.cancelQrLogin(previous);
    setState(() {
      _loading = true;
      _expired = false;
      _completing = false;
      _login = null;
      _imageBytes = null;
      _error = null;
      _statusText = '正在获取二维码…';
    });
    try {
      final login = await widget.provider.createQrLogin();
      if (!mounted || generation != _generation) {
        widget.provider.cancelQrLogin(login);
        return;
      }
      final bytes = decodePlatformQrImage(login.imageDataUrl);
      if (bytes == null) {
        widget.provider.cancelQrLogin(login);
        setState(() {
          _loading = false;
          _error = '二维码加载失败，请刷新重试';
          _statusText = '二维码加载失败';
        });
        return;
      }
      if (login.expireAt.isBefore(DateTime.now())) {
        setState(() {
          _loading = false;
          _login = login;
          _imageBytes = bytes;
          _expired = true;
          _statusText = '二维码已过期';
        });
        return;
      }
      setState(() {
        _loading = false;
        _login = login;
        _imageBytes = bytes;
        _statusText = '等待扫码';
      });
      _startTimers();
    } on PlatformLoginException catch (failure) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = failure.message;
        _statusText = '二维码获取失败';
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = '二维码获取失败，请稍后重试';
        _statusText = '二维码获取失败';
      });
    }
  }

  void _startTimers() {
    _cancelTimers();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remaining() <= Duration.zero) {
        _markExpired();
        return;
      }
      setState(() {});
    });
    _pollTimer = Timer.periodic(platformQrPollInterval, (_) {
      unawaited(_pollOnce());
    });
  }

  void _cancelTimers() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Duration _remaining() {
    final login = _login;
    if (login == null) return Duration.zero;
    final remaining = login.expireAt.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  void _markExpired() {
    _cancelTimers();
    final login = _login;
    if (login != null) {
      widget.provider.cancelQrLogin(login);
    }
    if (!mounted) return;
    setState(() {
      _expired = true;
      _error = null;
      _statusText = '二维码已过期';
    });
  }

  Future<void> _manualLogin(PlatformManualLoginProvider provider) async {
    if (_loading || _completing) return;
    final input = await showPixelTextInputDialog(
      context: context,
      title: provider.manualLoginLabel,
      subtitle: provider.manualLoginHint,
      hint: provider.manualLoginInputHint,
      obscure: true,
      confirmLabel: '登录',
      validator: (value) => value.trim().isEmpty ? '请粘贴登录凭据' : null,
    );
    if (!mounted || input == null) return;
    _cancelTimers();
    setState(() {
      _completing = true;
      _error = null;
      _statusText = '正在验证登录…';
    });
    try {
      final result = await provider.loginWithManualCredential(input);
      await widget.controller.completeLogin(widget.provider.id, result);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PlatformLoginException catch (failure) {
      if (!mounted) return;
      setState(() {
        _completing = false;
        _error = failure.message;
        _statusText = '登录失败';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _completing = false;
        _error = '登录失败，请稍后重试';
        _statusText = '登录失败';
      });
    }
  }

  Future<void> _pollOnce() async {
    final login = _login;
    if (!mounted || _loading || _expired || _completing || login == null) {
      return;
    }
    final generation = _generation;
    PlatformQrStatus status;
    try {
      status = await widget.provider.pollQrLogin(login);
    } on PlatformLoginException catch (failure) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = failure.message);
      return;
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = '查询扫码状态失败，请稍后重试');
      return;
    }
    if (!mounted || generation != _generation) return;
    switch (status.kind) {
      case PlatformQrStatusKind.waiting:
        setState(() {
          _error = null;
          _statusText = '等待扫码';
        });
      case PlatformQrStatusKind.scanned:
        setState(() {
          _error = null;
          _statusText = '已扫码，请在手机上确认';
        });
      case PlatformQrStatusKind.confirmed:
        _cancelTimers();
        setState(() {
          _completing = true;
          _error = null;
          _statusText = '登录确认中…';
        });
        try {
          final result = status.result;
          if (result == null) {
            throw const PlatformLoginException(
              'BAD_RESPONSE',
              '登录确认失败，请刷新二维码重试',
            );
          }
          await widget.controller.completeLogin(widget.provider.id, result);
          if (!mounted) return;
          Navigator.of(context).pop(true);
        } on PlatformLoginException catch (failure) {
          if (!mounted) return;
          setState(() {
            _completing = false;
            _error = failure.message;
            _statusText = '登录失败';
          });
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _completing = false;
            _error = '登录保存失败，请稍后重试';
            _statusText = '登录失败';
          });
        }
      case PlatformQrStatusKind.expired:
        _markExpired();
      case PlatformQrStatusKind.cancelled:
        _cancelTimers();
        setState(() {
          _error = '已取消扫码登录';
          _statusText = '已取消扫码登录';
        });
      case PlatformQrStatusKind.failed:
        _cancelTimers();
        setState(() {
          _error = status.message.isEmpty ? '扫码登录失败，请刷新二维码重试' : status.message;
          _statusText = '扫码登录失败';
        });
    }
  }

  String _formatRemaining() {
    final remaining = _remaining();
    final seconds = remaining.inSeconds;
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${rest.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final login = _login;
    final image = _imageBytes;
    final showQr = !_loading && !_expired && image != null;
    final manualProvider = widget.provider is PlatformManualLoginProvider
        ? widget.provider as PlatformManualLoginProvider
        : null;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (_loading) ...[
            SizedBox(
              height: t.metrics.xl * 4,
              child: Center(
                child: Text(
                  '正在获取二维码…',
                  key: const ValueKey('platform-qr-status'),
                  style: t.type.body,
                ),
              ),
            ),
          ] else if (showQr) ...[
            Container(
              padding: EdgeInsets.all(t.metrics.sm),
              decoration: BoxDecoration(
                color: t.colors.panel,
                borderRadius: t.metrics.panelRadius,
                border: Border.all(color: t.colors.divider),
              ),
              child: Image.memory(
                image,
                key: const ValueKey('platform-qr-image'),
                width: t.metrics.xl * 9,
                height: t.metrics.xl * 9,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                filterQuality: FilterQuality.none,
              ),
            ),
            SizedBox(height: t.metrics.md),
            Text(login!.title, style: t.type.label),
            SizedBox(height: t.metrics.xs),
            Text(
              login.description,
              style: t.type.caption,
              textAlign: TextAlign.center,
            ),
            SizedBox(height: t.metrics.xs),
            Text(
              '二维码有效期 ${_formatRemaining()}',
              key: const ValueKey('platform-qr-countdown'),
              style: t.type.caption,
            ),
          ] else if (_expired) ...[
            SizedBox(
              height: t.metrics.xl * 3,
              child: Center(
                child: Text(
                  '二维码已过期',
                  key: const ValueKey('platform-qr-expired'),
                  style: t.type.heading,
                ),
              ),
            ),
            Text('点击下方按钮刷新二维码', style: t.type.caption),
          ] else ...[
            SizedBox(
              height: t.metrics.xl * 3,
              child: Center(
                child: Text(
                  _statusText,
                  key: const ValueKey('platform-qr-status'),
                  style: t.type.body,
                ),
              ),
            ),
          ],
          if (showQr) ...[
            SizedBox(height: t.metrics.md),
            Text(
              _completing ? '正在完成登录…' : _statusText,
              key: const ValueKey('platform-qr-status'),
              style: t.type.body,
            ),
          ],
          if (_error != null) ...[
            SizedBox(height: t.metrics.xs),
            Text(
              _error!,
              key: const ValueKey('platform-qr-error'),
              style: t.type.caption.copyWith(color: t.colors.danger),
              textAlign: TextAlign.center,
            ),
          ],
          SizedBox(height: t.metrics.md),
          PixelButton(
            key: const ValueKey('platform-qr-refresh'),
            label: _loading ? '刷新中…' : '刷新二维码',
            onTap: _loading || _completing ? null : () => unawaited(_loadQr()),
          ),
          if (manualProvider != null) ...[
            SizedBox(height: t.metrics.sm),
            PixelButton(
              key: const ValueKey('platform-qr-manual-login'),
              label: manualProvider.manualLoginLabel,
              onTap: _loading || _completing
                  ? null
                  : () => unawaited(_manualLogin(manualProvider)),
            ),
          ],
        ],
      ),
    );
  }
}
