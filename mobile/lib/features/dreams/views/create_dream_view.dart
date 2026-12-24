import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/dreams/viewmodels/dream_creation_viewmodel.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/previews/preview_data.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/koini_store.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<DreamCreationViewModel, CreateDreamView>(
      (ref, view) => DreamCreationViewModel(view.store),
    );

class CreateDreamView extends ConsumerStatefulWidget {
  const CreateDreamView({super.key, required this.store});
  final KoiniStore store;

  @override
  ConsumerState<CreateDreamView> createState() => _CreateDreamViewState();
}

class _CreateDreamViewState extends ConsumerState<CreateDreamView> {
  final nameField = TextEditingController();
  final targetField = TextEditingController();
  late final _provider = _viewModelProvider(widget);
  DreamCreationViewModel get form => ref.read(_provider);

  @override
  void dispose() {
    nameField.dispose();
    targetField.dispose();
    super.dispose();
  }

  Future<void> save() async {
    FocusScope.of(context).unfocus();
    if (form.busy) return;
    final saved = await form.save();
    if (!mounted) return;
    if (!saved) {
      await kSheet(context, 'Lengkapi impianmu', form.error!, error: true);
      return;
    }
    await openPage<void>(
      context,
      KRoute.celebration,
      extra: Celebration(
        title: 'Impian tersimpan!',
        message: '${form.dreamName}\nYuk, mulai menabung sedikit demi sedikit.',
        button: 'Selesai',
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    return buildPage(context);
  }

  Widget buildPage(BuildContext context) {
    final plan = form.plan;
    return KPage(
      title: 'Buat impian',
      footer: KButton('Simpan impian', onTap: form.busy ? null : save),
      children: [
        heading('Pilih kategori impian', size: 16),
        caption(
          'Kategori hanya untuk gambarnya. Nama impian bebas kamu tulis.',
        ),
        const Gap(6),
        for (var row = 0; row < dreamCategories.length; row += 3) ...[
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, (label, image))
                    in dreamCategories.skip(row).take(3).indexed) ...[
                  if (i != 0) const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: image == form.image,
                      child: KCard(
                        border: image == form.image ? KColors.gold : null,
                        bright: image == form.image,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                        onTap: () => form.selectImage(image),
                        child: Column(
                          children: [
                            Illustration(dreamArt[image], size: 57),
                            const Gap(2),
                            caption(label, align: TextAlign.center),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Gap(8),
        ],
        KField(
          'Nama impian',
          nameField,
          hint: 'Contoh: Ke Dufan',
          length: 32,
          onChanged: form.changeName,
        ),
        const Gap(10),
        KField(
          'Harga target',
          targetField,
          numeric: true,
          hint: '100.000',
          onChanged: form.changeTarget,
        ),
        const Gap(),
        KCallout(
          form.weekly > 0
              ? 'Jatah Tabung ${rupiah(form.weekly)} per minggu'
              : 'Jatah Tabung masih Rp0',
          form.weekly == 0
              ? 'Minta Ayah/Bunda mengisi jatah Tabung supaya perkiraan minggunya muncul.'
              : plan == null
              ? 'Isi harga untuk melihat perkiraannya.'
              : '${rupiah(plan.target)} ÷ ${rupiah(plan.weekly)} = sekitar ${plan.weeks} minggu.',
        ),
      ],
    );
  }
}

@Preview(
  name: 'Buat impian dan ubah target',
  group: 'Impian',
  size: koiniPreviewSize,
)
Widget createDreamPreview() => KoiniPreviewHost(
  page: (context, store) => CreateDreamView(store: store),
  scenario: PreviewScenario.dream,
  returnPage: (context, store) =>
      ChildShell(store: store, initialTab: ChildTab.dreams),
);
