import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:pivote/firebase_options.dart';

class FirebaseService {
  static FirebaseFirestore? _firestore;
  static bool _isInitialized = false;
  static String? _initializationError;

  static bool _looksMisconfigured(FirebaseOptions options) {
    // Common placeholder used in this repo: "...:dummy"
    return options.appId.contains(':dummy');
  }

  /// Initialize Firebase with proper error handling
  static Future<void> initialize() async {
    // Avoid re-initialization
    if (_isInitialized) {
      debugPrint('✅ Firebase already initialized');
      return;
    }

    try {
      // En Web no se debe acceder a Firebase.apps antes de Firebase.initializeApp()
      // porque firebase_core_web inyecta el script JS recién dentro de initializeApp(),
      // y acceder antes lanza "Null check operator used on a null value".
      if (!kIsWeb && Firebase.apps.isNotEmpty) {
        debugPrint('✅ Firebase app already exists');
        _firestore = FirebaseFirestore.instance;
        _isInitialized = true;
        return;
      }

      debugPrint('🔵 Initializing Firebase...');

      // Initialize Firebase with platform-specific options
      final options = DefaultFirebaseOptions.currentPlatform;

      if (_looksMisconfigured(options)) {
        if (kIsWeb) {
          debugPrint(
            '⚠️ Firebase Web tiene un appId placeholder (${options.appId}). '
            'Inicializando igualmente con projectId=${options.projectId}. '
            'Se recomienda ejecutar "flutterfire configure" para registrar la app web.',
          );
        } else {
          throw StateError(
            'Firebase no está configurado correctamente para esta plataforma '
            '(appId placeholder). Ejecuta "flutterfire configure" y vuelve a compilar.',
          );
        }
      }

      await Firebase.initializeApp(options: options);

      _firestore = FirebaseFirestore.instance;

      // Enable offline persistence with generous cache for instant cold start
      if (!kIsWeb) {
        try {
          _firestore!.settings = const Settings(
            persistenceEnabled: true,
            cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
          );
          debugPrint('✅ Firestore offline persistence enabled');
        } catch (e) {
          debugPrint('⚠️ Could not enable offline persistence: $e');
        }
      }

      _isInitialized = true;
      _initializationError = null;

      // Endurecimiento (ETAPA 5): activar Firebase App Check en segundo plano
      // para no bloquear el primer frame de la app (Play Integrity puede tardar 1.5-4s)
      unawaited(_activateAppCheck());

      debugPrint('✅ Firebase initialized successfully');
      debugPrint(
          '   - Project ID: ${DefaultFirebaseOptions.currentPlatform.projectId}');
      debugPrint(
          '   - App ID: ${DefaultFirebaseOptions.currentPlatform.appId}');
    } catch (e, stackTrace) {
      _isInitialized = false;
      _initializationError = e.toString();

      debugPrint('❌ Error initializing Firebase: $e');
      debugPrint('Stack trace: $stackTrace');

      if (kDebugMode) {
        debugPrint('⚠️ App will continue with limited functionality');
      }

      // Don't throw - allow app to continue without Firebase
      // This is useful for development or when Firebase is temporarily unavailable
    }
  }

  /// Check if Firebase is initialized
  static bool get isInitialized => _isInitialized;

  /// Get initialization error if any
  static String? get initializationError => _initializationError;

  /// Get Firestore instance (throws if not initialized)
  static FirebaseFirestore get firestore {
    if (!_isInitialized || _firestore == null) {
      throw Exception(
        'FirebaseService not initialized. Call initialize() first. '
        'Error: ${_initializationError ?? "Unknown"}',
      );
    }
    return _firestore!;
  }

  /// Get Firestore instance safely (returns null if not initialized)
  static FirebaseFirestore? get firestoreSafe {
    return _isInitialized ? _firestore : null;
  }

  // ============================================
  // COLLECTION REFERENCES
  // ============================================

  /// Users access-control collection reference (`users/{uid}`)
  static CollectionReference<Map<String, dynamic>> get usersCollection {
    return firestore.collection('users');
  }

