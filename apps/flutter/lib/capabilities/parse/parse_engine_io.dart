import 'dart:async';

import '../../core/media/cancel.dart';
import '../../core/media/failure.dart';
import '../../core/media/plan.dart';
import 'parse_transport_io.dart';
import 'parse_types.dart';
import 'src/host.dart';
import 'src/models.dart';
import 'src/parse_input.dart';

/// 本地 Dart 解析引擎：与 `media-resolver` 的解析语义保持一致，直接运行
/// 在 Dart 里，不再加载 JS bundle 或跨异步桥。
class DartParseEngine implements ParseEngine {
  DartParseEngine({
    this.host = const ParseHostConfig(),
    this.hostProvider,
    ParseStateStore? state,
    ParseTransport? transport,
  }) : _state = state ?? MemoryParseStateStore() {
    _transport = transport;
  }

  final ParseHostConfig host;
  final ParseHostConfig Function()? hostProvider;
  final ParseStateStore _state;
  ParseTransport? _transport;

  ParseHostConfig get _host => hostProvider?.call() ?? host;

  @override
  Future<MediaPlan> resolve(
    String input, {
    ParseOptions options = const ParseOptions(),
    CancelToken? cancel,
  }) async {
    final config = _host;
    final transport =
        _transport ??
        IoParseTransport(defaultTimeoutMs: config.resolveTimeoutMs);
    final owned = _transport == null;
    final deadline = DateTime.now().add(options.timeout);
    final signal = ParseAbortSignal(cancel: cancel, deadline: deadline);
    final parserHost = ParseHost(
      config: config,
      state: _state,
      transport: transport,
      signal: signal,
    );

    Future<MediaPlan> work() async {
      final templates =
          options.fileNameTemplate != null &&
              options.fileNameTemplate!.isNotEmpty
          ? validateFileNameTemplates(options.fileNameTemplate)
          : defaultFileNameTemplates;
      final resolved = await parseInput(
        input,
        signal,
        ResolveOptions(maxHeight: options.maxHeight, plan: options.plan),
        parserHost,
      );
      final planJson = toMediaPlan(resolved, templates, parserHost);
      _state.update(parserHost.exportState());
      return MediaPlan.fromJson(planJson);
    }

    try {
      return await _guard(
        work(),
        options.timeout,
        cancel,
        onAbandon: owned ? () async => transport.close() : null,
      );
    } on ParseAppError catch (error) {
      throw _mediaFailure(error.code, error.message, error.status);
    } on ParseAbortedException {
      if (cancel?.isCanceled ?? false) throw _canceledFailure();
      throw _failure('TIMEOUT', hintFor('TIMEOUT'));
    } on TimeoutException {
      throw _failure('TIMEOUT', hintFor('TIMEOUT'));
    } on CanceledException {
      throw _canceledFailure();
    } finally {
      if (owned) await transport.close();
    }
  }

  Future<T> _guard<T>(
    Future<T> work,
    Duration timeout,
    CancelToken? cancel, {
    Future<void> Function()? onAbandon,
  }) {
    final completer = Completer<T>();
    Timer? timer;
    var settled = false;

    void abandon(Object error, StackTrace stack) {
      if (settled) return;
      settled = true;
      timer?.cancel();
      final cleanup = onAbandon;
      if (cleanup != null) unawaited(cleanup().catchError((_) {}));
      completer.completeError(error, stack);
    }

    timer = Timer(timeout, () {
      abandon(_failure('TIMEOUT', hintFor('TIMEOUT')), StackTrace.current);
    });
    if (cancel != null) {
      unawaited(
        cancel.whenCanceled.then((_) {
          abandon(_canceledFailure(), StackTrace.current);
        }, onError: (_) {}),
      );
    }
    work.then(
      (value) {
        if (settled) return;
        settled = true;
        timer?.cancel();
        completer.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        if (settled) return;
        settled = true;
        timer?.cancel();
        completer.completeError(error, stack);
      },
    );
    return completer.future;
  }

  MediaFailure _mediaFailure(String code, String message, int? status) =>
      MediaFailure(
        code: code,
        message: message,
        status: status,
        action: actionFor(code),
        retryable: retryableFor(code),
      );

  MediaFailure _failure(String code, String? message) => MediaFailure(
    code: code,
    message: message ?? hintFor(code),
    action: actionFor(code),
    retryable: retryableFor(code),
  );

  MediaFailure _canceledFailure() => MediaFailure(
    code: 'CANCELED',
    message: hintFor('CANCELED'),
    action: FailureAction.none,
    retryable: false,
  );

  @override
  Future<void> close() async {
    final transport = _transport;
    if (transport == null) return;
    await transport.close();
  }
}

ParseEngine createParseEngine({ParseHostConfig Function()? hostProvider}) =>
    DartParseEngine(hostProvider: hostProvider);
