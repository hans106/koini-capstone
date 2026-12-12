import 'package:flutter/foundation.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/models/mission.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RemoteSnapshot {
  const RemoteSnapshot({
    required this.missions,
    this.userId,
    this.anakId,
    this.childName,
    this.age,
    this.tutorialDone,
    this.streakHari,
    this.allowance,
    this.period,
    this.split,
    this.plan,
    this.dreams = const [],
    this.entries = const [],
    this.piggyChecks = const [],
    this.challenges = const [],
    this.bonuses = const [],
    this.missionScores = const {},
  });

  final List<Mission> missions;
  final String? userId;
  final int? anakId;
  final String? childName;
  final int? age;
  final bool? tutorialDone;
  final int? streakHari;
  final int? allowance;
  final AllowancePeriod? period;
  final Map<Jar, int>? split;
  final Plan? plan;
  final List<Dream> dreams;
  final List<MoneyEntry> entries;
  final List<PiggyBankCheck> piggyChecks;
  final List<RewardChallenge> challenges;
  final List<SavingsBonus> bonuses;
  final Map<String, int> missionScores;
}

class MidtransCheckoutSession {
  const MidtransCheckoutSession({
    required this.orderId,
    required this.redirectUrl,
    required this.amount,
    required this.plan,
  });

  final String orderId;
  final String redirectUrl;
  final int amount;
  final Plan plan;
}

class MidtransPaymentStatus {
  const MidtransPaymentStatus({
    required this.paid,
    required this.transactionStatus,
    required this.message,
  });

  final bool paid;
  final String transactionStatus;
  final String message;
}

abstract interface class KoiniRemoteRepository {
  bool get isSignedIn;
  String? get currentUserId;

  Future<List<Mission>> fetchMissions();
  Future<RemoteSnapshot?> fetchFamilySnapshot();

  Future<int?> saveOnboarding({
    required String parentName,
    required String childName,
    required int age,
    required int allowance,
    required AllowancePeriod period,
    required Map<Jar, int> split,
  });

  Future<void> saveAllowanceSetting({
    required int anakId,
    required int allowance,
    required AllowancePeriod period,
    required Map<Jar, int> split,
    required DateTime effectiveDate,
  });

  Future<int?> insertDream({
    required int anakId,
    required String name,
    required int imageIndex,
    required int target,
    required bool isPrimary,
  });

  Future<void> markDreamAchieved({required int impianId});

  Future<void> updateDream({
    required int impianId,
    required String name,
    required int target,
  });

  Future<void> deleteDream({required int impianId});

  Future<void> setPrimaryDream({required int anakId, required int impianId});

  Future<List<int>> insertEntry({
    required int anakId,
    required MoneyEntry entry,
  });

  Future<void> deleteCatatanRows({required List<int> catatanIds});

  Future<void> syncUnlockedBadges({
    required int anakId,
    required List<String> badgeNames,
  });

  Future<void> savePiggyBankCheck({
    required int anakId,
    required PiggyBankCheck check,
  });

  Future<void> saveMissionProgress({
    required int anakId,
    required int misiId,
    required int correctCount,
    required int stars,
    required int streakHari,
  });

  Future<void> markTutorialDone({required int anakId});

  Future<void> activatePlan({required Plan plan, bool isSimulation = true});

  Future<int?> insertChallenge({
    required int anakId,
    required RewardChallenge challenge,
  });

  Future<void> updateChallengeStatus({
    required int tantanganId,
    required ChallengeStatus status,
    DateTime? confirmedAt,
  });

  Future<int?> insertSavingsBonus({
    required int anakId,
    required SavingsBonus bonus,
  });

  Future<void> updateSavingsBonusStatus({
    required int bonusId,
    required BonusStatus status,
  });

  Future<int?> runSisaJajan({
    required int anakId,
    required DateTime periodStart,
    required DateTime periodEnd,
  });

  Future<MidtransCheckoutSession> createMidtransCheckout({required Plan plan});

  Future<MidtransPaymentStatus> checkMidtransStatus({required String orderId});
}

/// Talks directly to Supabase Postgres (14 ERD tables + `sisa_jajan` RPC) under RLS.
final class SupabaseKoiniRepository implements KoiniRemoteRepository {
  SupabaseKoiniRepository(this._client);

  final SupabaseClient _client;

  String? get _uid => _client.auth.currentUser?.id;

  @override
  bool get isSignedIn => _uid != null;

  @override
  String? get currentUserId => _uid;

