enum Jar {
  tabung('Tabung', 'Untuk impianmu'),
  jajan('Jajan', 'Kebutuhan harian'),
  berbagi('Berbagi', 'Sumbangan');

  const Jar(this.label, this.description);
  final String label;
  final String description;
}

enum AllowancePeriod {
  daily('harian', 'Harian', 'per hari', 'hari ini'),
  weekly('mingguan', 'Mingguan', 'per minggu', 'minggu ini'),
  monthly('bulanan', 'Bulanan', 'per bulan', 'bulan ini');

  const AllowancePeriod(
    this.dbValue,
    this.label,
    this.perLabel,
    this.currentLabel,
  );

  final String dbValue;
  final String label;
  final String perLabel;
  final String currentLabel;

  static AllowancePeriod fromDb(String? value) =>
      AllowancePeriod.values.firstWhere(
        (item) => item.dbValue == value || item.name == value,
        orElse: () => AllowancePeriod.weekly,
      );

  int perWeek(int amount) => switch (this) {
    daily => amount * 7,
    weekly => amount,
    monthly => amount * 12 ~/ 52,
  };
}

enum EntryKind {
  allowance('Uang saku'),
  income('Uang masuk'),
  spend('Jajan'),
  save('Menabung'),
  give('Berbagi'),
  transfer('Pindah toples'),
  leftoverTransfer('Sisa jajan'),
  challengeReward('Hadiah tantangan'),
  bonus('Bonus'),
  gift('Uang hadiah'),
  giftReturn('Pengembalian titipan'),
  dreamPurchase('Beli impian');

  const EntryKind(this.label);
  final String label;
}

enum ChallengeKind {
  examScore('nilai_ujian', 'Nilai ujian'),
  competition('lomba', 'Lomba'),
  chores('tugas_rumah', 'Tugas rumah'),
  other('lainnya', 'Lainnya');

  const ChallengeKind(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ChallengeKind fromDb(String? value) => ChallengeKind.values.firstWhere(
    (item) => item.dbValue == value || item.name == value,
    orElse: () => ChallengeKind.other,
  );
}

enum ChallengeStatus {
  active('berjalan', 'Berjalan'),
  waiting('menunggu_konfirmasi', 'Menunggu konfirmasi'),
  completed('berhasil', 'Berhasil'),
  failed('gagal', 'Belum berhasil');

  const ChallengeStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ChallengeStatus fromDb(String? value) =>
      ChallengeStatus.values.firstWhere(
        (item) => item.dbValue == value || item.name == value,
        orElse: () => ChallengeStatus.active,
      );
}

enum BonusStatus {
  active('berjalan', 'Berjalan'),
  completed('berhasil', 'Berhasil'),
  failed('gagal', 'Belum berhasil');

  const BonusStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static BonusStatus fromDb(String? value) => BonusStatus.values.firstWhere(
    (item) => item.dbValue == value || item.name == value,
    orElse: () => BonusStatus.active,
  );
}

enum Plan {
  free('Gratis', 'Rp0'),
  monthly('Bulanan', 'Rp5.000/bulan'),
  yearly('Tahunan', 'Rp50.000/tahun');

