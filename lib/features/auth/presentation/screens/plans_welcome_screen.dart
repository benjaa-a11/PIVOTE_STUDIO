import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/data/models/subscription_plan.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/payment_service.dart';
import 'package:pivote/features/auth/presentation/screens/auth_v5_screen.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/shared/widgets/common/apple_pressable.dart';

/// Puerta de bienvenida y Planes de **Pivote 5.0**.
///
/// Se muestra al ingresar sin sesión:
/// - Quienes ya tienen cuenta pueden iniciar sesión directo en 1 toque.
/// - Quienes aún no tienen cuenta eligen su plan (Básico, Fútbol o Premium),
///   pagan con Mercado Pago (`benjaferrer10`) y reciben su código de invitación
///   en su Gmail para activar la cuenta.
class PlansWelcomeScreen extends StatefulWidget {
  const PlansWelcomeScreen({super.key});

  @override
  State<PlansWelcomeScreen> createState() => _PlansWelcomeScreenState();
}

class _PlansWelcomeScreenState extends State<PlansWelcomeScreen>
    with SingleTickerProviderStateMixin {
  BillingCycle _cycle = BillingCycle.monthly;
  late final AnimationController _entranceCtrl;

  @override
  void initState() {
    super.initState();
    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
  }

  @override
  void dispose() {
    _entranceCtrl.dispose();
    super.dispose();
  }

  void _openLogin() {
    unawaited(HapticFeedback.selectionClick());
    Navigator.of(context).push(
      AppAnimations.createAuthRoute(
        const AuthV5Screen(initialMode: AuthV5Mode.login),
      ),
    );
  }

  void _openSignup({String? email, String? code}) {
    unawaited(HapticFeedback.selectionClick());
    Navigator.of(context).push(
      AppAnimations.createAuthRoute(
        AuthV5Screen(
          initialMode: AuthV5Mode.signup,
          initialEmail: email,
          initialCode: code,
        ),
      ),
    );
  }

  Future<void> _openCheckout(SubscriptionPlan plan) async {
    unawaited(HapticFeedback.mediumImpact());
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.78),
      builder: (ctx) => _CheckoutModalSheet(
        plan: plan,
        initialCycle: _cycle,
        onOpenSignup: (email, code) {
          Navigator.of(ctx).pop();
          _openSignup(email: email, code: code);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final isWide = width >= 880;
                  final isTablet = width >= 620;
                  final hPad = isWide ? 32.0 : (isTablet ? 24.0 : 18.0);

                  return CustomScrollView(
                    physics: const ClampingScrollPhysics(),
                    slivers: [
                      // ── Barra superior: Marca + Acceso directo a Login ──
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 0),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1080),
                              child: V5StaggeredEntrance(
                                animation: _entranceCtrl,
                                start: 0.0,
                                end: 0.45,
                                child: Row(
                                  children: [
                                    const V5BrandHeader(),
                                    const Spacer(),
                                    ApplePressable(
                                      scaleDownFactor: 0.94,
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: _openLogin,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 15,
                                          vertical: 9,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xCC161622),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: V5Colors.violet400
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const V5VectorIcon(
                                              kind: V5IconKind.user,
                                              size: 14,
                                              color: V5Colors.violet200,
                                            ),
                                            const SizedBox(width: 7),
                                            Text(
                                              'Iniciar sesión',
                                              style: V5Typography.sans(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: V5Colors.white,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // ── Hero de bienvenida y propuesta de valor ──
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(hPad, 26, hPad, 0),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 740),
                              child: V5StaggeredEntrance(
                                animation: _entranceCtrl,
                                start: 0.08,
                                end: 0.56,
                                child: Column(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 5.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: V5Colors.violet500
                                            .withValues(alpha: 0.16),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: V5Colors.violet400
                                              .withValues(alpha: 0.36),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 7,
                                            height: 7,
                                            decoration: const BoxDecoration(
                                              color: Color(0xFFF2C14E),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 7),
                                          Text(
                                            'PIVOTE 5.0 · FÚTBOL Y TV EN VIVO',
                                            style: V5Typography.mono(
                                              fontSize: 10.2,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.6,
                                              color: V5Colors.violet200,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'Todo el fútbol y +100 canales, donde estés.',
                                      textAlign: TextAlign.center,
                                      style: V5Typography.sans(
                                        fontSize: isWide ? 36 : 27,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.9,
                                        height: 1.12,
                                        color: V5Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 11),
                                    Text(
                                      'Packs de fútbol completos, agenda en vivo, radios 24/7 y señales estables de Argentina y Latinoamérica. Elegí tu plan para recibir tu código de acceso en tu Gmail.',
                                      textAlign: TextAlign.center,
                                      style: V5Typography.sans(
                                        fontSize: isWide ? 15 : 13.8,
                                        height: 1.5,
                                        color: V5Colors.textSubtitle,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    const Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        _HighlightChip(
                                          icon: Icons.live_tv_rounded,
                                          label: '+100 canales estables',
                                        ),
                                        _HighlightChip(
                                          icon: Icons.sports_soccer_rounded,
                                          label: 'Packs de fútbol completos',
                                        ),
                                        _HighlightChip(
                                          icon: Icons.radio_rounded,
                                          label: 'Radios en vivo',
                                        ),
                                        _HighlightChip(
                                          icon: Icons.verified_user_rounded,
                                          label: 'Pago seguro Mercado Pago',
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      // ── Selector de duración (30 días / 90 días / 365 días) ──
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 18),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: V5StaggeredEntrance(
                              animation: _entranceCtrl,
                              start: 0.16,
                              end: 0.65,
                              child: _BillingCycleSelector(
                                selected: _cycle,
                                onChanged: (next) {
                                  unawaited(HapticFeedback.selectionClick());
                                  setState(() => _cycle = next);
                                },
                              ),
                            ),
                          ),
                        ),
                      ),

                      // ── Tarjetas de los 3 planes ──
                      SliverPadding(
                        padding: EdgeInsets.symmetric(horizontal: hPad),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1080),
                              child: isWide
                                  ? IntrinsicHeight(
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          for (var i = 0;
                                              i < SubscriptionPlan.all.length;
                                              i++) ...[
                                            if (i > 0)
                                              const SizedBox(width: 16),
                                            Expanded(
                                              child: V5StaggeredEntrance(
                                                animation: _entranceCtrl,
                                                start: 0.22 + i * 0.08,
                                                end: 0.78 + i * 0.07,
                                                child: _PlanCard(
                                                  plan: SubscriptionPlan.all[i],
                                                  cycle: _cycle,
                                                  onSelect: () => _openCheckout(
                                                    SubscriptionPlan.all[i],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (var i = 0;
                                            i < SubscriptionPlan.all.length;
                                            i++) ...[
                                          if (i > 0) const SizedBox(height: 16),
                                          V5StaggeredEntrance(
                                            animation: _entranceCtrl,
                                            start: 0.20 + i * 0.08,
                                            end: 0.76 + i * 0.07,
                                            child: _PlanCard(
                                              plan: SubscriptionPlan.all[i],
                                              cycle: _cycle,
                                              onSelect: () => _openCheckout(
                                                SubscriptionPlan.all[i],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ),

                      // ── Comparativa rápida + Ya tengo cuenta / Tengo código ──
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 34),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1080),
                              child: V5StaggeredEntrance(
                                animation: _entranceCtrl,
                                start: 0.38,
                                end: 1.0,
                                child: Column(
                                  children: [
                                    const _PlansComparisonCard(),
                                    const SizedBox(height: 22),
                                    Container(
                                      padding: const EdgeInsets.all(18),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0E0E17),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: V5Colors.white
                                              .withValues(alpha: 0.10),
                                        ),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            '¿Ya tenés tu cuenta o código de invitación?',
                                            textAlign: TextAlign.center,
                                            style: V5Typography.sans(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w600,
                                              color: V5Colors.white,
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          Wrap(
                                            alignment: WrapAlignment.center,
                                            spacing: 12,
                                            runSpacing: 10,
                                            children: [
                                              ApplePressable(
                                                scaleDownFactor: 0.96,
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                onTap: _openLogin,
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 20,
                                                    vertical: 12,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: V5Colors.white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14),
                                                  ),
                                                  child: Text(
                                                    'Iniciar sesión',
                                                    style: V5Typography.sans(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: V5Colors.ctaText,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              ApplePressable(
                                                scaleDownFactor: 0.96,
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                onTap: () => _openSignup(),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 18,
                                                    vertical: 12,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFF171726),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14),
                                                    border: Border.all(
                                                      color: V5Colors.violet400
                                                          .withValues(
                                                              alpha: 0.45),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    'Ya tengo código · Crear cuenta',
                                                    style: V5Typography.sans(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: V5Colors.violet200,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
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
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HighlightChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HighlightChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF11111B),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: V5Colors.white.withValues(alpha: 0.10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: const Color(0xFF7DD3FA)),
          const SizedBox(width: 6),
          Text(
            label,
            style: V5Typography.sans(
              fontSize: 11.8,
              fontWeight: FontWeight.w500,
              color: V5Colors.white.withValues(alpha: 0.88),
            ),
          ),
        ],
      ),
    );
  }
}

class _BillingCycleSelector extends StatelessWidget {
  final BillingCycle selected;
  final ValueChanged<BillingCycle> onChanged;

  const _BillingCycleSelector({
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF11111C),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: V5Colors.white.withValues(alpha: 0.12)),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 4,
        runSpacing: 4,
        children: BillingCycle.values.map((cycle) {
          final active = cycle == selected;
          return ApplePressable(
            scaleDownFactor: 0.95,
            borderRadius: BorderRadius.circular(999),
            onTap: () => onChanged(cycle),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: V5Motion.springOut,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: active ? const Color(0xFF7DD3FA) : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    cycle.label,
                    style: V5Typography.sans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: active ? const Color(0xFF03146E) : V5Colors.white,
                    ),
                  ),
                  if (cycle.badge != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6.5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFF03146E).withValues(alpha: 0.14)
                            : const Color(0xFFF2C14E),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        cycle.badge!,
                        style: V5Typography.sans(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: active
                              ? const Color(0xFF03146E)
                              : const Color(0xFF2A1D00),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final SubscriptionPlan plan;
  final BillingCycle cycle;
  final VoidCallback onSelect;

  const _PlanCard({
    required this.plan,
    required this.cycle,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final isFeatured = plan.isFeatured;
    final isPremium = plan.id == 'premium';
    final accent = isFeatured
        ? const Color(0xFF7DD3FA)
        : (isPremium ? V5Colors.violet300 : V5Colors.violet400);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0C14),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isFeatured
              ? const Color(0xFF7DD3FA).withValues(alpha: 0.65)
              : (isPremium
                  ? V5Colors.violet400.withValues(alpha: 0.45)
                  : V5Colors.white.withValues(alpha: 0.12)),
          width: isFeatured ? 1.5 : 1.0,
        ),
        gradient: isFeatured
            ? RadialGradient(
                center: const Alignment(0, -0.9),
                radius: 1.5,
                colors: [
                  const Color(0xFF7DD3FA).withValues(alpha: 0.16),
                  const Color(0xFF0C0C14),
                ],
              )
            : (isPremium
                ? RadialGradient(
                    center: const Alignment(0, -0.9),
                    radius: 1.5,
                    colors: [
                      V5Colors.violet600.withValues(alpha: 0.18),
                      const Color(0xFF0C0C14),
                    ],
                  )
                : null),
        boxShadow: isFeatured
            ? [
                BoxShadow(
                  color: const Color(0xFF7DD3FA).withValues(alpha: 0.12),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  plan.name,
                  style: V5Typography.sans(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: V5Colors.white,
                  ),
                ),
              ),
              if (plan.badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isFeatured
                        ? const Color(0xFFF2C14E)
                        : const Color(0xFF7DD3FA),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    plan.badge!,
                    style: V5Typography.sans(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: isFeatured
                          ? const Color(0xFF2A1D00)
                          : const Color(0xFF03146E),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            plan.tagline,
            style: V5Typography.sans(
              fontSize: 13,
              color: V5Colors.textSubtitle,
            ),
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.12),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey('${plan.id}_${cycle.id}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      plan.formattedPriceFor(cycle),
                      style: V5Typography.sans(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.0,
                        color: V5Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      plan.periodSuffixFor(cycle),
                      style: V5Typography.sans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: V5Colors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Código de acceso de ${cycle.durationLabel}',
                  style: V5Typography.sans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  plan.savingsCaptionFor(cycle),
                  style: V5Typography.sans(
                    fontSize: 12,
                    color: V5Colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Divider(
            height: 1,
            color: V5Colors.white.withValues(alpha: 0.08),
          ),
          const SizedBox(height: 16),
          for (final feat in plan.features) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.check_rounded,
                    size: 16.5,
                    color: accent,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      feat,
                      style: V5Typography.sans(
                        fontSize: 13,
                        height: 1.35,
                        color: V5Colors.white.withValues(alpha: 0.90),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          V5PrimaryButton(
            label: 'Quiero el plan ${plan.name}',
            height: 48,
            onTap: onSelect,
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Recibís tu código en tu Gmail al pagar',
              style: V5Typography.sans(
                fontSize: 11.2,
                color: V5Colors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlansComparisonCard extends StatelessWidget {
  const _PlansComparisonCard();

  static const List<(String, String, String, String)> _rows = [
    ('Canales y radios en vivo', '✓', '✓', '✓'),
    ('Packs de fútbol completos', '–', '✓', '✓'),
    ('Agenda y datos en vivo', '–', '✓', '✓'),
    ('Seguir tu club y ligas', '–', '✓', '✓'),
    ('Canales exclusivos e internacionales', '–', '–', '✓'),
    ('Dispositivos incluidos', '1', '2', '3'),
    ('Soporte prioritario', '–', '–', '✓'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0C14),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: V5Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Comparación de planes',
            style: V5Typography.sans(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: V5Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Expanded(flex: 5, child: SizedBox()),
              for (final title in ['Básico', 'Fútbol', 'Premium'])
                Expanded(
                  flex: 2,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: V5Typography.sans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: title == 'Fútbol'
                          ? const Color(0xFF7DD3FA)
                          : V5Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final row in _rows) ...[
            Divider(
              height: 1,
              color: V5Colors.white.withValues(alpha: 0.06),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      row.$1,
                      style: V5Typography.sans(
                        fontSize: 12.2,
                        color: V5Colors.white.withValues(alpha: 0.86),
                      ),
                    ),
                  ),
                  for (final val in [row.$2, row.$3, row.$4])
                    Expanded(
                      flex: 2,
                      child: Text(
                        val,
                        textAlign: TextAlign.center,
                        style: V5Typography.sans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: val == '–'
                              ? V5Colors.textMuted
                              : const Color(0xFF7DD3FA),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CheckoutModalSheet extends StatefulWidget {
  final SubscriptionPlan plan;
  final BillingCycle initialCycle;
  final void Function(String email, String? code) onOpenSignup;

  const _CheckoutModalSheet({
    required this.plan,
    required this.initialCycle,
    required this.onOpenSignup,
  });

  @override
  State<_CheckoutModalSheet> createState() => _CheckoutModalSheetState();
}

class _CheckoutModalSheetState extends State<_CheckoutModalSheet> {
  late BillingCycle _cycle;
  final TextEditingController _emailCtrl = TextEditingController();
  final FocusNode _emailFocus = FocusNode();
  final V5ShakeController _emailShake = V5ShakeController();

  String? _emailError;
  bool _isSubmitting = false;
  bool _isCheckingStatus = false;
  CheckoutLaunchResult? _launchResult;
  String? _receivedCode;

  @override
  void initState() {
    super.initState();
    _cycle = widget.initialCycle;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _copyAlias() async {
    await PaymentService.copyAlias();
    if (!mounted) return;
    unawaited(HapticFeedback.selectionClick());
    V5Toast.show(
      context,
      'Alias "${PaymentService.mercadoPagoAlias}" copiado al portapapeles.',
      type: V5ToastType.success,
    );
  }

  Future<void> _startPayment() async {
    if (_isSubmitting) return;
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !UserModel.isValidEmail(email)) {
      setState(() {
        _emailError = 'Ingresá un Gmail válido para recibir tu código.';
      });
      unawaited(HapticFeedback.heavyImpact());
      _emailShake.shake();
      _emailFocus.requestFocus();
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isSubmitting = true;
      _emailError = null;
    });

    final result = await PaymentService.startMercadoPagoCheckout(
      plan: widget.plan,
      cycle: _cycle,
      buyerEmail: email,
    );

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _launchResult = result;
    });

    if (result.mode == CheckoutLaunchMode.mercadoPagoAliasRedirect) {
      V5Toast.show(
        context,
        'Alias "${PaymentService.mercadoPagoAlias}" copiado. Abriendo Mercado Pago...',
        type: V5ToastType.info,
      );
    } else if (result.mode == CheckoutLaunchMode.aliasCopiedOnly) {
      V5Toast.show(
        context,
        'Alias "${PaymentService.mercadoPagoAlias}" copiado. Abrí Mercado Pago para completar el pago.',
        type: V5ToastType.info,
      );
    }
  }

  Future<void> _verifyPaymentStatus() async {
    final checkoutId = _launchResult?.checkoutId;
    if (checkoutId == null || _isCheckingStatus) return;

    setState(() => _isCheckingStatus = true);
    final status = await PaymentService.checkPaymentStatus(
      checkoutId: checkoutId,
    );
    if (!mounted) return;
    setState(() => _isCheckingStatus = false);

    if (status != null && status.isApproved) {
      setState(() => _receivedCode = status.invitationCode);
      V5Toast.show(
        context,
        'Pago aprobado. Tu código fue enviado a ${_emailCtrl.text.trim()}.',
        type: V5ToastType.success,
      );
    } else {
      V5Toast.show(
        context,
        'Todavía estamos esperando la confirmación de Mercado Pago.',
        type: V5ToastType.info,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;

    return Theme(
      data: AppTheme.darkTheme,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Container(
              decoration: BoxDecoration(
                color: V5Colors.modalBg,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                border: Border.all(color: V5Colors.modalBorder),
              ),
              padding: EdgeInsets.fromLTRB(22, 12, 22, 24 + bottomSafe),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 18),
                        decoration: BoxDecoration(
                          color: V5Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFF7DD3FA).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: const Color(0xFF7DD3FA)
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.payments_rounded,
                            color: Color(0xFF7DD3FA),
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Plan ${widget.plan.name} · ${_cycle.durationLabel}',
                                style: V5Typography.sans(
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w700,
                                  color: V5Colors.white,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${widget.plan.formattedPriceFor(_cycle)} ${widget.plan.periodSuffixFor(_cycle)} · ${widget.plan.maxDevices} ${widget.plan.maxDevices == 1 ? 'dispositivo' : 'dispositivos'}',
                                style: V5Typography.sans(
                                  fontSize: 12.8,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF7DD3FA),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    if (_launchResult == null) ...[
                      _BillingCycleSelector(
                        selected: _cycle,
                        onChanged: (next) => setState(() => _cycle = next),
                      ),
                      const SizedBox(height: 18),
                      V5TextField(
                        label: 'Tu Gmail para recibir el código',
                        placeholder: 'ejemplo@gmail.com',
                        controller: _emailCtrl,
                        focusNode: _emailFocus,
                        leadingIcon: V5IconKind.mail,
                        shakeController: _emailShake,
                        errorText: _emailError,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) {
                          if (_emailError != null) {
                            setState(() => _emailError = null);
                          }
                        },
                        onSubmitted: (_) => _startPayment(),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF12121D),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: V5Colors.white.withValues(alpha: 0.10),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'ALIAS DE MERCADO PAGO',
                                    style: V5Typography.mono(
                                      fontSize: 9.8,
                                      fontWeight: FontWeight.w700,
                                      color: V5Colors.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    PaymentService.mercadoPagoAlias,
                                    style: V5Typography.mono(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF7DD3FA),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ApplePressable(
                              scaleDownFactor: 0.94,
                              borderRadius: BorderRadius.circular(10),
                              onTap: _copyAlias,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: V5Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'Copiar',
                                  style: V5Typography.sans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: V5Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      V5PrimaryButton(
                        label:
                            'Pagar ${widget.plan.formattedPriceFor(_cycle)} con Mercado Pago',
                        loadingLabel: 'Redirigiendo a Mercado Pago...',
                        isLoading: _isSubmitting,
                        height: 50,
                        onTap: _startPayment,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Al confirmarse el pago, el código de invitación por ${_cycle.durationLabel} se envía a ${_emailCtrl.text.trim().isNotEmpty ? _emailCtrl.text.trim() : 'tu Gmail'}.',
                        textAlign: TextAlign.center,
                        style: V5Typography.sans(
                          fontSize: 11.8,
                          height: 1.4,
                          color: V5Colors.textMuted,
                        ),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF101926),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: const Color(0xFF7DD3FA).withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _receivedCode != null
                                  ? '¡Pago confirmado!'
                                  : 'Completá tu pago en Mercado Pago',
                              style: V5Typography.sans(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: V5Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _receivedCode != null
                                  ? 'Tu código de acceso es $_receivedCode y ya fue enviado a ${_emailCtrl.text.trim()}.'
                                  : 'Alias "${PaymentService.mercadoPagoAlias}" copiado. Transferí ${widget.plan.formattedPriceFor(_cycle)} y revisá tu Gmail (${_emailCtrl.text.trim()}) para obtener tu código de ${_cycle.durationLabel}.',
                              style: V5Typography.sans(
                                fontSize: 13,
                                height: 1.45,
                                color: V5Colors.textSubtitle,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_launchResult!.checkoutId != null &&
                          _receivedCode == null) ...[
                        V5PrimaryButton(
                          label: 'Verificar confirmación de pago',
                          loadingLabel: 'Verificando...',
                          isLoading: _isCheckingStatus,
                          height: 48,
                          onTap: _verifyPaymentStatus,
                        ),
                        const SizedBox(height: 10),
                      ],
                      V5PrimaryButton(
                        label: 'Ya tengo mi código · Crear cuenta',
                        height: 49,
                        onTap: () => widget.onOpenSignup(
                          _emailCtrl.text.trim(),
                          _receivedCode,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _startPayment,
                        child: Text(
                          'Volver a abrir Mercado Pago',
                          style: V5Typography.sans(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF7DD3FA),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
