import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/app_dialogs.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Servicio y hoja interactiva para compartir canales de Pivote con amigos,
/// incentivando el registro de nuevos usuarios en la plataforma.
class PivoteShareChannel {
  PivoteShareChannel._();

  static const MethodChannel _nativeShareChannel = MethodChannel('pivote/share');

  /// Construye el mensaje promocional limpio y atractivo para compartir un canal.
  static String buildChannelShareMessage(
    Channel channel, {
    String? currentProgram,
  }) {
    final categoryPart =
        channel.category.trim().isNotEmpty ? ' · ${channel.category.trim()}' : '';
    final qualityPart = (channel.quality != null && channel.quality!.isNotEmpty)
        ? ' (${channel.quality})'
        : '';
    final programLine = (currentProgram != null && currentProgram.trim().isNotEmpty)
        ? '\n🎬 Ahora en pantalla: ${currentProgram.trim()}'
        : '';

    return '📺 Estoy viendo *${channel.name}*$qualityPart$categoryPart en vivo por *Pivote*.$programLine\n\n'
        '⚡ TV en directo, agenda de fútbol en tiempo real y radios en un solo lugar.\n'
        '🔒 Descargá *Pivote* e iniciá sesión con tu cuenta registrada para verlo en vivo.';
  }

  /// Invoca el selector nativo de compartir del sistema operativo (Android / Web fallback).
  static Future<bool> shareNatively({
    required String text,
    String subject = 'Ver en vivo por Pivote',
  }) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final ok = await _nativeShareChannel.invokeMethod<bool>(
          'shareText',
          <String, dynamic>{
            'text': text,
            'subject': subject,
          },
        );
        if (ok == true) return true;
      } catch (_) {}
    }

    await Clipboard.setData(ClipboardData(text: text));
    return false;
  }

  /// Abre la hoja moderna de compartir canal en `PlayerScreen`.
  static Future<void> showShareModal({
    required BuildContext context,
    required Channel channel,
    String? currentProgram,
  }) {
    unawaited(HapticFeedback.lightImpact());
    return AppDialogs.showModal<void>(
      context: context,
      glowColor: AppTheme.accent(context),
      child: _ShareChannelModalSheet(
        channel: channel,
        currentProgram: currentProgram,
      ),
    );
  }
}

class _ShareChannelModalSheet extends StatelessWidget {
  final Channel channel;
  final String? currentProgram;

  const _ShareChannelModalSheet({
    required this.channel,
    this.currentProgram,
  });

  Future<void> _shareToWhatsApp(BuildContext context, String message) async {
    unawaited(HapticFeedback.selectionClick());
    final encoded = Uri.encodeComponent(message);
    final whatsappAppUri = Uri.parse('whatsapp://send?text=$encoded');
    final whatsappWebUri = Uri.parse('https://wa.me/?text=$encoded');

    try {
      final launched = await launchUrl(
        whatsappAppUri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) {
        if (context.mounted) Navigator.pop(context);
        return;
      }
    } catch (_) {}

    try {
      final launchedWeb = await launchUrl(
        whatsappWebUri,
        mode: LaunchMode.externalApplication,
      );
      if (launchedWeb) {
        if (context.mounted) Navigator.pop(context);
        return;
      }
    } catch (_) {}

    final nativeOk = await PivoteShareChannel.shareNatively(text: message);
    if (context.mounted) {
      Navigator.pop(context);
      if (!nativeOk) {
        AppNotifications.showSuccess(
          context,
          'Invitación copiada al portapapeles',
        );
      }
    }
  }

  Future<void> _shareToTelegram(BuildContext context, String message) async {
    unawaited(HapticFeedback.selectionClick());
    final encoded = Uri.encodeComponent(message);
    final tgUri = Uri.parse('https://t.me/share/url?url=%20&text=$encoded');
    try {
      final launched = await launchUrl(
        tgUri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) {
        if (context.mounted) Navigator.pop(context);
        return;
      }
    } catch (_) {}

    final nativeOk = await PivoteShareChannel.shareNatively(text: message);
    if (context.mounted) {
      Navigator.pop(context);
      if (!nativeOk) {
        AppNotifications.showSuccess(
          context,
          'Invitación copiada al portapapeles',
        );
      }
    }
  }

  Future<void> _copyMessage(BuildContext context, String message) async {
    unawaited(HapticFeedback.mediumImpact());
    await Clipboard.setData(ClipboardData(text: message));
    if (context.mounted) {
      Navigator.pop(context);
      AppNotifications.showSuccess(
        context,
        'Invitación lista para pegar y compartir',
      );
    }
  }