  @override
  Future<List<Mission>> fetchMissions() async {
    if (!isSignedIn) return const [];
    final rawMissions = await _client
        .from('misi')
        .select('misi_id, topik, level, judul')
        .order('misi_id', ascending: true);
    final rawQuestions = await _client
        .from('soal')
        .select(
          'soal_id, misi_id, cerita, opsi_a, opsi_b, opsi_c, opsi_d, jawaban, penjelasan_benar, penjelasan_salah, sumber',
        )
        .order('soal_id', ascending: true);

    final byMission = <int, List<Question>>{};
    for (final row in rawQuestions) {
      final misiId = (row['misi_id'] as num).toInt();
      final answerChar = (row['jawaban'] as String).toLowerCase();
      final correctIndex = switch (answerChar) {
        'a' => 0,
        'b' => 1,
        'c' => 2,
        _ => 3,
      };
      byMission
          .putIfAbsent(misiId, () => [])
          .add(
            Question(
              row['cerita'] as String,
              [
                row['opsi_a'] as String,
                row['opsi_b'] as String,
                row['opsi_c'] as String,
                row['opsi_d'] as String,
              ],
              correctIndex,
              row['penjelasan_benar'] as String,
              wrongExplanation: row['penjelasan_salah'] as String?,
              source: (row['sumber'] as String?) ?? '',
            ),
          );
    }

    final result = <Mission>[];
    for (final row in rawMissions) {
      final misiId = (row['misi_id'] as num).toInt();
      final questions = byMission[misiId] ?? const <Question>[];
      if (questions.isEmpty) continue;
      final topik = row['topik'] as String;
      final level = (row['level'] as num).toInt();
      result.add(
        Mission(
          '${topik}_$level',
          row['judul'] as String,
          questions,
          dbId: misiId,
          topic: topik,
          level: level,
        ),
      );
    }
    return result;
  }

