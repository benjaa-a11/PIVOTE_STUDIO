// Pruebas unitarias del modelo de usuario privado y control de acceso de Pivote.
// No conecta a Firebase ni servicios externos.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:pivote/core/services/app_activity_service.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/auth/data/models/user_model.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/auth/presentation/providers/user_provider.dart';
import 'package:pivote/features/auth/presentation/screens/login_screen.dart';
import 'package:pivote/features/auth/presentation/screens/signup_screen.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';
import 'package:pivote/features/favorites/presentation/providers/favorites_provider.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/data/services/country_catalog.dart';
import 'package:pivote/features/preferences/data/services/match_alert_service.dart';
import 'package:pivote/features/preferences/presentation/providers/soccer_preferences_provider.dart';
import 'package:pivote/features/preferences/presentation/screens/soccer_preferences_screen.dart';
import 'package:pivote/features/profile/presentation/screens/about_screen.dart';
import 'package:pivote/features/profile/presentation/screens/account_membership_screen.dart';
import 'package:pivote/features/profile/presentation/screens/profile_screen.dart';
import 'package:pivote/features/profile/presentation/screens/support_screen.dart';
import 'package:pivote/features/radio/data/models/radio.dart' as radio_model;
import 'package:pivote/features/radio/presentation/providers/audio_manager.dart';
import 'package:pivote/features/radio/presentation/providers/radio_provider.dart';
import 'package:pivote/features/radio/presentation/screens/radio_player_screen.dart';
import 'package:pivote/features/radio/presentation/screens/radios_screen.dart';
import 'package:pivote/features/soccer/data/models/soccer_models.dart';
import 'package:pivote/features/soccer/presentation/providers/soccer_provider.dart';
import 'package:pivote/features/video/presentation/widgets/custom_video_controls.dart';
import 'package:pivote/features/video/presentation/widgets/exo_player_widget.dart';
import 'package:pivote/shared/widgets/common/floating_bottom_bar.dart';
import 'package:pivote/shared/widgets/common/liquid_glass.dart';

