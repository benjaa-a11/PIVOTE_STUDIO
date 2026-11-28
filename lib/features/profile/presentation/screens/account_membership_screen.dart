import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/device_identity_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';

/// Estado calculado en tiempo real sobre la membresía y vigencia del usuario.
class MembershipTimeStatus {
  final bool isActive;
  final bool isUnlimited;
  final bool isExpired;
  final bool isExpiringSoon;
  final Duration remaining;
  final double progressFraction;
  final String headline;
  final String compactBadge;
  final String statusPillLabel;
  final String helperMessage;
  final DateTime? expiresAt;
  final DateTime? createdAt;

  const MembershipTimeStatus({
    required this.isActive,
    required this.isUnlimited,
    required this.isExpired,
    required this.isExpiringSoon,
    required this.remaining,
    required this.progressFraction,
    required this.headline,
    required this.compactBadge,
    required this.statusPillLabel,
    required this.helperMessage,
    required this.expiresAt,
    required this.createdAt,
  });

  int get days => remaining.isNegative ? 0 : remaining.inDays;
  int get hours => remaining.isNegative ? 0 : (remaining.inHours % 24);
  int get minutes => remaining.isNegative ? 0 : (remaining.inMinutes % 60);
  int get seconds => remaining.isNegative ? 0 : (remaining.inSeconds % 60);

  static String formatDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = date.year.toString();
    return '$d/$m/$y';
  }

  static String formatDateTime(DateTime date) {
    final base = formatDate(date);
    final hh = date.hour.toString().padLeft(2, '0');
    final mm = date.minute.toString().padLeft(2, '0');
    return '$base · $hh:$mm hs';
  }

  static String formatPlanName(String? rawPlan) {
    final clean = (rawPlan ?? 'standard').trim().toLowerCase();
    switch (clean) {
      case 'admin':
        return 'Administrador';
      case 'vip':
        return 'Miembro VIP';
      default:
        return 'Plan Estándar';
    }
  }

  static String shortUid(String? uid) {
    if (uid == null || uid.isEmpty) return 'No disponible';
    if (uid.length <= 14) return uid;
    return '${uid.substring(0, 6)}…${uid.substring(uid.length - 5)}';
  }

  factory MembershipTimeStatus.compute(
    UserModel? user, {
    DateTime? fallbackMemberSince,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final created = user?.creadoEn ?? fallbackMemberSince;
    final vence = user?.vence;
    final active = user?.activo ?? false;

    if (vence == null) {
      return MembershipTimeStatus(
        isActive: active,
        isUnlimited: true,
        isExpired: false,
        isExpiringSoon: false,
        remaining: Duration.zero,
        progressFraction: active ? 1.0 : 0.0,
        headline: active ? 'Sin vencimiento' : 'Cuenta en revisión',
        compactBadge: active ? 'Ilimitado' : 'Pendiente',
        statusPillLabel: active ? 'ACCESO PERMANENTE' : 'PENDIENTE',
        helperMessage: active
            ? 'Tu cuenta tiene acceso continuo habilitado sin fecha límite de expiración.'
            : 'Tu cuenta aguarda habilitación del administrador.',
        expiresAt: null,
        createdAt: created,
      );
    }

    final diff = vence.difference(now);
    if (diff.isNegative || diff == Duration.zero) {
      return MembershipTimeStatus(
        isActive: false,
        isUnlimited: false,
        isExpired: true,
        isExpiringSoon: false,
        remaining: Duration.zero,
        progressFraction: 0.0,
        headline: 'Suscripción vencida',
        compactBadge: 'Vencida',
        statusPillLabel: 'VENCIDA',
        helperMessage:
            'El período habilitado finalizó el ${formatDateTime(vence)}. Contactá a soporte para renovar.',
        expiresAt: vence,
        createdAt: created,
      );
    }

    final d = diff.inDays;
    final h = diff.inHours % 24;
    final m = diff.inMinutes % 60;
    final expiringSoon = d < 5;

    String headline;
    String compactBadge;
    if (d >= 1) {
      headline = d == 1 ? '1 día y ${h}h' : '$d días y ${h}h';
      compactBadge = '${d}d ${h}h';
    } else if (h >= 1) {
      headline = '${h}h ${m}m';
      compactBadge = '${h}h ${m}m';
    } else {
      final s = diff.inSeconds % 60;
      headline = '${m}m ${s}s';
      compactBadge = '${m}m';
    }

    double progress = 1.0;
    if (created != null && vence.isAfter(created)) {
      final totalSeconds = vence.difference(created).inSeconds;
      if (totalSeconds >= 3600 && totalSeconds <= 366 * 86400) {
        progress = (diff.inSeconds / totalSeconds).clamp(0.03, 1.0);
      } else {
        progress = (diff.inHours / (30 * 24)).clamp(0.03, 1.0);
      }
    } else {
      progress = (diff.inHours / (30 * 24)).clamp(0.03, 1.0);
    }

    final helperMessage = expiringSoon
        ? 'Tu acceso vence pronto (${formatDateTime(vence)}). Podés renovarlo con anticipación para evitar cortes.'
        : 'Tu suscripción está al día y habilitada hasta el ${formatDateTime(vence)}.';

    return MembershipTimeStatus(
      isActive: active,
      isUnlimited: false,
      isExpired: false,
      isExpiringSoon: expiringSoon,
      remaining: diff,
      progressFraction: progress,
      headline: headline,
      compactBadge: compactBadge,
      statusPillLabel: expiringSoon ? 'VENCE PRONTO' : 'SUSCRIPCIÓN ACTIVA',
      helperMessage: helperMessage,
      expiresAt: vence,
      createdAt: created,
    );
  }
}

