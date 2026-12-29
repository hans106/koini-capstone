import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/transactions/viewmodels/transaction_viewmodel.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/previews/preview_data.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/sfx_service.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<TransactionViewModel, AddTransactionView>(
      (ref, view) => TransactionViewModel(
        view.store,
        kind: view.kind,
        dream: view.dream,
        destination: view.destination,
        source: view.source,
        initialAmount: view.initialAmount,
      ),
    );

class AddTransactionView extends ConsumerStatefulWidget {
  const AddTransactionView({
    super.key,
    required this.store,
    this.kind = EntryKind.spend,
    this.dream,
    this.destination,
    this.source,
    this.initialAmount,
    this.initialNote,
  });
  final KoiniStore store;
  final EntryKind kind;
  final Dream? dream;
  final Jar? destination;
  final Jar? source;
  final int? initialAmount;
  final String? initialNote;

  @override
  ConsumerState<AddTransactionView> createState() => _AddTransactionViewState();
}

class _AddTransactionViewState extends ConsumerState<AddTransactionView> {
  final memo = TextEditingController();
  late final _provider = _viewModelProvider(widget);
  TransactionViewModel get form => ref.read(_provider);
  EntryKind get kind => form.kind;
  Dream? get dream => form.dream;
  int get amount => form.amount;

  @override
  void initState() {
    super.initState();
    if (widget.initialNote case final text?) {
      memo.text = text;
    }
  }

  @override
  void dispose() {
    memo.dispose();
    super.dispose();
  }

