import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/screens/signup_screen.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';
import 'package:pivote/shared/widgets/common/pivote_loader.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _shakeController = AuthShakeController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _isLoading = false;

  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 540),
    )..forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) {
      unawaited(HapticFeedback.heavyImpact());
      _shakeController.shake();
      return;
    }

    FocusScope.of(context).unfocus();
    unawaited(HapticFeedback.lightImpact());

    final userProvider = context.read<UserProvider>();

    setState(() => _isLoading = true);
    try {
      await userProvider.login(
        _emailController.text.trim(),
        _passwordController.text,
      );
      TextInput.finishAutofillContext();
      if (mounted) {
        AppNotifications.showSuccess(context, '¡Bienvenido de nuevo!');
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on AccountAccessBlockedException {
      if (mounted) {
        setState(() => _isLoading = false);
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        unawaited(HapticFeedback.heavyImpact());
        _shakeController.shake();
        final errorMessage = AuthService.getErrorMessage(e);
        AppNotifications.showError(context, errorMessage);
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _showForgotPasswordSheet() async {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    final palette = AuthPalette.of(context);
    await AppDialogs.showModal<void>(
      context: context,
      glowColor: palette.ink,
      child: _ForgotPasswordSheet(
        initialEmail: _emailController.text.trim(),
      ),
    );
  }

  void _openSignUp() {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      AppAnimations.createAuthRoute(
        const SignUpScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();

    return AuthStageLayout(
      title: 'Inicia sesión aquí',
      onBack: canPop ? () => Navigator.of(context).pop() : null,
      sheetChildren: [
        AuthShakeWrapper(
          controller: _shakeController,
          child: AutofillGroup(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuthStaggeredEntrance(
                    parent: _animController,
                    start: 0.04,
                    end: 0.64,
                    child: AuthPillInput(
                      controller: _emailController,
                      focusNode: _emailFocus,
                      placeholder: 'Correo electrónico',
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      autofillHints: const [
                        AutofillHints.email,
                        AutofillHints.username,
                      ],
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) =>
                          FocusScope.of(context).requestFocus(_passwordFocus),
                      validator: (v) {
                        final email = (v ?? '').trim();
                        if (email.isEmpty) {
                          return 'Ingresa tu correo electrónico.';
                        }
                        if (!UserModel.isValidEmail(email)) {
                          return 'Ingresa un correo con formato válido.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  AuthStaggeredEntrance(
                    parent: _animController,
                    start: 0.14,
                    end: 0.74,
                    child: AuthPasswordInput(
                      controller: _passwordController,
                      focusNode: _passwordFocus,
                      placeholder: 'Contraseña',
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _handleLogin(),
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Ingresa tu contraseña.';
                        }
                        if (v.length < 6) {
                          return 'La contraseña tiene al menos 6 caracteres.';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AuthStaggeredEntrance(
          parent: _animController,
          start: 0.24,
          end: 0.84,
          child: AuthMainBtn(
            label: 'Iniciar sesión',
            loadingLabel: 'Ingresando...',
            isLoading: _isLoading,
            onTap: _handleLogin,
          ),
        ),
        AuthStaggeredEntrance(
          parent: _animController,
          start: 0.34,
          end: 0.92,
          child: AuthInlineNote(
            padding: const EdgeInsets.only(top: 22),
            segments: [
              const AuthNoteSegment('Solicitar una '),
              AuthNoteSegment(
                'nueva contraseña',
                onTap: _showForgotPasswordSheet,
              ),
            ],
          ),
        ),
        AuthStaggeredEntrance(
          parent: _animController,
          start: 0.42,
          end: 1.0,
          child: AuthInlineNote(
            isMain: true,
            padding: const EdgeInsets.only(top: 26),
            segments: [
              const AuthNoteSegment('¿Eres nuevo? '),
              AuthNoteSegment(
                'Crea una cuenta',
                onTap: _openSignUp,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ForgotPasswordSheet extends StatefulWidget {
  final String initialEmail;

  const _ForgotPasswordSheet({required this.initialEmail});

  @override
  State<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<_ForgotPasswordSheet> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  bool _sending = false;
  bool _sent = false;
  bool _focused = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialEmail);
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) setState(() => _focused = _focusNode.hasFocus);
  }

  Future<void> _submit() async {
    if (_sending) return;
    final email = _controller.text.trim().toLowerCase();
    if (email.isEmpty) {
      setState(() => _error = 'Ingresa tu correo electrónico.');
      unawaited(HapticFeedback.heavyImpact());
      return;
    }
    if (!UserModel.isValidEmail(email)) {
      setState(() => _error = 'Revisa el formato del correo electrónico.');
      unawaited(HapticFeedback.heavyImpact());
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });

    try {
      await AuthService.sendPasswordResetEmail(email);
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _sending = false;
        _sent = true;
      });
    } catch (e) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      setState(() {
        _sending = false;
        _error = AuthService.getErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final ringColor = _focused
        ? palette.ink
        : (_error != null ? palette.invalidRing : null);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          switchInCurve: AppAnimations.appleSpringEase,
          child: _sent
              ? Column(
                  key: const ValueKey<String>('reset_sent'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: palette.fieldBg,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.mark_email_read_rounded,
                        size: 28,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Revisa tu correo',
                      textAlign: TextAlign.center,
                      style: AppFont.primary(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.35,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Enviamos las instrucciones para restablecer tu contraseña a ${_controller.text.trim().toLowerCase()}. Revisa también la carpeta de spam.',
                      textAlign: TextAlign.center,
                      style: AppFont.primary(
                        fontSize: 14.5,
                        height: 1.5,
                        fontWeight: FontWeight.w400,
                        color: palette.ink2,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ApplePressable(
                      scaleDownFactor: 0.97,
                      borderRadius: BorderRadius.circular(30),
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: double.infinity,
                        height: 58,
                        decoration: BoxDecoration(
                          color: palette.ink,
                          borderRadius: BorderRadius.circular(29),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Listo',
                          style: AppFont.primary(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: palette.inkInverse,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  key: const ValueKey<String>('reset_form'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Nueva contraseña',
                      style: AppFont.primary(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.35,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Te enviaremos un enlace seguro a tu correo electrónico para restablecerla.',
                      style: AppFont.primary(
                        fontSize: 14.5,
                        height: 1.45,
                        fontWeight: FontWeight.w400,
                        color: palette.ink2,
                      ),
                    ),
                    const SizedBox(height: 20),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutCubic,
                      height: 62,
                      decoration: BoxDecoration(
                        color: palette.fieldBg,
                        borderRadius: BorderRadius.circular(31),
                        boxShadow: ringColor != null
                            ? [
                                BoxShadow(
                                  color: ringColor,
                                  spreadRadius: 2.0,
                                  blurRadius: 0,
                                ),
                              ]
                            : null,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      alignment: Alignment.center,
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        autofocus: true,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textInputAction: TextInputAction.send,
                        autofillHints: const [AutofillHints.email],
                        contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                        onSubmitted: (_) => _submit(),
                        cursorColor: palette.ink,
                        cursorWidth: 1.7,
                        style: AppFont.primary(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: palette.ink,
                        ),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          filled: false,
                          border: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          hintText: 'Correo electrónico',
                          hintStyle: AppFont.primary(
                            fontSize: 16,
                            fontWeight: FontWeight.w400,
                            color: palette.ink3,
                          ),
                        ),
                      ),
                    ),
                    AuthFieldHint(message: _error),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: ApplePressable(
                            scaleDownFactor: 0.97,
                            borderRadius: BorderRadius.circular(29),
                            onTap: _sending
                                ? null
                                : () => Navigator.pop(context),
                            child: Container(
                              height: 58,
                              decoration: BoxDecoration(
                                color: palette.fieldBg,
                                borderRadius: BorderRadius.circular(29),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'Cancelar',
                                style: AppFont.primary(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ApplePressable(
                            scaleDownFactor: 0.97,
                            borderRadius: BorderRadius.circular(29),
                            onTap: _sending ? null : _submit,
                            child: Container(
                              height: 58,
                              decoration: BoxDecoration(
                                color: palette.ink,
                                borderRadius: BorderRadius.circular(29),
                              ),
                              alignment: Alignment.center,
                              child: _sending
                                  ? PivoteLoader(
                                      size: 18,
                                      strokeWidth: 2.2,
                                      color: palette.inkInverse,
                                    )
                                  : Text(
                                      'Enviar enlace',
                                      style: AppFont.primary(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: palette.inkInverse,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
