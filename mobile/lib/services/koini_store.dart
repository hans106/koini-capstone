import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:koini/features/missions/mission_content.dart' as fallback;
import 'package:koini/features/rewards/viewmodels/badge_progress.dart';
import 'package:koini/features/rewards/viewmodels/saver_level.dart';
import 'package:koini/models/badge.dart';
import 'package:koini/models/mission.dart';

import '../models/koini_data.dart';
import 'koini_storage.dart';
import 'smart_plan.dart';
import 'supabase_config.dart';
import 'supabase_koini_repository.dart';

const kQuickQuizMissionId = 'kuis_kilat';

class KoiniStore extends ChangeNotifier {
  KoiniStore(this.storage, {DateTime Function()? clock, this.remote})
    : _clock = clock ?? DateTime.now;

  final KoiniStorage storage;
  final KoiniRemoteRepository? remote;
  final DateTime Function() _clock;
  KoiniData _data = KoiniData();
  List<Mission> _remoteMissions = const [];
  bool _saving = false;
  int _syncEpoch = 0;
  int _pinFailures = 0;
  DateTime? _pinLockedUntil;
  final List<KoiniBadge> _pendingBadgeCelebrations = [];

  bool get hasPendingBadgeCelebration => _pendingBadgeCelebrations.isNotEmpty;
  KoiniBadge? takePendingBadgeCelebration() => _pendingBadgeCelebrations.isEmpty
      ? null
      : _pendingBadgeCelebrations.removeAt(0);
  void clearPendingBadgeCelebrations() => _pendingBadgeCelebrations.clear();

  DateTime get now => _clock();
  bool get hasProfile => _data.hasProfile;
  bool get isRemoteConnected => remote != null && remote!.isSignedIn;
  int? get anakId => _data.anakId;
  String get name => _data.name;
  String get email => _data.email;
  int get age => _data.age;
  int get allowance => _data.allowance;
  AllowancePeriod get allowancePeriod => _data.allowancePeriod;
  int get dailyLimit => _data.dailyLimit;
  Map<Jar, int> get split => Map.unmodifiable(_data.split);
  Plan get plan => _data.plan;
  MidtransCheckoutSession? get pendingPayment => _data.pendingPayment;
  bool get hasPlus => plan != Plan.free;
  bool get hasYearly => plan == Plan.yearly;
  bool get reminders => _data.reminders;
  bool get alerts => _data.emailAlerts;
  bool get stories => _data.stories;
  bool get tutorialDone => _data.tutorialDone;
  int get rating => _data.rating;
  int get heldGift => _data.heldGiftMoney;
  List<Dream> get dreams => List.unmodifiable(_data.dreams);
  List<MoneyEntry> get entries => List.unmodifiable(_data.entries.reversed);
  List<PiggyBankCheck> get piggyChecks => List.unmodifiable(_data.piggyChecks);
  List<RewardChallenge> get challenges => List.unmodifiable(_data.challenges);
  List<SavingsBonus> get bonuses => List.unmodifiable(_data.bonuses);
  List<Mission> get catalogMissions =>
      _remoteMissions.isNotEmpty ? _remoteMissions : fallback.missions;
  Map<String, int> get scores => Map.unmodifiable(_data.missionScores);
  int get missionStars =>
      scores.values.fold(0, (sum, score) => sum + 3 * score);
  int get habitStars =>
      _data.noSpendDays.length * 2 +
      _data.quickQuizDays.values.fold(0, (sum, c) => sum + c * 2);
  int get stars => missionStars + habitStars;
  SaverLevel get saverLevel => saverLevelFor(stars);
  bool get allMissionsCompleted =>
      catalogMissions.every((m) => _data.missionScores.containsKey(m.id));
  bool get completedQuickQuizToday =>
      _data.quickQuizDays.containsKey(isoDate(now));
  int get quickQuizScoreToday => _data.quickQuizDays[isoDate(now)] ?? 0;

  Mission get dailyQuickQuizMission {
    final pool = [for (final m in catalogMissions) ...m.questions];
    final seed = now.year * 10000 + now.month * 100 + now.day;
    final rng = Random(seed);
    for (var i = pool.length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final tmp = pool[i];
      pool[i] = pool[j];
      pool[j] = tmp;
    }
    return Mission(
      kQuickQuizMissionId,
      'Kuis Kilat Hari Ini',
      pool.take(3).toList(),
    );
  }

  int get streak {
    var date = dayStart(now);
    if (!_data.studyDays.contains(_dayKey(date))) {
      date = DateTime(date.year, date.month, date.day - 1);
    }
    var count = 0;
    while (_data.studyDays.contains(_dayKey(date))) {
      count++;
      date = DateTime(date.year, date.month, date.day - 1);
    }
    return max(count, _data.remoteStreak);
  }

  int get longestStreak {
    final days = _data.studyDays.map(DateTime.parse).toList()..sort();
    var longest = 0;
    var current = 0;
    DateTime? previous;
    for (final day in days) {
      final followsPrevious =
          previous != null &&
          day == DateTime(previous.year, previous.month, previous.day + 1);
      current = followsPrevious ? current + 1 : 1;
      longest = max(longest, current);
      previous = day;
    }
    return max(longest, _data.remoteStreak);
  }

  int netSavings(Iterable<MoneyEntry> period) =>
      period.fold(0, (sum, entry) => sum + (entry.changes[Jar.tabung] ?? 0));

  bool _isPurchasedIn(KoiniData data, Dream dream) => data.entries.any(
    (entry) =>
        entry.kind == EntryKind.dreamPurchase && entry.dreamId == dream.id,
  );
  bool isPurchased(Dream dream) => _isPurchasedIn(_data, dream);

  int _balanceIn(KoiniData data, Jar jar) =>
      data.entries.fold(0, (sum, item) => sum + (item.changes[jar] ?? 0));

  int balance(Jar jar) => _balanceIn(_data, jar);
  int get total => Jar.values.fold(0, (sum, jar) => sum + balance(jar));

  int _savedForIn(KoiniData data, Dream dream) => data.entries
      .where(
        (entry) =>
            entry.dreamId == dream.id && entry.kind != EntryKind.dreamPurchase,
      )
      .fold(0, (sum, entry) => sum + entry.amount);

  int savedFor(Dream dream) => _savedForIn(_data, dream);
  int remaining(Dream dream) => max(0, dream.target - savedFor(dream));
  double progress(Dream dream) =>
      (savedFor(dream) / dream.target).clamp(0.0, 1.0);

  int _availableSavingsIn(KoiniData data) =>
      _balanceIn(data, Jar.tabung) -
      data.dreams
          .where((dream) => !_isPurchasedIn(data, dream))
          .fold(0, (sum, dream) => sum + _savedForIn(data, dream));

  int get availableSavings => _availableSavingsIn(_data);

  /// The Tabung share of the pocket money, per week.
  int get weeklySavings => allowancePeriod.perWeek(split[Jar.tabung] ?? 0);

