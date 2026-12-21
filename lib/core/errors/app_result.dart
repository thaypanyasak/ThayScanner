/// Sealed result hierarchy for scanner, IO, filter, and PDF export operations.
/// Ensures UI handles every outcome exhaustively via `switch`.
sealed class AppResult<T> {
  const AppResult();
}

final class AppSuccess<T> extends AppResult<T> {
  const AppSuccess(this.value);
  final T value;
}

final class AppCancelled<T> extends AppResult<T> {
  const AppCancelled();
}

final class AppPermissionDenied<T> extends AppResult<T> {
  const AppPermissionDenied({
    required this.message,
    this.isCamera = true,
  });

  final String message;
  final bool isCamera;
}

final class AppFailure<T> extends AppResult<T> {
  const AppFailure(this.message, [this.cause]);

  final String message;
  final Object? cause;
}
