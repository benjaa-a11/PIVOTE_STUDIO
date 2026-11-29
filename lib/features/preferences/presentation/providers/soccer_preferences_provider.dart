import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/core/services/notification_service.dart';
import 'package:pivote/core/services/user_preferences_sync_service.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/preferences/data/models/soccer_preferences.dart';
import 'package:pivote/features/preferences/data/services/match_alert_service.dart';
import 'package:pivote/features/preferences/data/services/soccer_catalog_service.dart';

/// Preferencias de fútbol del usuario (equipo favorito, país, equipos, ligas y
/// alertas). Se guardan en `users/{uid}/datos/preferencias` (campo `perfilFutbol`)
/// y se cachean localmente por usuario para abrir al instante.
class SoccerPreferencesProvider extends ChangeNotifier {
  SoccerPreferences _prefs = SoccerPreferences.empty;
  String? _uid;
  bool _loaded = false;
  bool _pendingSync = false;
  bool _disposed = false;
  bool _syncingAlerts = false;
  List<ScheduledMatchAlert> _alerts = const [];
  bool _permissionGranted = false;
  bool _eventAlertsEnabled = true;
  bool _exactAlarmsOk = true;
  DateTime? _lastAlertSync;
  Timer? _pushDebounce;
  Timer? _syncDebounce;

  SoccerPreferences get prefs => _prefs;
  bool get isLoaded => _loaded;
  bool get isSyncingAlerts => _syncingAlerts;
  List<ScheduledMatchAlert> get upcomingAlerts => _alerts;
  bool get permissionGranted => _permissionGranted;
  bool get eventAlertsEnabled => _eventAlertsEnabled;
  bool get exactAlarmsOk => _exactAlarmsOk;

  /// Alertas realmente operativas: permiso + eventos habilitados + equipos elegidos.
  bool get alertsActive =>
      _prefs.matchAlerts &&
      _prefs.hasTargets &&
      _permissionGranted &&
      _eventAlertsEnabled;

  String _localKey(String uid) => 'pivote_soccer_prefs_v1_$uid';
  String _pendingKey(String uid) => 'pivote_soccer_prefs_pending_v1_$uid';

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Resuelve de forma pura si debe prevalecer el estado local o el remoto,
  /// considerando cambios pendientes offline y registros remotos sin `updatedAtMs`.
  @visibleForTesting
  static ({SoccerPreferences merged, bool shouldPushRemote})
      resolveMergedPreferences({
    required SoccerPreferences local,
    required SoccerPreferences? remote,
    required bool hasPendingLocalSync,
  }) {
    if (remote == null) {
      return (
        merged: local,
        shouldPushRemote: !local.isEmpty || hasPendingLocalSync,
      );
    }

    if (hasPendingLocalSync && local.updatedAtMs >= remote.updatedAtMs) {
      return (merged: local, shouldPushRemote: true);
    }

    if (remote.updatedAtMs > local.updatedAtMs) {
      return (merged: remote, shouldPushRemote: false);
    }

    if (local.isEmpty && !remote.isEmpty) {
      return (merged: remote, shouldPushRemote: false);
    }

    if (local.updatedAtMs > remote.updatedAtMs) {
      return (merged: local, shouldPushRemote: true);
    }

    return (merged: local, shouldPushRemote: false);
  }

  // ── Carga local instantánea y sincronización con la nube ───────────

