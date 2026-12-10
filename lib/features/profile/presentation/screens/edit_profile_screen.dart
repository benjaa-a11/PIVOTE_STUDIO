import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, this.focusPassword = false});

  final bool focusPassword;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _lastNameController;
  late final TextEditingController _emailController;

  late String _initialName;
  late String _initialLast;

  bool _saving = false;
  bool _photoBusy = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<UserProvider>().user;
    _initialName = (user?.nombre ?? '').trim();
    _initialLast = (user?.apellido ?? '').trim();

    _nameController = TextEditingController(text: _initialName)
      ..addListener(_onChanged);
    _lastNameController = TextEditingController(text: _initialLast)
      ..addListener(_onChanged);
    _emailController = TextEditingController(text: user?.email ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  String get _cleanName => UserModel.sanitizePersonName(_nameController.text);
  String get _cleanLast =>
      UserModel.sanitizePersonName(_lastNameController.text);

  bool get _dirty => _cleanName != _initialName || _cleanLast != _initialLast;

  String? get _validationError {
    if (!_dirty) return null;
    if (_cleanName.isEmpty || _cleanLast.isEmpty) {
      return 'Ingresa tu nombre y apellido.';
    }
    if (!UserModel.isValidName(_cleanName) ||
        !UserModel.isValidName(_cleanLast)) {
      return 'Nombre y apellido deben tener entre 2 y 80 caracteres.';
    }
    return null;
  }

  Future<void> _pickImage() async {
    if (_photoBusy) return;
    setState(() => _photoBusy = true);
    try {
      final updated =
          await context.read<UserProvider>().updateProfileImage();
      if (updated && mounted) {
        showPvToast(context, 'Foto actualizada');
      }
    } catch (e) {
      if (mounted) {
        showPvToast(context, AuthService.getErrorMessage(e));
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _removeImage() async {
    if (_photoBusy) return;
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

    setState(() => _photoBusy = true);
    try {
      await context.read<UserProvider>().removeProfileImage();
      if (mounted) showPvToast(context, 'Foto eliminada');
    } catch (e) {
      if (mounted) {
        showPvToast(context, AuthService.getErrorMessage(e));
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _save() async {
    if (!_dirty || _validationError != null || _saving) return;
    FocusScope.of(context).unfocus();
    final provider = context.read<UserProvider>();
    final user = provider.user;
    if (user == null) return;

    unawaited(HapticFeedback.mediumImpact());
    setState(() => _saving = true);

    try {
      final updated = user.copyWith(
        nombre: _cleanName,
        apellido: _cleanLast,
      );
      await AuthService.updateUser(updated);
      await provider.refreshUser();
      if (!mounted) return;
      setState(() {
        _initialName = _cleanName;
        _initialLast = _cleanLast;
        _saving = false;
      });
      showPvToast(context, 'Cambios guardados');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showPvToast(context, AuthService.getErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final hasImage = userProvider.hasProfileImage;
    final initial = ((_cleanName.isNotEmpty ? _cleanName[0] : '') +
            (_cleanLast.isNotEmpty ? _cleanLast[0] : ''))
        .toUpperCase();
    final fallback = initial.isEmpty ? 'P' : initial;
    final err = _validationError;

    return PvPage(
      title: 'Editar perfil',
      children: [
        // .photo del HTML: avatar 96x96 + píldoras a la derecha
        Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Row(
            children: [
              PvAvatar(
                size: 96,
                avatarBytes: userProvider.avatarBytes,
                imagePath: userProvider.profileImagePath,
                photoUrl: user?.photoUrl,
                fallbackInitial: fallback,
                onTap: _photoBusy ? null : _pickImage,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PvPill(
                      label: _photoBusy
                          ? 'Guardando…'
                          : (hasImage ? 'Cambiar foto' : 'Subir foto'),
                      surface3: true,
                      onTap: _photoBusy ? () {} : _pickImage,
                    ),
                    if (hasImage) ...[
                      const SizedBox(height: 8),
                      PvPill(
                        label: 'Quitar foto',
                        surface3: true,
                        onTap: _photoBusy ? () {} : _removeImage,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        // .two (Nombre / Apellido)
        Row(
          children: [
            Expanded(
              child: PvField(
                controller: _nameController,
                hint: 'Nombre',
                keyboardType: TextInputType.name,
                textInputAction: TextInputAction.next,
                invalid: _dirty && _cleanName.isEmpty,
                borderRadius: pvHorizontalRadiusFor(0, 2),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: PvField(
                controller: _lastNameController,
                hint: 'Apellido',
                keyboardType: TextInputType.name,
                textInputAction: TextInputAction.done,
                invalid: _dirty && _cleanLast.isEmpty,
                onSubmitted: (_) => _save(),
                borderRadius: pvHorizontalRadiusFor(1, 2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        PvField(
          controller: _emailController,
          hint: 'Correo electrónico',
          readOnly: true,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
          child: Text(
            err ??
                'El correo está vinculado a tu cuenta y no se modifica desde aquí.',
            style: pvFont(
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              height: 1.45,
              color: err != null ? p.danger : p.ink2,
            ),
          ),
        ),
        PvButton(
          label: 'Guardar cambios',
          loading: _saving,
          onTap: _dirty && err == null && !_saving ? _save : null,
        ),
      ],
    );
  }
}
