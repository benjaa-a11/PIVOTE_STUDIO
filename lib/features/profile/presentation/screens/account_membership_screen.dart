import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_design_system.dart';
import 'package:pivote/shared/widgets/app_notifications.dart';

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
        ? 'Tu acceso vence pronto (${formatDateTime(vence)}).'
        : 'Vence el ${formatDate(vence)}';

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
  bool _syncing = false;
  bool _showCode = false;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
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
      if (mounted) {
        showProfileToast(context, 'Estado sincronizado');
      }
    } catch (_) {
      if (mounted) {
        AppNotifications.showWarning(
          context,
          'No se pudo conectar al servidor. Mostrando caché.',
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  void _copy(String label, String value) {
    if (value.isEmpty) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(Clipboard.setData(ClipboardData(text: value)));
    showProfileToast(context, '$label copiado');
  }

  String _maskCode(String raw) {
    final clean = raw.trim();
    if (clean.length <= 8) return '••••••••';
    return '${clean.substring(0, 4)}••••-••••-${clean.substring(clean.length - 4)}';
  }

  @override
  Widget build(BuildContext context) {
    final userProvider = context.watch<UserProvider>();
    final activityService = context.watch<AppActivityService>();
    final user = userProvider.user;
    final status = MembershipTimeStatus.compute(
      user,
      fallbackMemberSince: activityService.firstActiveDate,
    );

    final accent = AppTheme.accent(context);
    final danger = AppTheme.danger(context);
    final barColor =
        (status.isExpiringSoon || status.isExpired) ? danger : accent;

    final rawCode = (user?.codigoInvitacion ?? '').trim();
    final createdText = status.createdAt != null
        ? MembershipTimeStatus.formatDate(status.createdAt!)
        : activityService.getFormattedStartDate();

    return ProfileSubsectionScaffold(
      title: 'Estado y acceso',
      trailing: ProfileHeaderCircleButton(
        icon: Icons.sync_rounded,
        tooltip: 'Sincronizar estado',
        spinning: _syncing,
        onTap: _syncAccountStatus,
      ),
      children: [
        // Tarjeta destacada (.hl)
        ProfileRise(
          index: 0,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.surface3(context),
              borderRadius: BorderRadius.circular(31),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (status.isUnlimited)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '∞',
                        style: AppFont.primary(
                          fontSize: 44,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'acceso permanente',
                        style: AppFont.primary(
                          fontSize: 15,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '${status.days}',
                        style: AppFont.primary(
                          fontSize: 46,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.9,
                          height: 1.0,
                          color: AppTheme.textPrimary(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          status.days == 1
                              ? 'día restante (${status.hours}h ${status.minutes}m)'
                              : 'días de acceso restantes',
                          style: AppFont.primary(
                            fontSize: 15,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Container(
                    height: 10,
                    color: AppTheme.surface1(context),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: 0.0,
                          end: status.progressFraction,
                        ),
                        duration: const Duration(milliseconds: 650),
                        curve: kProfileRiseCurve,
                        builder: (context, val, _) => FractionallySizedBox(
                          widthFactor: val.clamp(0.0, 1.0),
                          heightFactor: 1.0,
                          child: ColoredBox(color: barColor),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  status.expiresAt != null
                      ? 'Vence el ${MembershipTimeStatus.formatDateTime(status.expiresAt!)}'
                      : status.helperMessage,
                  style: AppFont.primary(
                    fontSize: 13,
                    color: AppTheme.textTertiary(context),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 8),

        // Ficha key-value (.kv)
        ProfileRise(
          index: 1,
          child: ProfileGroupCard(
            children: [
              _KvRow(
                label: 'Estado',
                value: status.isActive ? 'Activo' : status.compactBadge,
              ),
              _KvRow(
                label: 'Plan',
                value: MembershipTimeStatus.formatPlanName(user?.plan),
              ),
              if (rawCode.isNotEmpty)
                _KvCodeRow(
                  code: _showCode ? rawCode : _maskCode(rawCode),
                  shown: _showCode,
                  onToggle: () => setState(() => _showCode = !_showCode),
                  onCopy: () => _copy('Código', rawCode),
                ),
              _KvRow(
                label: 'Correo',
                value: user?.email.isNotEmpty == true
                    ? user!.email
                    : 'No disponible',
              ),
              if (user?.uid.isNotEmpty == true)
                _KvRow(
                  label: 'ID',
                  value: MembershipTimeStatus.shortUid(user!.uid),
                  onTap: () => _copy('ID de cuenta', user.uid),
                ),
            ],
          ),
        ),

        // Timeline (.tl)
        ProfileRise(
          index: 2,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 26, 6, 4),
            child: Column(
              children: [
                _TimelineItem(
                  title: 'Cuenta creada',
                  subtitle: createdText,
                  completed: true,
                ),
                if (rawCode.isNotEmpty)
                  _TimelineItem(
                    title: 'Código de acceso activado',
                    subtitle: rawCode,
                    completed: true,
                  ),
                _TimelineItem(
                  title: 'Dispositivo autorizado',
                  subtitle: userProvider.currentDevice?.model.isNotEmpty == true
                      ? userProvider.currentDevice!.model
                      : 'Este dispositivo',
                  completed: true,
                ),
                const _TimelineItem(
                  title: 'Último ingreso',
                  subtitle: 'Hoy',
                  completed: true,
                  isLast: true,
                ),
              ],
            ),
          ),
        ),

        ProfileRise(
          index: 3,
          child: ProfileActionButton(
            label: 'Consultar soporte',
            variant: ProfileButtonVariant.soft,
            onTap: () => Navigator.push<void>(
              context,
              profileRoute(const SupportScreen()),
            ),
          ),
        ),
      ],
    );
  }
}

class _KvRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _KvRow({
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ProfileGroupRow(
      title: label,
      valueText: value,
      onTap: onTap,
    );
  }
}

class _KvCodeRow extends StatelessWidget {
  final String code;
  final bool shown;
  final VoidCallback onToggle;
  final VoidCallback onCopy;

  const _KvCodeRow({
    required this.code,
    required this.shown,
    required this.onToggle,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    return ProfileGroupRow(
      title: 'Código',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            code,
            style: AppFont.mono(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.textPrimary(context),
            ),
          ),
          const SizedBox(width: 8),
          ProfileMiniPillButton(
            label: shown ? 'Ocultar' : 'Mostrar',
            onTap: onToggle,
          ),
          const SizedBox(width: 6),
          ProfileMiniPillButton(
            label: 'Copiar',
            onTap: onCopy,
          ),
        ],
      ),
    );
  }
}

class _TimelineItem extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool completed;
  final bool isLast;

  const _TimelineItem({
    required this.title,
    required this.subtitle,
    this.completed = false,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    final dotColor = completed
        ? AppTheme.accent(context)
        : AppTheme.surface3(context);
    final lineColor = AppTheme.surface3(context);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 2),
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dotColor,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: lineColor,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppFont.primary(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppFont.primary(
                      fontSize: 13,
                      color: AppTheme.textTertiary(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