class AccountMembershipScreen extends StatefulWidget {
  const AccountMembershipScreen({super.key});

  @override
  State<AccountMembershipScreen> createState() =>
      _AccountMembershipScreenState();
}

class _AccountMembershipScreenState extends State<AccountMembershipScreen> {
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    // Sincronización silenciosa automática al abrir la subsección
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          context.read<UserProvider>().refreshUser().catchError((_) {}),
        );
      }
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _copyValue(String label, String value) {
    if (value.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(Clipboard.setData(ClipboardData(text: value)));
    AppNotifications.showInfo(context, '$label copiado al portapapeles');
  }

  IconData _platformIcon(String? platform) {
    switch ((platform ?? '').toLowerCase()) {
      case 'android':
        return Icons.phone_android_rounded;
      case 'ios':
        return Icons.phone_iphone_rounded;
      case 'windows':
      case 'macos':
      case 'linux':
        return Icons.laptop_mac_rounded;
      default:
        return Icons.devices_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    final userProvider = context.watch<UserProvider>();
    final activityService = context.watch<AppActivityService>();
    final channelProvider = context.watch<ChannelProvider>();
    final radioProvider = context.watch<RadioProvider>();
    final soccerProvider = context.watch<SoccerProvider>();

    final user = userProvider.user;
    final currentDevice = userProvider.currentDevice;
    final status = MembershipTimeStatus.compute(
      user,
      fallbackMemberSince: activityService.firstActiveDate,
    );

    final isAlert = status.isExpiringSoon || status.isExpired;
    final highlightColor = isAlert ? pal.danger : pal.accent;
    final highlightBg = isAlert ? pal.dangerBg : pal.accentSoft;

    final maxDevices = (user?.maxDispositivos ?? 1).clamp(1, 99);
    final linkedDevices = user?.effectiveDevices.length ?? 1;
    final isVip = user?.isVip == true;

    return ProfileSubsectionScaffold(
      title: 'Mi suscripción',
      subtitle: 'Vigencia en tiempo real y detalles de tu acceso',
      children: [
        // 1. Hero de cuenta regresiva / estado de vigencia
        AppAnimations.staggeredSlideIn(
          index: 0,
          child: ProfileGroupCard(
            highlighted: true,
            glowColor: highlightColor,
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4.5,
                    ),
                    decoration: BoxDecoration(
                      color: highlightBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: highlightColor.withValues(alpha: 0.34),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: BoxDecoration(
                            color: highlightColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          status.statusPillLabel,
                          style: V5Typography.mono(
                            fontSize: 10.2,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.65,
                            color: highlightColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  ProfilePlanBadge(
                    isVip: isVip,
                    plan: user?.plan,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (status.isUnlimited) ...[
                Text(
                  'VIGENCIA',
                  style: V5Typography.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                    color: pal.muted,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.all_inclusive_rounded,
                      size: 32,
                      color: pal.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Acceso permanente',
                        style: V5Typography.sans(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.55,
                          color: pal.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                Text(
                  'TIEMPO EXACTO RESTANTE',
                  style: V5Typography.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                    color: pal.muted,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _CountdownCell(
                      value: status.days.toString().padLeft(2, '0'),
                      unit: status.days == 1 ? 'DÍA' : 'DÍAS',
                      accentColor: highlightColor,
                      emphasized: true,
                    ),
                    const SizedBox(width: 8),
                    _CountdownCell(
                      value: status.hours.toString().padLeft(2, '0'),
                      unit: 'HORAS',
                      accentColor: highlightColor,
                    ),
                    const SizedBox(width: 8),
                    _CountdownCell(
                      value: status.minutes.toString().padLeft(2, '0'),
                      unit: 'MIN',
                      accentColor: highlightColor,
                    ),
                    const SizedBox(width: 8),
                    _CountdownCell(
                      value: status.seconds.toString().padLeft(2, '0'),
                      unit: 'SEG',
                      accentColor: highlightColor,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    begin: 0.0,
                    end: status.progressFraction,
                  ),
                  duration: const Duration(milliseconds: 500),
                  curve: V5Motion.springOut,
                  builder: (context, val, _) {
                    return LinearProgressIndicator(
                      value: val,
                      minHeight: 6.5,
                      backgroundColor: pal.cardElevated,
                      valueColor: AlwaysStoppedAnimation<Color>(highlightColor),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Text(
                status.helperMessage,
                style: V5Typography.sans(
                  fontSize: 12.8,
                  height: 1.48,
                  fontWeight: FontWeight.w400,
                  color: pal.textSecondary,
                ),
              ),
              const SizedBox(height: 15),
              Divider(height: 1, thickness: 1, color: pal.divider),
              const SizedBox(height: 13),
              Row(
                children: [
                  Expanded(
                    child: _DateMetaColumn(
                      label: 'MIEMBRO DESDE',
                      value: status.createdAt != null
                          ? MembershipTimeStatus.formatDate(status.createdAt!)
                          : activityService.getFormattedStartDate(),
                    ),
                  ),
                  Container(width: 1, height: 28, color: pal.divider),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _DateMetaColumn(
                      label: 'VENCIMIENTO',
                      value: status.expiresAt != null
                          ? MembershipTimeStatus.formatDateTime(
                              status.expiresAt!,
                            )
                          : 'Sin caducidad',
                      highlight: isAlert,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 2. Ficha técnica de la cuenta
        AppAnimations.staggeredSlideIn(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Ficha de tu cuenta'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.shield,
                      highlight: true,
                    ),
                    title: 'Estado de acceso',
                    subtitle: 'Actualización automática en segundo plano',
                    valueText: user?.activo == true ? 'Habilitado' : 'Inactivo',
                    valueColor: user?.activo == true ? pal.emerald : pal.danger,
                    valueBgColor:
                        user?.activo == true ? pal.emeraldBg : pal.dangerBg,
                  ),
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.star,
                    ),
                    title: 'Nivel de suscripción',
                    subtitle: 'Beneficios y catálogo desbloqueado',
                    valueText: MembershipTimeStatus.formatPlanName(user?.plan),
                  ),
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      v5Icon: V5IconKind.mail,
                    ),
                    title: 'Correo registrado',
                    subtitle: user?.email.isNotEmpty == true
                        ? user!.email
                        : 'Sin correo',
                    trailing: user?.email.isNotEmpty == true
                        ? _MiniCopyPill(
                            onTap: () => _copyValue('Correo', user!.email),
                          )
                        : null,
                  ),
                  ProfileGroupRow(
                    leading: const ProfileSettingIconBox(
                      icon: Icons.fingerprint_rounded,
                    ),
                    title: 'Identificador (UID)',
                    subtitle: MembershipTimeStatus.shortUid(user?.uid),
                    trailing: user?.uid.isNotEmpty == true
                        ? _MiniCopyPill(
                            onTap: () => _copyValue('ID de cuenta', user!.uid),
                          )
                        : null,
                  ),
                  if (user?.codigoInvitacion != null &&
                      user!.codigoInvitacion!.trim().isNotEmpty)
                    ProfileGroupRow(
                      leading: const ProfileSettingIconBox(
                        v5Icon: V5IconKind.key,
                      ),
                      title: 'Código de invitación',
                      subtitle: 'Clave asociada a tu alta',
                      valueText: user.codigoInvitacion!.trim(),
                    ),
                ],
              ),
            ],
          ),
        ),

        // 3. Dispositivo vinculado
        AppAnimations.staggeredSlideIn(
          index: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Dispositivo vinculado'),
              ProfileGroupCard(
                children: [
                  ProfileGroupRow(
                    leading: ProfileSettingIconBox(
                      icon: _platformIcon(currentDevice?.platform),
                      highlight: true,
                    ),
                    title: currentDevice?.model.isNotEmpty == true
                        ? currentDevice!.model
                        : 'Este dispositivo',
                    subtitle: [
                      if (currentDevice?.osVersion.isNotEmpty == true)
                        currentDevice!.osVersion,
                      'ID ${DeviceIdentityService.shortId(currentDevice?.id ?? user?.deviceId)}',
                    ].join(' · '),
                    valueText: '$linkedDevices / $maxDevices',
                  ),
                ],
              ),
            ],
          ),
        ),

        // 4. Catálogo incluido en tu acceso
        AppAnimations.staggeredSlideIn(
          index: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileSectionTitle('Incluido en tu acceso'),
              Row(
                children: [
                  Expanded(
                    child: _CatalogStatTile(
                      v5Icon: V5IconKind.tv,
                      value: '${channelProvider.allChannels.length}',
                      label: 'Canales TV',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _CatalogStatTile(
                      icon: Icons.radio_rounded,
                      value: '${radioProvider.radios.length}',
                      label: 'Emisoras',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _CatalogStatTile(
                      v5Icon: V5IconKind.soccerBall,
                      value: '${soccerProvider.soccerData?.matches.length ?? 0}',
                      label: 'Partidos hoy',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 5. Acción contextual únicamente si está próxima a vencer o vencida
        if (isAlert)
          AppAnimations.staggeredSlideIn(
            index: 4,
            child: ProfileActionButton(
              label: 'Consultar renovación',
              variant: ProfileButtonVariant.primary,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const SupportScreen()),
              ),
            ),
          ),
      ],
    );
  }
}

class _CountdownCell extends StatelessWidget {
  final String value;
  final String unit;
  final Color accentColor;
  final bool emphasized;

  const _CountdownCell({
    required this.value,
    required this.unit,
    required this.accentColor,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        decoration: BoxDecoration(
          color: pal.cardElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: emphasized
                ? accentColor.withValues(alpha: 0.40)
                : pal.border,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: V5Typography.mono(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: emphasized ? accentColor : pal.text,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              unit,
              style: V5Typography.mono(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.65,
                color: pal.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateMetaColumn extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _DateMetaColumn({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: V5Typography.mono(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.7,
            color: pal.muted,
          ),
        ),
        const SizedBox(height: 3.5),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: V5Typography.mono(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: highlight ? pal.danger : pal.text,
          ),
        ),
      ],
    );
  }
}

class _MiniCopyPill extends StatelessWidget {
  final VoidCallback onTap;

  const _MiniCopyPill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return ApplePressable(
      scaleDownFactor: 0.93,
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: pal.accentSoft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: pal.accent.withValues(alpha: 0.30)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.copy_rounded, size: 12, color: pal.accent),
            const SizedBox(width: 4.5),
            Text(
              'Copiar',
              style: V5Typography.sans(
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                color: pal.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CatalogStatTile extends StatelessWidget {
  final V5IconKind? v5Icon;
  final IconData? icon;
  final String value;
  final String label;

  const _CatalogStatTile({
    this.v5Icon,
    this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final pal = ProfilePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 10),
      decoration: BoxDecoration(
        color: pal.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.border),
        boxShadow: pal.cardShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (v5Icon != null)
            V5VectorIcon(
              kind: v5Icon!,
              size: 18,
              strokeWidth: 1.85,
              color: pal.accent,
            )
          else if (icon != null)
            Icon(icon, size: 19, color: pal.accent),
          const SizedBox(height: 8),
          Text(
            value,
            style: V5Typography.mono(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: pal.text,
            ),
          ),
          const SizedBox(height: 2.5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: V5Typography.sans(
              fontSize: 11.2,
              fontWeight: FontWeight.w500,
              color: pal.muted,
            ),
          ),
        ],
      ),
    );
  }
}
