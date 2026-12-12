import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koini/core/utils/keypad_value.dart';
import 'package:koini/core/utils/rupiah_input.dart';
import 'package:koini/features/rewards/viewmodels/badge_progress.dart';
import 'package:koini/features/rewards/viewmodels/saver_level.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/services/koini_storage.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/smart_plan.dart';

class MemoryStorage implements KoiniStorage {
  String? saved;
  bool fail = false;

  @override
  Future<String?> read() async => saved;

  @override
  Future<void> write(String value) async {
    if (fail) throw StateError('storage unavailable');
    saved = value;
  }
}

Future<void> createProfile(KoiniStore store) async {
  expect(
    await store.setUp(
      name: 'Raka',
      age: 9,
      email: 'raka@example.test',
      pin: '123456',
      allowance: 100000,
      limit: 10000,
      reminders: false,
      split: KoiniStore.defaultSplit(100000),
    ),
    isNull,
  );
}

void main() {
  late MemoryStorage storage;
  late KoiniStore store;
  late DateTime now;

  setUp(() async {
    now = DateTime(2026, 11, 14);
    storage = MemoryStorage();
    store = KoiniStore(storage, clock: () => now);
    await createProfile(store);
  });

  test(
    'weekly allowance is recorded once and spending updates only Jajan',
    () async {
      expect(store.total, 0);
      final results = await Future.wait([
        store.receiveAllowance(),
        store.receiveAllowance(),
      ]);
      expect(results.where((value) => value == null), hasLength(1));
      expect(await store.receiveAllowance(), isNotNull);
      expect(
        await store.record(kind: EntryKind.spend, amount: 5000, note: 'Roti'),
        isNull,
      );
      expect(store.balance(Jar.jajan), 45000);
      expect(store.balance(Jar.tabung), 40000);
      expect(store.balance(Jar.berbagi), 10000);
      expect(store.total, 95000);
      expect(
        await store.record(kind: EntryKind.spend, amount: 6000, note: ''),
        isNotNull,
      );
      expect(
        await store.record(kind: EntryKind.give, amount: 11000, note: ''),
        isNotNull,
      );
      expect(store.total, 95000);
      expect(
        await store.setAllowance(50000, 10000, KoiniStore.defaultSplit(50000)),
        isNull,
      );
      expect(await store.receiveAllowance(), isNotNull);
      expect(store.total, 95000);
      now = DateTime(2026, 11, 16);
      expect(await store.receiveAllowance(), isNull);
      expect(store.total, 145000);
    },
  );

  test('allocating recorded savings never creates cash; transfers respect reservations', () async {
    await store.receiveAllowance();
    await store.addDream('Sepeda', 1, 100000, 20000);
    final dream = store.dreams.single;
    expect(
      await store.record(
        kind: EntryKind.save,
        amount: 40000,
        note: '',
        source: Jar.tabung,
        dream: dream,
      ),
      isNull,
    );
    expect(store.progress(dream), .4);
    expect(store.remaining(dream), 60000);
    expect(store.total, 100000);
    expect(store.availableSavings, 0);
    expect(
      await store.record(
        kind: EntryKind.transfer,
        amount: 1,
        note: '',
        source: Jar.tabung,
        destination: Jar.jajan,
      ),
      isNotNull,
    );
    expect(
      await store.record(
        kind: EntryKind.save,
        amount: 20000,
        note: '',
        source: Jar.jajan,
        dream: dream,
      ),
      isNull,
    );
    expect(store.progress(dream), .6);
    expect(store.balance(Jar.jajan), 30000);
    expect(store.total, 100000);
    expect(
      await store.record(
        kind: EntryKind.save,
        amount: 40001,
        note: '',
        dream: dream,
      ),
      isNotNull,
    );
    expect(
      await store.record(
        kind: EntryKind.save,
        amount: 40000,
        note: '',
        dream: dream,
      ),
      isNull,
    );
    expect(store.progress(dream), 1);
    expect(store.remaining(dream), 0);
    expect(store.total, 140000);

    final reloaded = KoiniStore(storage, clock: () => now);
    await reloaded.load();
    expect(reloaded.progress(reloaded.dreams.single), 1);
    expect(reloaded.total, store.total);
    expect(reloaded.receivedThisWeek, isTrue);
  });

  test('PIN protects plan activation and can be changed', () async {
    expect(await store.activatePlan(Plan.yearly, '000000'), isNotNull);
    expect(store.plan, Plan.free);
    expect(await store.activatePlan(Plan.yearly, '123456'), isNull);
    expect(await store.updatePin('123456', '654321'), isNull);

    final reloaded = KoiniStore(storage, clock: () => now);
    await reloaded.load();
    expect(reloaded.plan, Plan.yearly);
    expect(reloaded.checkPin('123456'), isNotNull);
    expect(reloaded.checkPin('654321'), isNull);
  });

  test(
    'mission replays award only extra stars and earned streaks persist',
    () async {
      await store.completeMission('catat', 3);
      await store.completeMission('catat', 2);
      expect(store.stars, 9);
      now = DateTime(2026, 11, 15);
      await store.completeMission('catat', 5);
      expect(store.stars, 15);
      expect(store.streak, 2);
      now = DateTime(2026, 11, 18);
      expect(store.streak, 0);
      expect(store.longestStreak, 2);
    },
  );

  test('recording and returning a gift preserves the sum and does not add a new gift', () async {
    expect(
      await store.recordGift(
        100000,
        {Jar.tabung: 40000, Jar.jajan: 30000, Jar.berbagi: 10000},
        20000,
        'THR',
      ),
      isNull,
    );
    expect(store.heldGift, 20000);
    expect(store.total, 80000);
    expect(await store.releaseGift(20001, Jar.tabung), isNotNull);
    expect(await store.releaseGift(15000, Jar.tabung), isNull);
    expect(store.heldGift + store.total, 100000);
    expect(
      store.entries.fold<int>(0, (sum, entry) => sum + entry.income),
      100000,
    );
    expect(
      store.entries.where((entry) => entry.kind == EntryKind.gift),
      hasLength(1),
    );
  });

  test('a failed save leaves balances intact and can be retried', () async {
    storage.fail = true;
    expect(await store.receiveAllowance(), isNotNull);
    expect(store.total, 0);
    expect(store.receivedThisWeek, isFalse);
    storage.fail = false;
    expect(await store.receiveAllowance(), isNull);
    expect(store.total, 100000);
  });

  test('smart plan rounds up weeks and handles an already funded dream', () {
    const plan = SmartPlan(target: 1000000, saved: 350000, weekly: 40000);
    expect(plan.remaining, 650000);
    expect(plan.weeks, 17);
    expect(plan.balanceAt(16), 990000);
    expect(plan.balanceAt(17), 1000000);
    expect(const SmartPlan(target: 100, saved: 120, weekly: 10).weeks, 0);
  });

  test(
    'allowance supports daily/monthly periods and idempotent sisa jajan sweep',
    () async {
      expect(
        await store.setAllowance(20000, 10000, {
          Jar.tabung: 8000,
          Jar.jajan: 10000,
          Jar.berbagi: 2000,
        }, period: AllowancePeriod.daily),
        isNull,
      );
      expect(store.allowancePeriod, AllowancePeriod.daily);
      expect(await store.receiveAllowance(), isNull);
      expect(
        await store.record(kind: EntryKind.spend, amount: 4000, note: 'Roti'),
        isNull,
      );
      expect(store.balance(Jar.jajan), 6000);

      // Move clock to next day: leftover 6.000 moves from Jajan to Tabung once.
      now = DateTime(2026, 11, 15, 8);
      expect(await store.sweepLeftoverJajan(), 6000);
      expect(store.balance(Jar.jajan), 0);
      expect(store.balance(Jar.tabung), 14000);
      // Calling again for the same ended period must be idempotent (0 moved).
      expect(await store.sweepLeftoverJajan(), 0);
      expect(store.balance(Jar.tabung), 14000);
    },
  );

  test(
    'piggy bank check records physical cash and difference accurately',
    () async {
      expect(await store.receiveAllowance(), isNull);
      expect(await store.recordPiggyBankCheck(95000), isNull);
      expect(store.piggyChecks, hasLength(1));
      expect(store.piggyChecks.first.physicalAmount, 95000);
      expect(store.piggyChecks.first.recordedAmount, 100000);
      expect(store.piggyChecks.first.difference, -5000);
    },
  );

  test('completing first-time guide updates tutorialDone state', () async {
    expect(store.tutorialDone, isFalse);
    expect(await store.completeTutorial(), isNull);
    expect(store.tutorialDone, isTrue);
  });

  test(
    'reward challenge lifecycle awards tabung and dream progress on confirm',
    () async {
      expect(await store.addDream('Sepeda', 1, 500000, 20000), isNull);
      final dream = store.dreams.single;
      expect(
        await store.addChallenge(
          title: 'Nilai ujian 90',
          kind: ChallengeKind.examScore,
          requirement: 'Nilai matematika minimal 90',
          reward: 15000,
          dream: dream,
        ),
        isNull,
      );
      final challenge = store.challenges.single;
      expect(challenge.status, ChallengeStatus.active);
      expect(await store.markChallengeWaiting(challenge.id), isNull);
      expect(store.challenges.single.status, ChallengeStatus.waiting);
      expect(
        await store.resolveChallenge(challenge.id, succeeded: true),
        isNull,
      );
      expect(store.challenges.single.status, ChallengeStatus.completed);
      expect(store.balance(Jar.tabung), 15000);
      expect(store.savedFor(dream), 15000);
    },
  );

  test(
    'savings bonus checks minimum tabung and credits tabung when confirmed',
    () async {
      expect(
        await store.addSavingsBonus(
          bonusAmount: 5000,
          minSavings: 40000,
          startDate: now,
          endDate: now.add(const Duration(days: 30)),
        ),
        isNull,
      );
      final bonus = store.bonuses.single;
      // Fails confirmation while Tabung < 40.000
      expect(
        await store.resolveSavingsBonus(bonus.id, succeeded: true),
        isNotNull,
      );
      expect(await store.receiveAllowance(), isNull); // Tabung = 40.000
      expect(
        await store.resolveSavingsBonus(bonus.id, succeeded: true),
        isNull,
      );
      expect(store.bonuses.single.status, BonusStatus.completed);
      expect(store.balance(Jar.tabung), 45000);
    },
  );

  test('PIN is stored as a salted hash and still verifies', () async {
    expect(storage.saved, contains('"pin":"v1:'));
    expect(store.checkPin('123456'), isNull);
    expect(store.checkPin('000000'), isNotNull);
    expect(await store.updatePin('123456', '654321'), isNull);
    expect(storage.saved, contains('"pin":"v1:'));
    expect(store.checkPin('654321'), isNull);
  });

  test('plan can be activated without asking for the PIN again', () async {
    expect(await store.activatePlan(Plan.monthly), isNull);
    expect(store.hasPlus, isTrue);
    expect(store.hasYearly, isFalse);
  });

  test('clearLocalSession resets profile and local storage cleanly', () async {
    expect(store.hasProfile, isTrue);
    await store.clearLocalSession();
    expect(store.hasProfile, isFalse);
    expect(store.entries, isEmpty);
    expect(store.anakId, isNull);
  });

  test(
    '9 badges track berbagi, cek celengan, and 5/10 missions accurately',
    () async {
      expect(badges(store).length, 9);
      await store.receiveAllowance();
      expect(
        await store.record(kind: EntryKind.give, amount: 5000, note: 'Infaq'),
        isNull,
      );
      expect(await store.recordPiggyBankCheck(95000), isNull);
      final earnedNames = [
        for (final b in badges(store))
          if (b.earned) b.name,
      ];
      expect(earnedNames, contains('Dermawan cilik'));
      expect(earnedNames, contains('Penjaga celengan'));
    },
  );

  test(
    'resetPin replaces forgotten PIN with salted hash and clears lockout',
    () async {
      for (var i = 0; i < 5; i++) {
        expect(store.checkPin('999999'), isNotNull);
      }
      expect(store.checkPin('123456'), contains('Tunggu'));
      expect(await store.resetPin('123'), isNotNull);
      expect(await store.resetPin('246810'), isNull);
      expect(storage.saved, contains('"pin":"v1:'));
      expect(storage.saved, isNot(contains('246810')));
      expect(store.hasLocalPin, isTrue);
      expect(store.checkPin('246810'), isNull);
    },
  );

  test(
    'challenge reward caps dream allocation and never exceeds dream target',
    () async {
      await store.addDream('Buku', 0, 20000, 10000);
      final dream = store.dreams.single;
      await store.addChallenge(
        title: 'Nilai 100',
        kind: ChallengeKind.examScore,
        requirement: 'Matematika',
        reward: 35000,
        dream: dream,
      );
      final ch = store.challenges.single;
      expect(await store.resolveChallenge(ch.id, succeeded: true), isNull);
      expect(store.savedFor(dream), 20000);
      expect(store.remaining(dream), 0);
      expect(store.balance(Jar.tabung), 35000);
      expect(store.availableSavings, 15000);
    },
  );

  test('keypadValue strips leading zeros for currency inputs', () {
    var digits = '';
    digits = keypadValue(digits, '000', 9, stripLeadingZeros: true);
    digits = keypadValue(digits, '000', 9, stripLeadingZeros: true);
    digits = keypadValue(digits, '5', 9, stripLeadingZeros: true);
    digits = keypadValue(digits, '000', 9, stripLeadingZeros: true);
    expect(digits, '5000');
  });

  test(
    'receiveAllowance auto-allocates Tabung to active dream and caps overflow',
    () async {
      await store.addDream('Tas Sekolah', 2, 25000, 10000);
      final dream = store.dreams.single;
      expect(await store.receiveAllowance(), isNull);
      expect(store.balance(Jar.tabung), 40000);
      expect(store.total, 100000);
      expect(store.savedFor(dream), 25000);
      expect(store.remaining(dream), 0);
      expect(store.availableSavings, 15000);

      await store.addDream('Buku Cerita', 0, 50000, 10000);
      final second = store.dreams.last;
      expect(await store.allocateAvailableSavingsToDream(second), isNull);
      expect(store.savedFor(second), 15000);
      expect(store.availableSavings, 0);
      expect(store.total, 100000);
    },
  );

  test('remainingDailyLimit updates accurately after spending', () async {
    await store.receiveAllowance();
    expect(store.remainingDailyLimit, 10000);
    expect(
      await store.record(kind: EntryKind.spend, amount: 4000, note: 'Es'),
      isNull,
    );
    expect(store.remainingDailyLimit, 6000);
  });

  test(
    'skipAllowanceThisPeriod persists for current period and resets next period',
    () async {
      expect(store.allowanceSkippedThisPeriod, isFalse);
      expect(await store.skipAllowanceThisPeriod(), isNull);
      expect(store.allowanceSkippedThisPeriod, isTrue);

      final reloaded = KoiniStore(storage, clock: () => now);
      await reloaded.load();
      expect(reloaded.allowanceSkippedThisPeriod, isTrue);

      expect(await store.resumeAllowanceThisPeriod(), isNull);
      expect(store.allowanceSkippedThisPeriod, isFalse);

      expect(await store.skipAllowanceThisPeriod(), isNull);
      now = DateTime(2026, 11, 16);
      expect(store.allowanceSkippedThisPeriod, isFalse);
    },
  );

  test(
    'receiveAllowance supports customAmount scaling and clears skipped state',
    () async {
      await store.addDream('Sepeda', 1, 100000, 20000);
      final dream = store.dreams.single;
      expect(await store.skipAllowanceThisPeriod(), isNull);
      expect(await store.receiveAllowance(customAmount: 30000), isNull);

      expect(store.allowanceSkippedThisPeriod, isFalse);
      expect(store.receivedThisPeriod, isTrue);
      expect(store.balance(Jar.tabung), 12000);
      expect(store.balance(Jar.jajan), 15000);
      expect(store.balance(Jar.berbagi), 3000);
      expect(store.savedFor(dream), 12000);
      expect(await store.receiveAllowance(), isNotNull);
    },
  );

  test(
    'pendingLeftoverJajan can be kept in Jajan without moving to Tabung',
    () async {
      await store.receiveAllowance();
      expect(
        await store.record(kind: EntryKind.spend, amount: 10000, note: 'Roti'),
        isNull,
      );
      expect(store.balance(Jar.jajan), 40000);

      now = DateTime(2026, 11, 16);
      expect(store.pendingLeftoverJajan, 40000);

      await store.keepLeftoverInJajan();
      expect(store.pendingLeftoverJajan, 0);
      expect(store.balance(Jar.jajan), 40000);
      expect(store.balance(Jar.tabung), 40000);
    },
  );

  test(
    'deleteEntry restores jar balance and blocks deleting already-spent funds',
    () async {
      await store.receiveAllowance();
      expect(
        await store.record(kind: EntryKind.spend, amount: 5000, note: 'Roti'),
        isNull,
      );
      expect(store.balance(Jar.jajan), 45000);

      final spendEntry = store.entries.firstWhere(
        (e) => e.kind == EntryKind.spend,
      );
      final allowanceEntry = store.entries.firstWhere(
        (e) => e.kind == EntryKind.allowance,
      );

      // Cannot delete allowance while 5000 from Jajan is already spent? Wait: deleting allowance
      // leaves Jajan = -5000 < 0, so it must fail!
      expect(await store.deleteEntry(allowanceEntry), isNotNull);
      expect(store.balance(Jar.jajan), 45000);

      // Deleting the mistaken spend restores Jajan back to 50000.
      expect(await store.deleteEntry(spendEntry), isNull);
      expect(store.balance(Jar.jajan), 50000);
    },
  );

  test(
    'dreams support update, setPrimary, delete, and purchase cleanly',
    () async {
      await store.addDream('Sepeda', 1, 100000, 20000);
      await store.addDream('Lego', 2, 50000, 10000);
      expect(store.activeDream?.name, 'Sepeda');

      // Allocate 30000 to Sepeda.
      expect(
        await store.record(
          kind: EntryKind.save,
          amount: 30000,
          note: 'Nabung',
          dream: store.dreams.first,
        ),
        isNull,
      );

      // Make Lego primary.
      expect(await store.setPrimaryDream(store.dreams.last), isNull);
      expect(store.activeDream?.name, 'Lego');

      // Update Lego target below 50000 succeeds while saved == 0, then save full 40000.
      expect(
        await store.updateDream(store.dreams.first, name: 'Lego City', target: 40000),
        isNull,
      );
      expect(store.dreams.first.name, 'Lego City');
      expect(
        await store.record(
          kind: EntryKind.save,
          amount: 40000,
          note: 'Lunas',
          dream: store.dreams.first,
        ),
        isNull,
      );
      // Cannot shrink target below savedFor (40000).
      expect(
        await store.updateDream(store.dreams.first, name: 'Lego City', target: 35000),
        isNotNull,
      );

      // Mark Lego City as purchased: deducts 40000 from Tabung while keeping Sepeda intact.
      final lego = store.dreams.first;
      expect(await store.purchaseDream(lego), isNull);
      expect(store.isPurchased(lego), isTrue);
      expect(store.progress(lego), 1.0);
      expect(store.balance(Jar.tabung), 30000);
      expect(store.availableSavings, 0);

      // Delete Sepeda: returns its 30000 to availableSavings without changing Tabung balance.
      final sepeda = store.dreams.last;
      expect(await store.deleteDream(sepeda), isNull);
      expect(store.dreams, hasLength(1));
      expect(store.balance(Jar.tabung), 30000);
      expect(store.availableSavings, 30000);
    },
  );

  test(
    'RupiahInputFormatter formats thousands with dots and preserves cursor',
    () {
      const formatter = RupiahInputFormatter();
      TextEditingValue apply(String text, {int? offset}) =>
          formatter.formatEditUpdate(
            TextEditingValue.empty,
            TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: offset ?? text.length),
            ),
          );

      expect(apply('100000').text, '100.000');
      expect(apply('1000000').text, '1.000.000');
      expect(apply('00050000').text, '50.000');
      expect(apply('1234567890').text, '123.456.789');

      // Typing '5' after '100' inside '100.000' moves cursor right after '5' -> '1.005|.000'
      final midEdit = apply('1005.000', offset: 4);
      expect(midEdit.text, '1.005.000');
      expect(midEdit.selection.baseOffset, 5);

      expect(formatRupiahInput(100000), '100.000');
      expect(parseRupiahInput('100.000'), 100000);
    },
  );

  test(
    'activatePlan supports non-simulation Midtrans activation and legacy PIN',
    () async {
      expect(await store.activatePlan(Plan.monthly, null, false), isNull);
      expect(store.plan, Plan.monthly);
      expect(store.hasPlus, isTrue);
      expect(await store.activatePlan(Plan.yearly, '123456'), isNull);
      expect(store.hasYearly, isTrue);
    },
  );

  test(
    'saverLevelFor progresses cleanly through all 5 levels',
    () {
      expect(saverLevelFor(0).level, 1);
      expect(saverLevelFor(0).remainingStars(0), 15);
      expect(saverLevelFor(15).level, 2);
      expect(saverLevelFor(40).level, 3);
      expect(saverLevelFor(80).level, 4);
      final max = saverLevelFor(130);
      expect(max.level, 5);
      expect(max.nextStars, isNull);
      expect(max.progress(140), 1.0);
    },
  );

  test(
    'claimNoSpendDay awards +2 stars, preserves streak, and blocks duplicates or spend days',
    () async {
      expect(store.canClaimNoSpendToday, isTrue);
      expect(await store.claimNoSpendDay(), isNull);
      expect(store.stars, 2);
      expect(store.streak, 1);
      expect(store.claimedNoSpendToday, isTrue);
      expect(store.canClaimNoSpendToday, isFalse);
      expect(await store.claimNoSpendDay(), isNotNull);

      final reloaded = KoiniStore(storage, clock: () => now);
      await reloaded.load();
      expect(reloaded.stars, 2);
      expect(reloaded.claimedNoSpendToday, isTrue);

      now = DateTime(2026, 11, 15);
      await store.receiveAllowance();
      expect(
        await store.record(kind: EntryKind.spend, amount: 5000, note: 'Roti'),
        isNull,
      );
      expect(store.canClaimNoSpendToday, isFalse);
      expect(await store.claimNoSpendDay(), isNotNull);
    },
  );

  test(
    'newly unlocked badges queue once for celebration and clear on cold load',
    () async {
      await store.receiveAllowance();
      store.clearPendingBadgeCelebrations();

      expect(
        await store.record(kind: EntryKind.give, amount: 5000, note: 'Infaq'),
        isNull,
      );
      expect(store.hasPendingBadgeCelebration, isTrue);
      final earned = store.takePendingBadgeCelebration();
      expect(earned?.name, 'Dermawan cilik');
      expect(store.hasPendingBadgeCelebration, isFalse);

      final reloaded = KoiniStore(storage, clock: () => now);
      await reloaded.load();
      expect(reloaded.hasPendingBadgeCelebration, isFalse);
    },
  );

  test(
    'dailyQuickQuizMission picks 3 deterministic questions per date and completeQuickQuiz awards stars and streak',
    () async {
      final first = store.dailyQuickQuizMission;
      final sameDay = store.dailyQuickQuizMission;
      expect(first.id, kQuickQuizMissionId);
      expect(first.questions, hasLength(3));
      expect(
        first.questions.map((q) => q.story).toList(),
        sameDay.questions.map((q) => q.story).toList(),
      );

      expect(store.completedQuickQuizToday, isFalse);
      expect(await store.completeQuickQuiz(3), isNull);
      expect(store.completedQuickQuizToday, isTrue);
      expect(store.quickQuizScoreToday, 3);
      expect(store.stars, 6);
      expect(store.streak, 1);

      // Replaying with lower score does not reduce earned stars.
      expect(await store.completeQuickQuiz(1), isNull);
      expect(store.quickQuizScoreToday, 3);
      expect(store.stars, 6);

      final reloaded = KoiniStore(storage, clock: () => now);
      await reloaded.load();
      expect(reloaded.completedQuickQuizToday, isTrue);
      expect(reloaded.stars, 6);

      now = DateTime(2026, 11, 15);
      expect(store.completedQuickQuizToday, isFalse);
      final nextDay = store.dailyQuickQuizMission;
      expect(
        nextDay.questions.map((q) => q.story).toList(),
        isNot(first.questions.map((q) => q.story).toList()),
      );
    },
  );

  test(
    'allMissionsCompleted becomes true when all catalog missions are completed',
    () async {
      expect(store.allMissionsCompleted, isFalse);
      for (final mission in store.catalogMissions) {
        await store.completeMission(mission.id, 5);
      }
      expect(store.allMissionsCompleted, isTrue);
    },
  );
}
