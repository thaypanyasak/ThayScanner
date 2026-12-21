import 'dart:async';

/// Web fallback: executes computation asynchronously on the event loop
/// because `dart:isolate` is not supported in browsers.
Future<T> runHeavyJob<T>(FutureOr<T> Function() computation) async =>
    await computation();
