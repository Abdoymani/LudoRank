import 'package:ludo_rank/core/database/database.dart';
import 'package:ludo_rank/core/transactions/transaction_runner.dart';

/// Drift implementation. Every DAO call made inside [action] (from any
/// repository that uses the same [AppDatabase]) joins this transaction,
/// and nested `transaction()` calls become savepoints.
class DriftTransactionRunner implements TransactionRunner {
  final AppDatabase database;

  const DriftTransactionRunner(this.database);

  @override
  Future<T> run<T>(Future<T> Function() action) {
    return database.transaction(action);
  }
}
