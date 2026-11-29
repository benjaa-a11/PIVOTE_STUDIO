import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/auth/data/services/device_identity_service.dart';

void main() {
  group('DeviceIdentityService', () {
    test('buildDeviceId es determinista y no depende de sesiones previas', () {
      const source = 'samsung|samsung|SM-A546E|a54x|s5e8835|a54x|s5e8835';
      final id1 = DeviceIdentityService.buildDeviceId('and', source);
      final id2 = DeviceIdentityService.buildDeviceId('and', source);

      expect(id1, id2);
      expect(id1.startsWith('and_'), isTrue);
      expect(id1.length, 36);
    });

    test('isAuthorizedIn reconoce tanto el ID actual como legacyIds del mismo equipo',
        () {
      const identity = DeviceIdentity(
        id: 'and_nuevo_id_estable_123456789012',
        legacyIds: ['and_viejo_id_con_salt_12345678901'],
        label: 'Samsung Galaxy A54 (Android 14)',
        platform: 'android',
        model: 'Samsung SM-A546E',
        osVersion: 'Android 14',
      );

      expect(
        identity.isAuthorizedIn(['and_nuevo_id_estable_123456789012']),
        isTrue,
      );
      expect(
        identity.isAuthorizedIn(['and_viejo_id_con_salt_12345678901']),
        isTrue,
      );
      expect(
        identity.isAuthorizedIn(['and_otro_dispositivo_distinto_99999']),
        isFalse,
      );
    });
  });
}
