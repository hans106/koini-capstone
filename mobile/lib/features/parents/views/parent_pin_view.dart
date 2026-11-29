import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/providers/app_providers.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/parents/viewmodels/parent_pin_viewmodel.dart';
import 'package:koini/previews/preview_host.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<ParentPinViewModel, ParentPinView>(
      (ref, view) => ParentPinViewModel(view.verify),
    );

class ParentPinView extends ConsumerStatefulWidget {
  const ParentPinView({
    super.key,
    required this.title,
    required this.prompt,
    required this.verify,
    this.recovery = false,
    this.onVerified,
    this.onResetPin,
    this.buttonLabel = 'Buka ringkasan',
  });

  final String title;
  final String prompt;
  final Future<String?> Function(String) verify;
  final bool recovery;
  final String buttonLabel;
  final VoidCallback? onVerified;
  final Future<String?> Function(String)? onResetPin;

  @override
  ConsumerState<ParentPinView> createState() => _ParentPinViewState();
}

class _ParentPinViewState extends ConsumerState<ParentPinView> {
  Future<void> submit() async {
    if (!await model.verify() || !mounted) return;
    _completeVerification();
  }

  void _completeVerification() {
    if (widget.onVerified case final onVerified?) {
      onVerified();
    } else {
      Navigator.pop(context, true);
    }
  }

  Future<void> _openForgotPinDialog() async {
    final resetPin = widget.onResetPin;
    if (resetPin == null) {
      kSheet(
        context,
        'Lupa PIN?',
        'PIN bawaan mode demo adalah 123456. Kamu juga dapat mengatur PIN di Area Orang Tua.',
      );
      return;
    }

    final auth = ref.read(authServiceProvider);
    final isLive = auth.isLiveBackend;
    final usesGoogle = isLive && auth.usesGoogleProvider;
    final email = auth.currentSession?.email ?? '';
    final passwordController = TextEditingController();
    final pinController = TextEditingController();
    final confirmController = TextEditingController();

    var busy = false;
    String? errorText;

    final didReset = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialog) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> handleReset() async {
            final newPin = pinController.text.trim();
            final confirmPin = confirmController.text.trim();
            if (!RegExp(r'^\d{6}$').hasMatch(newPin)) {
              setDialogState(
                () => errorText = 'PIN baru harus terdiri dari 6 angka.',
              );
              return;
            }
            if (newPin != confirmPin) {
              setDialogState(() => errorText = 'Konfirmasi PIN belum sama.');
              return;
            }
            setDialogState(() {
              busy = true;
              errorText = null;
            });
            if (isLive) {
              final authError = await auth.verifyParentForPinReset(
                password: usesGoogle ? null : passwordController.text,
              );
              if (!dialogContext.mounted) return;
              if (authError != null) {
                setDialogState(() {
                  busy = false;
                  errorText = authError;
                });
                return;
              }
            }
            final saveError = await resetPin(newPin);
            if (!dialogContext.mounted) return;
            if (saveError != null) {
              setDialogState(() {
                busy = false;
                errorText = saveError;
              });
              return;
            }
            Navigator.pop(dialog, true);
          }

          return AlertDialog(
            title: heading('Atur ulang PIN'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    !isLive
                        ? 'Mode demo: PIN bawaan 123456. Kamu bisa langsung buat PIN baru 6 angka di bawah.'
                        : usesGoogle
                        ? 'Verifikasi akun Google ($email) untuk membuat PIN baru di perangkat ini.'
                        : 'Masukkan kata sandi akun orang tua${email.isNotEmpty ? ' ($email)' : ''} untuk membuat PIN baru.',
                  ),
                  const Gap(12),
                  if (isLive && !usesGoogle) ...[
                    KField(
                      'Kata sandi akun',
                      passwordController,
                      secret: true,
                      hint: 'Kata sandi login Koini',
                    ),
                    const Gap(10),
                  ],
                  KField(
                    'PIN baru (6 angka)',
                    pinController,
                    numeric: true,
                    secret: true,
                    length: 6,
                    hint: 'Contoh: 123456',
                  ),
                  const Gap(10),
                  KField(
                    'Ulangi PIN baru',
                    confirmController,
                    numeric: true,
                    secret: true,
                    length: 6,
                    hint: 'Ketik ulang 6 angka',
                  ),
                  if (errorText != null) ...[
                    const Gap(8),
                    caption(errorText!, color: KColors.error),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(dialog, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: busy ? null : handleReset,
                child: Text(
                  busy
                      ? 'Memverifikasi...'
                      : (usesGoogle ? 'Verifikasi Google' : 'Simpan PIN baru'),
                ),
              ),
            ],
          );
        },
      ),
    );

    passwordController.dispose();
    pinController.dispose();
    confirmController.dispose();

    if (didReset == true && mounted) {
      note(context, 'PIN baru tersimpan.');
      _completeVerification();
    }
  }

  late final _provider = _viewModelProvider(widget);
  ParentPinViewModel get model => ref.read(_provider);

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    return buildPage(context);
  }

  Widget buildPage(BuildContext context) => KPage(
    title: widget.title,
    footer: KButton(widget.buttonLabel, onTap: model.busy ? null : submit),
    children: [
      KCard(
        bright: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading('Khusus Ayah/Bunda', size: 18, color: KColors.gold),
            Text(widget.prompt),
          ],
        ),
      ),
      const Gap(17),
      PinDots(count: model.length),
      const Gap(9),
      caption(
        model.error ?? 'PIN tersimpan di HP ini.',
        color: model.error == null ? KColors.text : KColors.error,
        align: TextAlign.center,
      ),
      const Gap(),
      Keypad(pin: true, onDigit: model.enterDigit),
      if (widget.recovery)
        Center(
          child: TextButton(
            onPressed: _openForgotPinDialog,
            child: const Text('Lupa PIN?'),
          ),
        ),
    ],
  );
}

@Preview(
  name: 'Masuk dengan PIN demo 123456',
  group: 'Orang tua',
  size: koiniPreviewSize,
)
Widget parentPinPreview() => KoiniPreviewHost(
  page: (context, store) => ParentPinView(
    title: 'PIN orang tua',
    prompt: 'Masukkan PIN 6 digit untuk membuka pengawasan di HP ini.',
    verify: (pin) async => store.checkPin(pin),
    onResetPin: store.resetPin,
    recovery: true,
    onVerified: () => openPage(context, KRoute.parentDashboard),
  ),
  returnPage: (_, store) =>
      ChildShell(store: store, initialTab: ChildTab.profile),
);
