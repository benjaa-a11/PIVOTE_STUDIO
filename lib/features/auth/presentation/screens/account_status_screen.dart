import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/app_tokens.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';
import 'package:pivote/shared/widgets/common/pivote_surfaces.dart';

/// Pantalla informativa de estado de cuenta cuando el perfil está pendiente
/// de aprobación, vencido, revocado o alcanzó el cupo de dispositivos.
class AccountStatusScreen extends StatelessWidget {
  final AccountBlockInfo info;

  const AccountStatusScreen({
    super.key,
    required this.info,
  });

  String _formatDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = date.year.toString();
    return '$d/$m/$y';
  }

  @override
  Widget build(BuildContext context) {
    final isPending = info.reason == AccountBlockReason.pending;
    final isExpired = info.reason == AccountBlockReason.expired;

    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);
    final onAccent = AppTheme.onAccent(context);
    final statusColor = isPending ? accent : danger;
    final statusDim =
        isPending ? AppTheme.accentDim(context) : AppTheme.dangerDim(context);

    final IconData icon;
    final String badgeText;
    final String title;
    final String body;

    if (isPending) {
      icon = Icons.hourglass_top_rounded;
      badgeText = 'REVISIÓN EN CURSO';
      title = 'Cuenta en activación';
      body =
          'Tu registro se completó con éxito y está pendiente de habilitación por parte del administrador.\n\nEn cuanto esté activa vas a poder ingresar normalmente con tu correo y contraseña.';
    } else if (isExpired) {
      icon = Icons.event_busy_rounded;
      badgeText = 'SUSCRIPCIÓN VENCIDA';
      title = 'Acceso finalizado';
      final dateStr =
          info.vence != null ? ' el ${_formatDate(info.vence!)}' : '';
      body =
          'La vigencia de tu plan finalizó$dateStr.\n\nComunicate con el administrador para renovar tu cuenta y seguir usando Pivote.';
    } else if (info.reason == AccountBlockReason.deviceLimitReached) {
      icon = Icons.phonelink_lock_rounded;
      badgeText = 'LÍMITE DE DISPOSITIVOS';
      title = 'Límite de dispositivos';
      final maxD = info.maxDispositivos ?? 1;
      final usedD = info.linkedDevicesCount ?? maxD;
      body =
          'Tu cuenta ya usa $usedD de $maxD dispositivo${maxD == 1 ? '' : 's'} permitido${maxD == 1 ? '' : 's'}.\n\nSi cambiaste de teléfono, pedile al administrador el restablecimiento de dispositivos.';
    } else if (info.reason == AccountBlockReason.deviceRevoked) {
      icon = Icons.devices_other_rounded;
      badgeText = 'DISPOSITIVO DESVINCULADO';
      title = 'Sesión cerrada';
      body =
          'Este dispositivo fue desvinculado de tu cuenta desde el panel de administración.\n\nPodés volver a iniciar sesión si tenés un cupo disponible.';
    } else if (info.reason == AccountBlockReason.revoked) {
      icon = Icons.lock_person_rounded;
      badgeText = 'CUENTA SUSPENDIDA';
      title = 'Acceso suspendido';
      body =
          'Tu cuenta fue desactivada temporalmente y la sesión se cerró por seguridad.\n\nSi ya fue reactivada, volvé a iniciar sesión.';
    } else {
      icon = Icons.shield_outlined;
      badgeText = 'PERFIL INCOMPLETO';
      title = 'Cuenta sin habilitar';
      body =
          'Esta cuenta todavía no tiene un perfil activo asignado en Pivote.\n\nContactá al administrador para completar la habilitación.';
    }

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: PivoteAmbientBackdrop(
        accentColor: statusColor,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AppAnimations.smoothFadeInScale(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Marca sutil superior
                      Opacity(
                        opacity: 0.85,
                        child: SvgPicture.asset(
                          'assets/logo.svg',
                          width: 34,
                          height: 34,
                        ),
                      ),
                      const SizedBox(height: 20),
                      PivoteDiffusedCard(
                        borderRadius: AppRadius.hero,
                        glowColor: statusColor,
                        glowAlignment: const Alignment(0.0, -0.9),
                        glowOpacity: 1.35,
                        highlighted: true,
                        borderColor: statusColor.withValues(alpha: 0.34),
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 74,
                              height: 74,
                              decoration: BoxDecoration(
                                color: statusDim,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.lg),
                                border: Border.all(
                                  color: statusColor.withValues(alpha: 0.38),
                                  width: 1.2,
                                ),
                              ),
                              child: Icon(
                                icon,
                                size: 34,
                                color: statusColor,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: statusDim,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                                border: Border.all(
                                  color: statusColor.withValues(alpha: 0.32),
                                ),
                              ),
                              child: Text(
                                badgeText,
                                style: AppFont.mono(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.9,
                                  color: statusColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              style: AppFont.primary(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary(context),
                                letterSpacing: -0.5,
                              ),
                            ),
                            if (info.email != null &&
                                info.email!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.surface2(context),
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.pill),
                                  border: Border.all(
                                    color: AppTheme.border(context),
                                  ),
                                ),
                                child: Text(
                                  info.email!,
                                  textAlign: TextAlign.center,
                                  style: AppFont.mono(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textSecondary(context),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Text(
                              body,
                              textAlign: TextAlign.center,
                              style: AppFont.primary(
                                fontSize: 13.8,
                                height: 1.52,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textSecondary(context),
                              ),
                            ),
                            const SizedBox(height: 26),
                            ApplePressable(
                              scaleDownFactor: 0.975,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.md + 2),
                              onTap: () {
                                HapticFeedback.lightImpact();
                                context.read<UserProvider>().returnToLogin();
                              },
                              child: Container(
                                width: double.infinity,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.md + 2),
                                  boxShadow:
                                      AppShadows.glow(accent, alpha: 0.25),
                                ),
                                alignment: Alignment.center,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Volver a iniciar sesión',
                                      style: AppFont.primary(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.15,
                                        color: onAccent,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 17,
                                      color: onAccent,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
