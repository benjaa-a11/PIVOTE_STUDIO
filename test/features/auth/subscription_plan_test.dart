import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/auth/data/models/subscription_plan.dart';
import 'package:pivote/features/auth/data/services/payment_service.dart';

void main() {
  group('SubscriptionPlan y BillingCycle', () {
    test('contiene los 3 planes con precios y dispositivos correctos', () {
      expect(SubscriptionPlan.all.length, 3);

      final basico = SubscriptionPlan.all[0];
      final futbol = SubscriptionPlan.all[1];
      final premium = SubscriptionPlan.all[2];

      expect(basico.id, 'basico');
      expect(basico.maxDevices, 1);
      expect(basico.priceFor(BillingCycle.monthly), 3990);
      expect(basico.priceFor(BillingCycle.annual), 39900);
      expect(basico.formattedPriceFor(BillingCycle.monthly), '\$3.990');

      expect(futbol.id, 'futbol');
      expect(futbol.isFeatured, isTrue);
      expect(futbol.maxDevices, 2);
      expect(futbol.priceFor(BillingCycle.monthly), 6990);
      expect(futbol.priceFor(BillingCycle.annual), 69900);

      expect(premium.id, 'premium');
      expect(premium.maxDevices, 3);
      expect(premium.firestorePlan, 'vip');
      expect(premium.priceFor(BillingCycle.monthly), 9990);
      expect(premium.priceFor(BillingCycle.annual), 99900);
    });

    test('duraciones de ciclo corresponden a 30, 90 y 365 días', () {
      expect(BillingCycle.monthly.days, 30);
      expect(BillingCycle.quarterly.days, 90);
      expect(BillingCycle.annual.days, 365);
    });

    test('alias oficial de Mercado Pago es benjaferrer10', () {
      expect(PaymentService.mercadoPagoAlias, 'benjaferrer10');
    });
  });
}
