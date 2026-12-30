import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/dreams/widgets/dream_image.dart';
import 'package:koini/features/home/viewmodels/home_viewmodel.dart';
import 'package:koini/features/home/widgets/first_time_guide.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/previews/preview_data.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/sfx_service.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<HomeViewModel, HomeView>((ref, view) => HomeViewModel(view.store));

class HomeView extends ConsumerStatefulWidget {
  const HomeView({super.key, required this.store, required this.parentAccess});
  final KoiniStore store;
  final VoidCallback parentAccess;

  @override
  ConsumerState<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends ConsumerState<HomeView> {
  KoiniStore get store => widget.store;
  late final _provider = _viewModelProvider(widget);
  HomeViewModel get model => ref.read(_provider);
  bool _checkedLeftover = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkLeftoverJajan());
  }

  Future<void> _checkLeftoverJajan() async {
    if (_checkedLeftover || !mounted) return;
    _checkedLeftover = true;
    final pending = model.pendingLeftoverJajan;
    if (pending <= 0) return;
    final dreamName = model.activeDream?.name;
    final moveToSavings = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        title: heading('Ada sisa jajan ${rupiah(pending)}!'),
        content: Text(
          'Sisa jajan periode lalu masih ${rupiah(pending)}. '
          'Mau dimasukkan ke Tabung${dreamName != null ? ' ($dreamName)' : ''} '
          'atau dibiarkan di toples Jajan untuk periode ini?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Biarkan di Jajan'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Masukkan ke Tabung'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (moveToSavings != true) {
      await model.keepLeftoverInJajan();
      if (mounted) note(context, 'Sisa jajan tetap di toples Jajan.');
      return;
    }
    final moved = await model.sweepLeftoverJajan();
    if (!mounted || moved <= 0) return;
    SfxService.celebrate();
    await kSheet(
      context,
      'Sisa jajan masuk tabungan!',
      'Hore! ${rupiah(moved)} sisa jajanmu periode lalu otomatis pindah ke toples Tabung. '
          'Jangan lupa masukkan uang tunainya ke celengan, ya!',
    );
  }

  Future<void> _handleReceiveAllowanceTap() async {
    final customController = TextEditingController();
    ({String action, int? amount})? choice;
    try {
      choice = await showDialog<({String action, int? amount})>(
        context: context,
        useRootNavigator: false,
        builder: (dialog) => AlertDialog(
          title: heading('Uang saku sudah diterima?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${rupiah(model.allowance)} akan dicatat dan dibagi ke tiga toples. '
                  'Jika sedang libur atau nominal berbeda, atur di bawah.',
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: customController,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [RupiahInputFormatter()],
                  decoration: InputDecoration(
                    prefixText: 'Rp ',
                    hintText:
                        'Nominal lain (kosong = ${formatRupiahInput(model.allowance)})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, (action: 'skip', amount: null)),
              child: Text('Libur ${model.allowancePeriod.currentLabel}'),
            ),
            FilledButton(
              onPressed: () {
                final rawDigits = customController.text.replaceAll(
                  RegExp(r'[^0-9]'),
                  '',
                );
                final customAmount = rawDigits.isEmpty
                    ? null
                    : int.tryParse(rawDigits);
                Navigator.pop(dialog, (action: 'receive', amount: customAmount));
              },
              child: const Text('Catat penerimaan'),
            ),
          ],
        ),
      );
    } finally {
      customController.dispose();
    }
    if (!mounted || choice == null || model.busy) return;
    if (choice.action == 'skip') {
      final skipped = await model.skipAllowance();
      if (!mounted) return;
      note(
        context,
        skipped
            ? 'Uang saku ${model.allowancePeriod.currentLabel} dilewati (mode libur).'
            : (model.error ?? 'Gagal melewati uang saku.'),
      );
      return;
    }
    final received = await model.receiveAllowance(customAmount: choice.amount);
    if (received) SfxService.coin();
    if (!mounted) return;
    note(
      context,
      received
          ? 'Uang saku ${model.allowancePeriod.currentLabel} tercatat.'
          : (model.error ?? 'Gagal mencatat uang saku.'),
    );
  }

  String _capitalize(String text) =>
      text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    return buildPage(context);
  }

  Widget buildPage(BuildContext context) {
    final dream = model.activeDream;
    final plan = dream == null ? null : model.planFor(dream);
    final spent = model.spentThisWeek;
    final next = model.nextMission;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!model.tutorialDone) ...[
          KRow(
            'Panduan Koini (4 langkah)',
            'Baru pertama kali buka? Ketuk untuk melihat cara pakai.',
            color: KColors.gold,
            icon: const Icon(Icons.auto_awesome, color: KColors.gold),
            onTap: () => showFirstTimeGuide(
              context,
              onComplete: model.completeTutorial,
              onFinish: dream == null
                  ? () => openPage(context, KRoute.createDream)
                  : null,
            ),
          ),
          const Gap(10),
        ],
        KCard(
          bright: true,
          onTap: dream == null
              ? () => openPage(context, KRoute.createDream)
              : () => openPage(
                  context,
                  KRoute.dream,
                  pathParameters: {'id': dream.id},
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'RASI IMPIANKU',
                style: TextStyle(
                  letterSpacing: 1.2,
                  color: KColors.gold,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Gap(4),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        heading(
                          dream?.name ??
                              (store.dreams.isEmpty
                                  ? 'Impian pertamamu'
                                  : 'Impian berikutnya'),
                          size: 24,
                        ),
                        if (dream != null) ...[
                          const Gap(5),
                          heading(
                            rupiah(model.savedFor(dream)),
                            size: 29,
                            color: KColors.gold,
                          ),
                          Text('dari ${rupiah(dream.target)}'),
                        ] else
                          const Text('Pilih apa yang ingin kamu wujudkan.'),
                      ],
                    ),
                  ),
                  const SizedBox(width: 7),
                  if (dream != null)
                    dreamImage(dream)
                  else
                    const Illustration('bike', size: 76),
                ],
              ),
              Constellation(dream == null ? 0 : model.progress(dream)),
              if (dream != null) ...[
                heading(
                  model.remaining(dream) == 0
                      ? 'Impian tercapai! Ketuk kalau sudah dibeli.'
                      : '${percentOf(model.progress(dream))}% tercapai · Kurang ${rupiah(model.remaining(dream))}',
                  size: 15,
                ),
                if (plan != null && plan.remaining > 0) ...[
                  const Gap(3),
                  caption(
                    'Sekitar ${plan.weeks} minggu lagi (jatah Tabung ${rupiah(plan.weekly)} per minggu)',
                    color: KColors.mint,
                  ),
                ],
              ] else
                const Pill('Buat impian', selected: true),
            ],
          ),
        ),
        const Gap(10),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 7,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  heading('Uang sakuku', size: 20),
                  caption(
                    '${_capitalize(model.allowancePeriod.currentLabel)} ${rupiah(model.allowance)}',
                  ),
                ],
              ),
            ),
            const SizedBox(width: 7),
            KButton('Atur', small: true, onTap: widget.parentAccess),
          ],
        ),
        const Gap(6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: heading(
            'Total tiga toples ${rupiah(model.total)}',
            size: 24,
            color: KColors.mint,
          ),
        ),
        const Gap(8),
        Row(
          children: [
            for (final jar in Jar.values) ...[
              if (jar != Jar.tabung) const SizedBox(width: 8),
              Expanded(
                child: KCard(
                  border: KColors.jar(jar),
                  padding: const EdgeInsets.all(9),
                  radius: 19,
                  onTap: () => openPage(
                    context,
                    KRoute.jar,
                    pathParameters: {'jar': jar.name},
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: heading(
                                jar.label,
                                size: 16,
                                color: KColors.jar(jar),
                              ),
                            ),
                          ),
                          const SizedBox(width: 3),
                          Illustration(jarArt(jar), size: 24),
                        ],
                      ),
                      const Gap(12),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: heading(rupiah(model.balance(jar)), size: 21),
                      ),
                      if (!model.receivedThisWeek &&
                          (store.split[jar] ?? 0) > 0)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: caption('Jatah ${rupiah(store.split[jar]!)}'),
                        ),
                      const Gap(3),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        if (!model.receivedThisWeek && !model.allowanceSkipped) ...[
          const Gap(8),
          KRow(
            'Terima uang saku',
            'Rencana ${rupiah(model.allowance)} siap dicatat. Ketuk setelah uang ${model.allowancePeriod.currentLabel} diterima.',
            color: KColors.gold,
            bright: true,
            icon: const Icon(Icons.payments_outlined, color: KColors.gold),
            onTap: _handleReceiveAllowanceTap,
          ),
        ] else if (!model.receivedThisWeek && model.allowanceSkipped) ...[
          const Gap(8),
          KRow(
            'Mode libur ${model.allowancePeriod.currentLabel}',
            'Uang saku dilewati. Ketuk jika ternyata menerima uang saku.',
            icon: const Icon(Icons.beach_access_outlined, color: KColors.soft),
            onTap: () async {
              if (model.busy) return;
              final ok = await model.resumeAllowance();
              if (context.mounted) {
                note(
                  context,
                  ok
                      ? 'Kartu terima uang saku ditampilkan kembali.'
                      : (model.error ?? 'Gagal membuka kartu uang saku.'),
                );
              }
            },
          ),
        ],
        const Gap(11),
        if (!model.allMissionsCompleted)
          KCard(
            onTap: () =>
                openPage(context, KRoute.quiz, pathParameters: {'id': next.id}),
            child: Row(
              children: [
                const Mascot(coin: false, size: 40),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      caption('Misi hari ini', color: KColors.gold),
                      heading(next.name, size: 18),
                      caption('Hingga 15 bintang belajar'),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Pill('Main', selected: true),
              ],
            ),
          )
        else
          KCard(
            bright: !model.completedQuickQuizToday,
            border: model.completedQuickQuizToday ? KColors.mint : KColors.gold,
            onTap: () => openPage(
              context,
              KRoute.quiz,
              pathParameters: {'id': kQuickQuizMissionId},
            ),
            child: Row(
              children: [
                Icon(
                  model.completedQuickQuizToday
                      ? Icons.verified_outlined
                      : Icons.bolt_rounded,
                  color: model.completedQuickQuizToday
                      ? KColors.mint
                      : KColors.gold,
                  size: 32,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      caption(
                        'Kuis Kilat Hari Ini',
                        color: model.completedQuickQuizToday
                            ? KColors.mint
                            : KColors.gold,
                      ),
                      heading(
                        model.completedQuickQuizToday
                            ? 'Kuis Kilat Selesai ✓'
                            : '3 Soal Acak Harian',
                        size: 18,
                      ),
                      caption(
                        model.completedQuickQuizToday
                            ? 'Skor ${model.quickQuizScoreToday}/3 · Besok muncul 3 soal baru!'
                            : 'Hingga +6★ & jaga streak hari ini',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Pill(
                  model.completedQuickQuizToday ? 'Ulang' : 'Main',
                  selected: !model.completedQuickQuizToday,
                ),
              ],
            ),
          ),
        const Gap(9),
        KCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    caption(
                      'Jajan terpakai ${model.allowancePeriod.currentLabel}',
                    ),
                    heading(rupiah(spent), size: 23, color: KColors.peach),
                    caption('dari jatah ${rupiah(model.jajanAllocation)}'),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              KButton(
                'Catat uang',
                small: true,
                onTap: () => openPage(context, KRoute.transaction),
              ),
            ],
          ),
        ),
        if (model.canClaimNoSpendToday) ...[
          const Gap(9),
          KRow(
            'Tidak jajan',
            'Jaga streak & dapat +2★ hari ini.',
            color: KColors.mint,
            bright: true,
            icon: const Icon(
              Icons.local_fire_department_rounded,
              color: KColors.mint,
            ),
            onTap: () async {
              if (model.busy) return;
              final ok = await model.claimNoSpendDay();
              if (!context.mounted) return;
              if (ok) {
                SfxService.celebrate();
                note(context, 'Hebat! Streak terjaga & +2★ belajar.');
              } else {
                note(context, model.error ?? 'Belum bisa mencatat tidak jajan.');
              }
            },
          ),
        ] else if (model.claimedNoSpendToday) ...[
          const Gap(9),
          const KRow(
            'Tidak jajan ✓',
            'Streak terjaga & +2★ diterima hari ini.',
            color: KColors.mint,
            icon: Icon(Icons.verified_outlined, color: KColors.mint),
          ),
        ],
        const Gap(9),
        KRow(
          'Cek celengan',
          'Hitung uang tunaimu dan cocokkan dengan catatan.',
          color: KColors.mint,
          onTap: () => openPage(context, KRoute.piggyCheck),
        ),
        if (store.hasPlus) ...[
          const Gap(9),
          KRow(
            'Hadiah tugas / nilai',
            'Lihat tantangan dari Ayah/Bunda untuk tambah tabungan.',
            color: KColors.gold,
            onTap: () => openPage(context, KRoute.challenges),
          ),
          const Gap(9),
          KRow(
            'Janji bonus tabungan',
            'Cek janji bonus dari Ayah/Bunda saat tabunganmu utuh.',
            color: KColors.gold,
            onTap: () => openPage(context, KRoute.savingsBonus),
          ),
        ],
        const Gap(9),
        KRow(
          'Minggu ini',
          'Lihat ringkasan minggumu.',
          onTap: () => openPage(context, KRoute.weeklySummary),
        ),
      ],
    );
  }
}

@Preview(
  name: 'Beranda - saldo normal',
  group: 'Beranda',
  size: koiniPreviewSize,
)
Widget homePreview() =>
    KoiniPreviewHost(page: (context, store) => ChildShell(store: store));

@Preview(
  name: 'Beranda - saldo kosong',
  group: 'Beranda',
  size: koiniPreviewSize,
)
Widget emptyHomePreview() => KoiniPreviewHost(
  page: (context, store) => ChildShell(store: store),
  scenario: PreviewScenario.empty,
);

@Preview(name: 'Beranda - impian 40%', group: 'Beranda', size: koiniPreviewSize)
Widget dreamHomePreview() => KoiniPreviewHost(
  page: (context, store) => ChildShell(store: store),
  scenario: PreviewScenario.dream,
);

@Preview(
  name: 'Beranda - misi selesai',
  group: 'Beranda',
  size: koiniPreviewSize,
)
Widget completedHomePreview() => KoiniPreviewHost(
  page: (context, store) => ChildShell(store: store),
  scenario: PreviewScenario.missionsComplete,
);
