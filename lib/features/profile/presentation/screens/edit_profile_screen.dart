import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';

class EditProfileScreen extends StatefulWidget {
  final bool focusPassword;

  const EditProfileScreen({
    super.key,
    this.focusPassword = false,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _lastNameController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  final FocusNode _passwordFocusNode = FocusNode();

  late String _initialName;
  late String _initialLastName;
  bool _saving = false;
  bool _obscurePassword = true;
  String? _validationError;

  static const String _maskedPassword = '••••••••';

  @override
  void initState() {
    super.initState();
    final user = context.read<UserProvider>().user;
    _initialName = user?.nombre ?? '';
    _initialLastName = user?.apellido ?? '';

    _nameController = TextEditingController(text: _initialName)
      ..addListener(_validate);
    _lastNameController = TextEditingController(text: _initialLastName)
      ..addListener(_validate);
    _emailController = TextEditingController(text: user?.email ?? '');
    _passwordController = TextEditingController(text: _maskedPassword)
      ..addListener(_validate);

    if (widget.focusPassword) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _passwordController.clear();
          _passwordFocusNode.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  bool get _isDirty {
    final first = _nameController.text.trim();
    final last = _lastNameController.text.trim();
    final pass = _passwordController.text;
    final passChanged = pass.isNotEmpty && pass != _maskedPassword;
    return first != _initialName.trim() ||
        last != _initialLastName.trim() ||
        passChanged;
  }

  void _validate() {
    if (!mounted) return;
    final first = UserModel.sanitizePersonName(_nameController.text);
    final last = UserModel.sanitizePersonName(_lastNameController.text);
    final pass = _passwordController.text;
    final passChanged = pass.isNotEmpty && pass != _maskedPassword;

    String? err;
    if (_isDirty) {
      if (first.isEmpty || last.isEmpty) {
        err = 'Ingresa tu nombre y apellido.';
      } else if (first.length < 2 || last.length < 2) {
        err = 'El nombre y apellido deben tener al menos 2 letras.';
      } else if (passChanged && pass.length < 6) {
        err = 'La nueva contraseña debe tener al menos 6 caracteres.';
      }
    }

    setState(() => _validationError = err);
  }

  Future<void> _pickPhoto() async {
    final userProvider = context.read<UserProvider>();
    try {
      final updated = await userProvider.updateProfileImage();
      if (updated && mounted) {
        showProfileToast(context, 'Foto actualizada');
      }
    } catch (e) {
      if (mounted) {
        AppNotifications.showError(context, AuthService.getErrorMessage(e));
      }
    }
  }

  Future<void> _deletePhoto() async {
    final userProvider = context.read<UserProvider>();
    if (!userProvider.hasProfileImage) return;
    final confirm = await AppDialogs.showConfirm(
      context: context,
      title: '¿Quitar foto de perfil?',
      message: 'Tu foto guardada se eliminará de tu cuenta.',
      confirmLabel: 'Quitar',
      cancelLabel: 'Cancelar',
      isDestructive: true,
      type: AppDialogType.warning,
    );
    if (confirm != true || !mounted) return;
    try {
      await userProvider.removeProfileImage();
      if (mounted) {
        showProfileToast(context, 'Foto eliminada');
      }
    } catch (e) {
      if (mounted) {
        AppNotifications.showError(context, AuthService.getErrorMessage(e));
      }
    }
  }

  Future<String?> _askCurrentPassword() {
    return AppDialogs.showInputDialog(
      context: context,
      title: 'Confirmar contraseña',
      message: 'Ingresá tu contraseña actual para guardar la nueva clave.',
      hintText: 'Contraseña actual',
      obscureText: true,
      icon: Icons.lock_outline_rounded,
    );
  }

  Future<void> _save() async {
    if (_saving || !_isDirty || _validationError != null) return;
    FocusScope.of(context).unfocus();
    final provider = context.read<UserProvider>();
    final user = provider.user;
    if (user == null) return;

    final firstName = UserModel.sanitizePersonName(_nameController.text);
    final lastName = UserModel.sanitizePersonName(_lastNameController.text);
    final rawPass = _passwordController.text;
    final passwordChanged = rawPass.isNotEmpty && rawPass != _maskedPassword;

    String? currentPassword;
    if (passwordChanged) {
      currentPassword = await _askCurrentPassword();
      if (currentPassword == null || currentPassword.isEmpty) return;
    }

    unawaited(HapticFeedback.mediumImpact());
    setState(() => _saving = true);

    try {
      final updated = user.copyWith(nombre: firstName, apellido: lastName);
      await AuthService.updateUser(updated);
      await provider.refreshUser();

      if (passwordChanged && currentPassword != null) {
        await provider.updatePassword(currentPassword, rawPass);
      }

      if (!mounted) return;
      _initialName = firstName;
      _initialLastName = lastName;
      _passwordController.text = _maskedPassword;
      showProfileToast(context, 'Cambios guardados');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      AppNotifications.showError(context, AuthService.getErrorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final currentName = _nameController.text.trim();
    final initial =
        currentName.isNotEmpty ? currentName[0].toUpperCase() : 'U';
    final canSave = _isDirty && _validationError == null && !_saving;

    return ProfileSubsectionScaffold(
      title: widget.focusPassword ? 'Cambiar contraseña' : 'Editar perfil',
      children: [
        if (!widget.focusPassword)
          ProfileRise(
            index: 0,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Row(
                children: [
                  ProfileAvatarWithRing(
                    size: 96,
                    avatarBytes: userProvider.avatarBytes,
                    imagePath: userProvider.profileImagePath,
                    photoUrl: user?.photoUrl,
                    fallbackInitial: initial,
                    onTap: _pickPhoto,
                  ),
                  const SizedBox(width: 18),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ProfileMiniPillButton(
                        label: 'Cambiar foto',
                        backgroundColor: AppTheme.surface3(context),
                        onTap: _pickPhoto,
                      ),
                      if (userProvider.hasProfileImage) ...[
                        const SizedBox(height: 8),
                        ProfileMiniPillButton(
                          label: 'Quitar foto',
                          backgroundColor: AppTheme.surface3(context),
                          onTap: _deletePhoto,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),

        // Nombre y Apellido (split-pill .two)
        ProfileRise(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ProfilePillField(
                      controller: _nameController,
                      placeholder: 'Nombre',
                      keyboardType: TextInputType.name,
                      textCapitalization: TextCapitalization.words,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(31),
                        bottomLeft: Radius.circular(31),
                        topRight: Radius.circular(8),
                        bottomRight: Radius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: ProfilePillField(
                      controller: _lastNameController,
                      placeholder: 'Apellido',
                      keyboardType: TextInputType.name,
                      textCapitalization: TextCapitalization.words,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(8),
                        bottomLeft: Radius.circular(8),
                        topRight: Radius.circular(31),
                        bottomRight: Radius.circular(31),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ProfilePillField(
                controller: _emailController,
                placeholder: 'Correo electrónico',
                readOnly: true,
              ),
              const SizedBox(height: 8),
              ProfilePillField(
                controller: _passwordController,
                focusNode: _passwordFocusNode,
                placeholder: 'Nueva contraseña',
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onTap: () {
                  if (_passwordController.text == _maskedPassword) {
                    _passwordController.clear();
                  }
                },
                onSubmitted: (_) => _save(),
                trailing: ProfilePressScale(
                  pressedScale: 0.9,
                  onTap: () {
                    unawaited(HapticFeedback.selectionClick());
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(
                      _obscurePassword
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                ),
              ),
              if (_validationError != null)
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 8),
                  child: Text(
                    _validationError!,
                    style: AppFont.primary(
                      fontSize: 13.5,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                ),
            ],
          ),
        ),

        ProfileRise(
          index: 2,
          child: ProfileActionButton(
            label: 'Guardar cambios',
            loading: _saving,
            enabled: canSave,
            onTap: _save,
          ),
        ),
      ],
    );
  }
}
