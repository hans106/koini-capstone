import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/core/providers/app_providers.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/services/auth_service.dart';
import 'package:koini/services/koini_store.dart';

class KoiniApp extends StatelessWidget {
  const KoiniApp({super.key, required this.store, this.authService});

  final KoiniStore store;
  final AuthService? authService;

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [
      koiniStoreProvider.overrideWithValue(store),
      if (authService case final service?)
        authServiceProvider.overrideWithValue(service),
    ],
    child: const _App(),
  );
}

class _App extends ConsumerWidget {
  const _App();

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Koini',
    debugShowCheckedModeBanner: false,
    // Android's stretch overscroll squashes text and cuts the sky background.
    scrollBehavior: const MaterialScrollBehavior().copyWith(overscroll: false),
    theme: koiniTheme(),
    routerConfig: ref.watch(routerProvider),
    builder: (context, child) {
      if (!kIsWeb || child == null) return child ?? const SizedBox.shrink();
      return LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth <= 480) return child;
          return ColoredBox(
            color: const Color(0xFF060921),
            child: Center(
              child: Container(
                width: 420,
                height: constraints.maxHeight.clamp(0, 880),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: KColors.sky,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    color: KColors.line.withValues(alpha: 0.7),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x88000000),
                      blurRadius: 36,
                      offset: Offset(0, 14),
                    ),
                  ],
                ),
                child: child,
              ),
            ),
          );
        },
      );
    },
  );
}
