/// The outcome of an operation that can fail in an expected way.
///
/// Switch over it instead of catching.
sealed class Result<T> {
  const Result();

  /// Whether this is a [Success].
  bool get isSuccess => this is Success<T>;

  /// Whether this is a [Failure].
  bool get isFailure => this is Failure<T>;
}

/// A [Result] that carries [data].
final class Success<T> extends Result<T> {
  /// Creates a success with [data].
  const Success(this.data);

  /// The value the operation produced.
  final T data;
}

/// A [Result] that failed with a user-facing [message].
final class Failure<T> extends Result<T> {
  /// Creates a failure with [message].
  const Failure(this.message);

  /// A sentence for the user.
  final String message;
}