void main() {
  group('UserModel (users/{uid})', () {
    test('fromJson crea el modelo correctamente con el nuevo esquema', () {
      final futureDate = DateTime.now().add(const Duration(days: 30));
      final json = {
        'uid': 'test-uid-123',
        'nombre': 'Juan',
        'apellido': 'García',
        'email': 'juan@test.com',
        'activo': true,
        'plan': 'standard',
        'vence': futureDate.toIso8601String(),
        'deviceId': 'device-abc-123',
        'maxDispositivos': 1,
        'creadoEn': '2026-01-01T00:00:00.000Z',
      };

      final user = UserModel.fromJson(json);

      expect(user.uid, 'test-uid-123');
      expect(user.nombre, 'Juan');
      expect(user.apellido, 'García');
      expect(user.name, 'Juan');
      expect(user.lastName, 'García');
      expect(user.email, 'juan@test.com');
      expect(user.activo, true);
      expect(user.isVip, false);
      expect(user.isExpired, false);
      expect(user.hasValidAccess, true);
      expect(user.deviceId, 'device-abc-123');
      expect(user.maxDispositivos, 1);
    });

    test('toJson / fromJson round-trip conserva campos de acceso', () {
      final futureDate = DateTime.now().add(const Duration(days: 60));
      final original = UserModel(
        uid: 'uid-456',
        nombre: 'María',
        apellido: 'López',
        email: 'maria@test.com',
        activo: true,
        plan: 'vip',
        vence: futureDate,
        deviceId: 'dev-99999999',
        dispositivos: const ['dev-99999999'],
        maxDispositivos: 2,
      );

      final json = original.toJson();
      final restored = UserModel.fromJson(json);

      expect(restored.uid, original.uid);
      expect(restored.nombre, original.nombre);
      expect(restored.apellido, original.apellido);
      expect(restored.email, original.email);
      expect(restored.activo, true);
      expect(restored.isVip, true);
      expect(restored.maxDispositivos, 2);
      expect(restored.deviceId, 'dev-99999999');
      expect(restored.hasValidAccess, true);
    });

    test('bloquea acceso si activo == false o vence está vencido', () {
      final past = DateTime.now().subtract(const Duration(minutes: 5));
      final future = DateTime.now().add(const Duration(days: 5));

      final pendingUser = UserModel(
        uid: 'u-pending',
        nombre: 'A',
        apellido: 'B',
        email: 'a@b.com',
        activo: false,
        vence: future,
      );
      expect(pendingUser.hasValidAccess, false);
      expect(pendingUser.blockReason, AccountBlockReason.pending);

      final expiredUser = UserModel(
        uid: 'u-expired',
        nombre: 'A',
        apellido: 'B',
        email: 'a@b.com',
        activo: true,
        vence: past,
      );
      expect(expiredUser.isExpired, true);
      expect(expiredUser.hasValidAccess, false);
      expect(expiredUser.blockReason, AccountBlockReason.expired);

      // Aprobación manual directa (`activo: true` sin fecha de caducidad)
      const approvedNoExpiry = UserModel(
        uid: 'u-unlimited',
        nombre: 'A',
        apellido: 'B',
        email: 'a@b.com',
        activo: true,
        vence: null,
      );
      expect(approvedNoExpiry.isExpired, false);
      expect(approvedNoExpiry.hasValidAccess, true);

      // Pendiente recién registrado (`activo: false` y `vence: null`)
      const pendingNoExpiry = UserModel(
        uid: 'u-pending-null',
        nombre: 'A',
        apellido: 'B',
        email: 'a@b.com',
        activo: false,
        vence: null,
      );
      expect(pendingNoExpiry.hasValidAccess, false);
      expect(pendingNoExpiry.blockReason, AccountBlockReason.pending);
    });

    test('control de dispositivos respeta maxDispositivos y autorización', () {
      final future = DateTime.now().add(const Duration(days: 30));
      final singleSlotFree = UserModel(
        uid: 'u-dev-1',
        nombre: 'Test',
        apellido: 'User',
        email: 'dev@test.com',
        activo: true,
        vence: future,
        deviceId: null,
        maxDispositivos: 1,
      );
      expect(singleSlotFree.hasAvailableDeviceSlot, true);
      expect(singleSlotFree.isDeviceAuthorized('and_11111111'), false);

      final singleSlotFull = singleSlotFree.copyWith(
        deviceId: 'and_11111111',
        dispositivos: const ['and_11111111'],
      );
      expect(singleSlotFull.hasAvailableDeviceSlot, false);
      expect(singleSlotFull.isDeviceAuthorized('and_11111111'), true);
      expect(singleSlotFull.isDeviceAuthorized('and_22222222'), false);

      final multiDevice = singleSlotFull.copyWith(maxDispositivos: 2);
      expect(multiDevice.hasAvailableDeviceSlot, true);
      final multiFull = multiDevice.copyWith(
        dispositivos: const ['and_11111111', 'and_22222222'],
      );
      expect(multiFull.hasAvailableDeviceSlot, false);
      expect(multiFull.isDeviceAuthorized('and_22222222'), true);
      expect(multiFull.isDeviceAuthorized('and_33333333'), false);
    });

    test('isValidEmail detecta correos válidos e inválidos con rigor', () {
      expect(UserModel.isValidEmail('user@example.com'), true);
      expect(UserModel.isValidEmail('juan.perez+tv@dominio.com.ar'), true);
      expect(UserModel.isValidEmail('invalido'), false);
      expect(UserModel.isValidEmail('sin-arroba.com'), false);
      expect(UserModel.isValidEmail('a@.'), false);
      expect(UserModel.isValidEmail('correo@dominio.'), false);
      expect(UserModel.isValidEmail('con espacio@dominio.com'), false);
    });

    test('sanitizeInvitationCode limpia espacios y caracteres invisibles', () {
      expect(
        UserModel.sanitizeInvitationCode('  PVT-\u200B1234-\uFEFFABCD \n'),
        'PVT-1234-ABCD',
      );
    });

    test('sanitizePersonName normaliza espacios múltiples', () {
      expect(
        UserModel.sanitizePersonName('  Juan   Martín \u200B '),
        'Juan Martín',
      );
    });

    test('copyWith actualiza solo los campos especificados', () {
      const user = UserModel(
        uid: 'u1',
        nombre: 'Original',
        apellido: 'Name',
        email: 'orig@test.com',
      );

      final updated = user.copyWith(nombre: 'Actualizado');
      expect(updated.nombre, 'Actualizado');
      expect(updated.uid, 'u1');
      expect(updated.email, 'orig@test.com');
    });
  });

  group('AuthService error messages', () {
    test('getErrorMessage retorna mensaje legible para PivoteAuthException',
        () {
      const ex = PivoteAuthException(
        code: 'email-already-in-use',
        message: 'Este correo ya está registrado.',
      );
      final msg = AuthService.getErrorMessage(ex);
      expect(msg, 'Este correo ya está registrado.');
    });

    test('getErrorMessage retorna mensaje legible para AccountAccessBlockedException',
        () {
      const pending = AccountAccessBlockedException(
        reason: AccountBlockReason.pending,
      );
      const expired = AccountAccessBlockedException(
        reason: AccountBlockReason.expired,
      );
      expect(AuthService.getErrorMessage(pending), contains('pendiente'));
      expect(AuthService.getErrorMessage(expired), contains('venció'));
    });

    test('getErrorMessage retorna mensaje para error de red y transitorios', () {
      final msg =
          AuthService.getErrorMessage('network error: connection refused');
      expect(msg, isNotEmpty);
      expect(
        AuthService.isTransientNetworkError(TimeoutException('slow')),
        true,
      );
    });
  });

  group('Pantallas de Login y Registro (UI limpia, en español y sin carteles)', () {
    setUpAll(() {
      GoogleFonts.config.allowRuntimeFetching = false;
    });

    Widget buildTestableAuth(Widget home) {
      return ChangeNotifierProvider<UserProvider>(
        create: (_) => UserProvider(),
        child: MaterialApp(
          locale: const Locale('es', 'AR'),
          supportedLocales: const [Locale('es', 'AR'), Locale('es')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.darkTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: home,
          ),
        ),
      );
    }

    testWidgets('LoginScreen v5.0 muestra diseño limpio en español, valida campos y abre recuperación',
        (tester) async {
      await tester.pumpWidget(buildTestableAuth(const LoginScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Pivote'), findsOneWidget);
      expect(find.text('Iniciar sesión'), findsNWidgets(2));
      expect(find.text('Mantener sesión iniciada'), findsOneWidget);
      expect(find.textContaining('INVITACIÓN'), findsNothing);
      expect(find.textContaining('Código de acceso'), findsNothing);

      // Enviar vacío muestra errores inline claros en español
      await tester.tap(find.text('Iniciar sesión').last);
      await tester.pumpAndSettle();

      expect(find.text('Ingresa un correo electrónico válido.'), findsOneWidget);
      expect(find.text('Ingresa tu contraseña para continuar.'), findsOneWidget);

      // Abrir Bottom Sheet de recuperar contraseña y verificar adaptación con teclado abierto
      await tester.tap(find.text('¿Olvidaste tu contraseña?'));
      await tester.pumpAndSettle();
      expect(find.text('Recuperar contraseña'), findsOneWidget);
      expect(find.text('Enviar enlace'), findsOneWidget);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('Recuperar contraseña'), findsNothing);

      // Cambiar fluidamente a la vista Crear cuenta
      await tester.ensureVisible(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(find.text('Código de acceso'), findsOneWidget);
    });

    testWidgets('SignUpScreen v5.0 autoformatea código 3-4-4-4, evalúa clave y abre Sheet legal con datos reales',
        (tester) async {
      await tester.pumpWidget(buildTestableAuth(const SignUpScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Pivote'), findsOneWidget);
      expect(find.text('Crear cuenta'), findsNWidgets(2));
      expect(find.text('Pegar'), findsOneWidget);
      expect(find.text('Datos personales'), findsOneWidget);
      expect(find.textContaining('REQUIERE CÓDIGO'), findsNothing);

      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(5));

      // Autoformateo 3-4-4-4 en mayúsculas
      await tester.enterText(fields.at(0), 'pvtabcd1234ef99');
      await tester.pumpAndSettle();
      expect(find.text('PVT-ABCD-1234-EF99'), findsOneWidget);
      expect(find.bySemanticsLabel('Código válido'), findsOneWidget);

      // Medidor de fortaleza de contraseña de 8 caracteres
      await tester.enterText(fields.at(4), 'abc12');
      await tester.pumpAndSettle();
      expect(find.text('Corta'), findsOneWidget);
      expect(find.text('Faltan 3 caracteres para el mínimo.'), findsOneWidget);

      await tester.enterText(fields.at(4), 'ClaveSegura2026!');
      await tester.pumpAndSettle();
      expect(find.text('Fuerte'), findsOneWidget);
      expect(find.text('Requisito de 8 caracteres cumplido.'), findsOneWidget);

      // Abrir Bottom Sheet de Términos y Privacidad desde la pantalla directa
      unawaited(
        V5LegalModal.show(
          context: tester.element(find.byType(SignUpScreen)),
          initialTab: V5LegalTab.terms,
          onAccepted: () {},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Acceso privado por código'), findsOneWidget);
      expect(find.text('Entendido y aceptar'), findsOneWidget);

      await tester.tap(find.text('Política de privacidad').first);
      await tester.pumpAndSettle();
      expect(find.text('Cifrado TLS + Firebase Auth'), findsOneWidget);

      await tester.tap(find.text('Entendido y aceptar'));
      await tester.pumpAndSettle();

      // Verificar responsividad extrema en pantalla angosta (320px) + teclado abierto sin overflow
      await tester.pumpWidget(
        ChangeNotifierProvider<UserProvider>(
          create: (_) => UserProvider(),
          child: MaterialApp(
            locale: const Locale('es', 'AR'),
            supportedLocales: const [Locale('es', 'AR'), Locale('es')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.darkTheme,
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(320, 640),
                viewInsets: EdgeInsets.only(bottom: 260),
                disableAnimations: true,
              ),
              child: SignUpScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    test('MembershipTimeStatus calcula vigencia, aviso próximo y acceso ilimitado',
        () {
      final fixedNow = DateTime(2026, 11, 26, 12, 0, 0);

      const unlimitedUser = UserModel(
        uid: 'uid-vip-unlimited',
        nombre: 'Sofía',
        apellido: 'Paz',
        email: 'sofia@pivote.com',
        activo: true,
        plan: 'vip',
        vence: null,
      );
      final unlimited = MembershipTimeStatus.compute(
        unlimitedUser,
        nowOverride: fixedNow,
      );
      expect(unlimited.isUnlimited, true);
      expect(unlimited.compactBadge, 'Ilimitado');
      expect(unlimited.progressFraction, 1.0);

      final activeUser = UserModel(
        uid: 'uid-active-20d',
        nombre: 'Lucas',
        apellido: 'Gómez',
        email: 'lucas@pivote.com',
        activo: true,
        plan: 'standard',
        creadoEn: fixedNow.subtract(const Duration(days: 10)),
        vence: fixedNow.add(const Duration(days: 20, hours: 6)),
      );
      final activeStatus = MembershipTimeStatus.compute(
        activeUser,
        nowOverride: fixedNow,
      );
      expect(activeStatus.isUnlimited, false);
      expect(activeStatus.isExpiringSoon, false);
      expect(activeStatus.days, 20);
      expect(activeStatus.hours, 6);
      expect(activeStatus.headline, '20 días y 6h');

      final soonUser = activeUser.copyWith(
        vence: fixedNow.add(const Duration(days: 2, hours: 4)),
      );
      final soonStatus = MembershipTimeStatus.compute(
        soonUser,
        nowOverride: fixedNow,
      );
      expect(soonStatus.isExpiringSoon, true);
      expect(soonStatus.statusPillLabel, 'VENCE PRONTO');
    });

    test('SoccerPreferences guarda equipos, país y detecta relación en partidos',
        () {
      const boca = PrefTeam(
        id: 'team_boca',
        name: 'Boca Juniors',
        shortName: 'Boca',
        leagueName: 'Liga Profesional',
      );
      const barca = PrefTeam(
        id: 'team_barca',
        name: 'FC Barcelona',
        leagueName: 'LaLiga',
      );
      const argentina = PrefCountry(
        code: 'AR',
        name: 'Argentina',
        flag: 'AR',
      );

      const original = SoccerPreferences(
        mainTeam: boca,
        teams: [boca, barca],
        country: argentina,
        leadMinutes: 45,
        dayOfAlert: true,
        includeNationalTeam: true,
      );

      final restored = SoccerPreferences.fromJson(original.toJson());
      expect(restored.mainTeam?.id, 'team_boca');
      expect(restored.allTeams.length, 2);
      expect(restored.country?.code, 'AR');
      expect(restored.leadMinutes, 45);

      final match = SoccerMatch(
        id: 'm_superclasico',
        leagueData: SoccerLeague(
          id: 'l_arg',
          name: 'Liga Profesional',
          country: 'Argentina',
          shortName: 'LPF',
        ),
        homeTeamData: SoccerTeam(
          id: 'team_boca',
          name: 'Boca Juniors',
          shortName: 'Boca',
        ),
        awayTeamData: SoccerTeam(
          id: 'team_river',
          name: 'River Plate',
          shortName: 'River',
        ),
        matchStatus: const SoccerMatchStatus(state: 'PRE'),
        venue: const SoccerVenue(name: 'La Bombonera', city: 'Buenos Aires'),
        tvChannels: [SoccerTVChannel(id: 'espn_ar', name: 'ESPN Premium')],
        goals: const [],
        cards: const [],
        homeTeam: 'Boca Juniors',
        awayTeam: 'River Plate',
        homeTeamId: 'team_boca',
        awayTeamId: 'team_river',
        leagueId: 'l_arg',
        score: const [0, 0],
        time: '',
        timeStatus: 'PRE',
        status: 'Programado',
        startTime: '',
        stage: 'Fecha 15',
        stageRound: 'Fecha 15',
      );

      final rel = restored.relationFor(match);
      expect(rel, isNotNull);
      expect(rel!.isMain, true);
      expect(rel.mineName, 'Boca Juniors');
      expect(rel.rivalName, 'River Plate');

      final kickoff = DateTime(2026, 11, 26, 21, 0);
      final now = DateTime(2026, 11, 26, 20, 15);
      final msg = MatchAlertService.composeMessage(
        match: match,
        relation: rel,
        prefs: restored,
        kickoff: kickoff,
        kind: 'pre',
        untilKickoff: const Duration(minutes: 45),
        now: now,
      );

      expect(msg.title, contains('Boca Juniors'));
      expect(msg.body, contains('River Plate'));
      expect(msg.body, contains('Liga Profesional'));
      expect(msg.bigText, contains('La Bombonera'));
      expect(msg.bigText, contains('ESPN Premium'));
      expect(msg.bigText, contains('equipo favorito'));

      expect(
        MatchAlertService.inQuietHours(
          DateTime(2026, 11, 26, 23, 30),
          '23:00 – 07:00',
        ),
        true,
      );
      expect(
        MatchAlertService.inQuietHours(
          DateTime(2026, 11, 26, 19, 0),
          '23:00 – 07:00',
        ),
        false,
      );
      expect(
        MatchAlertService.stableId('m_123@pre'),
        equals(MatchAlertService.stableId('m_123@pre')),
      );
    });

    test('CountryCatalog v5.0 no contiene emojis y clasifica confederaciones', () {
      final asciiIsoRegex = RegExp(r'^[A-Z]{2,3}$');
      for (final country in CountryCatalog.all) {
        expect(
          asciiIsoRegex.hasMatch(country.flag),
          isTrue,
          reason: 'El país ${country.name} no debe contener emojis: ${country.flag}',
        );
        expect(country.code, equals(country.flag));
        expect(CountryCatalog.confederationOf(country.code), isNotEmpty);
      }
      expect(CountryCatalog.confederationOf('AR'), 'CONMEBOL');
      expect(CountryCatalog.confederationOf('ES'), 'UEFA');
      expect(CountryCatalog.confederationOf('MX'), 'CONCACAF');
    });

    testWidgets('SoccerPreferencesScreen v5.0 renderiza sin emojis ni desbordes',
        (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SoccerPreferencesProvider>(
              create: (_) => SoccerPreferencesProvider(),
            ),
            ChangeNotifierProvider<SoccerProvider>(
              create: (_) => SoccerProvider(),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('es', 'AR'),
            supportedLocales: const [Locale('es', 'AR'), Locale('es')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.darkTheme,
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(360, 800),
                disableAnimations: true,
              ),
              child: SoccerPreferencesScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Preferencias de fútbol'), findsOneWidget);
      expect(find.text('CLUB PRINCIPAL'), findsOneWidget);
      expect(find.text('Selección nacional'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('CustomVideoControls v5.0 ubica EN VIVO junto a pantalla completa y sincroniza al tocarlo',
        (tester) async {
      final controller = PivotePlayerController();
      addTearDown(controller.dispose);
      var goLiveCount = 0;
      var fullScreenToggles = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 225,
              child: CustomVideoControls(
                controller: controller,
                channelName: 'ESPN Premium',
                isFullScreen: true,
                onGoLive: () => goLiveCount++,
                onFullScreenToggle: () => fullScreenToggles++,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('ESPN Premium'), findsOneWidget);
      expect(find.text('EN VIVO'), findsOneWidget);
      expect(find.textContaining('Opción'), findsNothing);
      expect(find.text('16:9'), findsNothing);
      expect(find.text('Auto'), findsNothing);

      await tester.tap(find.text('EN VIVO'));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(goLiveCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('RadiosScreen y RadioPlayerScreen v5.0 renderizan sin FM/AM ni estados ruidosos',
        (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<RadioProvider>(
              create: (_) => RadioProvider(),
            ),
            ChangeNotifierProvider<AudioManager>.value(
              value: AudioManager(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(360, 780),
                disableAnimations: true,
              ),
              child: RadiosScreen(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Radio'), findsOneWidget);
      expect(find.textContaining('FM / AM'), findsNothing);
      expect(tester.takeException(), isNull);

      final sampleRadio = radio_model.Radio(
        id: 'radio_la100',
        name: 'La 100',
        frequency: 'FM 99.9',
        logoUrl: '',
        streamUrl: const [],
        category: 'Música',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<RadioProvider>(
              create: (_) => RadioProvider(),
            ),
            ChangeNotifierProvider<AudioManager>.value(
              value: AudioManager(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 780),
                disableAnimations: true,
              ),
              child: RadioPlayerScreen(radio: sampleRadio),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('La 100'), findsOneWidget);
      expect(find.text('FM 99.9 · Música'), findsOneWidget);
      expect(find.text('EN PAUSA'), findsNothing);
      expect(find.text('CONECTANDO'), findsNothing);
      expect(find.text('EN VIVO'), findsNothing);
      expect(find.byType(Slider), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Perfil, Ayuda y Acerca de v5.0 eliminan Actividad/Rango, recargas y duplicados',
        (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ThemeProvider>(
              create: (_) => ThemeProvider(),
            ),
            ChangeNotifierProvider<UserProvider>(
              create: (_) => UserProvider(),
            ),
            ChangeNotifierProvider<AppActivityService>(
              create: (_) => AppActivityService(),
            ),
            ChangeNotifierProvider<FavoritesProvider>(
              create: (_) => FavoritesProvider(),
            ),
            ChangeNotifierProvider<RadioProvider>(
              create: (_) => RadioProvider(),
            ),
            ChangeNotifierProvider<SoccerPreferencesProvider>(
              create: (_) => SoccerPreferencesProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(390, 844),
                disableAnimations: true,
              ),
              child: ProfileScreen(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Perfil'), findsOneWidget);
      expect(find.text('Mi suscripción'), findsOneWidget);
      expect(find.byType(RefreshIndicator), findsNothing);
      expect(find.text('Actividad y evolución'), findsNothing);
      expect(find.text('Uso activo'), findsNothing);
      expect(find.text('Sesiones'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: SupportScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Ayuda y soporte'), findsOneWidget);
      expect(find.text('Diagnóstico de red'), findsNothing);
      expect(find.text('Gestionar almacenamiento'), findsNothing);
      expect(find.text('Herramientas rápidas'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: AboutScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Acerca de Pivote'), findsOneWidget);
      expect(find.text('Versión 5.0'), findsOneWidget);
      expect(find.text('Términos de servicio'), findsOneWidget);
      expect(find.text('Política de privacidad'), findsOneWidget);
      expect(find.text('Licencias de código abierto'), findsNothing);
      expect(find.text('Ayuda y soporte'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'FloatingBottomBar Liquid Glass selecciona pestañas por toque y arrastre con física de resorte',
        (tester) async {
      var selected = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: Row(
                        children: [
                          LiquidGlassIconButton(
                            icon: Icons.search_rounded,
                            tooltip: 'Buscar',
                            onTap: () {},
                          ),
                          LiquidGlassIconButton(
                            icon: Icons.notifications_none_rounded,
                            active: true,
                            tooltip: 'Notificaciones',
                            onTap: () {},
                          ),
                        ],
                      ),
                    ),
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
                        selectedIndex: selected,
                        onDestinationSelected: (idx) =>
                            setState(() => selected = idx),
                        destinations: [
                          FloatingBottomBarItem(
                            icon: Icons.home_outlined,
                            activeIcon: Icons.home_rounded,
                            label: 'Inicio',
                          ),
                          FloatingBottomBarItem(
                            icon: Icons.sports_soccer_outlined,
                            activeIcon: Icons.sports_soccer_rounded,
                            label: 'Fútbol',
                          ),
                          FloatingBottomBarItem(
                            icon: Icons.radio_outlined,
                            activeIcon: Icons.radio_rounded,
                            label: 'Radio',
                          ),
                          FloatingBottomBarItem(
                            icon: Icons.person_outline_rounded,
                            activeIcon: Icons.person_rounded,
                            label: 'Perfil',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Salto contiguo (Inicio -> Fútbol)
      await tester.tap(find.bySemanticsLabel('Fútbol'));
      await tester.pumpAndSettle();
      expect(selected, 1);

      // Salto múltiple (Fútbol -> Perfil, >1 pestaña)
      await tester.tap(find.bySemanticsLabel('Perfil'));
      await tester.pumpAndSettle();
      expect(selected, 3);

      // Gesto de arrastre horizontal continuo (Perfil -> Inicio)
      final perfilCenter = tester.getCenter(find.bySemanticsLabel('Perfil'));
      final inicioCenter = tester.getCenter(find.bySemanticsLabel('Inicio'));
      final gesture = await tester.startGesture(perfilCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(inicioCenter);
      await tester.pump(const Duration(milliseconds: 120));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(selected, 0);
      expect(tester.takeException(), isNull);
    });
  });
}
