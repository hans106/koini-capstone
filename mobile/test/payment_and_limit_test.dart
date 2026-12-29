import 'package:flutter_test/flutter_test.dart';
import 'package:koini/features/plus/views/active_plan_view.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/supabase_koini_repository.dart';

import 'offline_sync_test.dart' show FakeRemote, MemoryStorage;
import 'widget_test.dart' show pin, start, tap;

const order = MidtransCheckoutSession(
  orderId: 'KOINI-BLN-1',
  redirectUrl: 'https://example.com/pay',
  amount: 5000,
  plan: Plan.monthly,
);

class PayRemote extends FakeRemote {
  bool paid = false;
  bool planOffline = false;
  final plans = <Plan>[];

  @override
  Future<MidtransCheckoutSession> createMidtransCheckout({
    required Plan plan,
  }) async => order;

  @override
  Future<MidtransPaymentStatus> checkMidtransStatus({
    required String orderId,
  }) async => MidtransPaymentStatus(
    paid: paid && orderId == order.orderId,
    transactionStatus: paid ? 'settlement' : 'pending',
    message: 'Status Midtrans',
  );

  @override
  Future<void> activatePlan({
    required Plan plan,
    bool isSimulation = true,
  }) async {
    if (planOffline) throw Exception('offline');
    plans.add(plan);
  }
}

void main() {
  late PayRemote remote;
  late MemoryStorage storage;
  late KoiniStore store;

  Future<void> family() async {
    remote = PayRemote();
    storage = MemoryStorage();
    store = KoiniStore(storage, remote: remote);
    expect(
      await store.setUp(
        name: 'Raka',
        age: 9,
        email: '',
        pin: '123456',
        allowance: 100000,
        period: AllowancePeriod.weekly,
        limit: 10000,
        reminders: false,
        split: KoiniStore.defaultSplit(100000),
      ),
      isNull,
    );
    if (store.balance(Jar.jajan) == 0) await store.receiveAllowance();
  }

  test('spending over the daily limit needs a clear yes', () async {
    await family();
    Future<String?> spend(int amount, {bool overLimit = false}) => store.record(
      kind: EntryKind.spend,
      amount: amount,
      note: 'Sakit',
      overLimit: overLimit,
    );
    final before = store.balance(Jar.jajan);
    expect(await spend(15000), 'Nominal melebihi batas jajan harian.');
    expect(await spend(15000, overLimit: true), isNull);
    expect(store.balance(Jar.jajan), before - 15000);
    expect(store.remainingDailyLimit, 0);
    // Saying yes never lets the jar go below zero.
    expect(
      await spend(before, overLimit: true),
      'Uang di toples Jajan tidak cukup.',
    );
  });

  test('a started payment survives a reload and signing out', () async {
    await family();
    await store.createMidtransCheckout(Plan.monthly);
    store = KoiniStore(storage, remote: remote);
    await store.load();
    expect(store.pendingPayment?.orderId, order.orderId);
    expect(store.pendingPayment?.plan, Plan.monthly);
    await store.clearLocalSession();
    expect(store.pendingPayment?.orderId, order.orderId);
  });

  test('a paid order is kept until the server has the plan', () async {
    await family();
    await store.createMidtransCheckout(Plan.monthly);
    remote.planOffline = true;
    await store.activatePlan(Plan.monthly, null, false);
    expect(store.pendingPayment, isNotNull);
    remote.planOffline = false;
    await store.activatePlan(Plan.monthly, null, false);
    expect(store.pendingPayment, isNull);
    expect(remote.plans, [Plan.monthly]);
  });

  testWidgets('the limit question can be refused or accepted', (tester) async {
    await family();
    await start(tester, store);
    final entries = store.entries.length;
    await tester.ensureVisible(find.text('Catat uang'));
    await tester.pumpAndSettle();
    await tap(tester, 'Catat uang');
    await tap(tester, '+10rb');
    await tap(tester, '+5rb');
    await tap(tester, 'Simpan');
    expect(find.text('Kebutuhan mendadak?'), findsOneWidget);
    await tap(tester, 'Batal');
    expect(store.entries.length, entries);
    await tap(tester, 'Simpan');
    await tap(tester, 'Ya, catat');
    expect(find.text('Tersimpan!'), findsOneWidget);
    expect(store.entries.first.amount, 15000);
    expect(store.entries.length, entries + 1);
  });

  testWidgets('opening Koini Plus finishes a payment made earlier', (
    tester,
  ) async {
    await family();
    await store.createMidtransCheckout(Plan.monthly);
    await start(tester, store);
    Future<void> openPlus() async {
      await tap(tester, 'Profil');
      await tap(tester, 'Akses orang tua');
      await pin(tester, '123456');
      await tester.scrollUntilVisible(find.text('Koini Plus').last, 200);
      await tap(tester, 'Koini Plus');
    }

    await openPlus();
    // Not paid yet: nothing is activated and the row stays.
    expect(find.text('Cek pembayaran Midtrans terakhir'), findsOneWidget);
    expect(store.plan, Plan.free);
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    remote.paid = true;
    await tap(tester, 'Koini Plus');
    expect(find.byType(ActivePlanView), findsOneWidget);
    expect(store.plan, Plan.monthly);
    expect(store.pendingPayment, isNull);
    expect(remote.plans, [Plan.monthly]);
  });
}
