import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/account_membership_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/pivote_context_menu.dart';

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

  late final String _initialName;
  late final String _initialLast;

  bool _saving = false;
  static const String _maskedPassword = 'â€¢â€¢â€¢â€¢â€¢â€¢â€¢â€¢';

  @override
  void initState() {
    super.initState();
    final user = context.read<UserProvider>().user;

    _initialName = user?.nombre ?? '';
    _initialLast = user?.apellido ?? '';

    _nameController = TextEditingController(text: _initialName)
      ..addListener(_onChanged);
    _lastNameController = TextEditingController(text: _initialLast)
      ..addListener(_onChanged);
    _emailController = TextEditingController(text: user?.email ?? '');
    _passwordController = TextEditingController(text: _maskedPassword)
      ..addListener(_onChanged);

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

  void _onChanged() {
    if (mounted) setState(() {});
  }

  /// Hay cambios reales: nombre, apellido o una contraseÃ±a nueva escrita.
  bool get _dirty {
    final pass = _passwordController.text.trim();
    final passChanged = pass.isNotEmpty && pass != _maskedPassword;
    return _nameController.text.trim() != _initialName ||
        _lastNameController.text.trim() != _initialLast ||
        passChanged;
  }

  String _formatDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = date.year.toString();
    return '$d/$m/$y';
  }

  Future<void> _pickImage() async {
    final userProvider = context.read<UserProvider>();
    try {
      final updated = await userProvider.updateProfileImage();
      if (updated && mounted) {
        AppNotifications.showSuccess(
          context,
          'Logo actualizado y guardado en tu cuenta',
        );
      }
    } catch (e) {
      if (mounted) {
        AppNotifications.showError(context, AuthService.getErrorMessage(e));
      }
    }
  }

  Future<void> _removeImage() async {
    final confirm = await AppDialogs.showConfirm(
      context: context,
      title: 'Â¿Eliminar foto de perfil?',
      message: 'Tu logo guardado se eliminarÃ¡ de tu cuenta.',
      confirmLabel: 'Eliminar',
      cancelLabel: 'Cancelar',
      isDestructive: true,
      type: AppDialogType.warning,
    );
    if (confirm != true || !mounted) return;
    final userProvider = context.read<UserProvider>();
    try {
      await userProvider.removeProfileImage();
      if (mounted) {
        AppNotifications.showInfo(context, 'Foto de perfil eliminada');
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
      title: 'Confirmar contraseÃ±a',
      message: 'IngresÃ¡ tu contraseÃ±a actual para guardar la nueva clave.',
      hintText: 'ContraseÃ±a actual',
      obscureText: true,
      icon: Icons.lock_outline_rounded,
    );
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final provider = context.read<UserProvider>();
    final user = provider.user;
    if (user == null) return;

    final firstName = _nameController.text.trim();
    final lastName = _lastNameController.text.trim();
    if (firstName.isEmpty || lastName.isEmpty) {
      AppNotifications.showWarning(context, 'IngresÃ¡ tu nombre y apellido');
      return;
    }

    final rawPass = _passwordController.text.trim();
    final passwordChanged = rawPass.isNotEmpty && rawPass != _maskedPassword;

    if (passwordChanged && rawPass.length < 6) {
      AppNotifications.showWarning(
        context,
        'La contraseÃ±a debe tener al menos 6 caracteres',
      );
      return;
    }

    String? currentPassword;
    if (passwordChanged) {
      currentPassword = await _askCurrentPassword();
      if (currentPassword == null || currentPassword.isEmpty) return;
    }

    await HapticFeedback.mediumImpact();
    setState(() => _saving = true);

    try {
      final updated = user.copyWith(
        nombre: firstName,
        apellido: lastName,
      );

      await AuthService.updateUser(updated);
      await provider.refreshUser();

      if (passwordChanged && currentPassword != null) {
        await provider.updatePassword(currentPassword, rawPass);
      }

      if (!mounted) return;
      AppNotifications.showSuccess(context, 'Cambios guardados correctamente');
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
    final isVip = user?.isVip == true;
    final isAdmin = (user?.plan ?? '').toLowerCase() == 'admin';
    final hasImage = userProvider.hasProfileImage;

    return PvPage(
      title: 'Editar perfil',
      subtitle: 'Datos personales y credenciales',
      children: [
        // Foto: avatar + acciones, como `.photo` del HTML.
        Row(
          children: [
            PvAvatar(
              size: 96,
              avatarBytes: userProvider.avatarBytes,
              imagePath: userProvider.profileImagePath,
              photoUrl: user?.photoUrl,
              fallbackInitial: initial,
              onTap: () => _pickImage(),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PvPill(
                    label: hasImage ? 'Cambiar foto' : 'Subir foto',
                    icon: Icons.photo_camera_outlined,
                    onTap: () => _pickImage(),
                  ),
                  if (hasImage) ...[
                    const SizedBox(height: 8),
                    PvPill(
                      label: 'Quitar foto',
                      icon: Icons.delete_outline_rounded,
                      onTap: () => _removeImage(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 24),
          child: Text(
            'Se guarda en tu cuenta en la nube y no se pierde al reinstalar.',
            style: AppFont.primary(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              height: 1.45,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: _PvField(
                controller: _nameController,
                hint: 'Nombre',
                keyboardType: TextInputType.name,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(kPvBig),
                  right: Radius.circular(kPvSmall),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _PvField(
                controller: _lastNameController,
                hint: 'Apellido',
                keyboardType: TextInputType.name,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(kPvSmall),
                  right: Radius.circular(kPvBig),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _PvField(
          controller: _emailController,
          hint: 'Correo electrÃ³nico',
          readOnly: true,
        ),
        const SizedBox(height: 6),
        _PvField(
          controller: _passwordController,
          focusNode: _passwordFocusNode,
          hint: 'ContraseÃ±a',
          obscureText: true,
          onTap: () {
            if (_passwordController.text == _maskedPassword) {
              _passwordController.clear();
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 24),
          child: Text(
            'El correo estÃ¡ vinculado a tu cuenta y no se puede cambiar desde acÃ¡.',
            style: AppFont.primary(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              height: 1.45,
              color: AppTheme.textTertiary(context),
            ),
          ),
        ),
        PvGroup(
          title: 'Acceso y plan',
          items: [
            PvItem(
              icon: Icons.workspace_premium_outlined,
              title: 'Tu plan actual',
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.surface1(context),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isAdmin ? 'Admin' : (isVip ? 'VIP' : 'Estándar'),
                  style: AppFont.primary(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ),
            ),
            PvItem(
              icon: Icons.event_available_outlined,
              title: 'Vigencia del acceso',
              subtitle: user?.vence != null
                  ? 'Vence el ${_formatDate(user!.vence!)} Â· Ver contador'
                  : 'Acceso permanente Â· Ver ficha de cuenta',
              value: user?.vence != null
                  ? MembershipTimeStatus.compute(user).compactBadge
                  : 'Ilimitado',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const AccountMembershipScreen()),
              ),
            ),
          ],
        ),
        PvButton(
          label: 'Guardar cambios',
          loading: _saving,
          onTap: _dirty && !_saving ? () => _save() : null,
        ),
      ],
    );
  }
}

class _PvField extends StatelessWidget {
  const _PvField({
    required this.controller,
    required this.hint,
    this.focusNode,
    this.keyboardType,
    this.obscureText = false,
    this.readOnly = false,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(kPvBig)),
  });

  final TextEditingController controller;
  final String hint;
  final FocusNode? focusNode;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool readOnly;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: AppTheme.surface3(context),
        borderRadius: borderRadius,
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        readOnly: readOnly,
        enabled: !readOnly,
        keyboardType: keyboardType,
        obscureText: obscureText,
        onTap: onTap,
        cursorColor: AppTheme.textPrimary(context),
        contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
        style: AppFont.primary(
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: readOnly
              ? AppTheme.textTertiary(context)
              : AppTheme.textPrimary(context),
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: AppFont.primary(
            fontSize: 16,
            fontWeight: FontWeight.w400,
            color: AppTheme.textTertiary(context),
          ),
          isCollapsed: true,
          filled: false,
          contentPadding: EdgeInsets.zero,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          disabledBorder: InputBorder.none,
        ),
      ),
    );
  }
}









