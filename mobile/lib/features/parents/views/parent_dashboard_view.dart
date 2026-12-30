import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/parents/viewmodels/parent_overview_viewmodel.dart';
import 'package:koini/features/parents/widgets/dream_report.dart';
import 'package:koini/features/parents/widgets/period_widgets.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/previews/preview_data.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/koini_store.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<ParentOverviewViewModel, ParentDashboardView>(
      (ref, view) => ParentOverviewViewModel(view.store),
    );

class ParentDashboardView extends ConsumerStatefulWidget {
  const ParentDashboardView({super.key, required this.store});
  final KoiniStore store;

  @override
  ConsumerState<ParentDashboardView> createState() =>
      _ParentDashboardViewState();
}

class _ParentDashboardViewState extends ConsumerState<ParentDashboardView> {
  KoiniStore get store => widget.store;
  late final _provider = _viewModelProvider(widget);
  ParentOverviewViewModel get model => ref.read(_provider);

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    final dream = model.dream;
    final saved = model.savings;
    final spent = model.spent;
    final change = model.weeklyChange;
    return KPage(
      title: 'Ringkasan orang tua',
      subtitle: '${model.child} · ${dateLabel(model.periodStart)}',
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KButton(
            'Grafik minggu ini',
            onTap: () => openPage(context, KRoute.parentReport),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keluar ke profil anak'),
          ),
        ],
      ),
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: Pill(
            'Area Ayah/Bunda · PIN terverifikasi',
            color: KColors.mint,
            icon: Icons.lock_outline,
          ),
        ),
        const Gap(),
        KCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              caption('Tabungan minggu ini'),
              heading(rupiah(saved), size: 27, color: KColors.mint),
              caption(
                '${change > 0 ? '+' : ''}${rupiah(change)} dari minggu lalu',
              ),
              caption('Catatan tabungan anak.'),
            ],
          ),
        ),
        const Gap(),
        if (dream != null) ...[
          DreamReport(
            dream: dream,
            saved: model.savedFor(dream),
            progress: model.progress(dream),
          ),
          const Gap(),
        ] else ...[
          const KCallout(
            'Belum ada impian',
            'Progres impian anak akan muncul di sini.',
          ),
          const Gap(),
        ],
        Row(
          children: [
            Expanded(
              child: Stat(
                'Misi selesai',
                model.missionFraction,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Stat(
                'Jajan tercatat',
                rupiah(spent),
                color: KColors.peach,
              ),
            ),
          ],
        ),
        const Gap(),
        KRow(
          'Atur uang saku & batas jajan',
          '${rupiah(store.allowance)} ${store.allowancePeriod.perLabel} · Batas ${rupiah(store.dailyLimit)} per hari',
          onTap: () => openPage(context, KRoute.allowance),
        ),
        const Gap(),
        KRow(
          'Koini Plus',
          model.plan == Plan.free
              ? 'Paket sekarang: ${model.plan.label} · Klik lihat Koini Plus'
              : 'Paket aktif: ${model.plan.label}',
          color: KColors.gold,
          onTap: () => showPlus(context),
        ),
        const Gap(),
        KRow(
          'Hadiah tugas / nilai',
          'Buat tantangan & konfirmasi hadiah · Koini Plus',
          onTap: () {
            if (store.hasPlus) {
              openPage(context, KRoute.parentChallenges);
            } else {
              plusGate(
                context,
                yearly: false,
                feature: 'Hadiah tugas / nilai',
                parentAccess: () => showPlus(context),
              );
            }
          },
        ),
        const Gap(),
        KRow(
          'Janji bonus tabungan',
          'Janji bonus untuk menjaga tabungan · Koini Plus',
          onTap: () {
            if (store.hasPlus) {
              openPage(context, KRoute.parentSavingsBonus);
            } else {
              plusGate(
                context,
                yearly: false,
                feature: 'Janji bonus tabungan',
                parentAccess: () => showPlus(context),
              );
            }
          },
        ),
        const Gap(),
        KRow(
          'Rapor bulanan',
          'Ringkasan belajar sebulan · Plus',
          onTap: () => openPlus(
            context,
            store,
            () => openPage(context, KRoute.monthlyReport),
            feature: 'Rapor Bulanan',
          ),
        ),
        const Gap(),
        KRow(
          'Setelan orang tua',
          'Uang saku dan PIN',
          onTap: () => openPage(context, KRoute.parentSettings),
        ),
        const Gap(),
        PeriodChart(title: 'Pemakaian minggu ini', buckets: model.buckets),
      ],
    );
  }
}

@Preview(
  name: 'Ringkasan orang tua',
  group: 'Orang tua',
  size: koiniPreviewSize,
)
Widget parentDashboardPreview() => KoiniPreviewHost(
  page: (context, store) => ParentDashboardView(store: store),
  scenario: PreviewScenario.dream,
  returnPage: (context, store) =>
      ChildShell(store: store, initialTab: ChildTab.profile),
);
