import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';

/// Avatar de usuario unificado con anillo tonal del acento del tema.
/// Respeta estrictamente la paleta de 3 colores (sin arcos multicolores).
class UserAvatar extends StatefulWidget {
  final double size;
  final VoidCallback? onTap;
  final bool showBorder;
  final Color? borderColor;

  const UserAvatar({
    super.key,
    this.size = 44,
    this.onTap,
    this.showBorder = true,
    this.borderColor,
  });

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  String? _cachedLocalPath;
  ImageProvider? _cachedLocalProvider;

  ImageProvider? _resolveLocalImage(String? localPath) {
    if (kIsWeb || localPath == null || localPath.isEmpty) {
      _cachedLocalPath = null;
      _cachedLocalProvider = null;
      return null;
    }
    if (_cachedLocalPath == localPath) {
      return _cachedLocalProvider;
    }
    _cachedLocalPath = localPath;
    final file = File(localPath);
    _cachedLocalProvider = file.existsSync() ? FileImage(file) : null;
    return _cachedLocalProvider;
  }

  String _getInitials(String name, String lastName) {
    final cleanName = name.trim();
    final cleanLastName = lastName.trim();

    final firstLetter =
        cleanName.isNotEmpty ? cleanName[0].toUpperCase() : '';
    final secondLetter =
        cleanLastName.isNotEmpty ? cleanLastName[0].toUpperCase() : '';

    if (firstLetter.isEmpty && secondLetter.isEmpty) return 'U';
    if (firstLetter.isNotEmpty && secondLetter.isNotEmpty) {
      return '$firstLetter$secondLetter';
    }
    if (cleanName.contains(' ')) {
      final parts = cleanName.split(' ');
      if (parts.length > 1 && parts[1].isNotEmpty) {
        return '${parts[0][0].toUpperCase()}${parts[1][0].toUpperCase()}';
      }
    }
    return firstLetter.isNotEmpty ? firstLetter : 'U';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = widget.borderColor ?? AppTheme.accent(context);

    return Consumer<UserProvider>(
      builder: (context, userProvider, child) {
        final user = userProvider.user;
        final localPath = userProvider.profileImagePath;
        final photoUrl = user?.photoUrl;

        ImageProvider? imageProvider = _resolveLocalImage(localPath);
        if (imageProvider == null && photoUrl != null && photoUrl.isNotEmpty) {
          imageProvider = CachedNetworkImageProvider(photoUrl);
        }

        final initials = _getInitials(user?.name ?? '', user?.lastName ?? '');
        final ringPadding =
            widget.showBorder ? (widget.size >= 34 ? 2.0 : 1.5) : 0.0;
        final gapPadding =
            widget.showBorder ? (widget.size >= 34 ? 1.8 : 1.2) : 0.0;
        final innerSize =
            math.max(0.0, widget.size - (ringPadding + gapPadding) * 2);

        final innerCircle = Container(
          padding: EdgeInsets.all(gapPadding),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.bg(context),
          ),
          child: Container(
            width: innerSize,
            height: innerSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.surface2(context),
            ),
            child: imageProvider != null
                ? ClipOval(
                    child: Image(
                      image: imageProvider,
                      width: innerSize,
                      height: innerSize,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          _buildInitialsFallback(context, initials, innerSize),
                    ),
                  )
                : _buildInitialsFallback(context, initials, innerSize),
          ),
        );

        final avatarWidget = widget.showBorder
            ? RepaintBoundary(
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  padding: EdgeInsets.all(ringPadding),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: SweepGradient(
                      colors: [
                        accent,
                        accent.withValues(alpha: isDark ? 0.30 : 0.25),
                        accent.withValues(alpha: isDark ? 0.72 : 0.65),
                        accent,
                      ],
                      transform: const GradientRotation(0.75),
                    ),
                  ),
                  child: innerCircle,
                ),
              )
            : SizedBox(
                width: widget.size,
                height: widget.size,
                child: innerCircle,
              );

        if (widget.onTap != null) {
          return GestureDetector(
            onTap: widget.onTap,
            child: avatarWidget,
          );
        }
        return avatarWidget;
      },
    );
  }

  Widget _buildInitialsFallback(
    BuildContext context,
    String initials,
    double innerSize,
  ) {
    return Center(
      child: Text(
        initials,
        style: AppFont.primary(
          fontSize: innerSize * 0.42,
          fontWeight: FontWeight.w800,
          color: AppTheme.accent(context),
          letterSpacing: -0.3,
        ),
      ),
    );
  }
}
