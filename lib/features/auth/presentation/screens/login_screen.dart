import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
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
      duration: const Duration(milliseconds: 560),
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
    FocusScope.of(context).unfocus();
    await AppDialogs.showModal<void>(
      context: context,
      child: _ForgotPasswordSheet(
        initialEmail: _emailController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();

    return AuthStageLayout(
      onBack: canPop ? () => Navigator.of(context).pop() : null,
      card: AuthCard(
        hero: const AuthHero(
          title: 'Iniciá sesión',
          subtitle: 'Ingresá con tu cuenta para continuar en Pivote',
          single: true,
        ),
        panel: AuthPanel(
          footer: AuthStaggeredEntrance(
            parent: _animController,
            start: 0.40,
            end: 1.0,
            child: AuthFootLink(
              prefix: '¿Todavía no tenés cuenta?',
              linkText: 'Creá una ahora',
              onTap: () {
                if (_isLoading) return;
                FocusScope.of(context).unfocus();
                Navigator.of(context).push(
                  AppAnimations.createAuthRoute(
                    const SignUpScreen(),
                  ),
                );
              },
            ),
          ),
          children: [
            const SizedBox(height: 12),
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
                        start: 0.06,
                        end: 0.68,
                        child: AuthPillInput(
                          controller: _emailController,
                          focusNode: _emailFocus,
                          placeholder: 'Correo electrónico',
                          prefixIcon: Icons.mail_outline_rounded,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          autofillHints: const [
                            AutofillHints.email,
                            AutofillHints.username,
                          ],
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_passwordFocus),
                          validator: (v) {
                            final email = (v ?? '').trim();
                            if (email.isEmpty) {
                              return 'Ingresá tu correo electrónico';
                            }
                            if (!UserModel.isValidEmail(email)) {
                              return 'Ingresá un correo con formato válido';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      AuthStaggeredEntrance(
                        parent: _animController,
                        start: 0.16,
                        end: 0.78,
                        child: AuthPasswordInput(
                          controller: _passwordController,
                          focusNode: _passwordFocus,
                          placeholder: 'Contraseña',
                          autofillHints: const [AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _handleLogin(),
                          validator: (v) {
                            if (v == null || v.isEmpty) {
                              return 'Ingresá tu contraseña';
                            }
                            if (v.length < 6) {
                              return 'La contraseña tiene al menos 6 caracteres';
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
              start: 0.26,
              end: 0.88,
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
              end: 0.94,
              child: AuthSmallLink(
                text: '¿Olvidaste tu contraseña?',
                linkText: 'Recuperala aquí',
                onTap: _showForgotPasswordSheet,
              ),
            ),
          ],
        ),
      ),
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
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) return;
    final email = _controller.text.trim().toLowerCase();
    if (email.isEmpty) {
      setState(() => _error = 'Ingresá tu correo electrónico');
      unawaited(HapticFeedback.heavyImpact());
      return;
    }
    if (!UserModel.isValidEmail(email)) {
      setState(() => _error = 'Revisá el formato del correo electrónico');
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
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
    final danger = AppTheme.danger(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 26),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          child: _sent
              ? Column(
                  key: const ValueKey<String>('reset_sent'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: AppTheme.accentDim(context),
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.32),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.mark_email_read_rounded,
                        size: 28,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Revisá tu correo',
                      textAlign: TextAlign.center,
                      style: AppFont.primary(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.35,
                        color: AppTheme.textPrimary(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Enviamos las instrucciones para restablecer tu contraseña a ${_controller.text.trim().toLowerCase()}. Revisá también la carpeta de spam.',
                      textAlign: TextAlign.center,
                      style: AppFont.primary(
                        fontSize: 13.5,
                        height: 1.48,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                    const SizedBox(height: 22),
                    ApplePressable(
                      scaleDownFactor: 0.97,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: double.infinity,
                        height: 50,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Listo',
                          style: AppFont.primary(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: onAccent,
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  key: const ValueKey<String>('reset_form'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppTheme.accentDim(context),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.30),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.lock_reset_rounded,
                            size: 22,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Recuperar contraseña',
                                style: AppFont.primary(
                                  fontSize: 18.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.35,
                                  color: AppTheme.textPrimary(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Te enviaremos un enlace seguro a tu correo',
                                style: AppFont.primary(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppTheme.textTertiary(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextField(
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
                      style: AppFont.primary(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary(context),
                      ),
                      decoration: InputDecoration(
                        hintText: 'nombre@correo.com',
                        prefixIcon: Icon(
                          Icons.mail_outline_rounded,
                          size: 19,
                          color: AppTheme.textTertiary(context),
                        ),
                        filled: true,
                        fillColor: AppTheme.surface2(context),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 14,
                            color: danger,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              _error!,
                              style: AppFont.primary(
                                fontSize: 12.2,
                                fontWeight: FontWeight.w600,
                                color: danger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: ApplePressable(
                            scaleDownFactor: 0.97,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            onTap: _sending
                                ? null
                                : () => Navigator.pop(context),
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: AppTheme.surface2(context),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                border: Border.all(
                                  color: AppTheme.border(context),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'Cancelar',
                                style: AppFont.primary(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ApplePressable(
                            scaleDownFactor: 0.97,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            onTap: _sending ? null : _submit,
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                boxShadow: AppShadows.glow(accent, alpha: 0.22),
                              ),
                              alignment: Alignment.center,
                              child: _sending
                                  ? PivoteLoader(
                                      size: 18,
                                      strokeWidth: 2.2,
                                      color: onAccent,
                                    )
                                  : Text(
                                      'Enviar enlace',
                                      style: AppFont.primary(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: onAccent,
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
