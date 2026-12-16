import 'package:flutter_test/flutter_test.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/models/mission.dart';
import 'package:koini/services/koini_storage.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/supabase_koini_repository.dart';

class MemoryStorage implements KoiniStorage {
  String? saved;

  @override
  Future<String?> read() async => saved;

  @override
  Future<void> write(String value) async => saved = value;
}

/// Plays Supabase: keeps rows "on the server" and throws while offline.
class FakeRemote implements KoiniRemoteRepository {
  bool offline = false;
  int _nextId = 1;
  final serverEntries = <MoneyEntry>[];
  final serverDreams = <Dream>[];

  void _checkOnline() {
    if (offline) throw Exception('SocketException: offline');
  }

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
    _checkOnline();
    final id = _nextId++;
    serverEntries.add(entry.withRemoteIds([id]));
    return [id];
  }

  @override
  Future<int?> insertDream({
    required int anakId,
    required String name,
    required int imageIndex,
    required int target,
    required bool isPrimary,
  }) async {
    _checkOnline();
    final id = _nextId++;
    serverDreams.add(
      Dream(
        id: '$id',
        name: name,
        image: imageIndex,
        target: target,
        weekly: 0,
      ),
    );
    return id;
  }

  @override
  Future<RemoteSnapshot?> fetchFamilySnapshot() async {
    _checkOnline();
    return RemoteSnapshot(
      missions: const [],
      userId: 'parent-1',
      anakId: 7,
      childName: 'Raka',
      dreams: [...serverDreams],
      entries: [...serverEntries],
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

void main() {
  test('dreams and entries saved offline survive the next sync', () async {
    final remote = FakeRemote();
    final store = KoiniStore(
      MemoryStorage(),
      clock: () => DateTime(2026, 12, 16),
      remote: remote,
    );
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
    expect(await store.receiveAllowance(), isNull);

    remote.offline = true;
    expect(await store.addDream('Sepeda', 0, 800000, 20000), isNull);
    final dream = store.dreams.single;
    expect(
      await store.record(
        kind: EntryKind.save,
        amount: 5000,
        note: '',
        source: Jar.tabung,
        dream: dream,
      ),
      isNull,
    );
    expect(
      await store.record(kind: EntryKind.spend, amount: 3000, note: 'Roti'),
      isNull,
    );
    final jajan = store.balance(Jar.jajan);
    final entryCount = store.entries.length;

    // Still offline: the failed pull must not touch local data.
    await store.syncFromRemote();
    expect(store.entries.length, entryCount);
    expect(store.entries.where((e) => e.pendingSync), hasLength(2));

    remote.offline = false;
    await store.syncFromRemote();
    expect(store.entries.length, entryCount);
    expect(store.entries.any((e) => e.pendingSync), isFalse);
    expect(store.balance(Jar.jajan), jajan);
    expect(int.tryParse(store.dreams.single.id), isNotNull);
    expect(store.savedFor(store.dreams.single), 5000);
    expect(remote.serverDreams, hasLength(1));

    // A second sync must not upload anything twice.
    final serverCount = remote.serverEntries.length;
    await store.syncFromRemote();
    expect(remote.serverEntries.length, serverCount);
    expect(store.entries.length, entryCount);
  });
}
