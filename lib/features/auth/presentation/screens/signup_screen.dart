import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';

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
      duration: const Duration(milliseconds: 620),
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
        AppNotifications.showSuccess(context, '¡Bienvenido a Pivote!');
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

  void _showPolicyDialog(String title, String body) {
    AppDialogs.showAlert(
      context: context,
      title: title,
      message: body,
      type: AppDialogType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();

    return AuthStageLayout(
      onBack: canPop ? () => Navigator.of(context).pop() : null,
      card: AuthCard(
        hero: const AuthHero(
          title: 'Creá tu cuenta',
          subtitle: 'Completá tus datos para configurar tu acceso en Pivote',
          single: false,
        ),
        panel: AuthPanel(
          footer: AuthStaggeredEntrance(
            parent: _animController,
            start: 0.44,
            end: 1.0,
            child: AuthFootLink(
              prefix: '¿Ya tenés una cuenta?',
              linkText: 'Iniciá sesión',
              onTap: () {
                if (_isLoading) return;
                FocusScope.of(context).unfocus();
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ),
          children: [
            const SizedBox(height: 10),
            AuthShakeWrapper(
              controller: _shakeController,
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Código de acceso / invitación
                      AuthStaggeredEntrance(
                        parent: _animController,
                        start: 0.04,
                        end: 0.62,
                        child: AuthPillInput(
                          controller: _codeController,
                          focusNode: _codeFocus,
                          placeholder: 'Código de acceso',
                          prefixIcon: Icons.key_rounded,
                          enablePasteCodeHelper: true,
                          keyboardType: TextInputType.visiblePassword,
                          textCapitalization: TextCapitalization.characters,
                          autocorrect: false,
                          inputFormatters: [
                            FilteringTextInputFormatter.deny(RegExp(r'\s')),
                            LengthLimitingTextInputFormatter(64),
                          ],
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) =>
                              FocusScope.of(context).requestFocus(_nameFocus),
                          validator: (v) {
                            final code =
                                UserModel.sanitizeInvitationCode(v ?? '');
                            if (code.isEmpty) {
                              return 'Ingresá tu código de acceso';
                            }
                            if (code.length < 6) {
                              return 'El código debe tener al menos 6 caracteres';
                            }
                            if (code.contains('/')) {
                              return 'El código tiene un formato inválido';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Nombre y Apellido
                      AuthStaggeredEntrance(
                        parent: _animController,
                        start: 0.12,
                        end: 0.70,
                        child: AuthSplitNameRow(
                          firstController: _nameController,
                          lastController: _lastNameController,
                          firstFocus: _nameFocus,
                          lastFocus: _lastNameFocus,
                          firstPlaceholder: 'Nombre',
                          lastPlaceholder: 'Apellido',
                          onFirstSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_lastNameFocus),
                          firstValidator: (v) {
                            final clean =
                                UserModel.sanitizePersonName(v ?? '');
                            if (clean.isEmpty) {
                              return 'Ingresá tu nombre';
                            }
                            if (clean.length < 2) {
                              return 'Nombre demasiado corto';
                            }
                            return null;
                          },
                          onLastSubmitted: (_) =>
                              FocusScope.of(context).requestFocus(_emailFocus),
                          lastValidator: (v) {
                            final clean =
                                UserModel.sanitizePersonName(v ?? '');
                            if (clean.isEmpty) {
                              return 'Ingresá tu apellido';
                            }
                            if (clean.length < 2) {
                              return 'Apellido demasiado corto';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Correo electrónico
                      AuthStaggeredEntrance(
                        parent: _animController,
                        start: 0.20,
                        end: 0.78,
                        child: AuthPillInput(
                          controller: _emailController,
                          focusNode: _emailFocus,
                          placeholder: 'Correo electrónico',
                          prefixIcon: Icons.mail_outline_rounded,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.email],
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
                      const SizedBox(height: 12),

                      // Contraseña + barra de fortaleza
                      AuthStaggeredEntrance(
                        parent: _animController,
                        start: 0.28,
                        end: 0.86,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AuthPasswordInput(
                              controller: _passwordController,
                              focusNode: _passwordFocus,
                              placeholder: 'Creá una contraseña',
                              autofillHints: const [AutofillHints.newPassword],
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _handleSignUp(),
                              validator: (v) {
                                if (v == null || v.isEmpty) {
                                  return 'Creá una contraseña para tu cuenta';
                                }
                                if (v.length < 6) {
                                  return 'Debe tener al menos 6 caracteres';
                                }
                                return null;
                              },
                            ),
                            AuthPasswordStrengthBar(
                              controller: _passwordController,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            AuthStaggeredEntrance(
              parent: _animController,
              start: 0.34,
              end: 0.92,
              child: AuthMainBtn(
                label: 'Crear cuenta',
                loadingLabel: 'Creando cuenta...',
                isLoading: _isLoading,
                onTap: _handleSignUp,
              ),
            ),
            AuthStaggeredEntrance(
              parent: _animController,
              start: 0.40,
              end: 0.96,
              child: AuthLegalNotice(
                onPrivacyTap: () => _showPolicyDialog(
                  'Política de Privacidad',
                  'En Pivote protegemos tu cuenta y tus credenciales mediante cifrado de extremo a servidor. Nunca compartimos tus datos personales con terceros.',
                ),
                onTermsTap: () => _showPolicyDialog(
                  'Términos de Servicio',
                  'Tu cuenta de Pivote es personal e intransferible. El acceso está sujeto a las condiciones y vigencia de tu suscripción activa.',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
