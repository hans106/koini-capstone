import 'package:koini/core/viewmodels/view_model.dart';
import 'package:koini/features/transactions/viewmodels/transaction_viewmodel.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/models/transaction_totals.dart';
import 'package:koini/services/koini_store.dart';

class TransactionHistoryViewModel extends StoreViewModel {
  TransactionHistoryViewModel(this._store) : super(_store);
  final KoiniStore _store;

  TransactionTotals get totals => TransactionTotals.fromEntries(week);
  List<MoneyEntry> get week => _store.thisWeek;
  Map<DateTime, List<MoneyEntry>> get byDate {
    final sorted = [..._store.entries]
      ..sort((a, b) => b.date.compareTo(a.date));
    final groups = <DateTime, List<MoneyEntry>>{};
    for (final entry in sorted) {
      (groups[dayStart(entry.date)] ??= []).add(entry);
    }
    return groups;
  }

  String labelFor(DateTime date) =>
      date == dayStart(_store.now) ? 'Hari ini' : dateLabel(date);

  Future<bool> deleteEntry(MoneyEntry entry) =>
      submit(() => _store.deleteEntry(entry));
}

class StructuredHistoryViewModel extends TransactionHistoryViewModel {
  StructuredHistoryViewModel(super.store);

  EntryKind? _filter;
  EntryKind? get filter => _filter;
  DateTime get firstDay => periodStart(_store.now, _store.allowancePeriod);
  List<MoneyEntry> get periodEntries => _store.currentPeriodEntries;

  void select(EntryKind? value) {
    _filter = value;
    changed();
  }

  Iterable<MoneyEntry> get visibleEntries => periodEntries.where((entry) {
    if (filter == null) return true;
    if (filter == EntryKind.income) return entry.income > 0;
    if (filter == EntryKind.save) {
      return entry.kind == EntryKind.save ||
          (entry.changes[Jar.tabung] ?? 0) > 0;
    }
    return entry.kind == filter;
  });

  Iterable<({EntryKind kind, Jar jar, int amount, int planned, double ratio})>
  get summaries sync* {
    final period = periodEntries;
    for (final (kind, jar) in [
      (EntryKind.spend, Jar.jajan),
      (EntryKind.save, Jar.tabung),
      (EntryKind.give, Jar.berbagi),
    ]) {
      if (filter != null && filter != kind) continue;
      final amount = kind == EntryKind.save
          ? _store.netSavings(period)
          : _store.amountFor(kind, period);
      final planned = _store.split[jar]!;
      yield (
        kind: kind,
        jar: jar,
        amount: amount,
        planned: planned,
        ratio: planned == 0 ? 0 : (amount / planned).clamp(0, 1),
      );
    }
  }

  Map<String, int> get spendingByCategory {
    final amounts = <String, int>{};
    for (final entry in periodEntries.where(
      (entry) => entry.kind == EntryKind.spend,
    )) {
      final name = entry.category ?? 'Tanpa kategori';
      amounts.update(
        name,
        (value) => value + entry.amount,
        ifAbsent: () => entry.amount,
      );
    }
    return {
      for (final category in [...categories, 'Tanpa kategori'])
        if (amounts.containsKey(category)) category: amounts[category]!,
    };
  }
}