  /// Null when nothing goes to Tabung, because then no week can be estimated.
  SmartPlan? planFor(Dream dream) => weeklySavings > 0
      ? SmartPlan(
          target: dream.target,
          saved: savedFor(dream),
          weekly: weeklySavings,
        )
      : null;
  Dream? get activeDream =>
      dreams
          .where((dream) => !isPurchased(dream) && remaining(dream) > 0)
          .firstOrNull ??
      dreams.where((dream) => !isPurchased(dream)).firstOrNull ??
      dreams.firstOrNull;
  List<MoneyEntry> get thisWeek =>
      entries.where((entry) => !entry.date.isBefore(weekStart(now))).toList();
  List<MoneyEntry> get currentPeriodEntries => entries
      .where((entry) => !entry.date.isBefore(periodStart(now, allowancePeriod)))
      .toList();
  List<MoneyEntry> get thisMonth => entries
      .where(
        (entry) => entry.date.year == now.year && entry.date.month == now.month,
      )
      .toList();
  bool get receivedThisPeriod =>
      currentPeriodEntries.any((entry) => entry.kind == EntryKind.allowance);
  bool get receivedThisWeek => receivedThisPeriod;
  String get _currentPeriodKey => isoDate(periodStart(now, allowancePeriod));
  bool get allowanceSkippedThisPeriod =>
      _data.skippedAllowancePeriodStart == _currentPeriodKey;
  int get spentToday => entries
      .where(
        (entry) =>
            entry.kind == EntryKind.spend &&
            dayStart(entry.date) == dayStart(now),
      )
      .fold(0, (sum, entry) => sum + entry.amount);
  int get remainingDailyLimit => max(0, dailyLimit - spentToday);
  bool get claimedNoSpendToday => _data.noSpendDays.contains(isoDate(now));
  bool get canClaimNoSpendToday => spentToday == 0 && !claimedNoSpendToday;
  int amountFor(EntryKind kind, Iterable<MoneyEntry> period) => period
      .where((entry) => entry.kind == kind)
      .fold(0, (sum, entry) => sum + entry.amount);

  Future<void> load() async {
    try {
      final saved = await storage.read();
      if (saved != null) {
        _data = KoiniData.fromJson(jsonDecode(saved) as Map<String, dynamic>);
      }
    } catch (error) {
      debugPrint('Koini local storage read: $error');
      _data = KoiniData();
    }
    _pendingBadgeCelebrations.clear();
    notifyListeners();
    if (SupabaseConfig.pendingPasswordRecovery) return;
    await syncFromRemote().timeout(
      const Duration(seconds: 8),
      onTimeout: () => debugPrint('Koini remote sync timed out on startup'),
    );
  }

  Future<void> clearLocalSession() async {
    _syncEpoch++;
    final old = _data;
    _data = KoiniData();
    // The PIN and daily limit live only on this device, so keep them for when
    // the same account signs in again. Another account clears them on sync.
    if (old.ownerUserId != null) {
      _data
        ..ownerUserId = old.ownerUserId
        ..pin = old.pin
        ..pinLockedUntil = old.pinLockedUntil
        ..dailyLimit = old.dailyLimit
        ..pendingPayment = old.pendingPayment;
    }
    _pinFailures = 0;
    _pinLockedUntil = null;
    _pendingBadgeCelebrations.clear();
    await storage.write(jsonEncode(_data.toJson()));
    notifyListeners();
  }

  Future<void> syncFromRemote() async {
    final repo = remote;
    if (repo == null || !repo.isSignedIn) return;
    await _flushPendingToRemote();
    final epoch = _syncEpoch;
    try {
      final snapshot = await repo.fetchFamilySnapshot();
      if (snapshot == null || epoch != _syncEpoch) return;
      if (snapshot.missions.isNotEmpty) {
        _remoteMissions = List.unmodifiable(snapshot.missions);
      }
      final remoteUid = snapshot.userId ?? repo.currentUserId;
      final switchedAccount =
          (remoteUid != null &&
              _data.ownerUserId != null &&
              _data.ownerUserId != remoteUid) ||
          (snapshot.anakId != null &&
              _data.anakId != null &&
              _data.anakId != snapshot.anakId);

      if (snapshot.anakId == null || snapshot.childName == null) {
        if (_data.hasProfile) {
          _data = KoiniData()..ownerUserId = remoteUid;
          _pinFailures = 0;
          _pinLockedUntil = null;
          await storage.write(jsonEncode(_data.toJson()));
        }
        notifyListeners();
        return;
      }
      if (snapshot.anakId != null && snapshot.childName != null) {
        if (switchedAccount) {
          _pinFailures = 0;
          _pinLockedUntil = null;
        }
        final next = switchedAccount
            ? KoiniData()
            : KoiniData.fromJson(_data.toJson());
        next
          ..ownerUserId = remoteUid
          ..anakId = snapshot.anakId
          ..name = snapshot.childName!
          ..age = snapshot.age ?? next.age
          ..tutorialDone = snapshot.tutorialDone ?? next.tutorialDone
          ..remoteStreak = max(next.remoteStreak, snapshot.streakHari ?? 0)
          ..allowance = snapshot.allowance ?? next.allowance
          ..allowancePeriod = snapshot.period ?? next.allowancePeriod
          ..plan = snapshot.plan ?? next.plan;
        if (snapshot.split != null) {
          next.split = Map.of(snapshot.split!);
          if (switchedAccount || (!_data.hasProfile && !hasLocalPin)) {
            final jajanPortion = snapshot.split![Jar.jajan] ?? 10000;
            next.dailyLimit = max(10000, jajanPortion).clamp(1, rupiahLimit);
          }
        }
        // Data that never reached Supabase (offline) must survive the remote replace.
        final unsyncedDreams = switchedAccount
            ? const <Dream>[]
            : [
                for (final d in next.dreams)
                  if (int.tryParse(d.id) == null) d,
              ];
        final unsyncedEntries = switchedAccount
            ? const <MoneyEntry>[]
            : [
                for (final e in next.entries)
                  if (e.pendingSync) e,
              ];
        if (switchedAccount ||
            snapshot.dreams.isNotEmpty ||
            next.dreams.isEmpty) {
          // Supabase has no column for the weekly plan, so keep the one here.
          final plans = {for (final d in next.dreams) d.id: d};
          next.dreams
            ..clear()
            ..addAll([
              for (final d in snapshot.dreams)
                switch (plans[d.id]) {
                  final old? => d.withPlan(old.weekly, deadline: old.deadline),
                  null => d,
                },
            ])
            ..addAll(unsyncedDreams);
        }
        if (switchedAccount ||
            snapshot.entries.isNotEmpty ||
            next.entries.isEmpty) {
          next.entries
            ..clear()
            ..addAll(snapshot.entries)
            ..addAll(unsyncedEntries);
        }
        if (switchedAccount || snapshot.piggyChecks.isNotEmpty) {
          next.piggyChecks
            ..clear()
            ..addAll(snapshot.piggyChecks);
        }
        if (switchedAccount || snapshot.challenges.isNotEmpty) {
          next.challenges
            ..clear()
            ..addAll(snapshot.challenges);
        }
        if (switchedAccount || snapshot.bonuses.isNotEmpty) {
          next.bonuses
            ..clear()
            ..addAll(snapshot.bonuses);
        }
        for (final entry in snapshot.missionScores.entries) {
          next.missionScores[entry.key] = max(
            next.missionScores[entry.key] ?? 0,
            entry.value,
          );
        }
        final wasEmpty = !_data.hasProfile;
        if (epoch != _syncEpoch) return;
        await storage.write(jsonEncode(next.toJson()));
        _data = next;
        if (switchedAccount || wasEmpty) {
          _pendingBadgeCelebrations.clear();
        }
      }
      notifyListeners();
    } catch (error) {
      debugPrint('Koini remote sync: $error');
    }
  }

