import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/core/services/notification_service.dart';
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

  // ── Carga y sincronización con la nube ────────────────────────────

  Future<void> loadForUser(String uid) async {
    if (_uid == uid && _loaded) return;
    _uid = uid;

    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_localKey(uid));
      if (raw != null) {
        _prefs = SoccerPreferences.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
    } catch (e) {
      debugPrint('⚠️ SoccerPreferences: caché local inválida: $e');
    }
    if (_uid != uid) return;
    _loaded = true;
    notifyListeners();

    unawaited(refreshSystemStatus());
    _alerts = await MatchAlertService.loadStored();
    notifyListeners();

    try {
      final doc = await FirebaseService.userPrefsDoc(uid)
          .get()
          .timeout(const Duration(seconds: 10));
      if (_uid != uid) return;
      final remoteRaw = doc.data()?['perfilFutbol'];
      if (remoteRaw is Map) {
        final remote = SoccerPreferences.fromJson(
          Map<String, dynamic>.from(remoteRaw),
        );
        if (remote.updatedAtMs > _prefs.updatedAtMs) {
          _prefs = remote;
          await _persistLocal();
          notifyListeners();
        } else if (_prefs.updatedAtMs > remote.updatedAtMs) {
          unawaited(_pushRemote());
        }
      } else if (!_prefs.isEmpty) {
        unawaited(_pushRemote());
      }
    } catch (e) {
      debugPrint('⚠️ SoccerPreferences: no se pudo leer la nube: $e');
    }

    unawaited(syncAlerts(force: true));
  }

  Future<void> _persistLocal() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_localKey(uid), jsonEncode(_prefs.toJson()));
    } catch (_) {}
  }

  Future<void> _pushRemote() async {
    final uid = _uid;
    if (uid == null || !FirebaseService.isInitialized) return;
    try {
      await FirebaseService.userPrefsDoc(uid).set({
        'perfilFutbol': _prefs.toJson(),
        'futbolEquipoIds': _prefs.teamIds.toList(),
        'futbolPais': _prefs.country?.code,
        'actualizadoEn': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('⚠️ SoccerPreferences: error guardando en la nube: $e');
    }
  }

  // ── Mutaciones ────────────────────────────────────────────────────

  Future<void> _update(SoccerPreferences next, {bool resync = true}) async {
    _prefs = next.copyWith(updatedAtMs: DateTime.now().millisecondsSinceEpoch);
    notifyListeners();
    await _persistLocal();

    _pushDebounce?.cancel();
    _pushDebounce = Timer(const Duration(milliseconds: 700), () {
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
      if (permission != _permissionGranted ||
          events != _eventAlertsEnabled ||
          exact != _exactAlarmsOk) {
        _permissionGranted = permission;
        _eventAlertsEnabled = events;
        _exactAlarmsOk = exact;
        notifyListeners();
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
    if (_uid == null || _syncingAlerts) return _alerts.length;
    if (!force &&
        _lastAlertSync != null &&
        DateTime.now().difference(_lastAlertSync!) < const Duration(minutes: 8)) {
      return _alerts.length;
    }

    _syncingAlerts = true;
    notifyListeners();
    try {
      await refreshSystemStatus();
      _alerts = await MatchAlertService.sync(_prefs);
      _lastAlertSync = DateTime.now();
    } catch (e) {
      debugPrint('⚠️ SoccerPreferences.syncAlerts: $e');
    } finally {
      _syncingAlerts = false;
      notifyListeners();
    }
    return _alerts.length;
  }

  Future<void> sendPreview() => MatchAlertService.sendPreview(_prefs);

  // ── Cierre de sesión ──────────────────────────────────────────────

  Future<void> clearOnLogout() async {
    _pushDebounce?.cancel();
    _syncDebounce?.cancel();
    final uid = _uid;
    _uid = null;
    _loaded = false;
    _prefs = SoccerPreferences.empty;
    _alerts = const [];
    _lastAlertSync = null;
    SoccerCatalogService.clear();
    notifyListeners();
    await MatchAlertService.cancelAll(forgetShown: true);
    if (uid != null) {
      try {
        final sp = await SharedPreferences.getInstance();
        await sp.remove(_localKey(uid));
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _pushDebounce?.cancel();
    _syncDebounce?.cancel();
    super.dispose();
  }
}
