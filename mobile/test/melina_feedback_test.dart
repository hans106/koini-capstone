import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/supabase_koini_repository.dart';

import 'koini_store_test.dart' show createProfile;
import 'offline_sync_test.dart' show FakeRemote, MemoryStorage;
import 'widget_test.dart' show start, tap;

/// A signed-in server whose account can change between two sign-ins.
class AccountRemote extends FakeRemote {
  String user = 'parent-1';
  int child = 7;

  @override
  String? get currentUserId => user;

  @override
  Future<RemoteSnapshot?> fetchFamilySnapshot() async => RemoteSnapshot(
    missions: const [],
    userId: user,
    anakId: child,
    childName: 'Raka',
    allowance: 100000,
    period: AllowancePeriod.weekly,
    split: KoiniStore.defaultSplit(100000),
    dreams: [...serverDreams],
    entries: [...serverEntries],
  );
}

void main() {
  late AccountRemote remote;
  late MemoryStorage storage;
  late KoiniStore store;

  Future<void> setUpFamily(
    Map<Jar, int> split, {
    AllowancePeriod period = AllowancePeriod.weekly,
  }) async {
    remote = AccountRemote();
    storage = MemoryStorage();
    store = KoiniStore(
      storage,
      clock: () => DateTime(2026, 12, 24),
      remote: remote,
    );
    expect(
      await store.setUp(
        name: 'Raka',
        age: 9,
        email: '',
        pin: '123456',
        allowance: split.values.fold(0, (a, b) => a + b),
        period: period,
        limit: 7500,
        reminders: false,
        split: split,
      ),
      isNull,
    );
  }

  test('PIN and daily limit survive signing out of the same account', () async {
    await setUpFamily(KoiniStore.defaultSplit(100000));
    await store.clearLocalSession();
    expect(store.hasProfile, isFalse);
    // The app is also closed before signing in again.
    store = KoiniStore(storage, remote: remote);
    await store.load();
    expect(store.hasProfile, isTrue);
    expect(store.hasLocalPin, isTrue);
    expect(store.checkPin('123456'), isNull);
    expect(store.dailyLimit, 7500);
  });

  test('another account never gets the previous PIN or limit', () async {
    await setUpFamily(KoiniStore.defaultSplit(100000));
    await store.clearLocalSession();
    remote
      ..user = 'parent-2'
      ..child = 8;
    await store.syncFromRemote();
    expect(store.hasProfile, isTrue);
    expect(store.hasLocalPin, isFalse);
    expect(store.dailyLimit, 50000);
  });

  test('weeks follow the Tabung share, not a chosen amount', () async {
    await setUpFamily(KoiniStore.defaultSplit(100000));
    await store.addDream('Ke Dufan', 7, 100000, 20000);
    expect(store.planFor(store.dreams.single)!.weeks, 3);
    await store.receiveAllowance();
    expect(store.savedFor(store.dreams.single), 40000);
    expect(store.planFor(store.dreams.single)!.weeks, 2);
    await store.setAllowance(100000, 7500, {
      Jar.tabung: 20000,
      Jar.jajan: 70000,
      Jar.berbagi: 10000,
    });
    expect(store.planFor(store.dreams.single)!.weeks, 3);
  });

  test('daily, monthly and empty Tabung shares', () async {
    const split = {Jar.tabung: 5000, Jar.jajan: 10000, Jar.berbagi: 0};
    await setUpFamily(split, period: AllowancePeriod.daily);
    expect(store.weeklySavings, 35000);
    await setUpFamily(split, period: AllowancePeriod.monthly);
    expect(store.weeklySavings, 1153);
    await setUpFamily({Jar.tabung: 0, Jar.jajan: 10000, Jar.berbagi: 0});
    await store.addDream('Lego', 8, 50000, 10000);
    expect(store.planFor(store.dreams.single), isNull);
  });

  testWidgets('a bought dream leaves Beranda at once', (tester) async {
    store = KoiniStore(MemoryStorage());
    await createProfile(store);
    await store.addDream('Ke Dufan', 7, 40000, 10000);
    final dufan = store.dreams.single;
    await store.record(
      kind: EntryKind.save,
      amount: 40000,
      note: '',
      dream: dufan,
    );
    await start(tester, store);
    // Full but not bought yet: the money is still in Tabung.
    expect(
      find.text('Impian tercapai! Ketuk kalau sudah dibeli.'),
      findsOneWidget,
    );
    await tap(tester, 'Ke Dufan');
    await tester.scrollUntilVisible(find.text('Tandai sudah dibeli'), 200);
    expect(await store.purchaseDream(dufan), isNull);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(store.activeDream, isNull);
    expect(find.text('Ke Dufan'), findsNothing);
    expect(find.text('Impian berikutnya'), findsOneWidget);
    // It stays in the Impian tab, and the next dream takes its place.
    await tap(tester, 'Impian');
    expect(find.text('Ke Dufan'), findsOneWidget);
    expect(find.text('Sudah dibeli'), findsOneWidget);
    await store.addDream('Lego', 8, 50000, 10000);
    expect(store.activeDream!.name, 'Lego');
  });

  test('every category has its own picture and can be saved', () async {
    await setUpFamily(KoiniStore.defaultSplit(100000));
    expect({for (final (_, image) in dreamCategories) image}.length, 9);
    for (final (label, image) in dreamCategories) {
      expect(
        File('assets/illustrations/${dreamArt[image]}.png').existsSync(),
        isTrue,
      );
      expect(await store.addDream(label, image, 50000, 10000), isNull);
    }
    expect(remote.serverDreams.map((d) => d.image), [
      for (final (_, image) in dreamCategories) image,
    ]);
  });
}
