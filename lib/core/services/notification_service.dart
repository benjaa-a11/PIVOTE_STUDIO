import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static const String _matchChannelId = 'pivote_match_alerts';
  static const String _matchChannelName = 'Partidos de mis equipos';
  static const String _matchChannelDescription =
      'Avisos de partidos de tus equipos y país favorito';

  /// Id del partido tocado desde una notificación (`pvt_match:<id>`).
  /// La UI lo consume para abrir directamente el detalle del partido.
  static final ValueNotifier<String?> pendingMatchId =
      ValueNotifier<String?>(null);

  static FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  static FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  static const String _channelId = 'pivote_notifications';
  static const String _channelName = 'Pivote Notifications';
  static const String _channelDescription =
      'Notificaciones de la aplicación Pivote';
  static ValueChanged<RemoteMessage>? onMessageReceived;
  static final List<RemoteMessage> _pendingMessages = [];
  static bool _handlersRegistered = false;
  static bool _localInitialized = false;

  static List<RemoteMessage> takePendingMessages() {
    final messages = List<RemoteMessage>.from(_pendingMessages);
    _pendingMessages.clear();
    return messages;
  }

  static Future<void> initializeWithoutPermission() async {
    if (kIsWeb) return;
    try {
      final settings = await _messaging.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        await _setupNotificationHandlers();
      }
    } catch (e) {
      debugPrint('❌ Error initializing Notification Service: $e');
    }
  }

  static Future<void> initialize() async {
    if (kIsWeb) return;
    try {
      final settings = await _messaging.requestPermission(
          alert: true, badge: true, sound: true, provisional: false);
      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        await _setupNotificationHandlers();
      }
    } catch (e) {
      debugPrint('❌ Error initializing Notification Service: $e');
    }
  }

  static Future<void> _setupNotificationHandlers() async {
    if (kIsWeb) return;
    await _initializeLocalNotifications();

    if (!_handlersRegistered) {
      _handlersRegistered = true;
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);
      _messaging.onTokenRefresh.listen(_saveTokenToFirestore);

      // No bloquear el hilo de arranque esperando mensajes o tokens de red
      unawaited(
        _messaging.getInitialMessage().then((initialMessage) {
          if (initialMessage != null) _handleNotificationTap(initialMessage);
        }).catchError((Object _) {}),
      );
    }

    // Sincronizar token FCM en segundo plano sin bloquear la UI
    unawaited(
      getToken().then((token) {
        if (token != null && token.isNotEmpty) {
          unawaited(_saveTokenToFirestore(token));
        }
      }).catchError((Object _) {}),
    );
  }

  static Future<void> _initializeLocalNotifications() async {
    if (kIsWeb || _localInitialized) return;
    _localInitialized = true;
    try {
      tz_data.initializeTimeZones();
    } catch (_) {}
    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true);
      const initSettings =
          InitializationSettings(android: androidSettings, iOS: iosSettings);
      await _localNotifications.initialize(initSettings,
          onDidReceiveNotificationResponse: _onNotificationTapped);
      const androidChannel = AndroidNotificationChannel(
          _channelId, _channelName,
          description: _channelDescription,
          importance: Importance.high,
          enableVibration: true,
          playSound: true);
      const matchChannel = AndroidNotificationChannel(
          _matchChannelId, _matchChannelName,
          description: _matchChannelDescription,
          importance: Importance.high,
          enableVibration: true,
          playSound: true);
      final androidImpl = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.createNotificationChannel(androidChannel);
      await androidImpl?.createNotificationChannel(matchChannel);

      // Arranque en frío desde una notificación de partido
      try {
        final launch =
            await _localNotifications.getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp == true) {
          _handlePayload(launch!.notificationResponse?.payload);
        }
      } catch (_) {}
    } catch (e) {
      _localInitialized = false;
      debugPrint('❌ Error inicializando notificaciones locales: $e');
    }
  }

  static void _handlePayload(String? payload) {
    if (payload == null) return;
    if (payload.startsWith('pvt_match:')) {
      final id = payload.substring('pvt_match:'.length).trim();
      if (id.isNotEmpty) pendingMatchId.value = id;
    }
  }

  /// Garantiza que el plugin local y sus canales estén listos.
  static Future<void> ensureLocalReady() => _initializeLocalNotifications();

  static NotificationDetails _matchDetails(String body, String? bigText) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _matchChannelId,
        _matchChannelName,
        channelDescription: _matchChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.event,
        icon: '@mipmap/ic_launcher',
        styleInformation: BigTextStyleInformation(
          bigText ?? body,
          summaryText: 'Pivote · Fútbol',
        ),
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  static Future<bool> canScheduleExact() async {
    if (kIsWeb) return true;
    try {
      final android = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return true;
      return await android.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestExactAlarms() async {
    if (kIsWeb) return;
    try {
      await _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestExactAlarmsPermission();
    } catch (e) {
      debugPrint('❌ Error solicitando alarmas exactas: $e');
    }
  }

  /// Programa una notificación local real (se entrega aunque la app esté cerrada).
  static Future<bool> scheduleLocal({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? bigText,
    String? payload,
  }) async {
    if (kIsWeb) return false;
    try {
      await _initializeLocalNotifications();
      final exact = await canScheduleExact();
      await _localNotifications.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(when, tz.UTC),
        _matchDetails(body, bigText),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
      return true;
    } catch (e) {
      debugPrint('❌ Error programando notificación local: $e');
      return false;
    }
  }

  static Future<void> showLocalNow({
    required int id,
    required String title,
    required String body,
    String? bigText,
    String? payload,
  }) async {
    if (kIsWeb) return;
    try {
      await _initializeLocalNotifications();
      await _localNotifications.show(
        id,
        title,
        body,
        _matchDetails(body, bigText),
        payload: payload,
      );
    } catch (e) {
      debugPrint('❌ Error mostrando notificación local: $e');
    }
  }

  static Future<void> cancelLocal(int id) async {
    if (kIsWeb) return;
    try {
      await _localNotifications.cancel(id);
    } catch (_) {}
  }

  static Future<String?> getToken() async {
    if (kIsWeb) return null;
    try {
      return await _messaging.getToken();
    } catch (e) {
      debugPrint('❌ Error getting FCM token: $e');
      return null;
    }
  }

  static Future<void> _saveTokenToFirestore(String token) async {
    try {
      final uid = AuthService.currentUserId;
      if (uid == null || !FirebaseService.isInitialized) return;
      await AuthService.updateFcmToken(token);
    } catch (e) {
      debugPrint('❌ Error saving FCM token: $e');
    }
  }

  static Future<void> _handleForegroundMessage(RemoteMessage message) async {
    _pendingMessages.add(message);
    onMessageReceived?.call(message);
    final notification = message.notification;
    final title = notification?.title ?? _dataText(message, 'title');
    final body = notification?.body ?? _dataText(message, 'body');
    if (title == null && body == null) return;
    final android = notification?.android;
    await _initializeLocalNotifications();
    await _localNotifications.show(
        notification?.hashCode ?? message.messageId.hashCode,
        title,
        body,
        NotificationDetails(
            android: AndroidNotificationDetails(_channelId, _channelName,
                channelDescription: _channelDescription,
                importance: Importance.high,
                priority: Priority.high,
                icon: android?.smallIcon ?? '@mipmap/ic_launcher'),
            iOS: const DarwinNotificationDetails(
                presentAlert: true, presentBadge: true, presentSound: true)),
        payload: _payloadFor(message));
  }

  static String? _dataText(RemoteMessage message, String key) {
    final value = message.data[key];
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static String _payloadFor(RemoteMessage message) {
    final matchId = _dataText(message, 'matchId') ??
        _dataText(message, 'match_id') ??
        _dataText(message, 'partidoId');
    if (matchId != null) return 'pvt_match:$matchId';
    return message.data.toString();
  }

  /// Muestra una notificación local para mensajes de datos recibidos con la
  /// app en segundo plano o cerrada. Los mensajes con bloque `notification`
  /// ya son mostrados por el sistema operativo y no se duplican.
  static Future<void> showBackgroundNotification(RemoteMessage message) async {
    if (kIsWeb || message.notification != null) return;
    final title = _dataText(message, 'title');
    final body = _dataText(message, 'body');
    if (title == null && body == null) return;
    await _initializeLocalNotifications();
    await _localNotifications.show(
      message.messageId.hashCode,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      payload: _payloadFor(message),
    );
  }

  static void _handleNotificationTap(RemoteMessage message) {
    _pendingMessages.add(message);
    onMessageReceived?.call(message);
  }

  static void _onNotificationTapped(NotificationResponse response) {
    debugPrint('🔔 Local notification tapped: ${response.payload}');
    _handlePayload(response.payload);
  }

  static Future<bool> areNotificationsEnabled() async {
    if (kIsWeb) return false;
    try {
      final settings = await _messaging.getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized;
    } catch (e) {
      debugPrint('❌ Error checking notifications status: $e');
      return false;
    }
  }

  static Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      if (await Permission.notification.isDenied) {
        final status = await Permission.notification.request();
        if (status.isDenied) return false;
      }
      final settings = await _messaging.requestPermission(
          alert: true, badge: true, sound: true);
      final authorized =
          settings.authorizationStatus == AuthorizationStatus.authorized;
      if (authorized) await initialize();
      return authorized;
    } catch (_) {
      return false;
    }
  }

  static Future<void> disableNotifications() async {
    if (kIsWeb) return;
    try {
      final uid = AuthService.currentUserId;
      if (uid == null || !FirebaseService.isInitialized) return;
      await _firestore.collection('users').doc(uid).update({
        'fcmToken': FieldValue.delete(),
        'notificationsDisabled': true,
        'actualizadoEn': FieldValue.serverTimestamp(),
      });
      await FirebaseService.userPrefsDoc(uid).set({
        'fcmToken': null,
        'notificationsDisabled': true,
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await _messaging.deleteToken();
    } catch (e) {
      debugPrint('❌ Error disabling notifications: $e');
    }
  }

  static Future<void> sendTestNotification() async {
    if (kIsWeb) return;
    await _localNotifications.show(
        0,
        'Notificación de prueba',
        'Las notificaciones están funcionando correctamente',
        const NotificationDetails(
            android: AndroidNotificationDetails(_channelId, _channelName,
                channelDescription: _channelDescription,
                importance: Importance.high,
                priority: Priority.high),
            iOS: DarwinNotificationDetails(
                presentAlert: true, presentBadge: true, presentSound: true)));
  }
}
