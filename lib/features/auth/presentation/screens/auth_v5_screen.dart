import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';

enum AuthV5Mode { login, signup }

/// Escenario unificado de Autenticación **Pivote v5.0** (Iniciar sesión y Crear cuenta).
///
/// Combina:
/// - Atmósfera extendida violeta sobre obsidiana pura (`RepaintBoundary` a 120 fps).
/// - Coreografía escalonada de entrada y transición direccional espacial entre
///   `Iniciar sesión` y `Crear cuenta`.
/// - Adaptación fluida al teclado móvil sin desbordes en ninguna resolución.
class AuthV5Screen extends StatefulWidget {
  final AuthV5Mode initialMode;
  final String? initialEmail;
  final String? initialCode;

  const AuthV5Screen({
    super.key,
    required this.initialMode,
    this.initialEmail,
    this.initialCode,
  });

  @override
  State<AuthV5Screen> createState() => _AuthV5ScreenState();
}

class _AuthV5ScreenState extends State<AuthV5Screen>
    with SingleTickerProviderStateMixin {
  static const String _rememberPrefKey = 'pivote_v5_remember_session';
  static const String _savedEmailPrefKey = 'pivote_v5_saved_email';

  late AuthV5Mode _mode;
  bool _transitionForward = true;
  late final AnimationController _entranceCtrl;
  final ScrollController _scrollController = ScrollController();

  // ── Estado: Iniciar sesión ────────────────────────────────────────────────
  final TextEditingController _loginEmailCtrl = TextEditingController();
  final TextEditingController _loginPasswordCtrl = TextEditingController();
  final FocusNode _loginEmailFocus = FocusNode();
  final FocusNode _loginPasswordFocus = FocusNode();
  final V5ShakeController _loginEmailShake = V5ShakeController();
  final V5ShakeController _loginPasswordShake = V5ShakeController();

  String? _loginEmailError;
  String? _loginPasswordError;
  bool _rememberSession = true;
  bool _isLoggingIn = false;

  // ── Estado: Crear cuenta ──────────────────────────────────────────────────
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _firstNameCtrl = TextEditingController();
  final TextEditingController _lastNameCtrl = TextEditingController();
  final TextEditingController _signupEmailCtrl = TextEditingController();
  final TextEditingController _signupPasswordCtrl = TextEditingController();

  final FocusNode _codeFocus = FocusNode();
  final FocusNode _firstNameFocus = FocusNode();
  final FocusNode _lastNameFocus = FocusNode();
  final FocusNode _signupEmailFocus = FocusNode();
  final FocusNode _signupPasswordFocus = FocusNode();

  final V5ShakeController _codeShake = V5ShakeController();
  final V5ShakeController _firstNameShake = V5ShakeController();
  final V5ShakeController _lastNameShake = V5ShakeController();
  final V5ShakeController _signupEmailShake = V5ShakeController();
  final V5ShakeController _signupPasswordShake = V5ShakeController();
  final V5ShakeController _termsShake = V5ShakeController();

  String? _codeError;
  String? _firstNameError;
  String? _lastNameError;
  String? _signupEmailError;
  String? _signupPasswordError;
  String? _termsError;
  bool _acceptedTerms = false;
  bool _isSigningUp = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    if ((widget.initialEmail ?? '').trim().isNotEmpty) {
      final cleanEmail = widget.initialEmail!.trim();
      _signupEmailCtrl.text = cleanEmail;
      _loginEmailCtrl.text = cleanEmail;
    }
    if ((widget.initialCode ?? '').trim().isNotEmpty) {
      _codeCtrl.text = widget.initialCode!.trim().toUpperCase();
    }
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: V5Motion.entrance,
    )..forward();
    unawaited(_loadRememberedPreferences());
  }

  Future<void> _loadRememberedPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedRemember = prefs.getBool(_rememberPrefKey) ?? true;
      final savedEmail = (prefs.getString(_savedEmailPrefKey) ?? '').trim();
      if (!mounted) return;
      setState(() {
        _rememberSession = savedRemember;
        if (savedRemember &&
            savedEmail.isNotEmpty &&
            _loginEmailCtrl.text.isEmpty) {
          _loginEmailCtrl.text = savedEmail;
        }
      });
    } catch (_) {}
  }

  Future<void> _persistRememberedPreferences(String email) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_rememberPrefKey, _rememberSession);
      if (_rememberSession) {
        await prefs.setString(_savedEmailPrefKey, email);
      } else {
        await prefs.remove(_savedEmailPrefKey);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    _scrollController.dispose();

    _loginEmailCtrl.dispose();
    _loginPasswordCtrl.dispose();
    _loginEmailFocus.dispose();
    _loginPasswordFocus.dispose();

    _codeCtrl.dispose();
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _signupEmailCtrl.dispose();
    _signupPasswordCtrl.dispose();

    _codeFocus.dispose();
    _firstNameFocus.dispose();
    _lastNameFocus.dispose();
    _signupEmailFocus.dispose();
    _signupPasswordFocus.dispose();
    super.dispose();
  }

  void _switchMode(AuthV5Mode target) {
    if (_isLoggingIn || _isSigningUp) return;

    if (target == AuthV5Mode.login &&
        widget.initialMode == AuthV5Mode.signup &&
        Navigator.of(context).canPop()) {
      FocusScope.of(context).unfocus();
      Navigator.of(context).pop();
      return;
    }

    if (_mode == target) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _transitionForward = target == AuthV5Mode.signup;
      _mode = target;
    });

    if (_scrollController.hasClients) {
      unawaited(
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: V5Motion.springOut,
        ),
      );
    }
  }

  // ─── Envío de Iniciar sesión ──────────────────────────────────────────────

  Future<void> _submitLogin() async {
    if (_isLoggingIn) return;

    final email = _loginEmailCtrl.text.trim();
    final password = _loginPasswordCtrl.text;

    String? emailErr;
    String? passErr;
    FocusNode? firstInvalidFocus;

    if (email.isEmpty || !UserModel.isValidEmail(email)) {
      emailErr = 'Ingresa un correo electrónico válido.';
      firstInvalidFocus ??= _loginEmailFocus;
    }

    if (password.isEmpty) {
      passErr = 'Ingresa tu contraseña para continuar.';
      firstInvalidFocus ??= _loginPasswordFocus;
    }

    if (emailErr != null || passErr != null) {
      setState(() {
        _loginEmailError = emailErr;
        _loginPasswordError = passErr;
      });
      unawaited(HapticFeedback.heavyImpact());
      if (emailErr != null) _loginEmailShake.shake();
      if (passErr != null) _loginPasswordShake.shake();
      V5Toast.show(
        context,
        'Verifica tus credenciales e inténtalo nuevamente.',
        type: V5ToastType.error,
      );
      firstInvalidFocus?.requestFocus();
      return;
    }

    FocusScope.of(context).unfocus();
    unawaited(HapticFeedback.lightImpact());

    setState(() {
      _isLoggingIn = true;
      _loginEmailError = null;
      _loginPasswordError = null;
    });

    try {
      final userProvider = context.read<UserProvider>();
      await userProvider.login(email, password);
      await _persistRememberedPreferences(email);
      TextInput.finishAutofillContext();

      if (!mounted) return;
      final sessionNote =
          _rememberSession ? ' Sesión guardada en este dispositivo.' : '';
      V5Toast.show(
        context,
        'Has iniciado sesión correctamente.$sessionNote',
        type: V5ToastType.success,
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AccountAccessBlockedException {
      if (mounted) {
        setState(() => _isLoggingIn = false);
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      _loginEmailShake.shake();
      _loginPasswordShake.shake();
      final msg = AuthService.getErrorMessage(e);
      V5Toast.show(context, msg, type: V5ToastType.error);
      setState(() => _isLoggingIn = false);
    }
  }

  // ─── Envío de Crear cuenta ────────────────────────────────────────────────

  Future<void> _submitSignUp() async {
    if (_isSigningUp) return;

    final formattedCode = _codeCtrl.text.trim().toUpperCase();
    final firstName = UserModel.sanitizePersonName(_firstNameCtrl.text);
    final lastName = UserModel.sanitizePersonName(_lastNameCtrl.text);
    final email = _signupEmailCtrl.text.trim();
    final password = _signupPasswordCtrl.text;

    String? codeErr;
    String? firstErr;
    String? lastErr;
    String? emailErr;
    String? passErr;
    String? termsErr;
    FocusNode? firstInvalidFocus;

    if (!V5AccessCodeFormatter.isValidFormat(formattedCode)) {
      codeErr =
          'Ingresa un código válido de 15 caracteres (ej. PVT-KJAR-6944-KAB6).';
      firstInvalidFocus ??= _codeFocus;
    }

    if (firstName.isEmpty) {
      firstErr = 'Ingresa tu nombre.';
      firstInvalidFocus ??= _firstNameFocus;
    } else if (firstName.length < 2) {
      firstErr = 'Ingresa un nombre válido (mínimo 2 letras).';
      firstInvalidFocus ??= _firstNameFocus;
    }

    if (lastName.isEmpty) {
      lastErr = 'Ingresa tu apellido.';
      firstInvalidFocus ??= _lastNameFocus;
    } else if (lastName.length < 2) {
      lastErr = 'Ingresa un apellido válido (mínimo 2 letras).';
      firstInvalidFocus ??= _lastNameFocus;
    }

    if (email.isEmpty || !UserModel.isValidEmail(email)) {
      emailErr = 'Ingresa un correo electrónico válido.';
      firstInvalidFocus ??= _signupEmailFocus;
    }

    if (password.length < 8) {
      passErr = 'La contraseña debe tener al menos 8 caracteres.';
      firstInvalidFocus ??= _signupPasswordFocus;
    }

    if (!_acceptedTerms) {
      termsErr =
          'Debes aceptar los Términos de servicio y la Política de privacidad para continuar.';
    }

    final hasAnyError = codeErr != null ||
        firstErr != null ||
        lastErr != null ||
        emailErr != null ||
        passErr != null ||
        termsErr != null;

    if (hasAnyError) {
      setState(() {
        _codeError = codeErr;
        _firstNameError = firstErr;
        _lastNameError = lastErr;
        _signupEmailError = emailErr;
        _signupPasswordError = passErr;
        _termsError = termsErr;
      });
      unawaited(HapticFeedback.heavyImpact());
      if (codeErr != null) _codeShake.shake();
      if (firstErr != null) _firstNameShake.shake();
      if (lastErr != null) _lastNameShake.shake();
      if (emailErr != null) _signupEmailShake.shake();
      if (passErr != null) _signupPasswordShake.shake();
      if (termsErr != null) _termsShake.shake();

      V5Toast.show(
        context,
        'Revisa los campos resaltados para completar tu registro.',
        type: V5ToastType.error,
      );
      firstInvalidFocus?.requestFocus();
      return;
    }

    FocusScope.of(context).unfocus();
    unawaited(HapticFeedback.lightImpact());

    setState(() {
      _isSigningUp = true;
      _codeError = null;
      _firstNameError = null;
      _lastNameError = null;
      _signupEmailError = null;
      _signupPasswordError = null;
      _termsError = null;
    });

    try {
      final userProvider = context.read<UserProvider>();
      final sanitizedCode =
          UserModel.sanitizeInvitationCode(formattedCode).toUpperCase();

      final result = await userProvider.registerWithInvitation(
        invitationCode: sanitizedCode,
        email: email,
        password: password,
        nombre: firstName,
        apellido: lastName,
      );

      TextInput.finishAutofillContext();
      if (!mounted) return;

      if (result.requiresApproval) {
        V5Toast.show(
          context,
          '¡Bienvenido, $firstName! Tu cuenta en Pivote fue creada y está pendiente de activación.',
          type: V5ToastType.info,
        );
      } else {
        V5Toast.show(
          context,
          '¡Bienvenido, $firstName! Tu cuenta en Pivote ha sido creada.',
          type: V5ToastType.success,
        );
      }

      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      final msg = AuthService.getErrorMessage(e);

      if (e is PivoteAuthException) {
        if (e.code.contains('invitation')) {
          setState(() => _codeError = msg);
          _codeShake.shake();
          _codeFocus.requestFocus();
        } else if (e.code == 'email-already-in-use' ||
            e.code == 'invalid-email') {
          setState(() => _signupEmailError = msg);
          _signupEmailShake.shake();
          _signupEmailFocus.requestFocus();
        }
      }

      V5Toast.show(context, msg, type: V5ToastType.error);
      setState(() => _isSigningUp = false);
    }
  }

  void _openLegalSheet(V5LegalTab tab) {
    V5LegalModal.show(
      context: context,
      initialTab: tab,
      onAccepted: () {
        if (!mounted) return;
        setState(() {
          _acceptedTerms = true;
          _termsError = null;
        });
      },
    );
  }

  void _openForgotSheet() {
    V5ForgotPasswordModal.show(
      context: context,
      initialEmail: _loginEmailCtrl.text,
    );
  }

  // ─── Construcción de vistas responsivas y balanceadas ─────────────────────

  Widget _buildViewHeader({
    required String title,
    required String subtitle,
    required bool isWide,
  }) {
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: V5Typography.sans(
            fontSize: isWide ? 31 : 27,
            fontWeight: FontWeight.w600,
            letterSpacing: isWide ? -0.92 : -0.80,
            height: 1.18,
            color: V5Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Text(
            subtitle,
            textAlign: TextAlign.center,
            style: V5Typography.sans(
              fontSize: isWide ? 14.5 : 14.0,
              fontWeight: FontWeight.w400,
              height: 1.48,
              color: V5Colors.textSubtitle,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginView(BuildContext context, bool isWide) {
    return AutofillGroup(
      key: const ValueKey<AuthV5Mode>(AuthV5Mode.login),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.08,
            end: 0.56,
            child: _buildViewHeader(
              title: 'Iniciar sesión',
              subtitle: 'Ingresa tus credenciales para acceder a tu cuenta.',
              isWide: isWide,
            ),
          ),
          const SizedBox(height: 30),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.16,
            end: 0.68,
            child: V5TextField(
              label: 'Correo electrónico',
              placeholder: 'Ej. nombre@correo.com',
              controller: _loginEmailCtrl,
              focusNode: _loginEmailFocus,
              leadingIcon: V5IconKind.mail,
              shakeController: _loginEmailShake,
              errorText: _loginEmailError,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [
                AutofillHints.email,
                AutofillHints.username,
              ],
              onChanged: (_) {
                if (_loginEmailError != null) {
                  setState(() => _loginEmailError = null);
                }
              },
              onSubmitted: (_) => _loginPasswordFocus.requestFocus(),
            ),
          ),
          const SizedBox(height: 17),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.24,
            end: 0.76,
            child: V5PasswordField(
              label: 'Contraseña',
              placeholder: 'Ingresa tu contraseña',
              controller: _loginPasswordCtrl,
              focusNode: _loginPasswordFocus,
              shakeController: _loginPasswordShake,
              errorText: _loginPasswordError,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onForgotTap: _openForgotSheet,
              onChanged: (_) {
                if (_loginPasswordError != null) {
                  setState(() => _loginPasswordError = null);
                }
              },
              onSubmitted: (_) => _submitLogin(),
            ),
          ),
          const SizedBox(height: 18),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.30,
            end: 0.82,
            child: V5RememberSessionRow(
              value: _rememberSession,
              onChanged: (next) => setState(() => _rememberSession = next),
            ),
          ),
          const SizedBox(height: 24),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.36,
            end: 0.90,
            child: V5PrimaryButton(
              label: 'Iniciar sesión',
              loadingLabel: 'Iniciando sesión...',
              isLoading: _isLoggingIn,
              onTap: _submitLogin,
            ),
          ),
          const SizedBox(height: 28),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.44,
            end: 1.0,
            child: V5SwitchAuthLink(
              prompt: '¿No tienes una cuenta?',
              actionText: 'Crear cuenta',
              onTap: () => _switchMode(AuthV5Mode.signup),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignUpView(BuildContext context, bool isWide, double maxWidth) {
    final twoColumnNames = maxWidth >= 348;

    final firstNameWidget = V5TextField(
      label: 'Nombre',
      placeholder: 'Ej. Juan',
      controller: _firstNameCtrl,
      focusNode: _firstNameFocus,
      leadingIcon: V5IconKind.user,
      shakeController: _firstNameShake,
      errorText: _firstNameError,
      keyboardType: TextInputType.name,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.givenName],
      onChanged: (_) {
        if (_firstNameError != null) {
          setState(() => _firstNameError = null);
        }
      },
      onSubmitted: (_) => _lastNameFocus.requestFocus(),
    );

    final lastNameWidget = V5TextField(
      label: 'Apellido',
      placeholder: 'Ej. Francisco',
      controller: _lastNameCtrl,
      focusNode: _lastNameFocus,
      shakeController: _lastNameShake,
      errorText: _lastNameError,
      keyboardType: TextInputType.name,
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.familyName],
      onChanged: (_) {
        if (_lastNameError != null) {
          setState(() => _lastNameError = null);
        }
      },
      onSubmitted: (_) => _signupEmailFocus.requestFocus(),
    );

    return AutofillGroup(
      key: const ValueKey<AuthV5Mode>(AuthV5Mode.signup),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.06,
            end: 0.50,
            child: _buildViewHeader(
              title: 'Crear cuenta',
              subtitle: 'Ingresa tus datos personales para crear tu cuenta.',
              isWide: isWide,
            ),
          ),
          const SizedBox(height: 26),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.12,
            end: 0.60,
            child: V5AccessCodeField(
              controller: _codeCtrl,
              focusNode: _codeFocus,
              shakeController: _codeShake,
              errorText: _codeError,
              onChanged: (_) {
                if (_codeError != null) {
                  setState(() => _codeError = null);
                }
              },
              onPasteCompleted: () {
                if (_codeError != null) {
                  setState(() => _codeError = null);
                }
              },
              onSubmitted: (_) => _firstNameFocus.requestFocus(),
            ),
          ),
          const SizedBox(height: 22),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.18,
            end: 0.66,
            child: const V5GradientDivider(label: 'Datos personales'),
          ),
          const SizedBox(height: 20),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.22,
            end: 0.72,
            child: twoColumnNames
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: firstNameWidget),
                      const SizedBox(width: 13),
                      Expanded(child: lastNameWidget),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      firstNameWidget,
                      const SizedBox(height: 15),
                      lastNameWidget,
                    ],
                  ),
          ),
          const SizedBox(height: 15),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.28,
            end: 0.78,
            child: V5TextField(
              label: 'Correo electrónico',
              placeholder: 'Ej. nombre@correo.com',
              controller: _signupEmailCtrl,
              focusNode: _signupEmailFocus,
              leadingIcon: V5IconKind.mail,
              shakeController: _signupEmailShake,
              errorText: _signupEmailError,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              onChanged: (_) {
                if (_signupEmailError != null) {
                  setState(() => _signupEmailError = null);
                }
              },
              onSubmitted: (_) => _signupPasswordFocus.requestFocus(),
            ),
          ),
          const SizedBox(height: 15),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.34,
            end: 0.84,
            child: V5PasswordField(
              label: 'Contraseña',
              placeholder: 'Mínimo 8 caracteres',
              controller: _signupPasswordCtrl,
              focusNode: _signupPasswordFocus,
              shakeController: _signupPasswordShake,
              errorText: _signupPasswordError,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              showStrengthMeter: true,
              onChanged: (val) {
                if (_signupPasswordError != null && val.length >= 8) {
                  setState(() => _signupPasswordError = null);
                }
              },
              onSubmitted: (_) => _submitSignUp(),
            ),
          ),
          const SizedBox(height: 18),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.38,
            end: 0.88,
            child: V5TermsAgreementField(
              value: _acceptedTerms,
              errorText: _termsError,
              shakeController: _termsShake,
              onChanged: (checked) {
                setState(() {
                  _acceptedTerms = checked;
                  if (checked) _termsError = null;
                });
              },
              onOpenLegal: _openLegalSheet,
            ),
          ),
          const SizedBox(height: 22),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.42,
            end: 0.94,
            child: V5PrimaryButton(
              label: 'Crear cuenta',
              loadingLabel: 'Creando cuenta...',
              isLoading: _isSigningUp,
              onTap: _submitSignUp,
            ),
          ),
          const SizedBox(height: 26),
          V5StaggeredEntrance(
            animation: _entranceCtrl,
            start: 0.48,
            end: 1.0,
            child: V5SwitchAuthLink(
              prompt: '¿Ya tienes una cuenta?',
              actionText: 'Iniciar sesión',
              onTap: () => _switchMode(AuthV5Mode.login),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canInterceptBackToLogin =
        widget.initialMode == AuthV5Mode.login && _mode == AuthV5Mode.signup;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 20;

    return Theme(
      data: AppTheme.darkTheme,
      child: PopScope(
        canPop: !canInterceptBackToLogin,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && canInterceptBackToLogin) {
          _switchMode(AuthV5Mode.login);
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: V5Colors.canvas,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Scaffold(
            backgroundColor: V5Colors.canvas,
            resizeToAvoidBottomInset: true,
            body: V5AtmosphereBackdrop(
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final screenWidth = constraints.maxWidth;
                    final isWide = screenWidth >= 640;
                    final horizontalPad = isWide ? 28.0 : 20.0;
                    final topPad = keyboardOpen
                        ? 16.0
                        : (isWide ? 44.0 : 28.0);
                    final bottomPad = keyboardOpen ? 20.0 : 32.0;

                    return SingleChildScrollView(
                      controller: _scrollController,
                      physics: const ClampingScrollPhysics(),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad,
                        topPad,
                        horizontalPad,
                        bottomPad,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight:
                              (constraints.maxHeight - topPad - bottomPad)
                                  .clamp(0.0, double.infinity),
                        ),
                        child: Align(
                          // En Login sin teclado abierto, un ligero centro óptico (-0.08)
                          // luce mucho más armónico con el halo violeta superior.
                          alignment: keyboardOpen
                              ? Alignment.topCenter
                              : (_mode == AuthV5Mode.login
                                  ? const Alignment(0.0, -0.10)
                                  : Alignment.center),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 432),
                            child: LayoutBuilder(
                              builder: (context, cardConstraints) {
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    // Emblema superior de Pivote v5.0
                                    V5StaggeredEntrance(
                                      animation: _entranceCtrl,
                                      start: 0.0,
                                      end: 0.45,
                                      dy: 8,
                                      child: const Center(
                                        child: V5BrandHeader(),
                                      ),
                                    ),
                                    SizedBox(
                                      height: keyboardOpen
                                          ? 20
                                          : (isWide ? 32 : 26),
                                    ),

                                    // Transición direccional fluida entre vistas
                                    AnimatedSize(
                                      duration: V5Motion.viewSwitch,
                                      curve: V5Motion.springOut,
                                      alignment: Alignment.topCenter,
                                      child: AnimatedSwitcher(
                                        duration: V5Motion.viewSwitch,
                                        switchInCurve: V5Motion.springOut,
                                        switchOutCurve: Curves.easeInCubic,
                                        layoutBuilder:
                                            (currentChild, previousChildren) {
                                          return Stack(
                                            alignment: Alignment.topCenter,
                                            children: [
                                              ...previousChildren,
                                              if (currentChild != null)
                                                currentChild,
                                            ],
                                          );
                                        },
                                        transitionBuilder: (child, animation) {
                                          final isIncoming = child.key ==
                                              ValueKey<AuthV5Mode>(_mode);
                                          final dx = _transitionForward
                                              ? (isIncoming ? 0.045 : -0.045)
                                              : (isIncoming ? -0.045 : 0.045);

                                          final slide = Tween<Offset>(
                                            begin: Offset(dx, 0.015),
                                            end: Offset.zero,
                                          ).animate(animation);

                                          final scale = Tween<double>(
                                            begin: 0.985,
                                            end: 1.0,
                                          ).animate(animation);

                                          return FadeTransition(
                                            opacity: animation,
                                            child: SlideTransition(
                                              position: slide,
                                              child: ScaleTransition(
                                                scale: scale,
                                                child: child,
                                              ),
                                            ),
                                          );
                                        },
                                        child: _mode == AuthV5Mode.login
                                            ? _buildLoginView(context, isWide)
                                            : _buildSignUpView(
                                                context,
                                                isWide,
                                                cardConstraints.maxWidth,
                                              ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
