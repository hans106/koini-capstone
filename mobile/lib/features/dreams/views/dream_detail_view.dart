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

  Future<void> _confirmPurchase(BuildContext context, Dream dream) async {
    final saved = model.savedFor(dream);
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialog) => AlertDialog(
        title: heading('Tandai sudah dibeli?'),
        content: Text(
          'Saldo toples Tabung akan berkurang ${rupiah(saved)} untuk ${dream.name} '
          'agar cocok dengan uang fisik di celengan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Ya, sudah dibeli'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted || model.busy) return;
    final ok = await model.purchaseDream(dream);
    if (!context.mounted) return;
    if (ok) {
      SfxService.celebrate();
      note(context, '${dream.name} ditandai sudah dibeli!');
    } else {
      note(context, model.error ?? 'Belum bisa mencatat pembelian.');
    }
  }

  Future<void> _editDream(BuildContext context, Dream dream) async {
    final nameCtrl = TextEditingController(text: dream.name);
    final targetCtrl = TextEditingController(
      text: formatRupiahInput(dream.target),
    );
    ({String name, int target})? input;
    try {
      input = await showDialog<({String name, int target})>(
        context: context,
        useRootNavigator: false,
        builder: (dialog) => AlertDialog(
          title: heading('Ubah impian'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama impian',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: targetCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [RupiahInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Harga target',
                    prefixText: 'Rp ',
                    border: OutlineInputBorder(),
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
            FilledButton(
              onPressed: () {
                final raw = targetCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                final parsed = int.tryParse(raw) ?? 0;
                Navigator.pop(dialog, (name: nameCtrl.text, target: parsed));
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      );
    } finally {
      nameCtrl.dispose();
      targetCtrl.dispose();
    }
    if (input == null || !context.mounted || model.busy) return;
    final ok = await model.updateDream(
      dream,
      name: input.name,
      target: input.target,
    );
    if (!context.mounted) return;
    note(
      context,
      ok ? 'Impian diperbarui.' : (model.error ?? 'Gagal mengubah impian.'),
    );
  }

  Future<void> _deleteDream(BuildContext context, Dream dream) async {
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialog) => AlertDialog(
        title: heading('Hapus impian?'),
        content: const Text(
          'Tabungan yang sudah terkumpul akan kembali ke toples Tabung umum.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted || model.busy) return;
    final ok = await model.deleteDream(dream);
    if (!context.mounted) return;
    if (ok) {
      Navigator.pop(context);
      note(context, 'Impian dihapus.');
    } else {
      note(context, model.error ?? 'Gagal menghapus impian.');
    }
  }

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
    final purchased = model.isPurchased(dream);
    final plan = model.planFor(dream);
    final next = [
      10,
      25,
      50,
      75,
      100,
    ].where((value) => progress * 100 < value).firstOrNull;

    Widget milestoneTile(int milestone) {
      final reached = progress * 100 >= milestone;
      final isNext = milestone == next;
      return Expanded(
        child: KCard(
          border: isNext
              ? KColors.gold
              : reached
              ? KColors.mint
              : null,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
          child: Column(
            children: [
              heading(
                '$milestone%',
                size: 19,
                color: reached
                    ? KColors.mint
                    : isNext
                    ? KColors.gold
                    : Colors.white,
              ),
              caption(
                reached
                    ? (milestone == 100 ? 'Terwujud' : 'Terlewati')
                    : isNext
                    ? 'Berikutnya'
                    : 'Menunggu',
              ),
            ],
          ),
        ),
      );
    }

    return KPage(
      title: dream.name,
      footer: KButton(
        remaining == 0 || purchased ? 'Daftar impian' : 'Tambah tabungan',
        onTap: remaining == 0 || purchased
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
          remaining == 0
              ? '${percentOf(progress)}% · Target ${rupiah(dream.target)} · Tercapai!'
              : '${percentOf(progress)}% · Target ${rupiah(dream.target)} · Kurang ${rupiah(remaining)}',
          align: TextAlign.center,
        ),
        if (!purchased && remaining > 0) ...[
          const Gap(3),
          caption(
            model.featured?.id != dream.id
                ? 'Dimulai setelah impian utama tercapai.'
                : plan == null
                ? 'Jatah Tabung masih Rp0, jadi perkiraan minggunya belum ada.'
                : '${rupiah(remaining)} ÷ ${rupiah(plan.weekly)} per minggu = sekitar ${plan.weeks} minggu lagi',
            color: KColors.mint,
            align: TextAlign.center,
          ),
        ],
        if (purchased) ...[
          const Gap(10),
          const Center(
            child: Pill(
              'Sudah dibeli',
              selected: true,
              color: KColors.mint,
              icon: Icons.check_circle_outline,
            ),
          ),
        ],
        if (!purchased && remaining > 0 && model.availableSavings > 0) ...[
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
        const Gap(8),
        Row(
          children: [
            for (final milestone in const [10, 25, 50]) ...[
              if (milestone != 10) const SizedBox(width: 8),
              milestoneTile(milestone),
            ],
          ],
        ),
        const Gap(8),
        Row(
          children: [
            for (final milestone in const [75, 100]) ...[
              if (milestone != 75) const SizedBox(width: 8),
              milestoneTile(milestone),
            ],
            // Empty third slot keeps 75%/100% the same width as the row above.
            const SizedBox(width: 8),
            const Expanded(child: SizedBox()),
          ],
        ),
        const Gap(),
        KCallout(
          purchased
              ? 'Impian sudah terbeli!'
              : remaining == 0
              ? 'Impian terwujud!'
              : 'Makin dekat!',
          purchased
              ? 'Catatan tabungan impian ini sudah dipotong saat pembelian.'
              : remaining == 0
              ? 'Ajak Ayah/Bunda merayakan.'
              : 'Terus menabung, ya!',
        ),
        if (remaining == 0 && !purchased) ...[
          const Gap(9),
          KButton(
            'Tandai sudah dibeli',
            onTap: model.busy ? null : () => _confirmPurchase(context, dream),
          ),
        ],
        const Gap(9),
        if (remaining > 0 && plan != null) ...[
          KButton(
            'Simulasi',
            secondary: true,
            onTap: () {
              kSheet(
                context,
                'Simulasi impian',
                'Dengan ${rupiah(plan.weekly)} per minggu, '
                    '${dream.name} bisa tercapai dalam ${plan.weeks} minggu.',
              );
            },
          ),
          const Gap(9),
        ],
        if (!purchased) ...[
          if (model.featured?.id != dream.id && remaining > 0) ...[
            KRow(
              'Jadikan impian utama',
              'Tabungan otomatis akan diarahkan ke ${dream.name}.',
              color: KColors.gold,
              icon: const Icon(Icons.star_outline, color: KColors.gold),
              onTap: () async {
                if (model.busy) return;
                final ok = await model.setPrimaryDream(dream);
                if (!context.mounted) return;
                note(
                  context,
                  ok
                      ? '${dream.name} menjadi impian utama.'
                      : (model.error ?? 'Gagal mengatur impian utama.'),
                );
              },
            ),
            const Gap(8),
          ],
          KRow(
            'Ubah impian',
            'Ganti nama atau harga target.',
            icon: const Icon(Icons.edit_outlined, color: KColors.gold),
            onTap: () => _editDream(context, dream),
          ),
          const Gap(8),
          KRow(
            'Hapus impian',
            'Tabungan yang terkumpul kembali ke toples Tabung umum.',
            color: KColors.error,
            icon: const Icon(Icons.delete_outline, color: KColors.error),
            onTap: () => _deleteDream(context, dream),
          ),
        ],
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
