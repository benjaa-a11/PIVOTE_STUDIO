import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/screens/legal_document_screen.dart';
import 'package:pivote/features/auth/presentation/screens/login_screen.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _shakeController = AuthShakeController();

  final _codeController = TextEditingController();
  final _nameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _codeFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _lastNameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _isLoading = false;

  late final AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..forward();
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _codeFocus.dispose();
    _nameFocus.dispose();
    _lastNameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _handleSignUp() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) {
      unawaited(HapticFeedback.heavyImpact());
      _shakeController.shake();
      return;
    }

    FocusScope.of(context).unfocus();
    unawaited(HapticFeedback.lightImpact());

    setState(() => _isLoading = true);
    try {
      final userProvider = context.read<UserProvider>();
      final sanitizedCode =
          UserModel.sanitizeInvitationCode(_codeController.text).toUpperCase();

      final result = await userProvider.registerWithInvitation(
        invitationCode: sanitizedCode,
        email: _emailController.text.trim(),
        password: _passwordController.text,
        nombre: UserModel.sanitizePersonName(_nameController.text),
        apellido: UserModel.sanitizePersonName(_lastNameController.text),
      );

      TextInput.finishAutofillContext();

      if (!mounted) return;

      if (result.requiresApproval) {
        AppNotifications.showInfo(
          context,
          'Cuenta creada correctamente. Pendiente de activación.',
        );
      } else {
        AppNotifications.showSuccess(context, 'Bienvenido a Pivote');
      }

      Navigator.of(context).popUntil((route) => route.isFirst);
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

  void _openLogin() {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        AppAnimations.createAuthRoute(const LoginScreen()),
      );
    }
  }

  void _showPrivacyPolicy() {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      AppAnimations.createAuthRoute(LegalDocumentScreen.privacy()),
    );
  }

  void _showTermsOfService() {
    if (_isLoading) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      AppAnimations.createAuthRoute(LegalDocumentScreen.terms()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);
    final canPop = Navigator.of(context).canPop();

    return AuthStageLayout(
      title: 'Crea una cuenta',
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
                  // Código de acceso PVT-XXXX-XXXX-XXXX
                  AuthStaggeredEntrance(
                    parent: _animController,
                    start: 0.03,
                    end: 0.56,
                    child: AuthAccessCodeInput(
                      controller: _codeController,
                      focusNode: _codeFocus,
                      onSubmitted: (_) =>
                          FocusScope.of(context).requestFocus(_nameFocus),
                      validator: (v) {
                        final code = UserModel.sanitizeInvitationCode(v ?? '')
                            .toUpperCase();
                        if (code.isEmpty || code == 'PVT-') {
                          return 'Ingresa tu código de acceso.';
                        }
                        if (!AuthAccessCodeInput.validPattern.hasMatch(code)) {
                          return 'Revisa el código: debe tener el formato PVT-XXXX-XXXX-XXXX.';
                        }
                        return null;
                      },
                    ),
                  ),

                  // Separador sutil
                  AuthStaggeredEntrance(
                    parent: _animController,
                    start: 0.08,
                    end: 0.62,
                    child: Container(
                      height: 1,
                      margin: const EdgeInsets.fromLTRB(6, 16, 6, 16),
                      color: palette.separator,
                    ),
                  ),

                  // Nombre y apellido
                  AuthStaggeredEntrance(
                    parent: _animController,
                    start: 0.12,
                    end: 0.68,
                    child: AuthSplitNameRow(
                      firstController: _nameController,
                      lastController: _lastNameController,
                      firstFocus: _nameFocus,
                      lastFocus: _lastNameFocus,
                      firstPlaceholder: 'Nombre',
                      lastPlaceholder: 'Apellido',
                      onFirstSubmitted: (_) =>
                          FocusScope.of(context).requestFocus(_lastNameFocus),
                      firstValidator: (v) {
                        final clean = UserModel.sanitizePersonName(v ?? '');
                        if (clean.isEmpty) {
                          return 'Ingresa tu nombre.';
                        }
                        if (clean.length < 2) {
                          return 'Nombre demasiado corto.';
                        }
                        return null;
                      },
                      onLastSubmitted: (_) =>
                          FocusScope.of(context).requestFocus(_emailFocus),
                      lastValidator: (v) {
                        final clean = UserModel.sanitizePersonName(v ?? '');
                        if (clean.isEmpty) {
                          return 'Ingresa tu apellido.';
                        }
                        if (clean.length < 2) {
                          return 'Apellido demasiado corto.';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Correo electrónico
                  AuthStaggeredEntrance(
                    parent: _animController,
                    start: 0.18,
                    end: 0.76,
                    child: AuthPillInput(
                      controller: _emailController,
                      focusNode: _emailFocus,
                      placeholder: 'Correo electrónico',
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      autofillHints: const [AutofillHints.email],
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

                  // Contraseña
                  AuthStaggeredEntrance(
                    parent: _animController,
                    start: 0.24,
                    end: 0.84,
                    child: AuthPasswordInput(
                      controller: _passwordController,
                      focusNode: _passwordFocus,
                      placeholder: 'Contraseña',
                      autofillHints: const [AutofillHints.newPassword],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _handleSignUp(),
                      validator: (v) {
                        if (v == null || v.isEmpty) {
                          return 'Crea una contraseña para tu cuenta.';
                        }
                        if (v.length < 6) {
                          return 'Debe tener al menos 6 caracteres.';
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
          start: 0.30,
          end: 0.90,
          child: AuthMainBtn(
            label: 'Crear cuenta',
            loadingLabel: 'Creando cuenta...',
            isLoading: _isLoading,
            onTap: _handleSignUp,
          ),
        ),
        AuthStaggeredEntrance(
          parent: _animController,
          start: 0.36,
          end: 0.95,
          child: AuthInlineNote(
            padding: const EdgeInsets.only(top: 22),
            segments: [
              const AuthNoteSegment('Al crear una cuenta aceptas la '),
              AuthNoteSegment(
                'Política de Privacidad',
                onTap: _showPrivacyPolicy,
              ),
              const AuthNoteSegment(' y los '),
              AuthNoteSegment(
                'Términos de Servicio',
                onTap: _showTermsOfService,
              ),
              const AuthNoteSegment('.'),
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
              const AuthNoteSegment('¿Ya tienes cuenta? '),
              AuthNoteSegment(
                'Inicia sesión aquí',
                onTap: _openLogin,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