  static String _hashPin(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static String _newPinRecord(String pin) {
    final random = Random.secure();
    final salt = base64UrlEncode(List.generate(12, (_) => random.nextInt(256)));
    return 'v1:$salt:${_hashPin(pin, salt)}';
  }

  /// Format 'v1:salt:hash'. PIN lama (teks biasa) tetap valid sampai diganti.
  static bool _pinMatches(String record, String pin) {
    if (!record.startsWith('v1:')) return record == pin;
    final parts = record.split(':');
    return parts.length == 3 && _hashPin(pin, parts[1]) == parts[2];
  }

  bool get hasLocalPin => _data.pin.isNotEmpty;

  String? checkPin(String pin) {
    final lockedUntil = _pinLockedUntil ?? _data.pinLockedUntil;
    if (lockedUntil?.isAfter(now) ?? false) {
      return 'Terlalu banyak percobaan. Tunggu satu menit.';
    }
    if (_data.pin.isNotEmpty && _pinMatches(_data.pin, pin)) {
      _pinFailures = 0;
      _pinLockedUntil = null;
      _data.pinLockedUntil = null;
      return null;
    }
    _pinFailures++;
    if (_pinFailures == 5) {
      final until = now.add(const Duration(minutes: 1));
      _pinLockedUntil = until;
      _data.pinLockedUntil = until;
      _pinFailures = 0;
      storage.write(jsonEncode(_data.toJson())).catchError((_) {});
    }
    return 'PIN belum tepat. Coba lagi, ya.';
  }

  Future<String?> setUp({
    required String name,
    required int age,
    required String email,
    required String pin,
    required int allowance,
    required int limit,
    required bool reminders,
    required Map<Jar, int> split,
    String parentName = '',
    AllowancePeriod period = AllowancePeriod.weekly,
  }) async {
    if (_data.hasProfile) return 'Profil sudah dibuat.';
    if (name.trim().isEmpty || age < 6 || age > 12) {
      return 'Periksa nama dan usia.';
    }
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      return 'PIN harus terdiri dari 6 angka.';
    }
    if (!_validAmount(allowance) ||
        !_validAmount(limit) ||
        Jar.values.any((jar) => (split[jar] ?? -1) < 0) ||
        split.values.fold<int>(0, (a, b) => a + b) != allowance) {
      return 'Bagi seluruh uang saku ke tiga toples.';
    }

    final repo = remote;
    int? createdId;
    if (repo != null && repo.isSignedIn) {
      try {
        final effectiveParent = parentName.trim().isNotEmpty
            ? parentName.trim()
            : (email.trim().isEmpty ? 'Ayah/Bunda' : email.trim());
        createdId = await repo.saveOnboarding(
          parentName: effectiveParent,
          childName: name.trim(),
          age: age,
          allowance: allowance,
          period: period,
          split: split,
        );
        if (createdId == null) {
          return 'Gagal menyimpan profil ke server. Periksa koneksi internet dan coba lagi.';
        }
      } catch (e) {
        debugPrint('Koini onboarding remote sync: $e');
        return 'Gagal menyimpan profil ke server. Periksa koneksi internet dan coba lagi.';
      }
    }

    return _change((next) {
      if (next.hasProfile) return 'Profil sudah dibuat.';
      next
        ..ownerUserId = repo?.currentUserId
        ..anakId = createdId
        ..name = name.trim()
        ..age = age
        ..email = email.trim()
        ..pin = _newPinRecord(pin)
        ..pinLockedUntil = null
        ..allowance = allowance
        ..allowancePeriod = period
        ..dailyLimit = limit
        ..reminders = reminders
        ..split = Map.of(split);
      return null;
    });
  }

  static Map<Jar, int> defaultSplit(int amount) => {
    Jar.tabung: amount * 40 ~/ 100,
    Jar.berbagi: amount * 10 ~/ 100,
    Jar.jajan: amount - amount * 40 ~/ 100 - amount * 10 ~/ 100,
  };

