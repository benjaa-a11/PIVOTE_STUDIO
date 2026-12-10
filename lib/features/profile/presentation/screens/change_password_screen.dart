import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _currentCtrl = TextEditingController();
  final _nextCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  final _currentFocus = FocusNode();
  final _nextFocus = FocusNode();
  final _confirmFocus = FocusNode();

  bool _hideCurrent = true;
  bool _hideNext = true;
  bool _hideConfirm = true;
  bool _saving = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    _currentCtrl.addListener(_onChanged);
    _nextCtrl.addListener(_onChanged);
    _confirmCtrl.addListener(_onChanged);
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _nextCtrl.dispose();
    _confirmCtrl.dispose();
    _currentFocus.dispose();
    _nextFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() => _serverError = null);
  }

  bool get _hasAnyInput =>
      _currentCtrl.text.isNotEmpty ||
      _nextCtrl.text.isNotEmpty ||
      _confirmCtrl.text.isNotEmpty;

  String? get _validationError {
    final cur = _currentCtrl.text;
    final nxt = _nextCtrl.text;
    final cnf = _confirmCtrl.text;
    if (!_hasAnyInput) return null;
    if (cur.isEmpty) return 'Ingresa tu contraseña actual.';
    if (nxt.length < 6) {
      return 'La nueva contraseña debe tener al menos 6 caracteres.';
    }
    if (nxt.length > 128) {
      return 'La contraseña supera el máximo de 128 caracteres.';
    }
    if (nxt == cur) {
      return 'La nueva contraseña debe ser diferente a la actual.';
    }
    if (cnf != nxt) return 'Las contraseñas no coinciden.';
    return null;
  }

  bool get _canSubmit =>
      !_saving &&
      _currentCtrl.text.isNotEmpty &&
      _nextCtrl.text.isNotEmpty &&
      _confirmCtrl.text.isNotEmpty &&
      _validationError == null;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _saving = true;
      _serverError = null;
    });

    try {
      await context.read<UserProvider>().updatePassword(
            _currentCtrl.text,
            _nextCtrl.text,
          );
      if (!mounted) return;
      showPvToast(context, 'Contraseña actualizada');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      setState(() {
        _saving = false;
        _serverError = AuthService.getErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final email = context.select<UserProvider, String>(
      (u) => u.user?.email ?? '',
    );
    final message = _serverError ?? _validationError ?? '';

    return PvPage(
      title: 'Cambiar contraseña',
      subtitle:
          'Ingresa tu clave actual y define una nueva contraseña de al menos 6 caracteres.',
      children: [
        PvField(
          controller: _currentCtrl,
          focusNode: _currentFocus,
          hint: 'Contraseña actual',
          obscureText: _hideCurrent,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _nextFocus.requestFocus(),
          suffix: _EyeToggle(
            hidden: _hideCurrent,
            onTap: () => setState(() => _hideCurrent = !_hideCurrent),
          ),
        ),
        const SizedBox(height: 8),
        PvField(
          controller: _nextCtrl,
          focusNode: _nextFocus,
          hint: 'Nueva contraseña',
          obscureText: _hideNext,
          invalid: _nextCtrl.text.isNotEmpty &&
              (_nextCtrl.text.length < 6 ||
                  _nextCtrl.text == _currentCtrl.text),
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _confirmFocus.requestFocus(),
          suffix: _EyeToggle(
            hidden: _hideNext,
            onTap: () => setState(() => _hideNext = !_hideNext),
          ),
        ),
        const SizedBox(height: 8),
        PvField(
          controller: _confirmCtrl,
          focusNode: _confirmFocus,
          hint: 'Confirmar nueva contraseña',
          obscureText: _hideConfirm,
          invalid: _confirmCtrl.text.isNotEmpty &&
              _confirmCtrl.text != _nextCtrl.text,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          suffix: _EyeToggle(
            hidden: _hideConfirm,
            onTap: () => setState(() => _hideConfirm = !_hideConfirm),
          ),
        ),
        if (message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
            child: Text(
              message,
              style: pvFont(
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
                height: 1.45,
                color: _serverError != null ? p.danger : p.ink2,
              ),
            ),
          ),
        PvButton(
          label: 'Actualizar contraseña',
          loading: _saving,
          onTap: _canSubmit ? _submit : null,
        ),
        PvButton(
          label: '¿Olvidaste tu contraseña?',
          tone: PvTone.ghost,
          marginTop: 8,
          onTap: () => Navigator.push(
            context,
            pvRoute(ForgotPasswordScreen(initialEmail: email), context: context),
          ),
        ),
      ],
    );
  }
}

class _EyeToggle extends StatelessWidget {
  const _EyeToggle({required this.hidden, required this.onTap});

  final bool hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return PvPress(
      onTap: onTap,
      scale: 0.9,
      child: SizedBox(
        width: 38,
        height: 38,
        child: Icon(
          hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 20,
          color: p.ink3,
        ),
      ),
    );
  }
}
