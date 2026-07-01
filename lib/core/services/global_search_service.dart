import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gymkhana/core/database/app_database.dart';
import 'package:gymkhana/core/database/database_provider.dart';
import 'package:gymkhana/core/utils/currency_formatter.dart';

enum SearchResultType { member, transaction, plan }

class SearchResult {
  final SearchResultType type;
  final String id; // Represents entity database ID
  final String title;
  final String subtitle;
  final String? trailing;

  SearchResult({
    required this.type,
    required this.id,
    required this.title,
    required this.subtitle,
    this.trailing,
  });
}

class GlobalSearchService {
  final AppDatabase _db;

  GlobalSearchService(this._db);

  Future<List<SearchResult>> search(String query) async {
    if (query.trim().isEmpty) return [];

    final cleanQuery = '%${query.trim()}%';
    final List<SearchResult> results = [];

    // 1. Search Members (by name, phone, or membershipId)
    final memberQuery = _db.select(_db.members)
      ..where((t) =>
          t.fullName.like(cleanQuery) |
          t.phone.like(cleanQuery) |
          t.membershipId.like(cleanQuery))
      ..where((t) => t.deletedAt.isNull()) // Exclude soft-deleted
      ..limit(15);

    final members = await memberQuery.get();
    for (final member in members) {
      results.add(SearchResult(
        type: SearchResultType.member,
        id: member.id.toString(),
        title: member.fullName,
        subtitle: '${member.membershipId} • ${member.phone}',
        trailing: member.trainerName != null ? 'Trainer: ${member.trainerName}' : null,
      ));
    }

    // 2. Search Plans (by name)
    final planQuery = _db.select(_db.plans)
      ..where((t) => t.name.like(cleanQuery))
      ..where((t) => t.deletedAt.isNull())
      ..limit(5);

    final plans = await planQuery.get();
    for (final plan in plans) {
      results.add(SearchResult(
        type: SearchResultType.plan,
        id: plan.id.toString(),
        title: plan.name,
        subtitle: '${plan.durationInMonths} Months duration',
        trailing: CurrencyFormatter.format(plan.price),
      ));
    }

    // 3. Search Transactions (by notes or reference code matching)
    final txQuery = _db.select(_db.transactions)
      ..where((t) => t.notes.like(cleanQuery))
      ..where((t) => t.deletedAt.isNull())
      ..limit(5);

    final txs = await txQuery.get();
    for (final tx in txs) {
      results.add(SearchResult(
        type: SearchResultType.transaction,
        id: tx.id.toString(),
        title: '${tx.transactionType.label} - ${tx.paymentMethod.label}',
        subtitle: 'Date: ${tx.transactionDate.toLocal().toString().substring(0, 10)}',
        trailing: CurrencyFormatter.format(tx.amount),
      ));
    }

    return results;
  }
}

// Riverpod Provider for Global Search Service
final searchServiceProvider = Provider<GlobalSearchService>((ref) {
  final db = ref.watch(databaseProvider);
  return GlobalSearchService(db);
});
