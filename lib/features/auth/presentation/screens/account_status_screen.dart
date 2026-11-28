import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';

/// Pantalla informativa de estado de cuenta — **Pivote v5.0**.
///
/// Armonizada con la atmósfera obsidiana + violeta e iconografía vectorial fina
/// cuando la cuenta está pendiente de aprobación, vencida, revocada o alcanzó
/// el límite de dispositivos vinculados.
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

    final statusColor = isPending ? V5Colors.violet400 : V5Colors.error400;
    final statusBg = statusColor.withValues(alpha: 0.14);
    final statusBorder = statusColor.withValues(alpha: 0.30);

    final V5IconKind iconKind;
    final String badgeText;
    final String title;
    final String body;

    if (isPending) {
      iconKind = V5IconKind.clock;
      badgeText = 'REVISIÓN EN CURSO';
      title = 'Cuenta en activación';
      body =
          'Tu registro se completó con éxito y está aguardando habilitación por parte del administrador.\n\nApenas esté activa podrás ingresar normalmente con tu correo y contraseña.';
    } else if (isExpired) {
      iconKind = V5IconKind.alertCircle;
      badgeText = 'SUSCRIPCIÓN VENCIDA';
      title = 'Acceso finalizado';
      final dateStr =
          info.vence != null ? ' el ${_formatDate(info.vence!)}' : '';
      body =
          'La vigencia de tu plan finalizó$dateStr.\n\nComunícate con el administrador para renovar tu cuenta y continuar disfrutando de Pivote.';
    } else if (info.reason == AccountBlockReason.deviceLimitReached) {
      iconKind = V5IconKind.devices;
      badgeText = 'CUPO DE EQUIPOS';
      title = 'Límite de dispositivos';
      final maxD = info.maxDispositivos ?? 1;
      final usedD = info.linkedDevicesCount ?? maxD;
      body =
          'Tu cuenta ya utiliza $usedD de $maxD dispositivo${maxD == 1 ? '' : 's'} permitido${maxD == 1 ? '' : 's'}.\n\nSi cambiaste de teléfono, solicita el restablecimiento de dispositivos al administrador.';
    } else if (info.reason == AccountBlockReason.deviceRevoked) {
      iconKind = V5IconKind.devices;
      badgeText = 'EQUIPO DESVINCULADO';
      title = 'Sesión cerrada';
      body =
          'Este dispositivo fue desvinculado de tu cuenta desde el panel de administración.\n\nPuedes volver a iniciar sesión si cuentas con un cupo disponible.';
    } else if (info.reason == AccountBlockReason.revoked) {
      iconKind = V5IconKind.lock;
      badgeText = 'CUENTA PAUSADA';
      title = 'Acceso suspendido';
      body =
          'Tu cuenta fue desactivada temporalmente y cerramos la sesión de forma segura.\n\nSi ya fue reactivada, vuelve a iniciar sesión.';
    } else {
      iconKind = V5IconKind.shield;
      badgeText = 'PERFIL INCOMPLETO';
      title = 'Cuenta sin habilitar';
      body =
          'Esta cuenta aún no dispone de un perfil activo asignado en Pivote.\n\nContacta al administrador para completar la habilitación.';
    }

    return Theme(
      data: AppTheme.darkTheme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: V5Colors.canvas,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: V5Colors.canvas,
        body: V5AtmosphereBackdrop(
          primaryGlowOverride: isPending ? null : V5Colors.error500,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 32,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const V5BrandHeader(),
                      const SizedBox(height: 28),
                      Container(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                        decoration: BoxDecoration(
                          color: V5Colors.modalBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: V5Colors.modalBorder,
                            width: 1,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0xCC000000),
                              blurRadius: 64,
                              offset: Offset(0, 20),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: statusBg,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: statusBorder,
                                  width: 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: V5VectorIcon(
                                kind: iconKind,
                                size: 28,
                                strokeWidth: 1.9,
                                color: statusColor,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 4.5,
                              ),
                              decoration: BoxDecoration(
                                color: statusBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: statusBorder),
                              ),
                              child: Text(
                                badgeText,
                                style: V5Typography.mono(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.9,
                                  color: statusColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              title,
                              textAlign: TextAlign.center,
                              style: V5Typography.sans(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.6,
                                color: V5Colors.white,
                              ),
                            ),
                            if (info.email != null &&
                                info.email!.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: V5Colors.fieldBg,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: V5Colors.fieldBorder,
                                  ),
                                ),
                                child: Text(
                                  info.email!,
                                  textAlign: TextAlign.center,
                                  style: V5Typography.mono(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: V5Colors.textModalBody,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Text(
                              body,
                              textAlign: TextAlign.center,
                              style: V5Typography.sans(
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                height: 1.55,
                                color: V5Colors.textModalBody,
                              ),
                            ),
                            const SizedBox(height: 26),
                            V5PrimaryButton(
                              label: 'Volver a iniciar sesión',
                              trailingIcon: const V5VectorIcon(
                                kind: V5IconKind.arrowRight,
                                size: 16,
                                strokeWidth: 2.2,
                                color: V5Colors.ctaText,
                              ),
                              onTap: () {
                                context.read<UserProvider>().returnToLogin();
                              },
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
      ),
    );
  }
}
