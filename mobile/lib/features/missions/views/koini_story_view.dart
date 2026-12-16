import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/missions/viewmodels/koini_story_viewmodel.dart';
import 'package:koini/previews/preview_data.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/koini_store.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<KoiniStoryViewModel, KoiniStoryView>(
      (ref, view) => KoiniStoryViewModel(view.store),
    );

class KoiniStoryView extends ConsumerStatefulWidget {
  const KoiniStoryView({
    super.key,
    required this.store,
    required this.parentAccess,
  });
  final KoiniStore store;
  final VoidCallback parentAccess;

  @override
  ConsumerState<KoiniStoryView> createState() => _KoiniStoryViewState();
}

class _KoiniStoryViewState extends ConsumerState<KoiniStoryView> {
  late final _provider = _viewModelProvider(widget);
  KoiniStoryViewModel get model => ref.read(_provider);

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    final permitted = model.permitted;
    const topics = KoiniStoryViewModel.topics;
    return KPage(
      title: 'Cerita dengan Koini',
      subtitle: 'Pilih topik, belajar bersama',
      children: [
        KCallout('Koini', model.message),
        const Gap(),
        heading('Topik cerita', size: 19),
        const Gap(),
        for (var i = 0; i < topics.length; i++) ...[
          KRow(
            topics[i].$1,
            topics[i].$2,
            color: model.current == i ? KColors.gold : null,
            onTap: () => model.select(i),
          ),
          const Gap(),
        ],
        caption('Cerita edukasi mengikuti topik pilihanmu.'),
        const Gap(24),
        KButton(
          permitted ? 'Baca cerita' : 'Ajak Ayah/Bunda',
          onTap: () {
            if (permitted) {
              model.reveal();
            } else if (!model.hasPlus) {
              plusGate(
                context,
                yearly: false,
                feature: 'Cerita Koini',
                parentAccess: widget.parentAccess,
              );
            } else {
              widget.parentAccess();
            }
          },
        ),
      ],
    );
  }
}

@Preview(name: 'Cerita dengan Koini', group: 'Misi', size: koiniPreviewSize)
Widget storyPreview() => KoiniPreviewHost(
  page: (context, store) =>
      KoiniStoryView(store: store, parentAccess: () => openParentArea(context)),
  scenario: PreviewScenario.plus,
  returnPage: (context, store) =>
      ChildShell(store: store, initialTab: ChildTab.missions),
);
