import 'package:koini/core/utils/keypad_value.dart';
import 'package:koini/core/viewmodels/view_model.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/services/koini_store.dart';

const categories = ['Makanan', 'Sekolah', 'Hiburan', 'Transportasi', 'Lainnya'];

class TransactionViewModel extends StoreViewModel {
  TransactionViewModel(
    this._store, {
    required this._kind,
    Dream? dream,
    Jar? destination,
    Jar? source,
    int? initialAmount,
  }) : _dream =
           dream ??
           (_kind == EntryKind.save ? _pickActiveDream(_store) : null),
       _sourceJar = source ?? Jar.jajan,
       _destination =
           destination ??
           ((source ?? Jar.jajan) == Jar.tabung ? Jar.jajan : Jar.tabung),
       // Money already in Tabung comes first, or it would be counted twice.
       _savingSource = _store.availableSavings > 0 ? Jar.tabung : null,
       _digits = initialAmount != null && initialAmount > 0
           ? '${initialAmount.clamp(0, rupiahLimit)}'
           : '',
       super(_store);

  static Dream? _pickActiveDream(KoiniStore store) {
    final active = store.activeDream;
    if (active == null || store.remaining(active) <= 0) return null;
    return active;
  }

  final KoiniStore _store;
  EntryKind _kind;
  Dream? _dream;
  Jar _destination;
  Jar _sourceJar;
  Jar? _savingSource;
  String _digits = '';
  String _category = categories.first;

  EntryKind get kind => _kind;
  Dream? get dream => _dream;
  Jar get destination => _destination;
  Jar get source => _sourceJar;
  Jar? get savingSource => _savingSource;
  String get category => _category;
  int get amount => int.tryParse(_digits) ?? 0;
  bool get completed =>
      kind == EntryKind.save && dream != null && _store.remaining(dream!) == 0;
  int get savedForDream => dream == null ? 0 : _store.savedFor(dream!);
  int get spendingThisWeek =>
      _store.amountFor(EntryKind.spend, _store.currentPeriodEntries);
  int get dailyLimit => _store.dailyLimit;
  int get remainingDailyLimit => _store.remainingDailyLimit;
  bool get exceedsDailyLimit =>
      kind == EntryKind.spend &&
      amount > remainingDailyLimit &&
      amount <= balance(Jar.jajan);
  int get remainingForDream => dream == null ? 0 : _store.remaining(dream!);
  bool get hasPlus => _store.hasPlus;
  int get availableSavings => _store.availableSavings;
  int balance(Jar jar) => _store.balance(jar);
  Iterable<Dream> get activeDreams =>
      _store.dreams.where((item) => _store.remaining(item) > 0);

  void chooseKind(EntryKind value) {
    _kind = value;
    if (value == EntryKind.save && _dream == null) {
      _dream = _pickActiveDream(_store);
    }
    changed();
  }

  void chooseDream(Dream? value) {
    _dream = value;
    changed();
  }

  void chooseSource(Jar value) {
    if (_kind == EntryKind.transfer && value == _destination) {
      _destination = _sourceJar;
    }
    _sourceJar = value;
    changed();
  }

  void chooseDestination(Jar value) {
    if (_kind == EntryKind.transfer && value == _sourceJar) {
      _sourceJar = _destination;
    }
    _destination = value;
    changed();
  }

  void chooseSavingSource(Jar? value) {
    _savingSource = value;
    changed();
  }

  void chooseCategory(String value) {
    _category = value;
    changed();
  }

  void enterDigit(String value) {
    if (busy) return;
    _digits = keypadValue(_digits, value, 9, stripLeadingZeros: true);
    changed();
  }

  void addQuickAmount(int delta) {
    if (busy || delta <= 0) return;
    final next = (amount + delta).clamp(0, rupiahLimit);
    _digits = next == 0 ? '' : '$next';
    changed();
  }

  Future<bool> save(String note, {bool overLimit = false}) => submit(
    () => _store.record(
      kind: kind,
      amount: amount,
      note: note,
      source: switch (kind) {
        EntryKind.save when dream != null => savingSource,
        EntryKind.transfer => source,
        _ => null,
      },
      destination: destination,
      dream: kind == EntryKind.save ? dream : null,
      category: kind == EntryKind.spend && hasPlus ? category : null,
      overLimit: overLimit,
    ),
  );
}
