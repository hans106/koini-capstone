import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/transactions/viewmodels/transaction_history_viewmodel.dart';
import 'package:koini/features/transactions/widgets/transaction_summary.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/koini_store.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<TransactionHistoryViewModel, TransactionHistoryView>(
      (ref, view) => TransactionHistoryViewModel(view.store),
    );

class TransactionHistoryView extends ConsumerStatefulWidget {
  const TransactionHistoryView({
    super.key,
    required this.store,
    required this.onStructured,
  });
  final KoiniStore store;
  final VoidCallback onStructured;

  @override
  ConsumerState<TransactionHistoryView> createState() =>
      _TransactionHistoryViewState();
}

class _TransactionHistoryViewState
    extends ConsumerState<TransactionHistoryView> {
  KoiniStore get store => widget.store;
  late final _provider = _viewModelProvider(widget);
  TransactionHistoryViewModel get model => ref.read(_provider);

  Future<void> _confirmDelete(BuildContext context, MoneyEntry entry) async {
    final detail = entry.note.isEmpty
        ? '${entry.kind.label} · ${rupiah(entry.amount)}'
        : '${entry.kind.label} · ${rupiah(entry.amount)} (${entry.note})';
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialog) => AlertDialog(
        title: heading('Hapus transaksi?'),
        content: Text(
          '$detail\n\nMenghapus transaksi ini akan mengembalikan saldo toples seperti sebelumnya.',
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
    final ok = await model.deleteEntry(entry);
    if (!context.mounted) return;
    note(
      context,
      ok ? 'Transaksi dihapus.' : (model.error ?? 'Gagal menghapus transaksi.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    return buildPage(context);
  }

  Widget buildPage(BuildContext context) {
    final groups = model.byDate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: caption('Ringkasan minggu ini')),
            TextButton(
              onPressed: widget.onStructured,
              child: const Text('Lihat rincian'),
            ),
          ],
        ),
        Totals(model.totals),
        const Gap(16),
        if (groups.isEmpty) ...[
          const KCallout(
            'Belum ada catatan',
            'Catat uang yang kamu terima atau pakai hari ini.',
          ),
          const Gap(14),
        ],
        for (final group in groups.entries) ...[
          heading(model.labelFor(group.key), size: 16),
          const Gap(6),
          for (final entry in group.value) ...[
            EntryRow(entry, onTap: () => _confirmDelete(context, entry)),
            const Gap(8),
          ],
          const Gap(6),
        ],
        const Gap(6),
        KButton(
          'Catat uang baru',
          onTap: () => openPage(context, KRoute.transaction),
        ),
      ],
    );
  }
}

@Preview(name: 'Riwayat transaksi', group: 'Transaksi', size: koiniPreviewSize)
Widget historyPreview() => KoiniPreviewHost(
  page: (context, store) =>
      ChildShell(store: store, initialTab: ChildTab.history),
);
