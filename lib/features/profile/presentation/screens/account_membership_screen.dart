import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/profile/presentation/widgets/profile_html_kit.dart';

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

  static String formatLongDate(DateTime date) {
    try {
      return DateFormat("d 'de' MMMM 'de' y", 'es_AR').format(date);
    } catch (_) {
      return formatDate(date);
    }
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
        statusPillLabel: active ? 'Cuenta activa' : 'Pendiente',
        helperMessage: active
            ? 'Tu cuenta tiene acceso continuo sin fecha de vencimiento.'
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
        statusPillLabel: 'Vencida',
        helperMessage: 'El período habilitado finalizó el ${formatLongDate(vence)}.',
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

    return MembershipTimeStatus(
      isActive: active,
      isUnlimited: false,
      isExpired: false,
      isExpiringSoon: expiringSoon,
      remaining: diff,
      progressFraction: progress,
      headline: headline,
      compactBadge: compactBadge,
      statusPillLabel: expiringSoon ? 'Vence pronto' : 'Cuenta activa',
      helperMessage: 'Vence el ${formatLongDate(vence)}',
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
  Timer? _timer;
  bool _showCode = false;
  bool _verifying = false;
  bool _verificationSent = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _maskCode(String raw) {
    if (raw.length <= 8) return '••••${raw.substring(raw.length > 4 ? raw.length - 4 : 0)}';
    return '${raw.substring(0, 4)}••••-••••-${raw.substring(raw.length - 4)}';
  }

  Future<void> _copyCode(String value) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    unawaited(HapticFeedback.selectionClick());
    showPvToast(context, 'Código copiado');
  }

  Future<void> _verifyEmail() async {
    if (_verifying) return;
    final fbUser = AuthService.currentFirebaseUser;
    if (fbUser == null) return;

    setState(() => _verifying = true);
    try {
      if (_verificationSent) {
        await fbUser.reload();
        if (!mounted) return;
        final verified = AuthService.currentFirebaseUser?.emailVerified == true;
        setState(() => _verifying = false);
        showPvToast(
          context,
          verified
              ? 'Correo verificado'
              : 'Aún figura sin verificar. Revisa tu casilla.',
        );
      } else {
        await fbUser.sendEmailVerification();
        if (!mounted) return;
        setState(() {
          _verifying = false;
          _verificationSent = true;
        });
        showPvToast(context, 'Te enviamos un correo de verificación');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _verifying = false);
      showPvToast(context, AuthService.getErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    final user = context.watch<UserProvider>().user;
    final activity = context.watch<AppActivityService>();
    final status = MembershipTimeStatus.compute(
      user,
      fallbackMemberSince: activity.firstActiveDate,
    );

    final fbUser = AuthService.currentFirebaseUser;
    final emailVerified = fbUser?.emailVerified ?? false;
    final rawCode = (user?.codigoInvitacion ?? '').trim();
    final hasCode = rawCode.isNotEmpty;
    final codeOrUid = hasCode ? rawCode : (user?.uid ?? '');

    final createdDate = status.createdAt != null
        ? MembershipTimeStatus.formatLongDate(status.createdAt!)
        : activity.getFormattedStartDate();

    final bigValue = status.isUnlimited
        ? '∞'
        : (status.days > 0 ? '${status.days}' : '${status.hours}');
    final bigUnit = status.isUnlimited
        ? 'acceso permanente'
        : (status.days == 1
            ? 'día de acceso restante'
            : (status.days > 0
                ? 'días de acceso restantes'
                : 'horas de acceso restantes'));

    final barColor =
        (status.isExpired || status.isExpiringSoon) ? p.danger : p.acc;
    final calm = pvReduceMotion(context);

    return PvPage(
      title: 'Estado y acceso',
      children: [
        // .hl del HTML
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: p.bg3,
            borderRadius: BorderRadius.circular(kPvBig),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    bigValue,
                    style: pvFont(
                      fontSize: 46,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.92,
                      height: 1,
                      color: p.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      bigUnit,
                      style: pvFont(
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        color: p.ink2,
                      ),
                    ),
                  ),
                ],
              ),
              // .bar del HTML
              Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: SizedBox(
                    height: 10,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Positioned.fill(child: ColoredBox(color: p.bg1)),
                        TweenAnimationBuilder<double>(
                          tween: Tween<double>(
                            begin: 0,
                            end: status.progressFraction,
                          ),
                          duration: calm
                              ? Duration.zero
                              : const Duration(milliseconds: 900),
                          curve: kPvRise,
                          builder: (context, v, _) => FractionallySizedBox(
                            widthFactor: v.clamp(0.0, 1.0),
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: barColor,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Text(
                status.isUnlimited
                    ? 'Acceso permanente sin fecha de vencimiento'
                    : (status.expiresAt != null
                        ? 'Vence el ${MembershipTimeStatus.formatLongDate(status.expiresAt!)} · ${status.hours.toString().padLeft(2, '0')}h ${status.minutes.toString().padLeft(2, '0')}m ${status.seconds.toString().padLeft(2, '0')}s'
                        : status.helperMessage),
                style: pvFont(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: p.ink3,
                ),
              ),
            ],
          ),
        ),
        // .kv del HTML
        PvKvList(
          rows: [
            PvKvRow(
              label: 'Estado',
              value: user?.activo == true
                  ? (status.isExpired ? 'Vencido' : 'Activo')
                  : 'Pendiente',
            ),
            PvKvRow(
              label: 'Plan',
              value: MembershipTimeStatus.formatPlanName(user?.plan),
            ),
            if (codeOrUid.isNotEmpty)
              PvKvRow(
                label: hasCode ? 'Código' : 'ID',
                trailing: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.end,
                  children: [
                    Text(
                      _showCode ? codeOrUid : _maskCode(codeOrUid),
                      style: pvFont(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: p.ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    PvPill(
                      label: _showCode ? 'Ocultar' : 'Mostrar',
                      onTap: () => setState(() => _showCode = !_showCode),
                    ),
                    PvPill(
                      label: 'Copiar',
                      onTap: () => _copyCode(codeOrUid),
                    ),
                  ],
                ),
              ),
            PvKvRow(
              label: 'Correo',
              value: emailVerified ? 'Verificado' : 'Sin verificar',
            ),
          ],
        ),
        // .tl del HTML
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 26, 6, 0),
          child: Column(
            children: [
              _TimelineStep(
                title: 'Cuenta creada',
                subtitle: createdDate,
                ok: true,
                isLast: false,
              ),
              _TimelineStep(
                title: 'Acceso activado',
                subtitle: user?.activo == true ? createdDate : 'Pendiente',
                ok: user?.activo == true,
                isLast: false,
              ),
              _TimelineStep(
                title: 'Correo verificado',
                subtitle: emailVerified ? 'Listo' : 'Pendiente',
                ok: emailVerified,
                isLast: false,
              ),
              const _TimelineStep(
                title: 'Último ingreso',
                subtitle: 'Hoy',
                ok: true,
                isLast: true,
              ),
            ],
          ),
        ),
        if (!emailVerified && fbUser != null)
          PvButton(
            label: _verificationSent
                ? 'Ya verifiqué mi correo'
                : 'Verificar mi correo',
            loading: _verifying,
            onTap: _verifyEmail,
          ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.title,
    required this.subtitle,
    required this.ok,
    required this.isLast,
  });

  final String title;
  final String subtitle;
  final bool ok;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final p = PvPalette.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 18,
            child: Column(
              children: [
                const SizedBox(height: 2),
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ok ? p.acc : p.bg3,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: p.bg3,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: pvFont(
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: pvFont(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: p.ink3,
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
