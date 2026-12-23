import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:koini/features/parents/viewmodels/parent_overview_viewmodel.dart';
import 'package:koini/features/transactions/viewmodels/transaction_viewmodel.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/models/mission.dart';
import 'package:koini/models/transaction_totals.dart';
import 'package:koini/services/koini_storage.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/supabase_koini_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MemoryStorage implements KoiniStorage {
  String? saved;

  @override
  Future<String?> read() async => saved;

  @override
  Future<void> write(String value) async => saved = value;
}

/// Plays Supabase with the real row format, so a reload is checked too.
class RowServer implements KoiniRemoteRepository {
  final _codec = SupabaseKoiniRepository(
    SupabaseClient(
      'http://localhost',
      'test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ),
  );
  final rows = <Map<String, dynamic>>[];
  final dreams = <Dream>[];
  int? primary;
  bool offline = false;
  int _nextId = 1;

  @override
  bool get isSignedIn => true;

  @override
  String? get currentUserId => 'parent-1';

  @override
  Future<List<Mission>> fetchMissions() async => const [];

  @override
  Future<int?> saveOnboarding({
    required String parentName,
    required String childName,
    required int age,
    required int allowance,
    required AllowancePeriod period,
    required Map<Jar, int> split,
  }) async => 7;

  @override
  Future<List<int>> insertEntry({
    required int anakId,
    required MoneyEntry entry,
  }) async {
    if (offline) throw Exception('SocketException: offline');
    final added = _codec.rowsForEntry(anakId, entry);
    // Same rule as catatan_sisa_jajan_unik_idx.
    for (final row in added) {
      if (row['kategori'] == 'sisa_jajan' &&
          rows.any(
            (r) =>
                r['kategori'] == 'sisa_jajan' &&
                r['tanggal'] == row['tanggal'] &&
                r['toples'] == row['toples'],
          )) {
        throw Exception('duplicate key');
      }
    }
    for (final row in added) {
      rows.add({...row, 'catatan_id': _nextId++});
    }
    return [for (final row in added.indexed) _nextId - added.length + row.$1];
  }

  @override
  Future<void> deleteCatatanRows({required List<int> catatanIds}) async =>
      rows.removeWhere((row) => catatanIds.contains(row['catatan_id']));

  @override
  Future<int?> insertDream({
    required int anakId,
    required String name,
    required int imageIndex,
    required int target,
    required bool isPrimary,
  }) async {
    final id = _nextId++;
    dreams.add(
      Dream(
        id: '$id',
        name: name,
        image: imageIndex,
        target: target,
        weekly: 40000,
      ),
    );
    if (isPrimary) primary = id;
    return id;
  }

  @override
  Future<void> updateDream({
    required int impianId,
    required String name,
    required int target,
  }) async {
    final i = dreams.indexWhere((d) => d.id == '$impianId');
    dreams[i] = Dream(
      id: '$impianId',
      name: name,
      image: dreams[i].image,
      target: target,
      weekly: 40000,
    );
  }

  @override
  Future<void> setPrimaryDream({
    required int anakId,
    required int impianId,
  }) async => primary = impianId;

  @override
  Future<void> markDreamAchieved({required int impianId}) async {}

  @override
  Future<RemoteSnapshot?> fetchFamilySnapshot() async {
    final sorted = [...rows]
      ..sort((a, b) {
        final day = (a['tanggal'] as String).compareTo(b['tanggal'] as String);
        return day != 0
            ? day
            : (a['catatan_id'] as int).compareTo(b['catatan_id'] as int);
      });
    return RemoteSnapshot(
      missions: const [],
      userId: 'parent-1',
      anakId: 7,
      childName: 'Raka',
      dreams: [
        ...dreams.where((d) => d.id == '$primary'),
        ...dreams.where((d) => d.id != '$primary'),
      ],
      entries: _codec.entriesFromRows(sorted),
    );
  }

  @override
  Future<void> syncUnlockedBadges({
    required int anakId,
    required List<String> badgeNames,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<KoiniStore> newStore(
  DateTime Function() clock, {
  KoiniRemoteRepository? remote,
  int allowance = 100000,
  AllowancePeriod period = AllowancePeriod.weekly,
}) async {
  final store = KoiniStore(MemoryStorage(), clock: clock, remote: remote);
  expect(
    await store.setUp(
      name: 'Raka',
      age: 9,
      email: '',
      pin: '123456',
      allowance: allowance,
      limit: 1000000,
      period: period,
      reminders: false,
      split: KoiniStore.defaultSplit(allowance),
    ),
    isNull,
  );
  return store;
}

void main() {
  for (final period in AllowancePeriod.values) {
    test(
      'random use matches an independent cash book (${period.name})',
      () async {
        var steps = 0;
        for (var seed = 0; seed < 12; seed++) {
          final random = Random(seed);
          var now = DateTime(2026, 11, 2, 9);
          final server = RowServer();
          final store = await newStore(
            () => now,
            remote: server,
            // Odd amount on purpose: 40% and 10% do not divide evenly.
            allowance: 1003 + random.nextInt(150000),
            period: period,
          );
          // The cash book: only what the test itself decided, never store sums.
          final jars = {for (final jar in Jar.values) jar: 0};
          final saved = <String, int>{};
          final wins = <DateTime>[];
          void add(Jar jar, int amount) => jars[jar] = jars[jar]! + amount;
          void credit(Dream? dream, int amount) {
            if (dream != null) {
              saved.update(
                dream.name,
                (v) => v + amount,
                ifAbsent: () => amount,
              );
            }
          }

          void check(String step) {
            final where = 'seed $seed, $step, $now';
            for (final jar in Jar.values) {
              expect(
                store.balance(jar),
                jars[jar],
                reason: '$where, ${jar.name}',
              );
              expect(
                store.balance(jar),
                greaterThanOrEqualTo(0),
                reason: where,
              );
            }
            expect(store.total, jars.values.reduce((a, b) => a + b));
            for (final dream in store.dreams) {
              final amount = saved[dream.name] ?? 0;
              expect(
                store.savedFor(dream),
                amount,
                reason: '$where, ${dream.name}',
              );
              expect(amount, lessThanOrEqualTo(dream.target), reason: where);
              expect(store.remaining(dream), dream.target - amount);
            }
            expect(
              store.availableSavings,
              greaterThanOrEqualTo(0),
              reason: where,
            );
            final totals = TransactionTotals.fromEntries(store.entries);
            expect(totals.income - totals.expense, store.total, reason: where);
            expect(totals.saved, store.balance(Jar.tabung), reason: where);

            final report = ParentOverviewViewModel(store, monthly: true);
            for (final jar in [Jar.jajan, Jar.berbagi]) {
              expect(
                report.buckets.fold(0, (sum, b) => sum + b.amounts[jar]!),
                report.jarReport[jar]!.actual,
                reason: '$where, report ${jar.name}',
              );
            }
            expect(
              report.challengeCount,
              wins
                  .where((d) => d.year == now.year && d.month == now.month)
                  .length,
              reason: '$where, challenge count',
            );
            report.dispose();
          }

          for (var i = 0; i < 120; i++) {
            steps++;
            final amount = 1 + random.nextInt(30000);
            final dreams = store.dreams;
            final dream = dreams.isEmpty
                ? null
                : dreams[random.nextInt(dreams.length)];
            final open = store.activeDream;
            int fits(Dream? d, int value) =>
                d == null ? 0 : min(value, store.remaining(d));
            var step = '';
            switch (random.nextInt(15)) {
              case 0 || 1:
                step = 'next day';
                now = now.add(Duration(days: 1 + random.nextInt(4)));
                final before = store.balance(Jar.jajan);
                final asked = store.pendingLeftoverJajan;
                final share = fits(open, asked);
                if (random.nextBool()) {
                  step = 'leftover';
                  final moved = await store.sweepLeftoverJajan();
                  expect(moved, asked);
                  expect(moved, lessThanOrEqualTo(before));
                  if (moved > 0) {
                    add(Jar.jajan, -moved);
                    add(Jar.tabung, moved);
                    credit(open, share);
                  }
                }
              case 2 || 3:
                step = 'allowance';
                final value = random.nextBool() ? store.allowance : amount;
                final forDream = fits(
                  open,
                  value * store.split[Jar.tabung]! ~/ store.allowance,
                );
                if (await store.receiveAllowance(customAmount: value) == null) {
                  final tabung =
                      value * store.split[Jar.tabung]! ~/ store.allowance;
                  final berbagi =
                      value * store.split[Jar.berbagi]! ~/ store.allowance;
                  add(Jar.tabung, tabung);
                  add(Jar.berbagi, berbagi);
                  add(Jar.jajan, value - tabung - berbagi);
                  credit(open, forDream);
                }
              case 4 || 5:
                step = 'spend';
                if (await store.record(
                      kind: EntryKind.spend,
                      amount: amount,
                      note: '',
                    ) ==
                    null) {
                  add(Jar.jajan, -amount);
                }
              case 6:
                step = 'give';
                if (await store.record(
                      kind: EntryKind.give,
                      amount: amount,
                      note: '',
                    ) ==
                    null) {
                  add(Jar.berbagi, -amount);
                }
              case 7 || 8:
                final source = [null, ...Jar.values][random.nextInt(4)];
                step = 'save from ${source?.name ?? 'new cash'}';
                final error = await store.record(
                  kind: EntryKind.save,
                  amount: amount,
                  note: '',
                  source: source,
                  dream: dream,
                );
                if (error == null) {
                  if (source != Jar.tabung) add(Jar.tabung, amount);
                  if (source != null && source != Jar.tabung) {
                    add(source, -amount);
                  }
                  credit(dream, amount);
                }
              case 9:
                final from = Jar.values[random.nextInt(3)];
                final to = Jar.values[random.nextInt(3)];
                step = 'transfer ${from.name} to ${to.name}';
                final error = await store.record(
                  kind: EntryKind.transfer,
                  amount: amount,
                  note: '',
                  source: from,
                  destination: to,
                );
                if (error == null) {
                  add(from, -amount);
                  add(to, amount);
                }
              case 10:
                step = 'challenge';
                expect(
                  await store.addChallenge(
                    title: 'Ujian $i',
                    kind: ChallengeKind.values.first,
                    requirement: 'Nilai 90',
                    reward: amount,
                    dream: dream,
                  ),
                  isNull,
                );
                final target = dream ?? open;
                final share = fits(target, amount);
                expect(
                  await store.resolveChallenge(
                    store.challenges.first.id,
                    succeeded: true,
                  ),
                  isNull,
                );
                wins.add(now);
                add(Jar.tabung, amount);
                credit(target, share);
              case 11:
                step = 'purchase';
                if (dream != null && await store.purchaseDream(dream) == null) {
                  add(Jar.tabung, -saved[dream.name]!);
                }
              case 12:
                step = 'dream';
                if (dreams.length < 5) {
                  expect(
                    await store.addDream(
                      'Impian $i',
                      0,
                      1000 + random.nextInt(90000),
                      5000,
                    ),
                    isNull,
                  );
                } else {
                  await store.setPrimaryDream(dream!);
                }
              case 13:
                step = 'delete';
                final entries = store.entries
                    .where((e) => e.kind != EntryKind.challengeReward)
                    .toList();
                if (entries.isNotEmpty) {
                  final entry = entries[random.nextInt(entries.length)];
                  if (await store.deleteEntry(entry) == null) {
                    entry.changes.forEach((jar, value) => add(jar, -value));
                    if (entry.kind != EntryKind.dreamPurchase) {
                      credit(
                        dreams.where((d) => d.id == entry.dreamId).firstOrNull,
                        -entry.amount,
                      );
                    }
                  }
                }
              case 14:
                step = 'reload';
                await store.syncFromRemote();
            }
            check(step);
          }
          await store.syncFromRemote();
          check('last reload');
          store.dispose();
        }
        expect(steps, 1440);
      },
    );
  }

  test('percent never reaches 100 while money is still missing', () {
    expect(percentOf(249999 / 250000), 99);
    for (var i = 0; i <= 100; i++) {
      expect(percentOf(i / 100), i);
    }
  });

  test(
    'adding savings starts from Tabung, so the total stays the same',
    () async {
      final store = await newStore(() => DateTime(2026, 12, 2));
      await store.receiveAllowance();
      await store.addDream('Sepeda', 0, 250000, 10000);
      final form = TransactionViewModel(store, kind: EntryKind.save);
      expect(form.savingSource, Jar.tabung);
      form.addQuickAmount(40000);
      expect(await form.save(''), isTrue);
      expect(store.total, 100000);
      expect(store.balance(Jar.tabung), 40000);
      expect(store.savedFor(store.dreams.single), 40000);

      // Nothing left in Tabung: the money can only be new cash.
      final next = TransactionViewModel(store, kind: EntryKind.save);
      expect(next.savingSource, isNull);
      form.dispose();
      next.dispose();
      store.dispose();
    },
  );

  test('a reload keeps the weekly plan chosen for a dream', () async {
    final store = await newStore(
      () => DateTime(2026, 12, 2),
      remote: RowServer(),
    );
    await store.addDream('Sepeda', 0, 250000, 10000);
    await store.syncFromRemote();
    expect(store.dreams.single.weekly, 10000);
    store.dispose();
  });

  test('leftover waits for the network and is never moved twice', () async {
    var now = DateTime(2026, 12, 2);
    final server = RowServer();
    final store = await newStore(() => now, remote: server);
    await store.receiveAllowance();
    await store.addDream('Sepeda', 0, 30000, 10000);
    now = DateTime(2026, 12, 7);

    server.offline = true;
    expect(await store.sweepLeftoverJajan(), 0);
    expect(store.pendingLeftoverJajan, 50000);

    server.offline = false;
    expect(await store.sweepLeftoverJajan(), 50000);
    expect(await store.sweepLeftoverJajan(), 0);
    await store.syncFromRemote();
    expect(store.pendingLeftoverJajan, 0);
    expect(store.balance(Jar.jajan), 0);
    expect(store.balance(Jar.tabung), 90000);
    // The dream takes what it needs; the rest stays free in Tabung.
    expect(store.savedFor(store.dreams.single), 30000);
    expect(store.availableSavings, 60000);
    store.dispose();
  });
}