  const Plan(this.label, this.price);
  final String label;
  final String price;
}

const rupiahLimit = 999999999;

String rupiah(int value) {
  final grouped = value.abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return '${value < 0 ? '-' : ''}Rp$grouped';
}

/// Rounds down, so "100%" only shows when nothing is left to save.
int percentOf(double progress) => (progress * 100 + 1e-9).floor();

String dateLabel(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

DateTime dayStart(DateTime date) => DateTime(date.year, date.month, date.day);

DateTime weekStart(DateTime date) =>
    DateTime(date.year, date.month, date.day - date.weekday + 1);

DateTime periodStart(DateTime date, AllowancePeriod period) => switch (period) {
  AllowancePeriod.daily => dayStart(date),
  AllowancePeriod.weekly => weekStart(date),
  AllowancePeriod.monthly => DateTime(date.year, date.month),
};

({DateTime start, DateTime end}) previousPeriodRange(
  DateTime date,
  AllowancePeriod period,
) {
  final currentStart = periodStart(date, period);
  final prevEnd = DateTime(
    currentStart.year,
    currentStart.month,
    currentStart.day - 1,
  );
  final prevStart = periodStart(prevEnd, period);
  return (start: prevStart, end: prevEnd);
}

String isoDate(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

class PiggyBankCheck {
  const PiggyBankCheck({
    required this.physicalAmount,
    required this.recordedAmount,
    required this.checkedAt,
  });

  final int physicalAmount;
  final int recordedAmount;
  final DateTime checkedAt;

  int get difference => physicalAmount - recordedAmount;

  Map<String, dynamic> toJson() => {
    'physicalAmount': physicalAmount,
    'recordedAmount': recordedAmount,
    'checkedAt': checkedAt.toIso8601String(),
  };

  factory PiggyBankCheck.fromJson(Map<String, dynamic> json) => PiggyBankCheck(
    physicalAmount: json['physicalAmount'] as int,
    recordedAmount: json['recordedAmount'] as int,
    checkedAt: DateTime.parse(json['checkedAt'] as String),
  );
}

class RewardChallenge {
  const RewardChallenge({
    required this.id,
    required this.title,
    required this.kind,
    required this.requirement,
    required this.reward,
    required this.status,
    required this.createdAt,
    this.dreamId,
    this.confirmedAt,
  });

  final String id;
  final String title;
  final ChallengeKind kind;
  final String requirement;
  final int reward;
  final ChallengeStatus status;
  final DateTime createdAt;
  final String? dreamId;
  final DateTime? confirmedAt;

  RewardChallenge copyWith({
    String? id,
    ChallengeStatus? status,
    DateTime? confirmedAt,
  }) => RewardChallenge(
    id: id ?? this.id,
    title: title,
    kind: kind,
    requirement: requirement,
    reward: reward,
    status: status ?? this.status,
    createdAt: createdAt,
    dreamId: dreamId,
    confirmedAt: confirmedAt ?? this.confirmedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'kind': kind.dbValue,
    'requirement': requirement,
    'reward': reward,
    'status': status.dbValue,
    'createdAt': createdAt.toIso8601String(),
    'dreamId': dreamId,
    'confirmedAt': confirmedAt?.toIso8601String(),
  };

  factory RewardChallenge.fromJson(Map<String, dynamic> json) =>
      RewardChallenge(
        id: json['id'] as String,
        title: json['title'] as String,
        kind: ChallengeKind.fromDb(json['kind'] as String?),
        requirement: json['requirement'] as String,
        reward: json['reward'] as int,
        status: ChallengeStatus.fromDb(json['status'] as String?),
        createdAt: DateTime.parse(json['createdAt'] as String),
        dreamId: json['dreamId'] as String?,
        confirmedAt: DateTime.tryParse(json['confirmedAt'] as String? ?? ''),
      );
}

class SavingsBonus {
  const SavingsBonus({
    required this.id,
    required this.bonusAmount,
    required this.minSavings,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final int bonusAmount;
  final int minSavings;
  final DateTime startDate;
  final DateTime endDate;
  final BonusStatus status;
  final DateTime createdAt;

  SavingsBonus copyWith({String? id, BonusStatus? status}) => SavingsBonus(
    id: id ?? this.id,
    bonusAmount: bonusAmount,
    minSavings: minSavings,
    startDate: startDate,
    endDate: endDate,
    status: status ?? this.status,
    createdAt: createdAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'bonusAmount': bonusAmount,
    'minSavings': minSavings,
    'startDate': startDate.toIso8601String(),
    'endDate': endDate.toIso8601String(),
    'status': status.dbValue,
    'createdAt': createdAt.toIso8601String(),
  };

  factory SavingsBonus.fromJson(Map<String, dynamic> json) => SavingsBonus(
    id: json['id'] as String,
    bonusAmount: json['bonusAmount'] as int,
    minSavings: json['minSavings'] as int,
    startDate: DateTime.parse(json['startDate'] as String),
    endDate: DateTime.parse(json['endDate'] as String),
    status: BonusStatus.fromDb(json['status'] as String?),
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

class MoneyEntry {
  const MoneyEntry({
    required this.kind,
    required this.date,
    required this.amount,
    required this.note,
    this.changes = const {},
    this.dreamId,
    this.category,
    this.remoteIds = const [],
    this.pendingSync = false,
  });

  final EntryKind kind;
  final DateTime date;
  final int amount;
  final String note;
  final Map<Jar, int> changes;
  final String? dreamId;
  final String? category;
  final List<int> remoteIds;

  /// True when sending this entry to Supabase failed (e.g. offline); retried on next sync.
  final bool pendingSync;

  MoneyEntry withRemoteIds(List<int> ids) => MoneyEntry(
    kind: kind,
    date: date,
    amount: amount,
    note: note,
    changes: changes,
    dreamId: dreamId,
    category: category,
    remoteIds: List.unmodifiable(ids),
  );

  MoneyEntry copyWith({
    String? dreamId,
    bool clearDream = false,
    bool? pendingSync,
  }) => MoneyEntry(
    kind: kind,
    date: date,
    amount: amount,
    note: note,
    changes: changes,
    dreamId: clearDream ? null : (dreamId ?? this.dreamId),
    category: category,
    remoteIds: remoteIds,
    pendingSync: pendingSync ?? this.pendingSync,
  );

  int get net => changes.values.fold(0, (sum, amount) => sum + amount);

  int get income => switch (kind) {
    EntryKind.gift => amount,
    EntryKind.giftReturn => 0,
    _ => net > 0 ? net : 0,
  };

  int get expense => net < 0 ? -net : 0;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'date': date.toIso8601String(),
    'amount': amount,
    'note': note,
    'changes': changes.map((key, value) => MapEntry(key.name, value)),
    'dreamId': dreamId,
    'category': category,
    'remoteIds': remoteIds,
    'pendingSync': pendingSync,
  };

  factory MoneyEntry.fromJson(Map<String, dynamic> json) => MoneyEntry(
    kind: EntryKind.values.byName(json['kind'] as String),
    date: DateTime.parse(json['date'] as String),
    amount: json['amount'] as int,
    note: json['note'] as String,
    changes: (json['changes'] as Map<String, dynamic>).map(
      (key, value) => MapEntry(Jar.values.byName(key), value as int),
    ),
    dreamId: json['dreamId'] as String?,
    category: json['category'] as String?,
    remoteIds:
        (json['remoteIds'] as List?)?.map((e) => (e as num).toInt()).toList() ??
        const [],
    pendingSync: json['pendingSync'] as bool? ?? false,
  );
}

/// Saved dreams store the position in this list, so only add at the end.
const dreamArt = [
  'book',
  'bike',
  'game',
  'shirt',
  'shoe',
  'ball',
  'snack',
  'travel',
  'toy',
  'gift',
  'star',
];

/// Categories a child can pick, each with its position in [dreamArt].
const dreamCategories = [
  ('Makanan & minuman', 6),
  ('Jalan-jalan', 7),
  ('Mainan', 8),
  ('Game & elektronik', 2),
  ('Baju & sepatu', 3),
  ('Buku & sekolah', 0),
  ('Olahraga & hobi', 1),
  ('Hadiah untuk orang lain', 9),
  ('Lainnya', kOtherDreamImage),
];
const kOtherDreamImage = 10;

class Dream {
  const Dream({
    required this.id,
    required this.name,
    required this.image,
    required this.target,
    required this.weekly,
    this.deadline,
  });

  final String id;
  final String name;
  final int image;
  final int target;
  final int weekly;
  final DateTime? deadline;

  Dream withPlan(int amount, {DateTime? deadline}) => Dream(
    id: id,
    name: name,
    image: image,
    target: target,
    weekly: amount,
    deadline: deadline ?? this.deadline,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'image': image,
    'target': target,
    'weekly': weekly,
    'deadline': deadline?.toIso8601String(),
  };

  factory Dream.fromJson(Map<String, dynamic> json) => Dream(
    id: json['id'] as String,
    name: json['name'] as String,
    image: json['image'] as int,
    target: json['target'] as int,
    weekly: json['weekly'] as int,
    deadline: DateTime.tryParse(json['deadline'] as String? ?? ''),
  );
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

  Map<String, dynamic> toJson() => {
    'orderId': orderId,
    'redirectUrl': redirectUrl,
    'amount': amount,
    'plan': plan.name,
  };

  static MidtransCheckoutSession fromJson(Map<String, dynamic> json) =>
      MidtransCheckoutSession(
        orderId: json['orderId'] as String,
        redirectUrl: json['redirectUrl'] as String,
        amount: json['amount'] as int,
        plan: Plan.values.byName(json['plan'] as String),
      );
}

class KoiniData {
  String? ownerUserId;
  int? anakId;
  String name = '';
  String email = '';
  String pin = '';
  DateTime? pinLockedUntil;
  int remoteStreak = 0;
  int age = 9;
  int allowance = 100000;
  AllowancePeriod allowancePeriod = AllowancePeriod.weekly;
  int dailyLimit = 10000;
  Map<Jar, int> split = {
    Jar.tabung: 40000,
    Jar.jajan: 50000,
    Jar.berbagi: 10000,
  };
  Plan plan = Plan.free;

  /// Kept on the device because paying on the web leaves the Koini page.
  MidtransCheckoutSession? pendingPayment;
  bool reminders = false;
  bool emailAlerts = false;
  bool stories = false;
  bool tutorialDone = false;
  String? lastSweptPeriodEnd;
  String? skippedAllowancePeriodStart;
  int rating = 0;
  int heldGiftMoney = 0;
  final entries = <MoneyEntry>[];
  final dreams = <Dream>[];
  final piggyChecks = <PiggyBankCheck>[];
  final challenges = <RewardChallenge>[];
  final bonuses = <SavingsBonus>[];
  final missionScores = <String, int>{};
  final studyDays = <String>{};
  final noSpendDays = <String>{};
  final quickQuizDays = <String, int>{};

  bool get hasProfile => name.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'ownerUserId': ownerUserId,
    'anakId': anakId,
    'name': name,
    'email': email,
    'pin': pin,
    'pinLockedUntil': pinLockedUntil?.toIso8601String(),
    'remoteStreak': remoteStreak,
    'age': age,
    'allowance': allowance,
    'allowancePeriod': allowancePeriod.dbValue,
    'dailyLimit': dailyLimit,
    'split': split.map((jar, value) => MapEntry(jar.name, value)),
    'plan': plan.name,
    'pendingPayment': pendingPayment?.toJson(),
    'reminders': reminders,
    'emailAlerts': emailAlerts,
    'stories': stories,
    'tutorialDone': tutorialDone,
    'lastSweptPeriodEnd': lastSweptPeriodEnd,
    'skippedAllowancePeriodStart': skippedAllowancePeriodStart,
    'rating': rating,
    'heldGiftMoney': heldGiftMoney,
    'entries': entries.map((entry) => entry.toJson()).toList(),
    'dreams': dreams.map((dream) => dream.toJson()).toList(),
    'piggyChecks': piggyChecks.map((check) => check.toJson()).toList(),
    'challenges': challenges.map((item) => item.toJson()).toList(),
    'bonuses': bonuses.map((item) => item.toJson()).toList(),
    'missionScores': missionScores,
    'studyDays': studyDays.toList(),
    'noSpendDays': noSpendDays.toList(),
    'quickQuizDays': quickQuizDays,
  };

  KoiniData();

  KoiniData.fromJson(Map<String, dynamic> json) {
    ownerUserId = json['ownerUserId'] as String?;
    anakId = json['anakId'] as int?;
    name = json['name'] as String;
    email = json['email'] as String;
    pin = json['pin'] as String;
    pinLockedUntil = DateTime.tryParse(json['pinLockedUntil'] as String? ?? '');
    remoteStreak = json['remoteStreak'] as int? ?? 0;
    age = json['age'] as int;
    allowance = json['allowance'] as int;
    allowancePeriod = AllowancePeriod.fromDb(
      json['allowancePeriod'] as String?,
    );
    dailyLimit = json['dailyLimit'] as int;
    split = (json['split'] as Map<String, dynamic>).map(
      (key, value) => MapEntry(Jar.values.byName(key), value as int),
    );
    plan = Plan.values.byName(json['plan'] as String);
    if (json['pendingPayment'] case final Map<String, dynamic> payment) {
      pendingPayment = MidtransCheckoutSession.fromJson(payment);
    }
    reminders = json['reminders'] as bool;
    emailAlerts = json['emailAlerts'] as bool;
    stories = json['stories'] as bool;
    tutorialDone = json['tutorialDone'] as bool? ?? false;
    lastSweptPeriodEnd = json['lastSweptPeriodEnd'] as String?;
    skippedAllowancePeriodStart =
        json['skippedAllowancePeriodStart'] as String?;
    rating = json['rating'] as int;
    heldGiftMoney = json['heldGiftMoney'] as int? ?? 0;
    entries.addAll(
      (json['entries'] as List).cast<Map<String, dynamic>>().map(
        MoneyEntry.fromJson,
      ),
    );
    dreams.addAll(
      (json['dreams'] as List).cast<Map<String, dynamic>>().map(Dream.fromJson),
    );
    if (json['piggyChecks'] case final List rawChecks) {
      piggyChecks.addAll(
        rawChecks.cast<Map<String, dynamic>>().map(PiggyBankCheck.fromJson),
      );
    }
    if (json['challenges'] case final List rawChallenges) {
      challenges.addAll(
        rawChallenges.cast<Map<String, dynamic>>().map(
          RewardChallenge.fromJson,
        ),
      );
    }
    if (json['bonuses'] case final List rawBonuses) {
      bonuses.addAll(
        rawBonuses.cast<Map<String, dynamic>>().map(SavingsBonus.fromJson),
      );
    }
    missionScores.addAll((json['missionScores'] as Map).cast<String, int>());
    studyDays.addAll((json['studyDays'] as List).cast<String>());
    if (json['noSpendDays'] case final List rawNoSpend) {
      noSpendDays.addAll(rawNoSpend.cast<String>());
    }
    if (json['quickQuizDays'] case final Map rawQuick) {
      quickQuizDays.addAll(
        rawQuick.map((k, v) => MapEntry(k as String, (v as num).toInt())),
      );
    }
  }
}
