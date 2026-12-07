import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:pivote/features/auth/presentation/screens/signup_screen.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';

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
        AppNotifications.showSuccess(context, 'Bienvenido de nuevo');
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

  void _openForgotPassword() {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      AppAnimations.createAuthRoute(
        ForgotPasswordScreen(initialEmail: _emailController.text.trim()),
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
                onTap: _openForgotPassword,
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