  Future<void> save({bool overLimit = false}) async {
    FocusScope.of(context).unfocus();
    if (amount == 0) {
      await kSheet(
        context,
        'Nominalnya masih kosong',
        'Ketik dulu jumlah uangnya, ya.',
      );
      return;
    }
    if (form.busy) return;
    if (form.exceedsDailyLimit && !overLimit) {
      await kSheet(
        context,
        'Kebutuhan mendadak?',
        'Ini melebihi batas jajan hari ini. Kalau memang perlu, misalnya sakit atau lapar, catat saja dan ceritakan ke Ayah/Bunda.',
        primary: 'Ya, catat',
        secondary: 'Batal',
        action: () => save(overLimit: true),
      );
      return;
    }
    final saved = await form.save(memo.text, overLimit: overLimit);
    if (!mounted) return;
    if (!saved) {
      await kSheet(
        context,
        'Periksa nominalnya',
        form.error!,
        primary: 'Ubah nominal',
        error: true,
      );
      return;
    }
    final completed = form.completed;
    if (completed) {
      SfxService.celebrate();
    } else {
      SfxService.coin();
    }
    await openPage<void>(
      context,
      KRoute.celebration,
      extra: Celebration(
        header: completed ? 'Impian tercapai' : null,
        title: completed ? 'Hore, kamu berhasil!' : 'Tersimpan!',
        message: completed
            ? 'Kamu sudah tekun menabung. Ajak Ayah/Bunda untuk melihat catatan impianmu.'
            : '${kind.label} ${rupiah(amount)}\nKoini hanya mencatat uang saku.',
        details: completed
            ? [
                KCard(
                  border: KColors.gold,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      heading(dream!.name, size: 19),
                      caption(rupiah(form.savedForDream)),
                      const Gap(9),
                      const GoalProgress(1, color: KColors.mint),
                    ],
                  ),
                ),
                const Gap(),
                const KCallout(
                  'Saatnya ajak Ayah/Bunda',
                  'Lihat impianmu bersama dan tentukan langkah selanjutnya.',
                ),
              ]
            : [],
        button: completed ? 'Kembali ke impian' : 'Selesai',
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  Widget jarPicker(String label, Jar selected, ValueChanged<Jar> choose) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          caption(label),
          const Gap(5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final jar in Jar.values)
                Pill(
                  jar.label,
                  selected: selected == jar,
                  color: KColors.jar(jar),
                  onTap: () => choose(jar),
                ),
            ],
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    return buildPage(context);
  }

  Widget buildPage(BuildContext context) {
    final spending = form.spendingThisWeek;
    final options = [
      EntryKind.spend,
      EntryKind.save,
      EntryKind.give,
      EntryKind.income,
      EntryKind.transfer,
    ];
    return KPage(
      title: kind == EntryKind.bonus ? 'Catat hadiah' : 'Catat uangmu',
      footer: KButton('Simpan', onTap: form.busy ? null : save),
      children: [
        if (widget.kind != EntryKind.bonus && widget.dream == null) ...[
          caption('Pilih kategori'),
          const Gap(8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options)
                Pill(
                  option.label,
                  selected: kind == option,
                  onTap: () => form.chooseKind(option),
                ),
            ],
          ),
          const Gap(12),
        ],
        KCard(
          bright: true,
          child: Row(
            children: [
              const Text('Nominal'),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: heading(
                      rupiah(amount),
                      size: 30,
                      color: KColors.gold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Gap(8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final step in const [5000, 10000, 20000, 50000])
              Pill(
                '+${step ~/ 1000}rb',
                onTap: form.busy ? null : () => form.addQuickAmount(step),
              ),
          ],
        ),
        const Gap(8),
        KField('Catatan (opsional)', memo, hint: kind.label),
        const Gap(14),
        Keypad(onDigit: form.enterDigit),
        const Gap(12),
        if (kind == EntryKind.spend) ...[
          KCard(
            border: KColors.peach,
            child: caption(
              'Jajan terpakai ${rupiah(spending)} ${widget.store.allowancePeriod.currentLabel}.\n'
              'Sisa toples Jajan ${rupiah(form.balance(Jar.jajan))} · '
              'Sisa batas hari ini ${rupiah(form.remainingDailyLimit)} '
              '(maks ${rupiah(form.dailyLimit)}/hari).'
              '${!widget.store.receivedThisPeriod && form.balance(Jar.jajan) == 0 ? '\nKetuk "Terima uang saku" di Beranda dulu supaya toples terisi.' : ''}',
              color: KColors.peach,
            ),
          ),
          if (form.hasPlus) ...[
            const Gap(9),
            caption('Kategori pengeluaran'),
            const Gap(6),
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final name in categories)
                  Pill(
                    name,
                    selected: form.category == name,
                    onTap: () => form.chooseCategory(name),
                  ),
              ],
            ),
          ],
        ],
        if (kind == EntryKind.give)
          caption(
            'Sisa toples Berbagi ${rupiah(form.balance(Jar.berbagi))}.',
            color: KColors.lavender,
          ),
        if (kind == EntryKind.transfer) ...[
          jarPicker('Dari toples', form.source, form.chooseSource),
          const Gap(8),
        ],
        if (kind == EntryKind.income ||
            kind == EntryKind.transfer ||
            kind == EntryKind.bonus)
          jarPicker('Ke toples', form.destination, form.chooseDestination),
        if (kind == EntryKind.save) ...[
          caption('Tujuan tabungan'),
          const Gap(5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item
                  in widget.dream == null ? form.activeDreams : [widget.dream!])
                Pill(
                  item.name,
                  selected: dream?.id == item.id,
                  onTap: () => form.chooseDream(item),
                ),
              if (widget.dream == null)
                Pill(
                  'Toples Tabung',
                  selected: dream == null,
                  onTap: () => form.chooseDream(null),
                ),
            ],
          ),
          if (dream != null) ...[
            const Gap(6),
            caption(
              'Sisa target ${dream!.name}: ${rupiah(form.remainingForDream)}',
              color: KColors.gold,
            ),
            const Gap(8),
            caption('Sumber tabungan'),
            const Gap(5),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Pill(
                  'Uang tunai baru',
                  selected: form.savingSource == null,
                  onTap: () => form.chooseSavingSource(null),
                ),
                if (form.availableSavings > 0)
                  Pill(
                    'Tabung (${rupiah(form.availableSavings)})',
                    selected: form.savingSource == Jar.tabung,
                    onTap: () => form.chooseSavingSource(Jar.tabung),
                  ),
                for (final jar in const [Jar.jajan, Jar.berbagi])
                  Pill(
                    jar.label,
                    selected: form.savingSource == jar,
                    onTap: () => form.chooseSavingSource(jar),
                  ),
              ],
            ),
            const Gap(5),
            caption(switch (form.savingSource) {
              null =>
                'Menambah saldo Tabung sekaligus menaikkan progres ${dream!.name}.',
              Jar.tabung =>
                'Mengalokasikan tabungan yang belum dibagi (${rupiah(form.availableSavings)}) ke ${dream!.name}.',
              final jar =>
                'Memindahkan uang dari toples ${jar.label} ke ${dream!.name}.',
            }),
          ],
        ],
      ],
    );
  }
}

@Preview(name: 'Catat transaksi', group: 'Transaksi', size: koiniPreviewSize)
Widget transactionPreview() => KoiniPreviewHost(
  page: (context, store) => AddTransactionView(store: store),
  returnPage: (context, store) =>
      ChildShell(store: store, initialTab: ChildTab.history),
);

@Preview(
  name: 'Catat transaksi - saldo kurang',
  group: 'Transaksi',
  size: koiniPreviewSize,
)
Widget lowBalancePreview() => KoiniPreviewHost(
  page: (context, store) => AddTransactionView(store: store),
  scenario: PreviewScenario.lowBalance,
  returnPage: (context, store) =>
      ChildShell(store: store, initialTab: ChildTab.history),
);