  /// Invitation codes collection reference (`invitaciones/{codigo}`)
  static CollectionReference<Map<String, dynamic>> get invitacionesCollection {
    return firestore.collection('invitaciones');
  }

  /// Persistent UX preferences document (`users/{uid}/datos/preferencias`)
  static DocumentReference<Map<String, dynamic>> userPrefsDoc(String uid) {
    return usersCollection.doc(uid).collection('datos').doc('preferencias');
  }

  /// Persistent user avatar document (`users/{uid}/datos/avatar`)
  static DocumentReference<Map<String, dynamic>> userAvatarDoc(String uid) {
    return usersCollection.doc(uid).collection('datos').doc('avatar');
  }

  /// Protected app runtime configuration (`config/app`, readable only by active users/admin)
  static DocumentReference<Map<String, dynamic>> get appConfigDoc {
    return firestore.collection('config').doc('app');
  }

  static Future<void> _activateAppCheck() async {
    if (kIsWeb) return;
    try {
      await FirebaseAppCheck.instance.activate(
        androidProvider: kReleaseMode
            ? AndroidProvider.playIntegrity
            : AndroidProvider.debug,
        appleProvider: kReleaseMode
            ? AppleProvider.appAttest
            : AppleProvider.debug,
      );
      debugPrint(
        '🛡️ Firebase App Check activado (${kReleaseMode ? 'Play Integrity / App Attest' : 'Debug Provider'})',
      );
    } catch (e) {
      debugPrint('⚠️ No se pudo activar Firebase App Check: $e');
    }
  }

  /// Channels collection reference
  static CollectionReference get channelsCollection {
    return firestore.collection('channels');
  }

  /// Radios collection reference
  static CollectionReference get radiosCollection {
    return firestore.collection('radio');
  }

  /// Matches collection reference (agenda)
  static CollectionReference get matchesCollection {
    return firestore.collection('agenda');
  }

  /// Teams collection reference
  static CollectionReference get teamsCollection {
    return firestore.collection('teams');
  }

  /// Tournaments collection reference
  static CollectionReference get tournamentsCollection {
    return firestore.collection('tournaments');
  }

  /// Profile data collection reference
  static CollectionReference get profileCollection {
    return firestore.collection('profile');
  }

  // ============================================
  // HELPER METHODS
  // ============================================

  /// Fetch profile configuration (urls, etc)
  static Future<Map<String, dynamic>> getProfileData() async {
    try {
      if (!_isInitialized) {
        debugPrint('⚠️ Firebase not initialized, cannot fetch profile data');
        return {};
      }

      final doc = await profileCollection.doc('data').get();
      if (doc.exists && doc.data() != null) {
        return doc.data() as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('❌ Error fetching profile data: $e');
    }
    return {};
  }

  /// Check if a document exists
  static Future<bool> documentExists(String collection, String docId) async {
    try {
      if (!_isInitialized) return false;

      final doc = await firestore.collection(collection).doc(docId).get();
      return doc.exists;
    } catch (e) {
      debugPrint('❌ Error checking document existence: $e');
      return false;
    }
  }

  /// Batch write helper
  static WriteBatch batch() {
    return firestore.batch();
  }

  /// Transaction helper
  static Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    return await firestore.runTransaction(
      transactionHandler,
      timeout: timeout,
    );
  }

  /// Clear all local cache (useful for logout)
  static Future<void> clearCache() async {
    try {
      if (!_isInitialized || kIsWeb) return;

      debugPrint('🔵 Clearing Firestore cache...');
      await _firestore!.clearPersistence();
      debugPrint('✅ Firestore cache cleared');
    } catch (e) {
      debugPrint('⚠️ Error clearing Firestore cache: $e');
    }
  }

  /// Terminate Firebase (useful for testing)
  static Future<void> terminate() async {
    try {
      if (!_isInitialized) return;

      debugPrint('🔵 Terminating Firebase...');
      await _firestore!.terminate();
      _isInitialized = false;
      _firestore = null;
      debugPrint('✅ Firebase terminated');
    } catch (e) {
      debugPrint('⚠️ Error terminating Firebase: $e');
    }
  }
}