  @override
  Future<RemoteSnapshot?> fetchFamilySnapshot() async {
    final uid = _uid;
    if (uid == null) return null;

    final loadedMissions = await fetchMissions();
    final anakRows = await _client
        .from('anak')
        .select('anak_id, nama_panggilan, usia, tutorial_selesai, streak_hari')
        .eq('orang_tua_id', uid)
        .order('anak_id', ascending: true)
        .limit(1);

    if (anakRows.isEmpty) {
      return RemoteSnapshot(missions: loadedMissions, userId: uid);
    }

    final anak = anakRows.first;
    final anakId = (anak['anak_id'] as num).toInt();

    final settingRows = await _client
        .from('pengaturan_uang_saku')
        .select('nominal, periode, porsi_tabung, porsi_jajan, porsi_berbagi')
        .eq('anak_id', anakId)
        .order('berlaku_mulai', ascending: false)
        .order('pengaturan_id', ascending: false)
        .limit(1);

    int? allowance;
    AllowancePeriod? period;
    Map<Jar, int>? split;
    if (settingRows.isNotEmpty) {
      final s = settingRows.first;
      allowance = (s['nominal'] as num).toInt();
      period = AllowancePeriod.fromDb(s['periode'] as String?);
      split = {
        Jar.tabung: (s['porsi_tabung'] as num).toInt(),
        Jar.jajan: (s['porsi_jajan'] as num).toInt(),
        Jar.berbagi: (s['porsi_berbagi'] as num).toInt(),
      };
    }

    final planRows = await _client
        .from('langganan')
        .select('paket, berakhir')
        .eq('orang_tua_id', uid)
        .eq('status', 'aktif')
        .order('langganan_id', ascending: false)
        .limit(1);
    final today = dayStart(DateTime.now());
    Plan plan = Plan.free;
    if (planRows.isNotEmpty) {
      final rawEnd = planRows.first['berakhir'] as String?;
      final endDate = rawEnd == null ? null : DateTime.tryParse(rawEnd);
      final isExpired = endDate != null && dayStart(endDate).isBefore(today);
      if (!isExpired) {
        plan = switch (planRows.first['paket'] as String?) {
          'bulanan' => Plan.monthly,
          'tahunan' => Plan.yearly,
          _ => Plan.free,
        };
      }
    }

    final dreamRows = await _client
        .from('impian')
        .select('impian_id, nama, gambar, target_harga')
        .eq('anak_id', anakId)
        .neq('status', 'batal')
        .order('is_utama', ascending: false)
        .order('impian_id', ascending: true);
    final dreams = [
      for (final row in dreamRows)
        Dream(
          id: '${(row['impian_id'] as num).toInt()}',
          name: row['nama'] as String,
          image: _imageIndexFromDb(row['gambar'] as String?),
          target: (row['target_harga'] as num).toInt(),
          weekly: (split?[Jar.tabung] ?? 10000).clamp(5000, rupiahLimit),
        ),
    ];

    final entryRows = <Map<String, dynamic>>[];
    const pageSize = 1000;
    for (var offset = 0; ; offset += pageSize) {
      final page = await _client
          .from('catatan')
          .select(
            'catatan_id, impian_id, toples, jenis, kategori, nominal, keterangan, tanggal',
          )
          .eq('anak_id', anakId)
          .order('tanggal', ascending: true)
          .order('catatan_id', ascending: true)
          .range(offset, offset + pageSize - 1);
      entryRows.addAll(page);
      if (page.length < pageSize) break;
    }
    final entries = _entriesFromRows(entryRows);

    final checkRows = await _client
        .from('cek_celengan')
        .select('jumlah_fisik, jumlah_catatan, created_at')
        .eq('anak_id', anakId)
        .order('created_at', ascending: false)
        .limit(20);
    final checks = [
      for (final row in checkRows)
        PiggyBankCheck(
          physicalAmount: (row['jumlah_fisik'] as num).toInt(),
          recordedAmount: (row['jumlah_catatan'] as num).toInt(),
          checkedAt: DateTime.parse(row['created_at'] as String).toLocal(),
        ),
    ];

    final challengeRows = await _client
        .from('tantangan_hadiah')
        .select(
          'tantangan_id, impian_id, judul, jenis, syarat, hadiah, status, dikonfirmasi_pada, created_at',
        )
        .eq('anak_id', anakId)
        .order('created_at', ascending: false);
    final challenges = [
      for (final row in challengeRows)
        RewardChallenge(
          id: '${(row['tantangan_id'] as num).toInt()}',
          title: row['judul'] as String,
          kind: ChallengeKind.fromDb(row['jenis'] as String?),
          requirement: row['syarat'] as String,
          reward: (row['hadiah'] as num).toInt(),
          status: ChallengeStatus.fromDb(row['status'] as String?),
          createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
          dreamId: row['impian_id'] == null
              ? null
              : '${(row['impian_id'] as num).toInt()}',
          confirmedAt: row['dikonfirmasi_pada'] == null
              ? null
              : DateTime.parse(row['dikonfirmasi_pada'] as String).toLocal(),
        ),
    ];

    final bonusRows = await _client
        .from('bonus_tabungan')
        .select(
          'bonus_id, nominal_bonus, minimal_tabungan, mulai, berakhir, status, created_at',
        )
        .eq('anak_id', anakId)
        .order('created_at', ascending: false);
    final bonuses = [
      for (final row in bonusRows)
        SavingsBonus(
          id: '${(row['bonus_id'] as num).toInt()}',
          bonusAmount: (row['nominal_bonus'] as num).toInt(),
          minSavings: (row['minimal_tabungan'] as num).toInt(),
          startDate: DateTime.parse(row['mulai'] as String),
          endDate: DateTime.parse(row['berakhir'] as String),
          status: BonusStatus.fromDb(row['status'] as String?),
          createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
        ),
    ];

    final missionIdByDbId = {
      for (final m in loadedMissions)
        if (m.dbId != null) m.dbId!: m.id,
    };
    final progressRows = await _client
        .from('progres_misi')
        .select('misi_id, jumlah_benar')
        .eq('anak_id', anakId);
    final scores = <String, int>{};
    for (final row in progressRows) {
      final dbId = (row['misi_id'] as num).toInt();
      final key = missionIdByDbId[dbId];
      if (key != null) {
        scores[key] = (row['jumlah_benar'] as num).toInt();
      }
    }

    return RemoteSnapshot(
      missions: loadedMissions,
      userId: uid,
      anakId: anakId,
      childName: anak['nama_panggilan'] as String,
      age: (anak['usia'] as num).toInt(),
      tutorialDone: anak['tutorial_selesai'] as bool? ?? false,
      streakHari: (anak['streak_hari'] as num?)?.toInt() ?? 0,
      allowance: allowance,
      period: period,
      split: split,
      plan: plan,
      dreams: dreams,
      entries: entries,
      piggyChecks: checks,
      challenges: challenges,
      bonuses: bonuses,
      missionScores: scores,
    );
  }