  Future<String?> setAllowance(
    int amount,
    int limit,
    Map<Jar, int> split, {
    AllowancePeriod? period,
  }) async {
    final nextPeriod = period ?? _data.allowancePeriod;
    final error = await _change((next) {
      if (!_validAmount(amount) ||
          !_validAmount(limit) ||
          Jar.values.any((jar) => (split[jar] ?? -1) < 0) ||
          split.values.fold<int>(0, (a, b) => a + b) != amount) {
        return 'Bagi seluruh uang saku ke tiga toples.';
      }
      next
        ..allowance = amount
        ..allowancePeriod = nextPeriod
        ..dailyLimit = limit
        ..split = Map.of(split);
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final id = _data.anakId;
    if (repo != null && repo.isSignedIn && id != null) {
      try {
        await repo.saveAllowanceSetting(
          anakId: id,
          allowance: amount,
          period: nextPeriod,
          split: split,
          effectiveDate: now,
        );
      } catch (e) {
        debugPrint('Koini allowance remote sync: $e');
      }
    }
    return null;
  }

  Future<String?> skipAllowanceThisPeriod() => _change((next) {
    if (receivedThisPeriod) {
      return 'Uang saku ${allowancePeriod.currentLabel} sudah tercatat.';
    }
    next.skippedAllowancePeriodStart = _currentPeriodKey;
    return null;
  });

  Future<String?> resumeAllowanceThisPeriod() => _change((next) {
    next.skippedAllowancePeriodStart = null;
    return null;
  });

  Map<Jar, int> _scaledSplit(int targetAmount) {
    if (allowance <= 0 || targetAmount == allowance) {
      return Map.of(split);
    }
    final tabung = (split[Jar.tabung] ?? 0) * targetAmount ~/ allowance;
    final berbagi = (split[Jar.berbagi] ?? 0) * targetAmount ~/ allowance;
    final jajan = targetAmount - tabung - berbagi;
    return {Jar.tabung: tabung, Jar.jajan: jajan, Jar.berbagi: berbagi};
  }

  Future<String?> receiveAllowance({int? customAmount}) async {
    final effectiveAmount = customAmount ?? allowance;
    if (!_validAmount(effectiveAmount)) {
      return 'Nominal uang saku belum valid.';
    }
    final effectiveSplit = _scaledSplit(effectiveAmount);
    final entryNote = customAmount != null && customAmount != allowance
        ? 'Uang saku khusus ${allowancePeriod.label.toLowerCase()}'
        : 'Uang saku ${allowancePeriod.label.toLowerCase()}';
    final entry = MoneyEntry(
      kind: EntryKind.allowance,
      amount: effectiveAmount,
      date: now,
      note: entryNote,
      changes: Map.unmodifiable(effectiveSplit),
    );
    MoneyEntry? allocationEntry;
    Dream? allocatedDream;
    final error = await _change((next) {
      if (receivedThisPeriod) {
        return 'Uang saku ${allowancePeriod.currentLabel} sudah tercatat.';
      }
      final primary = activeDream;
      final tabungPortion = effectiveSplit[Jar.tabung] ?? 0;
      next.skippedAllowancePeriodStart = null;
      next.entries.add(entry);
      if (primary != null && tabungPortion > 0) {
        final rem = remaining(primary);
        final forDream = rem > 0 ? min(tabungPortion, rem) : 0;
        if (forDream > 0) {
          allocationEntry = MoneyEntry(
            kind: EntryKind.save,
            date: now,
            amount: forDream,
            note: 'Tabungan uang saku ke ${primary.name}',
            changes: const {},
            dreamId: primary.id,
          );
          next.entries.add(allocationEntry!);
          allocatedDream = primary;
        }
      }
      return null;
    });
    if (error != null) return error;
    await _syncEntryToRemote(entry);
    if (allocationEntry != null) {
      await _syncEntryToRemote(allocationEntry!);
    }
    if (allocatedDream != null && remaining(allocatedDream!) == 0) {
      await _markDreamAchievedRemote(allocatedDream!);
    }
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> record({
    required EntryKind kind,
    required int amount,
    required String note,
    Jar? source,
    Jar? destination,
    Dream? dream,
    String? category,
    bool overLimit = false,
  }) async {
    MoneyEntry? created;
    final error = await _change((next) {
      if (!_validAmount(amount)) {
        return 'Nominalnya masih kosong atau terlalu besar.';
      }
      final changes = <Jar, int>{};
      switch (kind) {
        case EntryKind.spend:
          if (amount > balance(Jar.jajan)) {
            return 'Uang di toples Jajan tidak cukup.';
          }
          if (!overLimit && amount + spentToday > dailyLimit) {
            return 'Nominal melebihi batas jajan harian.';
          }
          changes[Jar.jajan] = -amount;
        case EntryKind.give:
          if (amount > balance(Jar.berbagi)) {
            return 'Uang di toples Berbagi tidak cukup.';
          }
          changes[Jar.berbagi] = -amount;
        case EntryKind.save:
          if (dream != null &&
              !next.dreams.any((item) => item.id == dream.id)) {
            return 'Impian ini tidak ditemukan.';
          }
          if (dream != null && amount > remaining(dream)) {
            return 'Nominal melebihi sisa target impian.';
          }
          if (source == Jar.tabung) {
            if (dream == null || amount > availableSavings) {
              return 'Tabungan yang belum dibagi tidak cukup.';
            }
          } else if (source != null) {
            if (amount > balance(source)) {
              return 'Uang di toples ${source.label} tidak cukup.';
            }
            changes[source] = -amount;
            changes[Jar.tabung] = amount;
          } else {
            changes[Jar.tabung] = amount;
          }
        case EntryKind.transfer:
          if (source == null || destination == null || source == destination) {
            return 'Pilih dua toples berbeda.';
          }
          final available = source == Jar.tabung
              ? availableSavings
              : balance(source);
          if (amount > available) {
            return 'Uang yang tersedia di toples ${source.label} tidak cukup.';
          }
          changes[source] = -amount;
          changes[destination] = amount;
        case EntryKind.income:
        case EntryKind.bonus:
          if (destination == null) return 'Pilih toples tujuan.';
          changes[destination] = amount;
        case EntryKind.allowance:
        case EntryKind.leftoverTransfer:
        case EntryKind.challengeReward:
        case EntryKind.gift:
        case EntryKind.giftReturn:
          return 'Gunakan halaman penerimaan untuk mencatat ini.';
        case EntryKind.dreamPurchase:
          return 'Gunakan halaman impian untuk mencatat pembelian.';
      }
      created = MoneyEntry(
        kind: kind,
        date: now,
        amount: amount,
        note: note.trim(),
        changes: Map.unmodifiable(changes),
        dreamId: kind == EntryKind.save ? dream?.id : null,
        category: category,
      );
      next.entries.add(created!);
      _study(next);
      return null;
    });
    if (error != null) return error;
    if (created case final entry?) {
      await _syncEntryToRemote(entry);
    }
    if (kind == EntryKind.save && dream != null && remaining(dream) == 0) {
      await _markDreamAchievedRemote(dream);
    }
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> deleteEntry(MoneyEntry target) async {
    MoneyEntry? removed;
    final error = await _change((next) {
      final idx = _findEntryIndex(next.entries, target);
      if (idx < 0) return 'Transaksi tidak ditemukan.';
      removed = next.entries.removeAt(idx);
      final hasNegativeJar = Jar.values.any((jar) => _balanceIn(next, jar) < 0);
      if (hasNegativeJar || _availableSavingsIn(next) < 0) {
        return 'Transaksi ini tidak bisa dihapus karena uangnya sudah dipakai transaksi lain.';
      }
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final ids = removed?.remoteIds ?? const [];
    if (repo != null && repo.isSignedIn && ids.isNotEmpty) {
      try {
        await repo.deleteCatatanRows(catatanIds: ids);
      } catch (e) {
        debugPrint('Koini entry delete remote sync: $e');
      }
    }
    return null;
  }

  Future<String?> updateDream(
    Dream dream, {
    required String name,
    required int target,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || !_validAmount(target)) {
      return 'Isi nama dan harga target yang valid.';
    }
    Dream? updated;
    final error = await _change((next) {
      final idx = next.dreams.indexWhere((d) => d.id == dream.id);
      if (idx < 0) return 'Impian ini tidak ditemukan.';
      if (_isPurchasedIn(next, next.dreams[idx])) {
        return 'Impian yang sudah dibeli tidak dapat diubah.';
      }
      final currentSaved = _savedForIn(next, next.dreams[idx]);
      if (target < currentSaved) {
        return 'Target tidak boleh lebih kecil dari tabungan yang sudah terkumpul.';
      }
      final old = next.dreams[idx];
      updated = Dream(
        id: old.id,
        name: trimmed,
        image: old.image,
        target: target,
        weekly: old.weekly,
        deadline: old.deadline,
      );
      next.dreams[idx] = updated!;
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final dbId = int.tryParse(dream.id);
    if (repo != null && repo.isSignedIn && dbId != null) {
      try {
        await repo.updateDream(impianId: dbId, name: trimmed, target: target);
      } catch (e) {
        debugPrint('Koini dream update sync: $e');
      }
    }
    if (updated != null && remaining(updated!) == 0) {
      await _markDreamAchievedRemote(updated!);
    }
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> deleteDream(Dream dream) async {
    final error = await _change((next) {
      final idx = next.dreams.indexWhere((d) => d.id == dream.id);
      if (idx < 0) return 'Impian ini tidak ditemukan.';
      if (_isPurchasedIn(next, next.dreams[idx])) {
        return 'Impian yang sudah dibeli tidak dapat dihapus.';
      }
      next.dreams.removeAt(idx);
      for (var i = 0; i < next.entries.length; i++) {
        final e = next.entries[i];
        if (e.dreamId == dream.id) {
          next.entries[i] = e.copyWith(clearDream: true);
        }
      }
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final dbId = int.tryParse(dream.id);
    if (repo != null && repo.isSignedIn && dbId != null) {
      try {
        await repo.deleteDream(impianId: dbId);
      } catch (e) {
        debugPrint('Koini dream delete sync: $e');
      }
    }
    return null;
  }

  Future<String?> setPrimaryDream(Dream dream) async {
    final error = await _change((next) {
      final idx = next.dreams.indexWhere((d) => d.id == dream.id);
      if (idx < 0) return 'Impian ini tidak ditemukan.';
      if (_isPurchasedIn(next, next.dreams[idx])) {
        return 'Impian ini sudah dibeli.';
      }
      final item = next.dreams.removeAt(idx);
      next.dreams.insert(0, item);
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final childId = _data.anakId;
    final dbId = int.tryParse(dream.id);
    if (repo != null && repo.isSignedIn && childId != null && dbId != null) {
      try {
        await repo.setPrimaryDream(anakId: childId, impianId: dbId);
      } catch (e) {
        debugPrint('Koini primary dream sync: $e');
      }
    }
    return null;
  }

  Future<String?> purchaseDream(Dream dream) async {
    MoneyEntry? created;
    final error = await _change((next) {
      final idx = next.dreams.indexWhere((d) => d.id == dream.id);
      if (idx < 0) return 'Impian ini tidak ditemukan.';
      final item = next.dreams[idx];
      if (_isPurchasedIn(next, item)) {
        return 'Impian ini sudah ditandai dibeli.';
      }
      final saved = _savedForIn(next, item);
      if (saved < item.target) {
        return 'Tabungan impian belum mencapai 100%.';
      }
      if (_balanceIn(next, Jar.tabung) < saved) {
        return 'Saldo toples Tabung tidak cukup.';
      }
      created = MoneyEntry(
        kind: EntryKind.dreamPurchase,
        date: now,
        amount: saved,
        note: 'Beli impian: ${item.name}',
        changes: {Jar.tabung: -saved},
        dreamId: item.id,
      );
      next.entries.add(created!);
      _study(next);
      return null;
    });
    if (error != null) return error;
    if (created case final entry?) {
      await _syncEntryToRemote(entry);
    }
    await _markDreamAchievedRemote(dream);
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> allocateAvailableSavingsToDream(Dream dream) async {
    final toAllocate = min(availableSavings, remaining(dream));
    if (toAllocate <= 0) {
      return 'Tidak ada tabungan yang perlu dialokasikan.';
    }
    return record(
      kind: EntryKind.save,
      amount: toAllocate,
      note: 'Alokasi tabungan ke ${dream.name}',
      source: Jar.tabung,
      dream: dream,
    );
  }

  Future<String?> recordGift(
    int amount,
    Map<Jar, int> split,
    int held,
    String note,
  ) => _change((next) {
    if (!_validAmount(amount) ||
        held < 0 ||
        split.values.any((value) => value < 0) ||
        split.values.fold<int>(held, (sum, value) => sum + value) != amount) {
      return 'Bagi seluruh uang hadiah terlebih dahulu.';
    }
    next.heldGiftMoney += held;
    next.entries.add(
      MoneyEntry(
        kind: EntryKind.gift,
        date: now,
        amount: amount,
        note: note,
        changes: Map.unmodifiable(split),
      ),
    );
    return null;
  });

  Future<String?> releaseGift(int amount, Jar destination) => _change((next) {
    if (!_validAmount(amount) || amount > next.heldGiftMoney) {
      return 'Nominal melebihi uang yang dititipkan.';
    }
    next.heldGiftMoney -= amount;
    next.entries.add(
      MoneyEntry(
        kind: EntryKind.giftReturn,
        date: now,
        amount: amount,
        note: 'Pengembalian titipan ke ${destination.label}',
        changes: {destination: amount},
      ),
    );
    return null;
  });

  Future<String?> addDream(
    String name,
    int image,
    int target,
    int weekly,
  ) async {
    final isPrimary = _data.dreams.every((dream) => remaining(dream) == 0);
    String localId = '';
    final error = await _change((next) {
      if (image < 0 ||
          image >= dreamArt.length ||
          name.trim().isEmpty ||
          !_validAmount(target) ||
          !_validAmount(weekly)) {
        return 'Isi nama, harga target, dan tabungan mingguan.';
      }
      localId = '${now.microsecondsSinceEpoch}-${next.dreams.length}';
      next.dreams.add(
        Dream(
          id: localId,
          name: name.trim(),
          image: image,
          target: target,
          weekly: weekly,
        ),
      );
      _study(next);
      return null;
    });
    if (error != null) return error;
    await _uploadDream(localId, isPrimary: isPrimary);
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> setDreamPlan(Dream dream, int weekly, {DateTime? deadline}) =>
      _change((next) {
        final index = next.dreams.indexWhere((item) => item.id == dream.id);
        if (index < 0 || !_validAmount(weekly)) {
          return 'Periksa rencana tabungannya.';
        }
        next.dreams[index] = next.dreams[index].withPlan(
          weekly,
          deadline: deadline,
        );
        return null;
      });

  Future<String?> claimNoSpendDay() async {
    final error = await _change((next) {
      if (spentToday > 0) {
        return 'Hari ini sudah ada catatan jajan.';
      }
      final todayKey = isoDate(now);
      if (next.noSpendDays.contains(todayKey)) {
        return 'Status tidak jajan hari ini sudah tercatat.';
      }
      next.noSpendDays.add(todayKey);
      _study(next);
      return null;
    });
    if (error != null) return error;
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> completeQuickQuiz(int correct) async {
    if (correct < 0 || correct > 3) return 'Skor kuis kilat tidak valid.';
    final error = await _change((next) {
      final todayKey = isoDate(now);
      next.quickQuizDays[todayKey] = max(
        next.quickQuizDays[todayKey] ?? 0,
        correct,
      );
      _study(next);
      return null;
    });
    if (error != null) return error;
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> completeMission(String id, int correct) async {
    final error = await _change((next) {
      if (correct < 0 || correct > 5) return 'Skor misi tidak valid.';
      next.missionScores[id] = max(next.missionScores[id] ?? 0, correct);
      _study(next);
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final childId = _data.anakId;
    final mission = catalogMissions.where((item) => item.id == id).firstOrNull;
    if (repo != null &&
        repo.isSignedIn &&
        childId != null &&
        mission?.dbId != null) {
      try {
        await repo.saveMissionProgress(
          anakId: childId,
          misiId: mission!.dbId!,
          correctCount: _data.missionScores[id] ?? correct,
          stars: 3 * (_data.missionScores[id] ?? correct),
          streakHari: streak,
        );
      } catch (e) {
        debugPrint('Koini mission remote sync: $e');
      }
    }
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> recordPiggyBankCheck(int physicalAmount) async {
    if (physicalAmount < 0 || physicalAmount > rupiahLimit) {
      return 'Masukkan jumlah uang tunai yang valid.';
    }
    final check = PiggyBankCheck(
      physicalAmount: physicalAmount,
      recordedAmount: total,
      checkedAt: now,
    );
    final error = await _change((next) {
      next.piggyChecks.insert(0, check);
      _study(next);
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final childId = _data.anakId;
    if (repo != null && repo.isSignedIn && childId != null) {
      try {
        await repo.savePiggyBankCheck(anakId: childId, check: check);
      } catch (e) {
        debugPrint('Koini piggy check remote sync: $e');
      }
    }
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> completeTutorial() async {
    if (_data.tutorialDone) return null;
    final error = await _change((next) {
      next.tutorialDone = true;
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final childId = _data.anakId;
    if (repo != null && repo.isSignedIn && childId != null) {
      try {
        await repo.markTutorialDone(anakId: childId);
      } catch (e) {
        debugPrint('Koini tutorial remote sync: $e');
      }
    }
    return null;
  }

  Future<String?> addChallenge({
    required String title,
    required ChallengeKind kind,
    required String requirement,
    required int reward,
    Dream? dream,
  }) async {
    if (title.trim().isEmpty || requirement.trim().isEmpty) {
      return 'Isi judul dan syarat tantangan terlebih dahulu.';
    }
    if (!_validAmount(reward)) {
      return 'Nominal hadiah harus lebih dari Rp0.';
    }
    final localId =
        'ch-${now.microsecondsSinceEpoch}-${_data.challenges.length}';
    final created = RewardChallenge(
      id: localId,
      title: title.trim(),
      kind: kind,
      requirement: requirement.trim(),
      reward: reward,
      status: ChallengeStatus.active,
      createdAt: now,
      dreamId: dream?.id ?? activeDream?.id,
    );
    final error = await _change((next) {
      next.challenges.insert(0, created);
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final childId = _data.anakId;
    if (repo != null && repo.isSignedIn && childId != null) {
      try {
        final dbId = await repo.insertChallenge(
          anakId: childId,
          challenge: created,
        );
        if (dbId != null) {
          await _change((next) {
            final idx = next.challenges.indexWhere((c) => c.id == localId);
            if (idx >= 0) {
              next.challenges[idx] = next.challenges[idx].copyWith(id: '$dbId');
            }
            return null;
          });
        }
      } catch (e) {
        debugPrint('Koini challenge insert remote sync: ${e.runtimeType}');
      }
    }
    return null;
  }

  Future<String?> markChallengeWaiting(String challengeId) async {
    final error = await _change((next) {
      final idx = next.challenges.indexWhere((c) => c.id == challengeId);
      if (idx < 0) return 'Tantangan tidak ditemukan.';
      if (next.challenges[idx].status != ChallengeStatus.active) {
        return 'Tantangan ini sudah selesai atau menunggu konfirmasi.';
      }
      next.challenges[idx] = next.challenges[idx].copyWith(
        status: ChallengeStatus.waiting,
      );
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final dbId = int.tryParse(challengeId);
    if (repo != null && repo.isSignedIn && dbId != null) {
      try {
        await repo.updateChallengeStatus(
          tantanganId: dbId,
          status: ChallengeStatus.waiting,
        );
      } catch (e) {
        debugPrint('Koini challenge waiting sync: ${e.runtimeType}');
      }
    }
    return null;
  }

  Future<String?> resolveChallenge(
    String challengeId, {
    required bool succeeded,
  }) async {
    final createdEntries = <MoneyEntry>[];
    Dream? creditedDream;
    final targetStatus = succeeded
        ? ChallengeStatus.completed
        : ChallengeStatus.failed;
    final error = await _change((next) {
      final idx = next.challenges.indexWhere((c) => c.id == challengeId);
      if (idx < 0) return 'Tantangan tidak ditemukan.';
      final item = next.challenges[idx];
      if (item.status == ChallengeStatus.completed ||
          item.status == ChallengeStatus.failed) {
        return 'Tantangan ini sudah dikonfirmasi.';
      }
      next.challenges[idx] = item.copyWith(
        status: targetStatus,
        confirmedAt: now,
      );
      if (succeeded) {
        final dreamId = item.dreamId ?? activeDream?.id;
        final targetDream = dreamId == null
            ? null
            : next.dreams.where((d) => d.id == dreamId).firstOrNull;
        creditedDream = targetDream;
        final dreamRem = targetDream == null ? 0 : remaining(targetDream);
        final forDream = dreamRem > 0 ? min(item.reward, dreamRem) : 0;
        final overflow = item.reward - forDream;
        if (forDream > 0) {
          final e = MoneyEntry(
            kind: EntryKind.challengeReward,
            date: now,
            amount: forDream,
            note: 'Hadiah tantangan: ${item.title}',
            changes: {Jar.tabung: forDream},
            dreamId: targetDream!.id,
          );
          createdEntries.add(e);
          next.entries.add(e);
        }
        if (overflow > 0) {
          final e = MoneyEntry(
            kind: EntryKind.challengeReward,
            date: now,
            amount: overflow,
            note: 'Hadiah tantangan: ${item.title}',
            changes: {Jar.tabung: overflow},
          );
          createdEntries.add(e);
          next.entries.add(e);
        }
        _study(next);
      }
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final dbId = int.tryParse(challengeId);
    if (repo != null && repo.isSignedIn && dbId != null) {
      try {
        await repo.updateChallengeStatus(
          tantanganId: dbId,
          status: targetStatus,
          confirmedAt: now,
        );
      } catch (e) {
        debugPrint('Koini challenge resolve sync: ${e.runtimeType}');
      }
    }
    for (final entry in createdEntries) {
      await _syncEntryToRemote(entry);
    }
    if (creditedDream case final dream? when remaining(dream) == 0) {
      await _markDreamAchievedRemote(dream);
    }
    await _syncBadgesToRemote();
    return null;
  }

  Future<String?> addSavingsBonus({
    required int bonusAmount,
    required int minSavings,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    if (!_validAmount(bonusAmount) || !_validAmount(minSavings)) {
      return 'Isi nominal bonus dan minimal tabungan lebih dari Rp0.';
    }
    if (endDate.isBefore(startDate)) {
      return 'Tanggal berakhir tidak boleh sebelum tanggal mulai.';
    }
    final localId = 'bn-${now.microsecondsSinceEpoch}-${_data.bonuses.length}';
    final created = SavingsBonus(
      id: localId,
      bonusAmount: bonusAmount,
      minSavings: minSavings,
      startDate: dayStart(startDate),
      endDate: dayStart(endDate),
      status: BonusStatus.active,
      createdAt: now,
    );
    final error = await _change((next) {
      next.bonuses.insert(0, created);
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final childId = _data.anakId;
    if (repo != null && repo.isSignedIn && childId != null) {
      try {
        final dbId = await repo.insertSavingsBonus(
          anakId: childId,
          bonus: created,
        );
        if (dbId != null) {
          await _change((next) {
            final idx = next.bonuses.indexWhere((b) => b.id == localId);
            if (idx >= 0) {
              next.bonuses[idx] = next.bonuses[idx].copyWith(id: '$dbId');
            }
            return null;
          });
        }
      } catch (e) {
        debugPrint('Koini bonus insert remote sync: ${e.runtimeType}');
      }
    }
    return null;
  }

  Future<String?> resolveSavingsBonus(
    String bonusId, {
    required bool succeeded,
  }) async {
    final createdEntries = <MoneyEntry>[];
    Dream? creditedDream;
    final targetStatus = succeeded ? BonusStatus.completed : BonusStatus.failed;
    final error = await _change((next) {
      final idx = next.bonuses.indexWhere((b) => b.id == bonusId);
      if (idx < 0) return 'Janji bonus tidak ditemukan.';
      final item = next.bonuses[idx];
      if (item.status != BonusStatus.active) {
        return 'Janji bonus ini sudah selesai.';
      }
      if (succeeded && balance(Jar.tabung) < item.minSavings) {
        return 'Saldo Tabung belum mencapai minimal ${rupiah(item.minSavings)}.';
      }
      next.bonuses[idx] = item.copyWith(status: targetStatus);
      if (succeeded) {
        final targetDream = activeDream;
        creditedDream = targetDream;
        final dreamRem = targetDream == null ? 0 : remaining(targetDream);
        final forDream = dreamRem > 0 ? min(item.bonusAmount, dreamRem) : 0;
        final overflow = item.bonusAmount - forDream;
        if (forDream > 0) {
          final e = MoneyEntry(
            kind: EntryKind.bonus,
            date: now,
            amount: forDream,
            note: 'Bonus tabungan (${rupiah(item.minSavings)})',
            changes: {Jar.tabung: forDream},
            dreamId: targetDream!.id,
          );
          createdEntries.add(e);
          next.entries.add(e);
        }
        if (overflow > 0) {
          final e = MoneyEntry(
            kind: EntryKind.bonus,
            date: now,
            amount: overflow,
            note: 'Bonus tabungan (${rupiah(item.minSavings)})',
            changes: {Jar.tabung: overflow},
          );
          createdEntries.add(e);
          next.entries.add(e);
        }
        _study(next);
      }
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    final dbId = int.tryParse(bonusId);
    if (repo != null && repo.isSignedIn && dbId != null) {
      try {
        await repo.updateSavingsBonusStatus(
          bonusId: dbId,
          status: targetStatus,
        );
      } catch (e) {
        debugPrint('Koini bonus resolve sync: ${e.runtimeType}');
      }
    }
    for (final entry in createdEntries) {
      await _syncEntryToRemote(entry);
    }
    if (creditedDream case final dream? when remaining(dream) == 0) {
      await _markDreamAchievedRemote(dream);
    }
    await _syncBadgesToRemote();
    return null;
  }

  int get pendingLeftoverJajan {
    if (!hasProfile) return 0;
    final prev = previousPeriodRange(now, allowancePeriod);
    final endKey = isoDate(prev.end);
    if (_data.lastSweptPeriodEnd == endKey) return 0;
    final alreadyRecorded = _data.entries.any(
      (entry) =>
          entry.kind == EntryKind.leftoverTransfer &&
          isoDate(entry.date) == endKey,
    );
    if (alreadyRecorded) return 0;
    final historicalLeftover = _data.entries
        .where((entry) => !dayStart(entry.date).isAfter(prev.end))
        .fold<int>(0, (sum, entry) => sum + (entry.changes[Jar.jajan] ?? 0));
    final leftover = min(historicalLeftover, balance(Jar.jajan));
    return leftover > 0 ? leftover : 0;
  }

  Future<void> keepLeftoverInJajan() async {
    if (!hasProfile) return;
    final prev = previousPeriodRange(now, allowancePeriod);
    final endKey = isoDate(prev.end);
    await _change((next) {
      next.lastSweptPeriodEnd = endKey;
      return null;
    });
  }

  /// Idempotent leftover-jajan sweep for the just-completed allowance period.
  /// Returns the rupiah amount moved from Jajan to Tabung, or 0 if nothing moved.
  Future<int> sweepLeftoverJajan() async {
    if (!hasProfile) return 0;
    final prev = previousPeriodRange(now, allowancePeriod);
    final endKey = isoDate(prev.end);
    if (_data.lastSweptPeriodEnd == endKey) return 0;
    final alreadyRecorded = _data.entries.any(
      (entry) =>
          entry.kind == EntryKind.leftoverTransfer &&
          isoDate(entry.date) == endKey,
    );
    if (alreadyRecorded) return 0;

    final historicalLeftover = _data.entries
        .where((entry) => !dayStart(entry.date).isAfter(prev.end))
        .fold<int>(0, (sum, entry) => sum + (entry.changes[Jar.jajan] ?? 0));
    final currentJajan = balance(Jar.jajan);
    final leftover = min(historicalLeftover, currentJajan);
    if (leftover <= 0) return 0;

    final sweep = MoneyEntry(
      kind: EntryKind.leftoverTransfer,
      date: prev.end,
      amount: leftover,
      note: 'Sisa jajan ${dateLabel(prev.start)} - ${dateLabel(prev.end)}',
      changes: {Jar.jajan: -leftover, Jar.tabung: leftover},
    );
    var ids = const <int>[];
    final repo = remote;
    final childId = _data.anakId;
    if (repo != null && repo.isSignedIn && childId != null) {
      try {
        // Supabase refuses a second sweep of the same period.
        ids = await repo.insertEntry(anakId: childId, entry: sweep);
      } catch (e) {
        debugPrint('Koini leftover sync: $e');
        // Do not mark the period swept, so it retries later.
        return 0;
      }
    }

    final dream = activeDream;
    final forDream = dream == null ? 0 : min(leftover, remaining(dream));
    final allocation = forDream > 0
        ? MoneyEntry(
            kind: EntryKind.save,
            date: now,
            amount: forDream,
            note: 'Sisa jajan ke ${dream!.name}',
            changes: const {},
            dreamId: dream.id,
          )
        : null;
    final error = await _change((next) {
      next.lastSweptPeriodEnd = endKey;
      next.entries.add(sweep.withRemoteIds(ids));
      if (allocation != null) next.entries.add(allocation);
      return null;
    });
    if (error != null) return 0;
    if (allocation != null) {
      await _syncEntryToRemote(allocation);
      if (remaining(dream!) == 0) await _markDreamAchievedRemote(dream);
    }
    await _syncBadgesToRemote();
    return leftover;
  }

  Future<String?> settings({
    bool? reminders,
    bool? alerts,
    bool? stories,
    int? rating,
  }) => _change((next) {
    next.reminders = reminders ?? next.reminders;
    next.emailAlerts = alerts ?? next.emailAlerts;
    next.stories = stories ?? next.stories;
    next.rating = rating ?? next.rating;
    return null;
  });

  Future<String?> updatePin(String current, String pin) => _change((next) {
    final error = checkPin(current);
    if (error != null) return error;
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      return 'PIN harus terdiri dari 6 angka.';
    }
    next.pin = _newPinRecord(pin);
    return null;
  });

  /// Mengatur ulang PIN lokal setelah orang tua lolos verifikasi akun
  /// atau saat akun lama masuk dari perangkat/browser baru.
  Future<String?> resetPin(String pin) => _change((next) {
    if (!RegExp(r'^\d{6}$').hasMatch(pin)) {
      return 'PIN harus terdiri dari 6 angka.';
    }
    next.pin = _newPinRecord(pin);
    next.pinLockedUntil = null;
    _pinFailures = 0;
    _pinLockedUntil = null;
    return null;
  });

  /// PIN hanya dicek bila diberikan. Layar paket hanya terbuka setelah PIN
  /// area orang tua diverifikasi, jadi tidak perlu meminta PIN lagi.
  Future<String?> activatePlan(
    Plan plan, [
    String? pin,
    bool isSimulation = true,
  ]) async {
    final error = await _change((next) {
      if (pin != null) {
        final pinError = checkPin(pin);
        if (pinError != null) return pinError;
      }
      next.plan = plan;
      return null;
    });
    if (error != null) return error;
    final repo = remote;
    if (repo != null && repo.isSignedIn) {
      try {
        await repo.activatePlan(plan: plan, isSimulation: isSimulation);
        // A paid order is only forgotten once the server knows the plan.
        if (!isSimulation) await _setPendingPayment(null);
      } catch (e) {
        debugPrint('Koini plan remote sync: $e');
      }
    }
    return null;
  }

  Future<MidtransCheckoutSession> createMidtransCheckout(Plan plan) async {
    final repo = remote;
    if (repo == null || !repo.isSignedIn) {
      throw const FormatException(
        'Pembayaran Midtrans Sandbox hanya tersedia saat masuk dengan Supabase.',
      );
    }
    final session = await repo.createMidtransCheckout(plan: plan);
    final error = await _setPendingPayment(session);
    if (error != null) throw FormatException(error);
    return session;
  }

  Future<String?> _setPendingPayment(MidtransCheckoutSession? session) =>
      _change((next) {
        next.pendingPayment = session;
        return null;
      });

  Future<MidtransPaymentStatus> checkMidtransStatus(String orderId) async {
    final repo = remote;
    if (repo == null || !repo.isSignedIn) {
      throw const FormatException('Sesi Supabase tidak aktif.');
    }
    return repo.checkMidtransStatus(orderId: orderId);
  }

  int _findEntryIndex(List<MoneyEntry> list, MoneyEntry target) {
    bool sameIds(List<int> a, List<int> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }

    bool sameChanges(Map<Jar, int> a, Map<Jar, int> b) {
      if (a.length != b.length) return false;
      for (final entry in a.entries) {
        if (b[entry.key] != entry.value) return false;
      }
      return true;
    }

    for (var i = list.length - 1; i >= 0; i--) {
      final entry = list[i];
      if (target.remoteIds.isNotEmpty &&
          entry.remoteIds.isNotEmpty &&
          sameIds(entry.remoteIds, target.remoteIds)) {
        return i;
      }
      if (entry.kind == target.kind &&
          entry.date == target.date &&
          entry.amount == target.amount &&
          entry.note == target.note &&
          entry.dreamId == target.dreamId &&
          entry.category == target.category &&
          sameChanges(entry.changes, target.changes)) {
        return i;
      }
    }
    return -1;
  }

  /// Returns false when Supabase could not be reached; the entry then stays
  /// in local storage as pendingSync and is retried by [syncFromRemote].
  Future<bool> _syncEntryToRemote(MoneyEntry entry) async {
    final repo = remote;
    final id = _data.anakId;
    if (repo == null || !repo.isSignedIn || id == null) return true;
    var ids = const <int>[];
    var sent = true;
    try {
      ids = await repo.insertEntry(anakId: id, entry: entry);
    } catch (e) {
      debugPrint('Koini entry remote sync: $e');
      sent = false;
    }
    if (sent && ids.isEmpty && !entry.pendingSync) return true;
    await _change((next) {
      final idx = _findEntryIndex(next.entries, entry);
      if (idx >= 0) {
        next.entries[idx] = sent
            ? next.entries[idx].withRemoteIds(ids)
            : next.entries[idx].copyWith(pendingSync: true);
      }
      return null;
    });
    return sent;
  }

  /// Sends a dream created on this phone to Supabase and swaps its local id
  /// for the database id. A dream whose id is not a number never reached Supabase.
  Future<bool> _uploadDream(String localId, {required bool isPrimary}) async {
    final repo = remote;
    final childId = _data.anakId;
    final dream = _data.dreams.where((d) => d.id == localId).firstOrNull;
    if (repo == null || !repo.isSignedIn || childId == null || dream == null) {
      return false;
    }
    try {
      final dbDreamId = await repo.insertDream(
        anakId: childId,
        name: dream.name,
        imageIndex: dream.image,
        target: dream.target,
        isPrimary: isPrimary,
      );
      if (dbDreamId == null) return false;
      final remoteId = '$dbDreamId';
      await _change((next) {
        final idx = next.dreams.indexWhere((d) => d.id == localId);
        if (idx >= 0) {
          final old = next.dreams[idx];
          next.dreams[idx] = Dream(
            id: remoteId,
            name: old.name,
            image: old.image,
            target: old.target,
            weekly: old.weekly,
            deadline: old.deadline,
          );
        }
        for (var i = 0; i < next.entries.length; i++) {
          if (next.entries[i].dreamId == localId) {
            next.entries[i] = next.entries[i].copyWith(dreamId: remoteId);
          }
        }
        return null;
      });
      return true;
    } catch (e) {
      debugPrint('Koini dream remote sync: $e');
      return false;
    }
  }

  /// Retries dreams and entries saved while offline. Dreams go first so the
  /// entries that point at them get the database id.
  // shortcut: if Supabase saved a row but the reply was lost, the retry adds it
  // twice; upgrade to a client-generated id column if that shows up in beta.
  Future<void> _flushPendingToRemote() async {
    for (final dream in [..._data.dreams]) {
      if (int.tryParse(dream.id) != null) continue;
      final isPrimary = _data.dreams.first.id == dream.id;
      if (!await _uploadDream(dream.id, isPrimary: isPrimary)) return;
    }
    for (var i = 0; i < _data.entries.length; i++) {
      final entry = _data.entries[i];
      if (entry.pendingSync && !await _syncEntryToRemote(entry)) return;
    }
  }

  Future<void> _markDreamAchievedRemote(Dream dream) async {
    final repo = remote;
    final impianId = int.tryParse(dream.id);
    if (repo == null || !repo.isSignedIn || impianId == null) return;
    try {
      await repo.markDreamAchieved(impianId: impianId);
    } catch (e) {
      debugPrint('Koini dream achieved sync: $e');
    }
  }

  Future<void> _syncBadgesToRemote() async {
    final repo = remote;
    final childId = _data.anakId;
    if (repo == null || !repo.isSignedIn || childId == null) return;
    final earnedNames = [
      for (final badge in badges(this))
        if (badge.earned) badge.name,
    ];
    if (earnedNames.isEmpty) return;
    try {
      await repo.syncUnlockedBadges(anakId: childId, badgeNames: earnedNames);
    } catch (e) {
      debugPrint('Koini badges remote sync: $e');
    }
  }

  bool _validAmount(int amount) => amount > 0 && amount <= rupiahLimit;

  String _dayKey(DateTime day) => dayStart(day).toIso8601String();
  void _study(KoiniData data) => data.studyDays.add(_dayKey(now));

  Future<String?> _change(String? Function(KoiniData) update) async {
    if (_saving) return 'Koini sedang menyimpan. Coba lagi sebentar.';
    _saving = true;
    try {
      final beforeEarned = _data.hasProfile
          ? {
              for (final badge in badges(this))
                if (badge.earned) badge.name,
            }
          : null;
      final next = KoiniData.fromJson(_data.toJson());
      final error = update(next);
      if (error != null) return error;
      _syncEpoch++;
      await storage.write(jsonEncode(next.toJson()));
      _data = next;
      if (beforeEarned != null) {
        for (final badge in badges(this)) {
          if (badge.earned &&
              !beforeEarned.contains(badge.name) &&
              !_pendingBadgeCelebrations.any((b) => b.name == badge.name)) {
            _pendingBadgeCelebrations.add(badge);
          }
        }
      }
      notifyListeners();
      return null;
    } catch (error) {
      debugPrint('Koini storage: ${error.runtimeType}');
      return 'Perubahan belum tersimpan. Coba lagi, ya.';
    } finally {
      _saving = false;
    }
  }
}
