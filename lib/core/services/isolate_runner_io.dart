import 'dart:async';
import 'dart:isolate';

/// Runs heavy image/PDF computation on a background Isolate on native platforms.
Future<T> runHeavyJob<T>(FutureOr<T> Function() computation) =>
    Isolate.run(computation);