  @override
  Future<int?> saveOnboarding({
    required String parentName,
    required String childName,
    required int age,
    required int allowance,
    required AllowancePeriod period,
    required Map<Jar, int> split,
  }) async {
    final uid = _uid;
    if (uid == null) return null;

    final safeParent = _clip(
      parentName.trim().isEmpty ? 'Ayah/Bunda' : parentName.trim(),
      100,
    );
    final safeChild = _clip(childName.trim(), 50);
    await _client.from('orang_tua').upsert({
      'orang_tua_id': uid,
      'nama': safeParent,
      'pin_diatur': true,
      'persetujuan_data_pada': DateTime.now().toUtc().toIso8601String(),
    });

    final existingAnak = await _client
        .from('anak')
        .select('anak_id')
        .eq('orang_tua_id', uid)
        .limit(1);

    final int anakId;
    if (existingAnak.isNotEmpty) {
      anakId = (existingAnak.first['anak_id'] as num).toInt();
      await _client
          .from('anak')
          .update({'nama_panggilan': safeChild, 'usia': age})
          .eq('anak_id', anakId);
    } else {
      final inserted = await _client
          .from('anak')
          .insert({
            'orang_tua_id': uid,
            'nama_panggilan': safeChild,
            'usia': age,
          })
          .select('anak_id')
          .single();
      anakId = (inserted['anak_id'] as num).toInt();
    }

    await saveAllowanceSetting(
      anakId: anakId,
      allowance: allowance,
      period: period,
      split: split,
      effectiveDate: DateTime.now(),
    );

    final existingPlan = await _client
        .from('langganan')
        .select('langganan_id')
        .eq('orang_tua_id', uid)
        .limit(1);
    if (existingPlan.isEmpty) {
      await _client.from('langganan').insert({
        'orang_tua_id': uid,
        'paket': 'gratis',
        'harga': 0,
        'mulai': isoDate(DateTime.now()),
        'status': 'aktif',
        'is_simulasi': true,
      });
    }

    return anakId;
  }

  @override
  Future<void> saveAllowanceSetting({
    required int anakId,
    required int allowance,
    required AllowancePeriod period,
    required Map<Jar, int> split,
    required DateTime effectiveDate,
  }) async {
    if (!isSignedIn) return;
    await _client.from('pengaturan_uang_saku').insert({
      'anak_id': anakId,
      'nominal': allowance,
      'periode': period.dbValue,
      'porsi_tabung': split[Jar.tabung] ?? 0,
      'porsi_jajan': split[Jar.jajan] ?? 0,
      'porsi_berbagi': split[Jar.berbagi] ?? 0,
      'berlaku_mulai': isoDate(effectiveDate),
    });
  }

  @override
  Future<int?> insertDream({
    required int anakId,
    required String name,
    required int imageIndex,
    required int target,
    required bool isPrimary,
  }) async {
    if (!isSignedIn) return null;
    final inserted = await _client
        .from('impian')
        .insert({
          'anak_id': anakId,
          'nama': _clip(name.trim(), 100),
          'gambar': 'dream_${imageIndex.clamp(0, 5)}',
          'target_harga': target,
          'is_utama': isPrimary,
          'status': 'aktif',
        })
        .select('impian_id')
        .single();
    return (inserted['impian_id'] as num).toInt();
  }

