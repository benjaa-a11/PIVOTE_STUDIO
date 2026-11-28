import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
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

  bool _saving = false;
  bool _obscurePassword = true;
  static const String _maskedPassword = '••••••••';

  @override
  void initState() {
    super.initState();
    final user = context.read<UserProvider>().user;

    _nameController = TextEditingController(text: user?.nombre ?? '')
      ..addListener(() {
        if (mounted) setState(() {});
      });
    _lastNameController = TextEditingController(text: user?.apellido ?? '')
      ..addListener(() {
        if (mounted) setState(() {});
      });
    _emailController = TextEditingController(text: user?.email ?? '');
    _passwordController = TextEditingController(text: _maskedPassword);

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

  Future<void> _showAvatarOptionsSheet() async {
    final userProvider = context.read<UserProvider>();
    final hasImage = userProvider.hasProfileImage;

    final action = await showV5ProfileSheet<String>(
      context: context,
      title: 'Foto de perfil',
      subtitle:
          'Se guarda en tu cuenta en la nube para conservarla al cambiar o reinstalar la app.',
      icon: Icons.photo_camera_outlined,
      builder: (ctx) => ProfileGroupCard(
        children: [
          ProfileGroupRow(
            leading: const ProfileSettingIconBox(
              icon: Icons.photo_library_outlined,
              highlight: true,
            ),
            title: hasImage ? 'Cambiar foto de perfil' : 'Subir foto de perfil',
            subtitle: 'Elegir una imagen desde tu galería',
            showChevron: true,
            onTap: () => Navigator.pop(ctx, 'pick'),
          ),
          if (hasImage)
            ProfileGroupRow(
              leading: const ProfileSettingIconBox(
                v5Icon: V5IconKind.trash,
                danger: true,
              ),
              title: 'Eliminar foto actual',
              subtitle: 'Volver a mostrar la inicial de tu nombre',
              isDanger: true,
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
        ],
      ),
    );

    if (!mounted || action == null) return;

    if (action == 'pick') {
      try {
        final updated = await userProvider.updateProfileImage();
        if (updated && mounted) {
          AppNotifications.showSuccess(
            context,
            'Foto actualizada y guardada en tu cuenta',
          );
        }
      } catch (e) {
        if (mounted) {
          AppNotifications.showError(context, AuthService.getErrorMessage(e));
        }
      }
    } else if (action == 'delete') {
      final confirm = await showV5ConfirmSheet(
        context: context,
        title: '¿Eliminar foto de perfil?',
        message: 'La imagen guardada en tu cuenta se quitará de inmediato.',
        confirmLabel: 'Eliminar',
        cancelLabel: 'Cancelar',
        isDestructive: true,
        v5Icon: V5IconKind.trash,
      );
      if (confirm != true || !mounted) return;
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
  }

  Future<String?> _askCurrentPassword() {
    return showV5PasswordSheet(
      context: context,
      title: 'Confirmar contraseña',
      subtitle: 'Ingresá tu contraseña actual para guardar la nueva clave.',
      hintText: 'Contraseña actual',
      confirmLabel: 'Confirmar',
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
      AppNotifications.showWarning(context, 'Ingresá tu nombre y apellido');
      return;
    }

    final rawPass = _passwordController.text.trim();
    final passwordChanged = rawPass.isNotEmpty && rawPass != _maskedPassword;

    if (passwordChanged && rawPass.length < 6) {
      AppNotifications.showWarning(
        context,
        'La contraseña debe tener al menos 6 caracteres',
      );
      return;
    }

    String? currentPassword;
    if (passwordChanged) {
      currentPassword = await _askCurrentPassword();
      if (currentPassword == null || currentPassword.isEmpty) {
        return;
      }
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
      AppNotifications.showError(
        context,
        AuthService.getErrorMessage(e),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final userProvider = context.watch<UserProvider>();
    final user = userProvider.user;
    final imagePath = userProvider.profileImagePath;
    final photoUrl = user?.photoUrl;

    final currentName = _nameController.text.trim();
    final initial =
        currentName.isNotEmpty ? currentName[0].toUpperCase() : 'U';

    return ProfileSubsectionScaffold(
      title: 'Editar perfil',
      subtitle: 'Datos personales y seguridad de acceso',
      children: [
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 22),
              child: Column(
                children: [
                  SizedBox(
                    width: 104,
                    height: 104,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ProfileAvatarWithRing(
                          size: 104,
                          avatarBytes: userProvider.avatarBytes,
                          imagePath: imagePath,
                          photoUrl: photoUrl,
                          fallbackInitial: initial,
                          onTap: () {
                            HapticFeedback.lightImpact();
                            _showAvatarOptionsSheet();
                          },
                        ),
                        Positioned(
                          right: -2,
                          bottom: 2,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              _showAvatarOptionsSheet();
                            },
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: pal.primaryBtnBg,
                                border: Border.all(
                                  color: pal.bg,
                                  width: 3,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.camera_alt_outlined,
                                size: 15,
                                color: pal.primaryBtnText,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: _showAvatarOptionsSheet,
                    child: Text(
                      'Cambiar foto de perfil',
                      style: V5Typography.sans(
                        fontSize: 12.8,
                        fontWeight: FontWeight.w600,
                        color: pal.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Información personal', first: true),
              ProfileGroupCard(
                children: [
                  _EditableProfileField(
                    label: 'Nombre',
                    controller: _nameController,
                    keyboardType: TextInputType.name,
                    leadingIcon: V5IconKind.user,
                  ),
                  _EditableProfileField(
                    label: 'Apellido',
                    controller: _lastNameController,
                    keyboardType: TextInputType.name,
                    leadingIcon: V5IconKind.user,
                  ),
                  _EditableProfileField(
                    label: 'Correo electrónico',
                    helperBadge: 'Vinculado',
                    controller: _emailController,
                    readOnly: true,
                    leadingIcon: V5IconKind.mail,
                  ),
                ],
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Seguridad'),
              ProfileGroupCard(
                children: [
                  _EditableProfileField(
                    label: 'Nueva contraseña',
                    controller: _passwordController,
                    focusNode: _passwordFocusNode,
                    obscureText: _obscurePassword,
                    leadingIcon: V5IconKind.lock,
                    onTap: () {
                      if (_passwordController.text == _maskedPassword) {
                        _passwordController.clear();
                      }
                    },
                    trailing: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: V5VectorIcon(
                          kind: _obscurePassword
                              ? V5IconKind.eyeOff
                              : V5IconKind.eye,
                          size: 18,
                          color: pal.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 4),
                child: Text(
                  'Dejá la contraseña sin cambios si no querés actualizarla.',
                  style: V5Typography.sans(
                    fontSize: 12,
                    color: pal.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
        AppAnimations.staggeredSlideIn(
          index: 3,
          child: ProfileActionButton(
            label: 'Guardar cambios',
            loading: _saving,
            onTap: _save,
          ),
        ),
      ],
    );
  }
}

class _EditableProfileField extends StatefulWidget {
  final String label;
  final String? helperBadge;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool readOnly;
  final FocusNode? focusNode;
  final VoidCallback? onTap;
  final V5IconKind leadingIcon;
  final Widget? trailing;

  const _EditableProfileField({
    required this.label,
    this.helperBadge,
    required this.controller,
    this.keyboardType,
    this.obscureText = false,
    this.readOnly = false,
    this.focusNode,
    this.onTap,
    required this.leadingIcon,
    this.trailing,
  });

  @override
  State<_EditableProfileField> createState() => _EditableProfileFieldState();
}

class _EditableProfileFieldState extends State<_EditableProfileField> {
  late FocusNode _node;
  bool _ownsNode = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode != null) {
      _node = widget.focusNode!;
    } else {
      _node = FocusNode();
      _ownsNode = true;
    }
    _node.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (mounted) {
      setState(() => _focused = _node.hasFocus);
    }
  }

  @override
  void dispose() {
    _node.removeListener(_handleFocusChange);
    if (_ownsNode) _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final activeFocus = _focused && !widget.readOnly;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.readOnly
          ? null
          : () {
              _node.requestFocus();
              widget.onTap?.call();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        color: activeFocus
            ? pal.accentSoft.withValues(alpha: pal.isDark ? 0.35 : 0.25)
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Row(
          children: [
            V5VectorIcon(
              kind: widget.leadingIcon,
              size: 17,
              strokeWidth: 1.8,
              color: activeFocus ? pal.accent : pal.muted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 150),
                        style: V5Typography.sans(
                          fontSize: 11.8,
                          fontWeight: FontWeight.w600,
                          color: activeFocus ? pal.accent : pal.muted,
                        ),
                        child: Text(widget.label),
                      ),
                      if (widget.helperBadge != null) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: pal.cardElevated,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: pal.border),
                          ),
                          child: Text(
                            widget.helperBadge!,
                            style: V5Typography.mono(
                              fontSize: 9.8,
                              fontWeight: FontWeight.w600,
                              color: pal.muted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: widget.controller,
                    focusNode: _node,
                    readOnly: widget.readOnly,
                    enabled: !widget.readOnly,
                    keyboardType: widget.keyboardType,
                    obscureText: widget.obscureText,
                    cursorColor: pal.accent,
                    contextMenuBuilder: PivoteContextMenu.editableTextBuilder,
                    onTap: widget.onTap,
                    style: V5Typography.sans(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: widget.readOnly ? pal.muted : pal.text,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.trailing != null) widget.trailing!,
          ],
        ),
      ),
    );
  }
}