  Future<void> loadLocalForUser(String uid) async {
    if (uid.isEmpty) return;
    if (_uid == uid && _loaded) return;
    _uid = uid;

    try {
      final sp = await SharedPreferences.getInstance();
      if (_uid != uid || _disposed) return;
      final raw = sp.getString(_localKey(uid));
      if (raw != null) {
        _prefs = SoccerPreferences.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
      _pendingSync = sp.getBool(_pendingKey(uid)) ?? false;
    } catch (e) {
      debugPrint('⚠️ SoccerPreferences: caché local inválida: $e');
    }
    if (_uid != uid || _disposed) return;

    _loaded = true;
    _safeNotify();

    unawaited(refreshSystemStatus());
    try {
      _alerts = await MatchAlertService.loadStored();
      if (_uid == uid && !_disposed) {
        _safeNotify();
      }
    } catch (_) {}
  }

  Future<void> syncFromCloudData(
    String uid,
    Map<String, dynamic>? docData,
  ) async {
    if (uid.isEmpty) return;
    await loadLocalForUser(uid);
    if (_uid != uid || _disposed) return;

    try {
      final remoteRaw = docData?['perfilFutbol'];
      final remote = remoteRaw is Map
          ? SoccerPreferences.fromJson(Map<String, dynamic>.from(remoteRaw))
          : null;

      final resolution = resolveMergedPreferences(
        local: _prefs,
        remote: remote,
        hasPendingLocalSync: _pendingSync,
      );

      final prevJson = jsonEncode(_prefs.toJson());
      final nextJson = jsonEncode(resolution.merged.toJson());
      final changed = prevJson != nextJson;

      _prefs = resolution.merged;
      _pendingSync = resolution.shouldPushRemote;

      if (changed || !resolution.shouldPushRemote) {
        await _persistLocal(pendingSync: resolution.shouldPushRemote);
      }
      if (changed) {
        _safeNotify();
      }

      if (resolution.shouldPushRemote) {
        unawaited(_pushRemote());
      }
    } catch (e) {
      debugPrint('⚠️ SoccerPreferences: error aplicando datos remotos: $e');
    }

    unawaited(syncAlerts(force: true));
  }

  Future<void> loadForUser(String uid) async {
    if (uid.isEmpty) return;
    await loadLocalForUser(uid);
    if (_uid != uid || _disposed) return;

    try {
      final docData = await UserPreferencesSyncService.fetchPreferencesDoc(uid);
      if (_uid != uid || _disposed) return;
      await syncFromCloudData(uid, docData);
    } catch (e) {
      debugPrint('⚠️ SoccerPreferences: no se pudo leer la nube: $e');
      unawaited(syncAlerts(force: true));
    }
  }

  Future<void> _persistLocal({required bool pendingSync}) async {
    final uid = _uid ?? AuthService.currentUserId;
    if (uid == null || uid.isEmpty) return;
    _uid = uid;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_localKey(uid), jsonEncode(_prefs.toJson()));
      await sp.setBool(_pendingKey(uid), pendingSync);
    } catch (_) {}
  }

  Future<void> _pushRemote() async {
    final uid = _uid ?? AuthService.currentUserId;
    if (uid == null || uid.isEmpty || !FirebaseService.isInitialized) {
      _pendingSync = true;
      return;
    }
    _uid = uid;
    try {
      await FirebaseService.userPrefsDoc(uid).set({
        'perfilFutbol': _prefs.toJson(),
        'futbolEquipoPrincipalId': _prefs.mainTeam?.id,
        'futbolEquipoIds': _prefs.teamIds.toList(),
        'futbolPais': _prefs.country?.code,
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      if (_uid == uid) {
        _pendingSync = false;
        final sp = await SharedPreferences.getInstance();
        await sp.setBool(_pendingKey(uid), false);
      }
    } catch (e) {
      _pendingSync = true;
      debugPrint('⚠️ SoccerPreferences: error guardando en la nube: $e');
    }
  }

  /// Fuerza el envío inmediato de cambios pendientes (útil antes de logout o background).
  Future<void> flushPendingSync() async {
    final hadPendingTimer = _pushDebounce?.isActive == true;
    _pushDebounce?.cancel();
    _pushDebounce = null;
    if (hadPendingTimer) {
      _pendingSync = true;
    }
    if (!_pendingSync) return;
    await _pushRemote().timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  /// Reintenta subir cambios guardados localmente si una sincronización previa falló.
  Future<void> retryPendingSyncIfNeeded() async {
    if (_pendingSync) {
      await _pushRemote();
    }
  }

  // ── Mutaciones ────────────────────────────────────────────────────

  Future<void> _update(SoccerPreferences next, {bool resync = true}) async {
    _uid ??= AuthService.currentUserId;
    _prefs = next.copyWith(updatedAtMs: DateTime.now().millisecondsSinceEpoch);
    _loaded = true;
    _pendingSync = true;
    _safeNotify();
    await _persistLocal(pendingSync: true);

    _pushDebounce?.cancel();
    _pushDebounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(_pushRemote());
    });

    if (resync) {
      _syncDebounce?.cancel();
      _syncDebounce = Timer(const Duration(milliseconds: 1400), () {
        unawaited(syncAlerts(force: true));
      });
    }
  }

  Future<void> setMainTeam(PrefTeam? team) =>
      _update(_prefs.copyWith(mainTeam: team));

  Future<void> setTeams(List<PrefTeam> teams) =>
      _update(_prefs.copyWith(teams: teams));

  Future<void> removeTeam(String teamId) {
    final next = _prefs.copyWith(
      teams: _prefs.teams.where((t) => t.id != teamId).toList(),
      mainTeam: _prefs.mainTeam?.id == teamId ? null : _prefs.mainTeam,
    );
    return _update(next);
  }

  Future<void> setCountry(PrefCountry? country) =>
      _update(_prefs.copyWith(country: country));

  Future<void> setLeagues(List<PrefLeague> leagues) =>
      _update(_prefs.copyWith(leagues: leagues));

  Future<void> removeLeague(String leagueId) => _update(_prefs.copyWith(
        leagues: _prefs.leagues.where((l) => l.id != leagueId).toList(),
      ));

  Future<void> setMatchAlerts(bool value) =>
      _update(_prefs.copyWith(matchAlerts: value));

  Future<void> setLeadMinutes(int minutes) =>
      _update(_prefs.copyWith(leadMinutes: minutes));

  Future<void> setDayOfAlert(bool value) =>
      _update(_prefs.copyWith(dayOfAlert: value));

  Future<void> setIncludeNationalTeam(bool value) =>
      _update(_prefs.copyWith(includeNationalTeam: value));

  Future<void> dismissNudge() =>
      _update(_prefs.copyWith(nudgeDismissed: true), resync: false);

  // ── Estado del sistema y alertas ──────────────────────────────────

  Future<void> refreshSystemStatus() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final permission = await NotificationService.areNotificationsEnabled();
      final events = sp.getBool('notif_live_now') ?? true;
      final exact = await NotificationService.canScheduleExact();
      if (_disposed) return;
      if (permission != _permissionGranted ||
          events != _eventAlertsEnabled ||
          exact != _exactAlarmsOk) {
        _permissionGranted = permission;
        _eventAlertsEnabled = events;
        _exactAlarmsOk = exact;
        _safeNotify();
      }
    } catch (_) {}
  }

  Future<bool> enableSystemPermission() async {
    final granted = await NotificationService.requestPermission();
    await refreshSystemStatus();
    if (granted) unawaited(syncAlerts(force: true));
    return granted;
  }

  Future<void> setEventAlertsEnabled(bool value) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setBool('notif_live_now', value);
    unawaited(UserPreferencesSyncService.saveNotificationSettings(liveNow: value));
    await refreshSystemStatus();
    unawaited(syncAlerts(force: true));
  }

  Future<void> requestExactAlarms() async {
    await NotificationService.requestExactAlarms();
    await refreshSystemStatus();
    unawaited(syncAlerts(force: true));
  }

  /// Reprograma los avisos. Retorna la cantidad de avisos programados.
  Future<int> syncAlerts({bool force = false}) async {
    if (_uid == null || _syncingAlerts || _disposed) return _alerts.length;
    if (!force &&
        _lastAlertSync != null &&
        DateTime.now().difference(_lastAlertSync!) < const Duration(minutes: 8)) {
      return _alerts.length;
    }

    _syncingAlerts = true;
    _safeNotify();
    try {
      await refreshSystemStatus();
      _alerts = await MatchAlertService.sync(_prefs);
      _lastAlertSync = DateTime.now();
    } catch (e) {
      debugPrint('⚠️ SoccerPreferences.syncAlerts: $e');
    } finally {
      _syncingAlerts = false;
      _safeNotify();
    }
    return _alerts.length;
  }

  Future<void> sendPreview() => MatchAlertService.sendPreview(_prefs);

  // ── Cierre de sesión ──────────────────────────────────────────────

  Future<void> clearOnLogout() async {
    _pushDebounce?.cancel();
    _pushDebounce = null;
    _syncDebounce?.cancel();
    _syncDebounce = null;
    final uid = _uid;
    _uid = null;
    _loaded = false;
    _pendingSync = false;
    _prefs = SoccerPreferences.empty;
    _alerts = const [];
    _lastAlertSync = null;
    SoccerCatalogService.clear();
    _safeNotify();
    await MatchAlertService.cancelAll(forgetShown: true);
    if (uid != null) {
      try {
        final sp = await SharedPreferences.getInstance();
        await sp.remove(_localKey(uid));
        await sp.remove(_pendingKey(uid));
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pushDebounce?.cancel();
    _syncDebounce?.cancel();
    super.dispose();
  }
}
