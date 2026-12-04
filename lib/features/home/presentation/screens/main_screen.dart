import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/animations/app_animations.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/services/user_preferences_sync_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/core/theme/v5_design_system.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/features/favorites/data/services/viewing_history_service.dart';
import 'package:pivote/features/home/presentation/screens/home_screen.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/profile/presentation/screens/profile_screen.dart';
import 'package:pivote/features/radio/presentation/screens/radios_screen.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/data/services/followed_matches_service.dart';
import 'package:pivote/features/soccer/data/services/soccer_service.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/soccer/presentation/screens/futbol_screen.dart';
import 'package:pivote/features/soccer/presentation/screens/match_detail_screen.dart';
import 'package:pivote/shared/widgets/common/animated_indexed_stack.dart';
import 'package:pivote/shared/widgets/common/floating_bottom_bar.dart';
import 'package:pivote/shared/widgets/common/liquid_glass.dart';
import 'package:pivote/shared/widgets/common/user_avatar.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;

  final List<ScrollController> _scrollControllers =
      List.generate(4, (_) => ScrollController());

  /// Árbol de pestañas construido una sola vez para evitar recrear los widgets
  /// (y sus `PrimaryScrollController`) en cada rebuild del Scaffold.
  late final List<Widget> _screens;

  @override
  void initState() {
    super.initState();
    final pages = <Widget>[
      HomeScreen(onNavigateToTab: _onNavItemTapped),
      const FutbolScreen(),
      const RadiosScreen(),
      const ProfileScreen(),
    ];
    _screens = [
      for (var i = 0; i < pages.length; i++)
        PrimaryScrollController(
          controller: _scrollControllers[i],
          child: pages[i],
        ),
    ];
    WidgetsBinding.instance.addObserver(this);
    NotificationService.pendingMatchId.addListener(_onPendingMatchNotification);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkNotificationPermission();
      _onPendingMatchNotification();
    });
  }

  @override
  void dispose() {
    NotificationService.pendingMatchId
        .removeListener(_onPendingMatchNotification);
    WidgetsBinding.instance.removeObserver(this);
    for (final c in _scrollControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _onPendingMatchNotification() {
    final matchId = NotificationService.pendingMatchId.value;
    if (matchId == null || matchId.isEmpty || !mounted) return;
    NotificationService.pendingMatchId.value = null;
    unawaited(_openMatchFromNotification(matchId));
  }

  Future<void> _openMatchFromNotification(String matchId) async {
    try {
      final soccerProvider = context.read<SoccerProvider>();
      SoccerMatch? match;
      final todayMatches = soccerProvider.soccerData?.matches ?? const [];
      for (final m in todayMatches) {
        if (m.id == matchId) {
          match = m;
          break;
        }
      }
      if (match == null) {
        final detail = await SoccerService().fetchMatchDetail(matchId);
        match = detail.match;
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        AppAnimations.createRoute(MatchDetailScreen(match: match)),
      );
    } catch (e) {
      debugPrint('⚠️ No se pudo abrir partido $matchId desde notificación: $e');
      if (mounted) {
        setState(() => _selectedIndex = 1);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      try {
        context.read<SoccerProvider>().fetchData(silent: true);
        final soccerPrefs = context.read<SoccerPreferencesProvider>();
        unawaited(soccerPrefs.syncAlerts());
        unawaited(soccerPrefs.retryPendingSyncIfNeeded());
        unawaited(ViewingHistoryService.flushPendingSync());
        unawaited(FollowedMatchesService.flushPendingSync());
      } catch (e) {
        debugPrint('⚠️ Error al refrescar datos de fútbol: $e');
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      try {
        unawaited(
          context.read<SoccerPreferencesProvider>().flushPendingSync(),
        );
        unawaited(ViewingHistoryService.flushPendingSync());
        unawaited(FollowedMatchesService.flushPendingSync());
        unawaited(context.read<ThemeProvider>().flushPendingSync());
        unawaited(UserPreferencesSyncService.flushNotificationSettings());
      } catch (e) {
        debugPrint('⚠️ Error haciendo flush de preferencias: $e');
      }
    }
  }

  void _onNavItemTapped(int index) {
    if (_selectedIndex == index) {
      final c = _scrollControllers[index];
      if (c.hasClients && c.offset > 0) {
        HapticFeedback.selectionClick();
        c.animateTo(
          0,
          duration: const Duration(milliseconds: 420),
          curve: V5Motion.springOut,
        );
      }
      return;
    }

    setState(() {
      _selectedIndex = index;
    });
  }

  Future<void> _checkNotificationPermission() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hasPrompted = prefs.getBool('notification_prompt_shown') ?? false;
      if (hasPrompted) return;

      final isAlreadyEnabled =
          await NotificationService.areNotificationsEnabled();
      if (isAlreadyEnabled) {
        await prefs.setBool('notification_prompt_shown', true);
        return;
      }

      await Future.delayed(const Duration(seconds: 2));
      if (!mounted) return;

      _showNotificationPrompt(prefs);
    } catch (e) {
      debugPrint('⚠️ Error checking notification permission: $e');
    }
  }

  void _showNotificationPrompt(SharedPreferences prefs) {
    showV5BottomSheet<void>(
      context: context,
      builder: (ctx) {
        final bottomSafe = MediaQuery.paddingOf(ctx).bottom;
        return Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              decoration: BoxDecoration(
                color: V5Colors.modalBg,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border.all(color: V5Colors.modalBorder),
              ),
              padding: EdgeInsets.fromLTRB(22, 12, 22, 24 + bottomSafe),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: V5Colors.white.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: V5Colors.violet500.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: V5Colors.violet400.withValues(alpha: 0.30),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.notifications_active_rounded,
                      size: 28,
                      color: V5Colors.violet300,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Mantente al día en vivo',
                    textAlign: TextAlign.center,
                    style: V5Typography.sans(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.4,
                      color: V5Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Activa las notificaciones para recibir alertas de inicio de partidos seguidos, eventos especiales y avisos de tu cuenta.',
                    textAlign: TextAlign.center,
                    style: V5Typography.sans(
                      fontSize: 13.5,
                      height: 1.5,
                      color: V5Colors.textModalBody,
                    ),
                  ),
                  const SizedBox(height: 22),
                  V5PrimaryButton(
                    label: 'Activar notificaciones',
                    height: 49,
                    onTap: () async {
                      Navigator.pop(ctx);
                      await NotificationService.requestPermission();
                      await prefs.setBool('notification_prompt_shown', true);
                      if (mounted) {
                        unawaited(
                          context
                              .read<SoccerPreferencesProvider>()
                              .syncAlerts(force: true),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await prefs.setBool('notification_prompt_shown', true);
                    },
                    child: Text(
                      'Ahora no',
                      style: V5Typography.sans(
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5,
                        color: V5Colors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    final selectedIconColor = isDark ? V5Colors.violet200 : accent;
    final inactiveColor =
        isDark ? const Color(0xFFA09AB4) : AppTheme.textTertiary(context);

    return Scaffold(
      extendBody: true,
      backgroundColor: AppTheme.bg(context),
      body: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedIndexedStack(
            index: _selectedIndex,
            children: _screens,
          ),
          // Desenfoque progresivo inferior estilo iOS 26 (.scrollEdgeEffectStyle(.soft))
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LiquidGlassScrollEdge(),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FloatingBottomBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _onNavItemTapped,
              destinations: [
                FloatingBottomBarItem(
                  popKind: NavTabPopKind.hop,
                  icon: SvgPicture.asset(
                    'assets/icons/home_16.svg',
                    width: 22,
                    height: 22,
                    colorFilter: ColorFilter.mode(
                      inactiveColor,
                      BlendMode.srcIn,
                    ),
                  ),
                  activeIcon: SvgPicture.asset(
                    'assets/icons/home_active_16.svg',
                    width: 22,
                    height: 22,
                    colorFilter: ColorFilter.mode(
                      selectedIconColor,
                      BlendMode.srcIn,
                    ),
                  ),
                  label: 'Inicio',
                ),
                FloatingBottomBarItem(
                  popKind: NavTabPopKind.roll,
                  icon: Icon(
                    Icons.sports_soccer_outlined,
                    size: 23,
                    color: inactiveColor,
                  ),
                  activeIcon: Icon(
                    Icons.sports_soccer_rounded,
                    size: 23,
                    color: selectedIconColor,
                  ),
                  label: 'Fútbol',
                ),
                FloatingBottomBarItem(
                  popKind: NavTabPopKind.wiggle,
                  icon: FaIcon(
                    FontAwesomeIcons.radio,
                    size: 19.5,
                    color: inactiveColor,
                  ),
                  activeIcon: FaIcon(
                    FontAwesomeIcons.radio,
                    size: 19.5,
                    color: selectedIconColor,
                  ),
                  label: 'Radio',
                ),
                FloatingBottomBarItem(
                  popKind: NavTabPopKind.hop,
                  icon: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.white
                              .withValues(alpha: isDark ? 0.14 : 0.0),
                          spreadRadius: 1.2,
                        ),
                      ],
                    ),
                    child: const UserAvatar(
                      size: 26,
                      showBorder: false,
                    ),
                  ),
                  activeIcon: Transform.scale(
                    scale: 1.06,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (isDark ? V5Colors.violet500 : accent)
                                .withValues(alpha: isDark ? 0.65 : 0.28),
                            blurRadius: 14,
                            spreadRadius: 0.5,
                          ),
                        ],
                      ),
                      child: UserAvatar(
                        size: 26,
                        showBorder: true,
                        borderColor:
                            isDark ? V5Colors.violet200 : accent,
                      ),
                    ),
                  ),
                  label: 'Perfil',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
