import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/dreams/viewmodels/dreams_viewmodel.dart';
import 'package:koini/features/dreams/widgets/dream_image.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/previews/preview_data.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/sfx_service.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<DreamsViewModel, DreamDetailView>(
      (ref, view) => DreamsViewModel(view.store),
    );

class DreamDetailView extends ConsumerStatefulWidget {
  const DreamDetailView({
    super.key,
    required this.store,
    required this.id,
    this.parentAccess,
  });
  final KoiniStore store;
  final String id;
  final VoidCallback? parentAccess;

  @override
  ConsumerState<DreamDetailView> createState() => _DreamDetailViewState();
}

class _DreamDetailViewState extends ConsumerState<DreamDetailView> {
  KoiniStore get store => widget.store;
  late final _provider = _viewModelProvider(widget);
  DreamsViewModel get model => ref.read(_provider);

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    final dream = model.find(widget.id);
    if (dream == null) {
      return KPage(
        title: 'Detail impian',
        footer: KButton('Kembali', onTap: () => Navigator.pop(context)),
        children: const [
          KCallout(
            'Impian diperbarui',
            'Data impian sedang disinkronkan. Kembali ke daftar impian untuk melihat perubahan.',
          ),
        ],
      );
    }
    final progress = model.progress(dream);
    final remaining = model.remaining(dream);
    final next = [
      25,
      50,
      100,
    ].where((value) => progress * 100 < value).firstOrNull;
    return KPage(
      title: dream.name,
      footer: KButton(
        remaining == 0 ? 'Daftar impian' : 'Tambah tabungan',
        onTap: remaining == 0
            ? () => Navigator.pop(context)
            : () => openPage(
                context,
                KRoute.transaction,
                extra: (
                  kind: EntryKind.save,
                  dream: dream,
                  source: null,
                  destination: null,
                ),
              ),
      ),
      children: [
        const Gap(12),
        Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: KColors.gold.withValues(alpha: .14),
                  blurRadius: 40,
                  spreadRadius: 10,
                ),
              ],
            ),
            child: dreamImage(dream, size: 112),
          ),
        ),
        const Gap(8),
        caption('Sudah ditabung', align: TextAlign.center),
        heading(
          rupiah(model.savedFor(dream)),
          size: 37,
          color: KColors.gold,
          align: TextAlign.center,
        ),
        Constellation(progress),
        caption(
          '${(progress * 100).round()}% · Target ${rupiah(dream.target)} · Kurang ${rupiah(remaining)}',
          align: TextAlign.center,
        ),
        if (remaining > 0 && model.availableSavings > 0) ...[
          const Gap(12),
          KRow(
            'Masukkan tabungan ke ${dream.name}',
            'Ada ${rupiah(model.availableSavings)} di Tabung belum dialokasikan. '
                'Ketuk untuk masukkan ${rupiah(min(model.availableSavings, remaining))}.',
            color: KColors.gold,
            bright: true,
            icon: const Icon(Icons.savings_outlined, color: KColors.gold),
            onTap: () async {
              if (model.busy) return;
              final ok = await model.allocateAvailable(dream);
              if (!context.mounted) return;
              if (ok) {
                if (model.remaining(dream) == 0) {
                  SfxService.celebrate();
                } else {
                  SfxService.coin();
                }
                note(context, 'Tabungan dimasukkan ke ${dream.name}!');
              } else {
                note(context, model.error ?? 'Belum bisa memasukkan tabungan.');
              }
            },
          ),
        ],
        const Gap(15),
        heading('Jejak langkahmu', size: 18),
        const Gap(6),
        Row(
          children: [
            for (final milestone in [25, 50, 100]) ...[
              if (milestone != 25) const SizedBox(width: 6),
              Expanded(
                child: KCard(
                  border: milestone == next
                      ? KColors.gold
                      : progress * 100 >= milestone
                      ? KColors.mint
                      : null,
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 3,
                  ),
                  child: Column(
                    children: [
                      heading(
                        '$milestone%',
                        size: 19,
                        color: progress * 100 >= milestone
                            ? KColors.mint
                            : milestone == next
                            ? KColors.gold
                            : Colors.white,
                      ),
                      caption(
                        progress * 100 >= milestone
                            ? (milestone == 100 ? 'Terwujud' : 'Terlewati')
                            : milestone == next
                            ? 'Berikutnya'
                            : 'Menunggu',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const Gap(),
        KCallout(
          remaining == 0 ? 'Impian terwujud!' : 'Makin dekat!',
          remaining == 0 ? 'Ajak Ayah/Bunda merayakan.' : 'Terus menabung, ya!',
        ),
        const Gap(9),
        if (remaining > 0)
          KButton(
            'Simulasi',
            secondary: true,
            onTap: () {
              final plan = model.simulation(dream);
              kSheet(
                context,
                'Simulasi impian',
                'Dengan ${rupiah(plan.weekly)} per minggu, '
                    '${dream.name} bisa tercapai dalam ${plan.weeks} minggu.',
              );
            },
          ),
      ],
    );
  }
}

@Preview(name: 'Detail sepeda - 40%', group: 'Impian', size: koiniPreviewSize)
Widget dreamDetailPreview() => KoiniPreviewHost(
  page: (context, store) => DreamDetailView(
    store: store,
    id: store.activeDream!.id,
    parentAccess: () => openParentArea(context),
  ),
  scenario: PreviewScenario.dream,
  returnPage: (context, store) =>
      ChildShell(store: store, initialTab: ChildTab.dreams),
);