  @override
  Future<void> markDreamAchieved({required int impianId}) async {
    if (!isSignedIn) return;
    await _client
        .from('impian')
        .update({
          'status': 'tercapai',
          'tercapai_pada': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('impian_id', impianId);
  }

  @override
  Future<void> updateDream({
    required int impianId,
    required String name,
    required int target,
  }) async {
    if (!isSignedIn) return;
    await _client
        .from('impian')
        .update({'nama': _clip(name.trim(), 100), 'target_harga': target})
        .eq('impian_id', impianId);
  }

  @override
  Future<void> deleteDream({required int impianId}) async {
    if (!isSignedIn) return;
    await _client.from('impian').delete().eq('impian_id', impianId);
  }

  @override
  Future<void> setPrimaryDream({
    required int anakId,
    required int impianId,
  }) async {
    if (!isSignedIn) return;
    await _client
        .from('impian')
        .update({'is_utama': false})
        .eq('anak_id', anakId)
        .eq('status', 'aktif');
    await _client
        .from('impian')
        .update({'is_utama': true})
        .eq('impian_id', impianId);
  }

  @override
  Future<List<int>> insertEntry({
    required int anakId,
    required MoneyEntry entry,
  }) async {
    if (!isSignedIn) return const [];
    final rows = <Map<String, dynamic>>[];
    final impianId = int.tryParse(entry.dreamId ?? '');
    final dateText = isoDate(entry.date);
    final keterangan = entry.note.length > 100
        ? entry.note.substring(0, 100)
        : entry.note;

    for (final change in entry.changes.entries) {
      if (change.value == 0) continue;
      final isIncome = change.value > 0;
      final linkDream =
          change.key == Jar.tabung &&
          (isIncome || entry.kind == EntryKind.dreamPurchase);
      rows.add({
        'anak_id': anakId,
        'impian_id': linkDream ? impianId : null,
        'toples': change.key.name,
        'jenis': isIncome ? 'masuk' : 'keluar',
        'kategori': _kategoriFor(entry.kind),
        'nominal': change.value.abs(),
        'keterangan': keterangan,
        'tanggal': dateText,
      });
    }
    if (rows.isEmpty &&
        entry.kind == EntryKind.save &&
        impianId != null &&
        entry.amount > 0) {
      final label = keterangan.isEmpty ? 'Alokasi ke impian' : keterangan;
      rows.addAll([
        {
          'anak_id': anakId,
          'impian_id': null,
          'toples': 'tabung',
          'jenis': 'keluar',
          'kategori': 'lainnya',
          'nominal': entry.amount,
          'keterangan': label,
          'tanggal': dateText,
        },
        {
          'anak_id': anakId,
          'impian_id': impianId,
          'toples': 'tabung',
          'jenis': 'masuk',
          'kategori': 'lainnya',
          'nominal': entry.amount,
          'keterangan': label,
          'tanggal': dateText,
        },
      ]);
    }
    if (rows.isEmpty) return const [];
    final inserted = await _client
        .from('catatan')
        .insert(rows)
        .select('catatan_id');
    return [for (final row in inserted) (row['catatan_id'] as num).toInt()];
  }

  @override
  Future<void> deleteCatatanRows({required List<int> catatanIds}) async {
    if (!isSignedIn || catatanIds.isEmpty) return;
    await _client.from('catatan').delete().inFilter('catatan_id', catatanIds);
  }

  @override
  Future<void> syncUnlockedBadges({
    required int anakId,
    required List<String> badgeNames,
  }) async {
    if (!isSignedIn || badgeNames.isEmpty) return;
    final allBadges = await _client.from('lencana').select('lencana_id, nama');
    final idByName = <String, int>{
      for (final row in allBadges)
        row['nama'] as String: (row['lencana_id'] as num).toInt(),
    };
    final targetIds = <int>{for (final name in badgeNames) ?idByName[name]};
    if (targetIds.isEmpty) return;

    await _client
        .from('lencana_anak')
        .upsert(
          [
            for (final lencanaId in targetIds)
              {'anak_id': anakId, 'lencana_id': lencanaId},
          ],
          onConflict: 'anak_id,lencana_id',
          ignoreDuplicates: true,
        );
  }

  @override
  Future<void> savePiggyBankCheck({
    required int anakId,
    required PiggyBankCheck check,
  }) async {
    if (!isSignedIn) return;
    await _client.from('cek_celengan').insert({
      'anak_id': anakId,
      'jumlah_fisik': check.physicalAmount,
      'jumlah_catatan': check.recordedAmount,
      'selisih': check.difference,
    });
  }

  @override
  Future<void> saveMissionProgress({
    required int anakId,
    required int misiId,
    required int correctCount,
    required int stars,
    required int streakHari,
  }) async {
    if (!isSignedIn) return;
    final existing = await _client
        .from('progres_misi')
        .select('jumlah_benar, bintang')
        .eq('anak_id', anakId)
        .eq('misi_id', misiId)
        .limit(1);
    final bestCorrect = existing.isEmpty
        ? correctCount
        : (existing.first['jumlah_benar'] as num).toInt() > correctCount
        ? (existing.first['jumlah_benar'] as num).toInt()
        : correctCount;
    final bestStars = existing.isEmpty
        ? stars
        : (existing.first['bintang'] as num).toInt() > stars
        ? (existing.first['bintang'] as num).toInt()
        : stars;
    await _client.from('progres_misi').upsert({
      'anak_id': anakId,
      'misi_id': misiId,
      'jumlah_benar': bestCorrect,
      'bintang': bestStars,
      'selesai_pada': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'anak_id,misi_id');
    await _client
        .from('anak')
        .update({'streak_hari': streakHari})
        .eq('anak_id', anakId);
  }

  @override
  Future<void> markTutorialDone({required int anakId}) async {
    if (!isSignedIn) return;
    await _client
        .from('anak')
        .update({'tutorial_selesai': true})
        .eq('anak_id', anakId);
  }

  @override
  Future<void> activatePlan({
    required Plan plan,
    bool isSimulation = true,
  }) async {
    final uid = _uid;
    if (uid == null) return;
    final now = DateTime.now();
    final (paket, harga, end) = switch (plan) {
      Plan.free => ('gratis', 0, null),
      Plan.monthly => (
        'bulanan',
        5000,
        isoDate(DateTime(now.year, now.month + 1, now.day)),
      ),
      Plan.yearly => (
        'tahunan',
        50000,
        isoDate(DateTime(now.year + 1, now.month, now.day)),
      ),
    };
    await _client
        .from('langganan')
        .update({'status': 'berakhir'})
        .eq('orang_tua_id', uid)
        .eq('status', 'aktif');
    await _client.from('langganan').insert({
      'orang_tua_id': uid,
      'paket': paket,
      'harga': harga,
      'mulai': isoDate(now),
      'berakhir': end,
      'status': 'aktif',
      'is_simulasi': isSimulation,
    });
  }

  @override
  Future<int?> insertChallenge({
    required int anakId,
    required RewardChallenge challenge,
  }) async {
    if (!isSignedIn) return null;
    final inserted = await _client
        .from('tantangan_hadiah')
        .insert({
          'anak_id': anakId,
          'impian_id': int.tryParse(challenge.dreamId ?? ''),
          'judul': _clip(challenge.title.trim(), 100),
          'jenis': challenge.kind.dbValue,
          'syarat': _clip(challenge.requirement.trim(), 150),
          'hadiah': challenge.reward,
          'status': challenge.status.dbValue,
        })
        .select('tantangan_id')
        .single();
    return (inserted['tantangan_id'] as num).toInt();
  }

  @override
  Future<void> updateChallengeStatus({
    required int tantanganId,
    required ChallengeStatus status,
    DateTime? confirmedAt,
  }) async {
    if (!isSignedIn) return;
    await _client
        .from('tantangan_hadiah')
        .update({
          'status': status.dbValue,
          if (confirmedAt != null)
            'dikonfirmasi_pada': confirmedAt.toUtc().toIso8601String(),
        })
        .eq('tantangan_id', tantanganId);
  }

  @override
  Future<int?> insertSavingsBonus({
    required int anakId,
    required SavingsBonus bonus,
  }) async {
    if (!isSignedIn) return null;
    final inserted = await _client
        .from('bonus_tabungan')
        .insert({
          'anak_id': anakId,
          'nominal_bonus': bonus.bonusAmount,
          'minimal_tabungan': bonus.minSavings,
          'mulai': isoDate(bonus.startDate),
          'berakhir': isoDate(bonus.endDate),
          'status': bonus.status.dbValue,
        })
        .select('bonus_id')
        .single();
    return (inserted['bonus_id'] as num).toInt();
  }

  @override
  Future<void> updateSavingsBonusStatus({
    required int bonusId,
    required BonusStatus status,
  }) async {
    if (!isSignedIn) return;
    await _client
        .from('bonus_tabungan')
        .update({'status': status.dbValue})
        .eq('bonus_id', bonusId);
  }

  @override
  Future<int?> runSisaJajan({
    required int anakId,
    required DateTime periodStart,
    required DateTime periodEnd,
  }) async {
    if (!isSignedIn) return null;
    try {
      final result = await _client.rpc<Object?>(
        'sisa_jajan',
        params: {
          'p_anak_id': anakId,
          'p_periode_mulai': isoDate(periodStart),
          'p_periode_selesai': isoDate(periodEnd),
        },
      );
      if (result is num) return result.toInt();
      return 0;
    } catch (error) {
      debugPrint('Koini sisa_jajan RPC: $error');
      return null;
    }
  }

  @override
  Future<MidtransCheckoutSession> createMidtransCheckout({
    required Plan plan,
  }) async {
    if (!isSignedIn) {
      throw const FormatException(
        'Masuk dengan akun orang tua terlebih dahulu.',
      );
    }
    final planKey = switch (plan) {
      Plan.monthly => 'bulanan',
      Plan.yearly => 'tahunan',
      Plan.free => throw const FormatException(
        'Paket Gratis tidak memerlukan pembayaran.',
      ),
    };
    try {
      final response = await _client.functions.invoke(
        'midtrans-checkout',
        body: {'action': 'create', 'plan': planKey},
      );
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      if (response.status >= 400 || data['redirect_url'] is! String) {
        throw FormatException(
          (data['error'] as String?) ??
              'Gagal memulai pembayaran Midtrans Sandbox.',
        );
      }
      return MidtransCheckoutSession(
        orderId: data['order_id'] as String,
        redirectUrl: data['redirect_url'] as String,
        amount:
            (data['gross_amount'] as num?)?.toInt() ??
            (plan == Plan.yearly ? 50000 : 5000),
        plan: plan,
      );
    } on FunctionException catch (error) {
      final details = error.details;
      final message = details is Map && details['error'] is String
          ? details['error'] as String
          : 'Layanan Midtrans Sandbox belum siap. Periksa koneksi internet lalu coba lagi.';
      throw FormatException(message);
    }
  }

  @override
  Future<MidtransPaymentStatus> checkMidtransStatus({
    required String orderId,
  }) async {
    if (!isSignedIn) {
      throw const FormatException('Sesi login tidak ditemukan.');
    }
    try {
      final response = await _client.functions.invoke(
        'midtrans-checkout',
        body: {'action': 'status', 'order_id': orderId},
      );
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      if (response.status >= 400) {
        throw FormatException(
          (data['error'] as String?) ?? 'Gagal memeriksa status Midtrans.',
        );
      }
      return MidtransPaymentStatus(
        paid: data['paid'] == true,
        transactionStatus: (data['transaction_status'] as String?) ?? 'pending',
        message:
            (data['message'] as String?) ?? 'Menunggu konfirmasi Midtrans.',
      );
    } on FunctionException catch (error) {
      final details = error.details;
      final message = details is Map && details['error'] is String
          ? details['error'] as String
          : 'Gagal memeriksa status pembayaran Midtrans.';
      throw FormatException(message);
    }
  }

  String _kategoriFor(EntryKind kind) => switch (kind) {
    EntryKind.allowance => 'uang_saku',
    EntryKind.spend => 'jajan',
    EntryKind.give => 'sumbangan',
    EntryKind.leftoverTransfer => 'sisa_jajan',
    EntryKind.challengeReward => 'tantangan',
    EntryKind.gift => 'hadiah',
    EntryKind.bonus => 'bonus',
    EntryKind.save ||
    EntryKind.income ||
    EntryKind.transfer ||
    EntryKind.giftReturn ||
    EntryKind.dreamPurchase => 'lainnya',
  };

  String _clip(String value, int maxLen) =>
      value.length > maxLen ? value.substring(0, maxLen) : value;

  List<MoneyEntry> _entriesFromRows(List<Map<String, dynamic>> rows) {
    final result = <MoneyEntry>[];
    var i = 0;
    while (i < rows.length) {
      final row = rows[i];
      final kategori = row['kategori'] as String? ?? 'lainnya';
      final tanggal = row['tanggal'] as String;
      final note = (row['keterangan'] as String?) ?? '';

      // 1. Regroup multi-jar allowance rows ('uang_saku') on the same date/note.
      if (kategori == 'uang_saku' && row['jenis'] == 'masuk') {
        final changes = <Jar, int>{};
        final ids = <int>[];
        var total = 0;
        var j = i;
        while (j < rows.length) {
          final next = rows[j];
          if ((next['kategori'] as String?) != 'uang_saku' ||
              next['jenis'] != 'masuk' ||
              next['tanggal'] != tanggal ||
              ((next['keterangan'] as String?) ?? '') != note) {
            break;
          }
          final jar = _jarFromRow(next);
          if (changes.containsKey(jar)) break;
          final nominal = (next['nominal'] as num).toInt();
          if (next['catatan_id'] case final num id) {
            ids.add(id.toInt());
          }
          changes[jar] = nominal;
          total += nominal;
          j++;
        }
        result.add(
          MoneyEntry(
            kind: EntryKind.allowance,
            date: DateTime.parse(tanggal),
            amount: total,
            note: note,
            changes: Map.unmodifiable(changes),
            remoteIds: List.unmodifiable(ids),
          ),
        );
        i = j;
        continue;
      }

      // 2. Regroup paired 'sisa_jajan' rows (keluar jajan + masuk tabung).
      if (kategori == 'sisa_jajan' && i + 1 < rows.length) {
        final next = rows[i + 1];
        final nomA = (row['nominal'] as num).toInt();
        final nomB = (next['nominal'] as num).toInt();
        final sameMeta =
            next['kategori'] == 'sisa_jajan' &&
            next['tanggal'] == tanggal &&
            nomA == nomB;
        final isPair =
            sameMeta &&
            row['jenis'] != next['jenis'] &&
            ((row['toples'] == 'jajan' && next['toples'] == 'tabung') ||
                (row['toples'] == 'tabung' && next['toples'] == 'jajan'));
        if (isPair) {
          final inRow = row['jenis'] == 'masuk' ? row : next;
          final ids = <int>[
            if (row['catatan_id'] case final num a) a.toInt(),
            if (next['catatan_id'] case final num b) b.toInt(),
          ];
          result.add(
            MoneyEntry(
              kind: EntryKind.leftoverTransfer,
              date: DateTime.parse(tanggal),
              amount: nomA,
              note: note,
              changes: {Jar.jajan: -nomA, Jar.tabung: nomA},
              dreamId: inRow['impian_id'] == null
                  ? null
                  : '${(inRow['impian_id'] as num).toInt()}',
              remoteIds: List.unmodifiable(ids),
            ),
          );
          i += 2;
          continue;
        }
      }

      // 3. Regroup paired 'lainnya' rows (transfers or Tabung->Dream allocation).
      if (kategori == 'lainnya' && i + 1 < rows.length) {
        final next = rows[i + 1];
        final nomA = (row['nominal'] as num).toInt();
        final nomB = (next['nominal'] as num).toInt();
        final nextNote = (next['keterangan'] as String?) ?? '';
        final isPair =
            next['kategori'] == 'lainnya' &&
            next['tanggal'] == tanggal &&
            nextNote == note &&
            nomA == nomB &&
            row['jenis'] != next['jenis'];
        if (isPair) {
          final outRow = row['jenis'] == 'keluar' ? row : next;
          final inRow = row['jenis'] == 'masuk' ? row : next;
          final outJar = _jarFromRow(outRow);
          final inJar = _jarFromRow(inRow);
          final dreamId = inRow['impian_id'] == null
              ? null
              : '${(inRow['impian_id'] as num).toInt()}';
          final ids = List<int>.unmodifiable([
            if (row['catatan_id'] case final num a) a.toInt(),
            if (next['catatan_id'] case final num b) b.toInt(),
          ]);
          if (outJar == inJar) {
            result.add(
              MoneyEntry(
                kind: EntryKind.save,
                date: DateTime.parse(tanggal),
                amount: nomA,
                note: note,
                changes: const {},
                dreamId: dreamId,
                remoteIds: ids,
              ),
            );
          } else {
            result.add(
              MoneyEntry(
                kind: dreamId != null && inJar == Jar.tabung
                    ? EntryKind.save
                    : EntryKind.transfer,
                date: DateTime.parse(tanggal),
                amount: nomA,
                note: note,
                changes: {outJar: -nomA, inJar: nomA},
                dreamId: dreamId,
                remoteIds: ids,
              ),
            );
          }
          i += 2;
          continue;
        }
      }

      result.add(_entryFromRow(row));
      i++;
    }
    return result;
  }

  Jar _jarFromRow(Map<String, dynamic> row) => Jar.values.firstWhere(
    (j) => j.name == row['toples'],
    orElse: () => Jar.jajan,
  );

  MoneyEntry _entryFromRow(Map<String, dynamic> row) {
    final jar = _jarFromRow(row);
    final isIn = row['jenis'] == 'masuk';
    final nominal = (row['nominal'] as num).toInt();
    final kategori = row['kategori'] as String? ?? 'lainnya';
    final impianId = row['impian_id'] == null
        ? null
        : '${(row['impian_id'] as num).toInt()}';
    final kind = switch (kategori) {
      'uang_saku' => EntryKind.allowance,
      'jajan' => EntryKind.spend,
      'sumbangan' => EntryKind.give,
      'sisa_jajan' => EntryKind.leftoverTransfer,
      'tantangan' => EntryKind.challengeReward,
      'bonus' => EntryKind.bonus,
      'hadiah' => isIn ? EntryKind.income : EntryKind.gift,
      _ =>
        !isIn && jar == Jar.tabung && impianId != null
            ? EntryKind.dreamPurchase
            : isIn && jar == Jar.tabung
            ? EntryKind.save
            : (isIn ? EntryKind.income : EntryKind.spend),
    };
    return MoneyEntry(
      kind: kind,
      date: DateTime.parse(row['tanggal'] as String),
      amount: nominal,
      note: (row['keterangan'] as String?) ?? '',
      changes: {jar: isIn ? nominal : -nominal},
      dreamId: impianId,
      remoteIds: row['catatan_id'] == null
          ? const []
          : List.unmodifiable([(row['catatan_id'] as num).toInt()]),
    );
  }

  int _imageIndexFromDb(String? raw) {
    if (raw == null) return 0;
    final parsed = int.tryParse(raw.replaceFirst('dream_', ''));
    if (parsed != null && parsed >= 0 && parsed < 6) return parsed;
    return 0;
  }
}
