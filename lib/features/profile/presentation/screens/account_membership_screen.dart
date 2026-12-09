import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/device_identity_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/privacy_security_screen.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/video/presentation/providers/channel_provider.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';

/// Estado calculado en tiempo real sobre la membresÃ­a y vigencia del usuario.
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
    return '$base Â· $hh:$mm hs';
  }

  static String formatPlanName(String? rawPlan) {
    final clean = (rawPlan ?? 'standard').trim().toLowerCase();
    switch (clean) {
      case 'admin':
        return 'Administrador';
      case 'vip':
        return 'Miembro VIP';
      default:
        return 'Plan EstÃ¡ndar';
    }
  }

  static String shortUid(String? uid) {
    if (uid == null || uid.isEmpty) return 'No disponible';
    if (uid.length <= 14) return uid;
    return '${uid.substring(0, 6)}â€¦${uid.substring(uid.length - 5)}';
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
        headline: active ? 'Sin vencimiento' : 'Cuenta en revisiÃ³n',
        compactBadge: active ? 'Ilimitado' : 'Pendiente',
        statusPillLabel: active ? 'ACCESO PERMANENTE' : 'PENDIENTE',
        helperMessage: active
            ? 'Tu cuenta tiene acceso continuo habilitado sin fecha lÃ­mite de expiraciÃ³n.'
            : 'Tu cuenta aguarda habilitaciÃ³n del administrador.',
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
        headline: 'SuscripciÃ³n vencida',
        compactBadge: 'Vencida',
        statusPillLabel: 'VENCIDA',
        helperMessage:
            'El perÃ­odo habilitado finalizÃ³ el ${formatDateTime(vence)}. ContactÃ¡ a soporte para renovar.',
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
      headline = d == 1 ? '1 dÃ­a y ${h}h' : '$d dÃ­as y ${h}h';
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
        ? 'Tu acceso vence pronto (${formatDateTime(vence)}). PodÃ©s renovarlo con anticipaciÃ³n para evitar cortes.'
        : 'Tu suscripciÃ³n estÃ¡ al dÃ­a y habilitada hasta el ${formatDateTime(vence)}.';

    return MembershipTimeStatus(
      isActive: active,
      isUnlimited: false,
      isExpired: false,
      isExpiringSoon: expiringSoon,
      remaining: diff,
      progressFraction: progress,
      headline: headline,
      compactBadge: compactBadge,
      statusPillLabel: expiringSoon ? 'VENCE PRONTO' : 'SUSCRIPCIÃ“N ACTIVA',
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
  bool _syncing = false;
  bool _notificationsEnabled = false;

  @override
  void initState() {
    super.initState();
    _checkNotifications();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _checkNotifications() async {
    try {
      final enabled = await NotificationService.areNotificationsEnabled();
      if (mounted) {
        setState(() => _notificationsEnabled = enabled);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncAccountStatus() async {
    if (_syncing) return;
    unawaited(HapticFeedback.mediumImpact());
    setState(() => _syncing = true);
    try {
      await context.read<UserProvider>().refreshUser();
      await _checkNotifications();
      if (mounted) {
        AppNotifications.showSuccess(
          context,
          'Estado y vigencia sincronizados con el servidor',
        );
      }
    } catch (_) {
      if (mounted) {
        AppNotifications.showWarning(
          context,
          'No se pudo conectar al servidor. Mostrando datos en cachÃ©.',
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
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

    final danger = AppTheme.danger(context);
    final highlight =
        (status.isExpiringSoon || status.isExpired) ? danger : AppTheme.textPrimary(context);

    final maxDevices = (user?.maxDispositivos ?? 1).clamp(1, 99);
    final linkedDevices = user?.effectiveDevices.length ?? 1;
    final isVip = user?.isVip == true;
    final email = user?.email ?? '';
    final uid = user?.uid ?? '';

    final createdLabel = status.createdAt != null
        ? MembershipTimeStatus.formatDate(status.createdAt!)
        : activityService.getFormattedStartDate();

    return PvPage(
      title: 'Mi cuenta y vigencia',
      subtitle: 'Estado en tiempo real, suscripciÃ³n y seguridad',
      trailing: PvIconButton(
        icon: Icons.sync_rounded,
        tooltip: 'Sincronizar estado',
        onTap: _syncing ? null : () => _syncAccountStatus(),
      ),
      children: [
        _StatusCard(
          status: status,
          highlight: highlight,
          isVip: isVip,
          plan: user?.plan,
          createdLabel: createdLabel,
        ),
        PvGroup(
          title: 'Ficha de tu cuenta',
          items: [
            PvItem(
              icon: Icons.verified_user_outlined,
              title: 'Estado de acceso',
              subtitle: 'Monitoreo automÃ¡tico en tiempo real',
              value: user?.activo == true ? 'Habilitado' : 'Inactivo',
            ),
            PvItem(
              icon: Icons.workspace_premium_outlined,
              title: 'Nivel de suscripciÃ³n',
              subtitle: 'Beneficios y catÃ¡logo desbloqueado',
              value: MembershipTimeStatus.formatPlanName(user?.plan),
            ),
            PvItem(
              icon: Icons.alternate_email_rounded,
              title: 'Correo registrado',
              subtitle: email.isNotEmpty ? email : 'Sin correo',
              trailing: email.isNotEmpty
                  ? PvPill(
                      label: 'Copiar',
                      icon: Icons.copy_rounded,
                      onTap: () => _copyValue('Correo', email),
                    )
                  : null,
            ),
            PvItem(
              icon: Icons.fingerprint_rounded,
              title: 'Identificador de usuario (UID)',
              subtitle: MembershipTimeStatus.shortUid(user?.uid),
              trailing: uid.isNotEmpty
                  ? PvPill(
                      label: 'Copiar',
                      icon: Icons.copy_rounded,
                      onTap: () => _copyValue('ID de cuenta', uid),
                    )
                  : null,
            ),
            if (user?.codigoInvitacion != null &&
                user!.codigoInvitacion!.trim().isNotEmpty)
              PvItem(
                icon: Icons.confirmation_number_outlined,
                title: 'CÃ³digo de alta',
                subtitle: 'InvitaciÃ³n asociada a tu registro',
                value: user.codigoInvitacion!.trim(),
              ),
          ],
        ),
        _Timeline(
          entries: [
            ('Miembro desde', createdLabel, true),
            (
              'Ãšltima actualizaciÃ³n',
              user?.actualizadoEn != null
                  ? MembershipTimeStatus.formatDateTime(user!.actualizadoEn!)
                  : 'Sin registros',
              user?.actualizadoEn != null,
            ),
            (
              'Vencimiento',
              status.expiresAt != null
                  ? MembershipTimeStatus.formatDateTime(status.expiresAt!)
                  : 'Sin caducidad',
              status.isExpired,
            ),
          ],
        ),
        PvGroup(
          title: 'Dispositivos y sesiÃ³n',
          items: [
            PvItem(
              icon: _platformIcon(currentDevice?.platform),
              title: currentDevice?.model.isNotEmpty == true
                  ? currentDevice!.model
                  : 'Este dispositivo',
              subtitle: [
                if (currentDevice?.osVersion.isNotEmpty == true)
                  currentDevice!.osVersion,
                'ID ${DeviceIdentityService.shortId(currentDevice?.id ?? user?.deviceId)}',
              ].join(' Â· '),
              value: 'Autorizado',
            ),
            PvItem(
              icon: Icons.devices_other_rounded,
              title: 'Cupo de pantallas simultÃ¡neas',
              subtitle: linkedDevices >= maxDevices
                  ? 'Todos los cupos de tu plan estÃ¡n vinculados'
                  : 'TenÃ©s ${maxDevices - linkedDevices} cupo disponible',
              value: '$linkedDevices / $maxDevices',
              chevron: true,
              onTap: () => Navigator.push(
                context,
                AppAnimations.createRoute(const DevicesScreen()),
              ),
            ),
            PvItem(
              icon: Icons.notifications_active_outlined,
              title: 'Alertas push del sistema',
              subtitle: _notificationsEnabled
                  ? 'Recibiendo avisos de partidos y novedades'
                  : 'Permiso desactivado en este dispositivo',
              value: _notificationsEnabled ? 'Activas' : 'Pausadas',
            ),
          ],
        ),
        _CatalogRow(
          channels: channelProvider.allChannels.length,
          radios: radioProvider.radios.length,
          matches: soccerProvider.soccerData?.matches.length ?? 0,
        ),
        PvButton(
          label: 'Sincronizar estado ahora',
          icon: Icons.sync_rounded,
          loading: _syncing,
          onTap: _syncing ? null : () => _syncAccountStatus(),
        ),
        const SizedBox(height: 8),
        PvButton(
          label: 'Consultar renovaciÃ³n o soporte',
          tone: PvTone.ghost,
          icon: Icons.support_agent_rounded,
          onTap: () => Navigator.push(
            context,
            AppAnimations.createRoute(const SupportScreen()),
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.status,
    required this.highlight,
    required this.isVip,
    required this.plan,
    required this.createdLabel,
  });

  final MembershipTimeStatus status;
  final Color highlight;
  final bool isVip;
  final String? plan;
  final String createdLabel;

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.textPrimary(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: PvCard(
        borderRadius: BorderRadius.circular(kPvBig),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.surface1(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: highlight,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        status.statusPillLabel,
                        style: AppFont.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: highlight,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.surface1(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    (plan ?? '').toLowerCase() == 'admin' ? 'Admin' : (isVip ? 'VIP' : 'Estándar'),
                    style: AppFont.primary(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              status.isUnlimited ? 'TIEMPO RESTANTE' : 'TIEMPO EXACTO RESTANTE',
              style: AppFont.mono(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
                color: AppTheme.textTertiary(context),
              ),
            ),
            const SizedBox(height: 10),
            if (status.isUnlimited)
              Row(
                children: [
                  Icon(Icons.all_inclusive_rounded, size: 34, color: ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Acceso permanente',
                      style: AppFont.primary(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: ink,
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  _CountdownCell(
                    value: status.days.toString().padLeft(2, '0'),
                    unit: status.days == 1 ? 'DÃA' : 'DÃAS',
                    accentColor: highlight,
                    emphasized: true,
                  ),
                  const SizedBox(width: 8),
                  _CountdownCell(
                    value: status.hours.toString().padLeft(2, '0'),
                    unit: 'HORAS',
                    accentColor: highlight,
                  ),
                  const SizedBox(width: 8),
                  _CountdownCell(
                    value: status.minutes.toString().padLeft(2, '0'),
                    unit: 'MIN',
                    accentColor: highlight,
                  ),
                  const SizedBox(width: 8),
                  _CountdownCell(
                    value: status.seconds.toString().padLeft(2, '0'),
                    unit: 'SEG',
                    accentColor: highlight,
                  ),
                ],
              ),
            const SizedBox(height: 18),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: status.progressFraction),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (context, val, _) => LinearProgressIndicator(
                  value: val,
                  minHeight: 7,
                  backgroundColor: AppTheme.surface1(context),
                  valueColor: AlwaysStoppedAnimation<Color>(highlight),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              status.helperMessage,
              style: AppFont.primary(
                fontSize: 13,
                height: 1.45,
                fontWeight: FontWeight.w500,
                color: AppTheme.textSecondary(context),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _DateMetaColumn(
                    label: 'MIEMBRO DESDE',
                    value: createdLabel,
                  ),
                ),
                Container(
                  width: 1,
                  height: 28,
                  color: AppTheme.border(context),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _DateMetaColumn(
                    label: 'VENCIMIENTO',
                    value: status.expiresAt != null
                        ? MembershipTimeStatus.formatDateTime(status.expiresAt!)
                        : 'Sin caducidad',
                    highlight: status.isExpiringSoon,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// CronologÃ­a del HTML: pasos con punto y lÃ­nea vertical.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.entries});

  final List<(String, String, bool)> entries;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PvSectionTitle('CronologÃ­a'),
          PvCard(
            borderRadius: BorderRadius.circular(kPvBig),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
            child: Column(
              children: [
                for (var i = 0; i < entries.length; i++)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Column(
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              margin: const EdgeInsets.only(top: 4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: entries[i].$3
                                    ? AppTheme.textPrimary(context)
                                    : AppTheme.surface1(context),
                              ),
                            ),
                            if (i < entries.length - 1)
                              Expanded(
                                child: Container(
                                  width: 2,
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  color: AppTheme.surface1(context),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entries[i].$1,
                                  style: AppFont.primary(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: AppTheme.textPrimary(context),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  entries[i].$2,
                                  style: AppFont.primary(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w400,
                                    color: AppTheme.textTertiary(context),
                                  ),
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
        ],
      ),
    );
  }
}

class _CatalogRow extends StatelessWidget {
  const _CatalogRow({
    required this.channels,
    required this.radios,
    required this.matches,
  });

  final int channels;
  final int radios;
  final int matches;

  @override
  Widget build(BuildContext context) {
    final tiles = <(IconData, int, String)>[
      (Icons.live_tv_rounded, channels, 'Canales TV'),
      (Icons.radio_rounded, radios, 'Emisoras FM/AM'),
      (Icons.sports_soccer_rounded, matches, 'Partidos hoy'),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PvSectionTitle('Incluido en tu acceso'),
          Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: PvCard(
                    borderRadius: pvHorizontalRadiusFor(i, tiles.length),
                    padding: const EdgeInsets.symmetric(
                      vertical: 16,
                      horizontal: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          tiles[i].$1,
                          size: 19,
                          color: AppTheme.textPrimary(context),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${tiles[i].$2}',
                          style: AppFont.mono(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tiles[i].$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppFont.primary(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textTertiary(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CountdownCell extends StatelessWidget {
  const _CountdownCell({
    required this.value,
    required this.unit,
    required this.accentColor,
    this.emphasized = false,
  });

  final String value;
  final String unit;
  final Color accentColor;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
        decoration: BoxDecoration(
          color: AppTheme.surface1(context),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: AppFont.mono(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: emphasized ? accentColor : AppTheme.textPrimary(context),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              unit,
              style: AppFont.mono(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppTheme.textTertiary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateMetaColumn extends StatelessWidget {
  const _DateMetaColumn({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppFont.mono(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: AppTheme.textTertiary(context),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppFont.mono(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: highlight
                ? AppTheme.danger(context)
                : AppTheme.textPrimary(context),
          ),
        ),
      ],
    );
  }
}

