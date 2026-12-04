/// Runs several repository calls as one unit: either all of them are
/// saved, or none of them.
///
/// The domain layer depends on this interface only, so use cases do not
/// need to know about Drift.
abstract interface class TransactionRunner {
  Future<T> run<T>(Future<T> Function() action);
}

/// Runs the action without a transaction (for unit tests with fakes).
class NoTransactionRunner implements TransactionRunner {
  const NoTransactionRunner();

  @override
  Future<T> run<T>(Future<T> Function() action) => action();
}