  Future<void> _openSystemShare(BuildContext context, String message) async {
    unawaited(HapticFeedback.lightImpact());
    final nativeOk = await PivoteShareChannel.shareNatively(
      text: message,
      subject: '${channel.name} en vivo · Pivote',
    );
    if (context.mounted) {
      Navigator.pop(context);
      if (!nativeOk) {
        AppNotifications.showSuccess(
          context,
          'Invitación copiada al portapapeles',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final onAccent = AppTheme.onAccent(context);
    final danger = AppTheme.danger(context);
    final logoUrl = channel.getLogoUrl(isDark);
    final shareMessage = PivoteShareChannel.buildChannelShareMessage(
      channel,
      currentProgram: currentProgram,
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PivoteSheetHeader(
              title: 'Compartir canal',
              subtitle: 'Recomendá esta señal e invitá amigos a Pivote',
              icon: Icons.ios_share_rounded,
            ),
            const SizedBox(height: 16),

            // Tarjeta previa del canal compartido
            PivoteDiffusedCard(
              borderRadius: AppRadius.card,
              glowColor: accent,
              glowAlignment: const Alignment(-0.85, -0.65),
              glowOpacity: 1.15,
              highlighted: true,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.darkBg2 : Colors.white,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: AppTheme.border(context)),
                        ),
                        child: logoUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: logoUrl,
                                cacheManager: ImageCacheHelper.logoCacheManager,
                                fit: BoxFit.contain,
                                errorWidget: (_, __, ___) => Icon(
                                  Icons.live_tv_rounded,
                                  color: accent,
                                  size: 24,
                                ),
                              )
                            : Icon(
                                Icons.live_tv_rounded,
                                color: accent,
                                size: 24,
                              ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.dangerDim(context),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.pill),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 5.5,
                                        height: 5.5,
                                        decoration: BoxDecoration(
                                          color: danger,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 4.5),
                                      Text(
                                        'EN VIVO',
                                        style: AppFont.mono(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: danger,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (channel.category.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      channel.category.toUpperCase(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppFont.mono(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              channel.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppFont.primary(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: AppTheme.textPrimary(context),
                              ),
                            ),
                            if (currentProgram != null &&
                                currentProgram!.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                currentProgram!.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFont.primary(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppTheme.textSecondary(context),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surface2(context),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: AppTheme.border(context)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 15,
                          color: accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Quienes reciban tu invitación necesitarán cuenta activa en Pivote para reproducir la señal.',
                            style: AppFont.primary(
                              fontSize: 11.5,
                              height: 1.35,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textSecondary(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Acciones rápidas directas
            Row(
              children: [
                Expanded(
                  child: _ShareQuickOption(
                    iconWidget: FaIcon(
                      FontAwesomeIcons.whatsapp,
                      size: 20,
                      color: accent,
                    ),
                    label: 'WhatsApp',
                    onTap: () => _shareToWhatsApp(context, shareMessage),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ShareQuickOption(
                    iconWidget: FaIcon(
                      FontAwesomeIcons.telegram,
                      size: 20,
                      color: accent,
                    ),
                    label: 'Telegram',
                    onTap: () => _shareToTelegram(context, shareMessage),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ShareQuickOption(
                    iconWidget: Icon(
                      Icons.copy_rounded,
                      size: 21,
                      color: accent,
                    ),
                    label: 'Copiar',
                    onTap: () => _copyMessage(context, shareMessage),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Botón principal de hoja de compartir del sistema
            ApplePressable(
              scaleDownFactor: 0.975,
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: () => _openSystemShare(context, shareMessage),
              child: Container(
                width: double.infinity,
                height: 50,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  boxShadow: AppShadows.glow(accent, alpha: 0.24),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.share_rounded,
                      size: 18,
                      color: onAccent,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Compartir en otras apps',
                      style: AppFont.primary(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.15,
                        color: onAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShareQuickOption extends StatelessWidget {
  final Widget iconWidget;
  final String label;
  final VoidCallback onTap;

  const _ShareQuickOption({
    required this.iconWidget,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ApplePressable(
      scaleDownFactor: 0.95,
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
        decoration: BoxDecoration(
          color: AppTheme.surface2(context),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppTheme.border(context)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            iconWidget,
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFont.primary(
                fontSize: 12.2,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
