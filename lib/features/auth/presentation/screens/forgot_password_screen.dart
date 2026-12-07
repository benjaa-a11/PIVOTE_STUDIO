import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';

class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;

  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _shakeController = AuthShakeController();
  late final TextEditingController _emailController;
  final _emailFocus = FocusNode();

  late final AnimationController _animController;

  bool _sending = false;
  bool _sent = false;
  String? _inlineError;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    _emailFocus.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldown <= 1) {
        t.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown -= 1);
      }
    });
  }

  Future<void> _send() async {
    if (_sending || _cooldown > 0) return;
    if (!_formKey.currentState!.validate()) {
      unawaited(HapticFeedback.heavyImpact());
      _shakeController.shake();
      return;
    }

    FocusScope.of(context).unfocus();
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _sending = true;
      _inlineError = null;
    });

    try {
      await AuthService.sendPasswordResetEmail(_emailController.text.trim());
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _sending = false;
        _sent = true;
      });
      _startCooldown();
    } catch (e) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      _shakeController.shake();
      setState(() {
        _sending = false;
        _inlineError = AuthService.getErrorMessage(e);
      });
    }
  }

  void _editEmail() {
    setState(() {
      _sent = false;
      _inlineError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _emailFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return AuthStageLayout(
      title: 'Recupera tu contraseña',
      heroBack: true,
      onBack: () => Navigator.of(context).pop(),
      sheetChildren: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _sent ? _buildSent(palette) : _buildForm(palette),
        ),
      ],
    );
  }

  Widget _buildForm(AuthPalette palette) {
    return Column(
      key: const ValueKey<String>('forgot_form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthStaggeredEntrance(
          parent: _animController,
          start: 0.02,
          end: 0.62,
          child: Padding(
            padding: const EdgeInsets.only(left: 6, right: 6, bottom: 24),
            child: Text(
              'Escribe el correo de tu cuenta y te enviaremos un enlace para crear una nueva contraseña.',
              textAlign: TextAlign.center,
              style: AppFont.primary(
                fontSize: 16,
                height: 1.55,
                fontWeight: FontWeight.w400,
                color: palette.ink2,
              ),
            ),
          ),
        ),
        AuthShakeWrapper(
          controller: _shakeController,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthStaggeredEntrance(
                  parent: _animController,
                  start: 0.10,
                  end: 0.72,
                  child: AuthPillInput(
                    controller: _emailController,
                    focusNode: _emailFocus,
                    placeholder: 'Correo electrónico',
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _send(),
                    validator: (v) {
                      final email = (v ?? '').trim();
                      if (email.isEmpty) return 'Ingresa tu correo electrónico.';
                      if (!UserModel.isValidEmail(email)) {
                        return 'Ingresa un correo con formato válido.';
                      }
                      return null;
                    },
                  ),
                ),
                if (_inlineError != null) AuthFieldHint(message: _inlineError),
              ],
            ),
          ),
        ),
        AuthStaggeredEntrance(
          parent: _animController,
          start: 0.24,
          end: 0.86,
          child: AuthMainBtn(
            label: 'Enviar enlace',
            loadingLabel: 'Enviando...',
            isLoading: _sending,
            onTap: _send,
          ),
        ),
        AuthStaggeredEntrance(
          parent: _animController,
          start: 0.38,
          end: 1.0,
          child: AuthInlineNote(
            isMain: true,
            padding: const EdgeInsets.only(top: 26),
            segments: [
              const AuthNoteSegment('¿La recordaste? '),
              AuthNoteSegment(
                'Inicia sesión',
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSent(AuthPalette palette) {
    final email = _emailController.text.trim().toLowerCase();
    return Column(
      key: const ValueKey<String>('forgot_sent'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 6),
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.ink,
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.mark_email_read_outlined,
              size: 34,
              color: palette.inkInverse,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Revisa tu correo',
          textAlign: TextAlign.center,
          style: AppFont.primary(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: palette.ink,
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text.rich(
            TextSpan(
              style: AppFont.primary(
                fontSize: 16,
                height: 1.55,
                fontWeight: FontWeight.w400,
                color: palette.ink2,
              ),
              children: [
                const TextSpan(text: 'Enviamos un enlace para restablecer tu contraseña a '),
                TextSpan(
                  text: email,
                  style: AppFont.primary(
                    fontSize: 16,
                    height: 1.55,
                    fontWeight: FontWeight.w500,
                    color: palette.ink,
                  ),
                ),
                const TextSpan(text: '. Puede tardar unos minutos; revisa también la carpeta de spam.'),
              ],
            ),
            textAlign: TextAlign.center,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: ApplePressable(
            scaleDownFactor: 0.978,
            borderRadius: BorderRadius.circular(34),
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: double.infinity,
              height: 68,
              decoration: BoxDecoration(
                color: palette.ink,
                borderRadius: BorderRadius.circular(34),
              ),
              alignment: Alignment.center,
              child: Text(
                'Volver a iniciar sesión',
                style: AppFont.primary(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: palette.inkInverse,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: ApplePressable(
            scaleDownFactor: 0.96,
            borderRadius: BorderRadius.circular(10),
            onTap: _cooldown > 0 || _sending ? null : _send,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                _cooldown > 0 ? 'Reenviar en $_cooldown s' : 'Reenviar enlace',
                style: AppFont.primary(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: (_cooldown > 0 || _sending) ? palette.ink3 : palette.ink,
                  decoration: (_cooldown > 0 || _sending)
                      ? TextDecoration.none
                      : TextDecoration.underline,
                  decorationColor: palette.linkUnderline,
                ),
              ),
            ),
          ),
        ),
        Center(
          child: ApplePressable(
            scaleDownFactor: 0.96,
            borderRadius: BorderRadius.circular(10),
            onTap: _editEmail,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                'Usar otro correo',
                style: AppFont.primary(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: palette.ink2,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
