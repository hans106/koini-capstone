import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/parents/views/parent_dashboard_view.dart';
import 'package:koini/features/plus/viewmodels/plus_packages_viewmodel.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/previews/preview_data.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/supabase_koini_repository.dart';
import 'package:url_launcher/url_launcher.dart';

const _features = [
  ('Catat, impian, dan misi', Plan.free),
  ('Tiga toples, cek celengan, lencana', Plan.free),
  ('Ringkasan mingguan', Plan.free),
  ('Hadiah tugas / nilai', Plan.monthly),
  ('Janji bonus tabungan', Plan.monthly),
  ('Catatan terstruktur', Plan.monthly),
  ('Rapor bulanan', Plan.monthly),
];

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<PlusPackagesViewModel, PlusPackagesView>(
      (ref, view) => PlusPackagesViewModel(view.store),
    );

class PlusPackagesView extends ConsumerStatefulWidget {
  const PlusPackagesView({
    super.key,
    required this.store,
    required this.yearlyFeatures,
  });
  final KoiniStore store;
  final Map<String, VoidCallback> yearlyFeatures;

  @override
  ConsumerState<PlusPackagesView> createState() => _PlusPackagesViewState();
}

class _PlusPackagesViewState extends ConsumerState<PlusPackagesView>
    with WidgetsBindingObserver {
  Future<void> Function()? _onResumeCheck;
  MidtransCheckoutSession? _lastSession;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onResumeCheck?.call();
    }
  }

  Future<void> confirmPlan() async {
    if (!model.beginConfirmation()) return;
    final plan = model.selected;
    final isLive = widget.store.isRemoteConnected;
    final canUseMidtrans = isLive && plan != Plan.free;
    final choice = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (dialog) => AlertDialog(
        title: heading('Konfirmasi paket'),
        content: Text(
          plan == Plan.free
              ? 'Beralih kembali ke paket Gratis? Fitur dasar Koini tetap aktif selamanya.'
              : canUseMidtrans
              ? '${plan.label} · ${plan.price}\n\n'
                    '1. Halaman pembayaran Midtrans Sandbox akan terbuka.\n'
                    '2. Pilih metode (GoPay / QRIS / Transfer VA) lalu selesaikan pembayaran uji coba (tidak memotong uang asli).\n'
                    '3. Kembali ke Koini — status pembayaran dicek otomatis.'
              : '${plan.label} · ${plan.price}\n\nAktivasi ini adalah simulasi. Tidak ada pembayaran.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Batal'),
          ),
          if (canUseMidtrans)
            FilledButton(
              onPressed: () => Navigator.pop(dialog, 'midtrans'),
              child: const Text('Bayar Midtrans'),
            )
          else
            FilledButton(
              onPressed: () => Navigator.pop(dialog, 'demo'),
              child: Text(
                plan == Plan.free
                    ? 'Gunakan paket Gratis'
                    : 'Aktifkan paket demo',
              ),
            ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == null) {
      model.endConfirmation();
      return;
    }
    if (choice == 'midtrans') {
      await _payWithMidtrans(plan);
      if (mounted) model.endConfirmation();
      return;
    }
    await _finishActivation(plan);
    if (mounted) model.endConfirmation();
  }

  Future<void> _finishActivation(Plan plan, {bool isSimulation = true}) async {
    final saved = await model.activate(plan, isSimulation: isSimulation);
    if (!mounted) return;
    if (!saved) {
      note(context, model.error ?? 'Paket belum bisa diaktifkan.');
    } else if (plan != Plan.free) {
      await openPage<void>(context, KRoute.activePlan);
      if (mounted) Navigator.pop(context);
    } else {
      note(context, 'Paket Gratis aktif.');
    }
  }

  Future<void> _payWithMidtrans(Plan plan) async {
    note(context, 'Menyiapkan transaksi Midtrans Sandbox...');
    MidtransCheckoutSession session;
    try {
      session = await widget.store.createMidtransCheckout(plan);
    } on FormatException catch (error) {
      if (mounted) note(context, error.message);
      return;
    } catch (_) {
      if (mounted) {
        note(context, 'Gagal terhubung ke Midtrans Sandbox. Coba lagi.');
      }
      return;
    }
    if (!mounted) return;
    setState(() => _lastSession = session);

    Future<bool> openCheckout() async {
      final uri = Uri.parse(session.redirectUrl);
      if (kIsWeb) {
        return launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: '_blank',
        );
      }
      final opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      if (!opened && mounted) {
        return launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return opened;
    }

    final launched = await openCheckout();
    if (!mounted) return;

    await _showMidtransStatusDialog(session, popupBlocked: kIsWeb && !launched);
  }

  Future<void> _showMidtransStatusDialog(
    MidtransCheckoutSession session, {
    bool popupBlocked = false,
  }) async {
    Future<void> reopenCheckout() async {
      final uri = Uri.parse(session.redirectUrl);
      if (kIsWeb) {
        await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: '_blank',
        );
        return;
      }
      final opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      if (!opened && mounted) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    }

    Future<void> openSimulator() async {
      await launchUrl(
        Uri.parse('https://simulator.sandbox.midtrans.com/'),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    }

    var statusText = popupBlocked
        ? 'Tab pembayaran diblokir browser. Ketuk "Buka lagi" untuk membuka halaman Midtrans Sandbox, lalu tekan "Cek status".'
        : 'Setelah bayar di Midtrans Sandbox, kembali ke Koini — status dicek otomatis atau tekan "Cek status".';
    var checking = false;
    var dialogClosed = false;

    final paid = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> runCheck() async {
            if (checking || dialogClosed || !dialog.mounted) return;
            setDialogState(() {
              checking = true;
              statusText = 'Memeriksa status ke Midtrans Sandbox...';
            });
            try {
              final result = await widget.store.checkMidtransStatus(
                session.orderId,
              );
              if (dialogClosed || !dialog.mounted) return;
              if (result.paid) {
                dialogClosed = true;
                Navigator.pop(dialog, true);
                return;
              }
              setDialogState(() {
                checking = false;
                statusText = result.message;
              });
            } on FormatException catch (error) {
              if (dialogClosed || !dialog.mounted) return;
              setDialogState(() {
                checking = false;
                statusText = error.message;
              });
            } catch (_) {
              if (dialogClosed || !dialog.mounted) return;
              setDialogState(() {
                checking = false;
                statusText = 'Gagal memeriksa status. Pastikan internet aktif.';
              });
            }
          }

          _onResumeCheck = runCheck;

          return AlertDialog(
            title: heading('Pembayaran Midtrans'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${session.plan.label} · ${rupiah(session.amount)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const Gap(4),
                  caption('Order ID: ${session.orderId}'),
                  const Gap(10),
                  Text(statusText),
                  const Gap(10),
                  caption(
                    'Pilih VA / QRIS? Selesaikan di Simulator Sandbox Midtrans, lalu tekan Cek status.',
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: checking ? null : openSimulator,
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Buka Simulator Midtrans'),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: checking
                    ? null
                    : () {
                        dialogClosed = true;
                        Navigator.pop(dialog, false);
                      },
                child: const Text('Tutup'),
              ),
              TextButton(
                onPressed: checking ? null : reopenCheckout,
                child: const Text('Buka lagi'),
              ),
              FilledButton(
                onPressed: checking ? null : runCheck,
                child: Text(checking ? 'Memeriksa...' : 'Cek status'),
              ),
            ],
          );
        },
      ),
    );
    _onResumeCheck = null;
    if (paid == true && mounted) {
      setState(() => _lastSession = null);
      await _finishActivation(session.plan, isSimulation: false);
    }
  }

  late final _provider = _viewModelProvider(widget);
  PlusPackagesViewModel get model => ref.read(_provider);

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    return buildPage(context);
  }

  Widget buildPage(BuildContext context) => KPage(
    title: 'Koini Plus',
    trailing: Pill(model.current.label, icon: Icons.star, color: KColors.gold),
    footer: KButton(
      model.selected == model.current
          ? 'Paket sedang aktif'
          : 'Mulai paket ${model.selected.label}',
      onTap: model.canConfirm ? confirmPlan : null,
    ),
    children: [
      KCallout(
        'Pilihan Ayah/Bunda',
        widget.store.isRemoteConnected
            ? 'Belajar lebih jauh bersama Koini Plus. Pembayaran uji coba menggunakan Midtrans Sandbox.'
            : 'Belajar lebih jauh bersama Koini Plus. Aktivasi paket tersedia dalam mode demo.',
      ),
      if (_lastSession case final pending?) ...[
        const Gap(8),
        KRow(
          'Cek pembayaran Midtrans terakhir',
          '${pending.plan.label} · ${pending.orderId}',
          color: KColors.gold,
          bright: true,
          onTap: () => _showMidtransStatusDialog(pending),
        ),
      ],
      const Gap(),
      heading('Pilih paket', size: 18),
      const Gap(8),
      for (final plan in Plan.values) ...[
        KCard(
          border: plan == model.selected ? KColors.gold : null,
          onTap: () => model.select(plan),
          child: Row(
            children: [
              Icon(
                plan == model.selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: plan == model.selected ? KColors.gold : KColors.soft,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading(plan.label, size: 18),
                    caption(switch (plan) {
                      Plan.free => 'Fitur dasar selamanya',
                      Plan.monthly => 'Hadiah tugas, janji bonus, rapor',
                      Plan.yearly =>
                        'Fitur sama dengan Bulanan · hemat Rp10.000',
                    }),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  heading(
                    plan.price.split('/').first,
                    size: 16,
                    color: plan == Plan.free ? KColors.mint : KColors.gold,
                  ),
                  if (plan.price.contains('/'))
                    caption('/${plan.price.split('/').last}'),
                ],
              ),
            ],
          ),
        ),
        const Gap(),
      ],
      KCard(
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: heading('Manfaat Koini Plus', size: 16)),
                for (final label in ['Gratis', 'Bulan', 'Tahun'])
                  SizedBox(
                    width: 42,
                    child: caption(label, align: TextAlign.center),
                  ),
              ],
            ),
            const Gap(7),
            for (final (label, required) in _features)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: caption(label)),
                    for (final plan in Plan.values)
                      SizedBox(
                        width: 42,
                        child: Icon(
                          plan.index >= required.index
                              ? Icons.check
                              : Icons.remove,
                          size: 16,
                          color: plan.index >= required.index
                              ? KColors.mint
                              : KColors.soft,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const Gap(9),
      caption(
        widget.store.isRemoteConnected
            ? 'Fitur dasar tetap gratis. Pembayaran Koini Plus menggunakan Midtrans Sandbox (uang uji coba).'
            : 'Fitur dasar tetap gratis. Aktivasi paket dalam mode demo.',
        color: KColors.mint,
        align: TextAlign.center,
      ),
    ],
  );
}

@Preview(
  name: 'Pilih paket - PIN 123456',
  group: 'Plus',
  size: koiniPreviewSize,
)
Widget plusPackagesPreview() => KoiniPreviewHost(
  page: (context, store) => PlusPackagesView(
    store: store,
    yearlyFeatures: yearlyPlanActions(context, store),
  ),
  scenario: PreviewScenario.dream,
  returnPage: (context, store) => ParentDashboardView(store: store),
);
