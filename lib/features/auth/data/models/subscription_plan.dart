/// Ciclos de suscripción disponibles en Pivote 5.0.
enum BillingCycle {
  monthly(
    id: 'monthly',
    label: 'Mensual',
    durationLabel: '30 días',
    days: 30,
    badge: null,
  ),
  quarterly(
    id: 'quarterly',
    label: '3 meses',
    durationLabel: '90 días',
    days: 90,
    badge: '10% OFF',
  ),
  annual(
    id: 'annual',
    label: 'Anual',
    durationLabel: '365 días',
    days: 365,
    badge: '2 meses gratis',
  );

  final String id;
  final String label;
  final String durationLabel;
  final int days;
  final String? badge;

  const BillingCycle({
    required this.id,
    required this.label,
    required this.durationLabel,
    required this.days,
    required this.badge,
  });
}

/// Plan de acceso a Pivote 5.0 con precios en ARS y contrato de dispositivos.
class SubscriptionPlan {
  final String id;
  final String firestorePlan;
  final String name;
  final String tagline;
  final String? badge;
  final bool isFeatured;
  final int maxDevices;
  final int monthlyPriceArs;
  final int quarterlyPriceArs;
  final int annualPriceArs;
  final List<String> features;

  const SubscriptionPlan({
    required this.id,
    required this.firestorePlan,
    required this.name,
    required this.tagline,
    this.badge,
    this.isFeatured = false,
    required this.maxDevices,
    required this.monthlyPriceArs,
    required this.quarterlyPriceArs,
    required this.annualPriceArs,
    required this.features,
  });

  int priceFor(BillingCycle cycle) {
    switch (cycle) {
      case BillingCycle.monthly:
        return monthlyPriceArs;
      case BillingCycle.quarterly:
        return quarterlyPriceArs;
      case BillingCycle.annual:
        return annualPriceArs;
    }
  }

  String formattedPriceFor(BillingCycle cycle) => _formatArs(priceFor(cycle));

  String periodSuffixFor(BillingCycle cycle) {
    switch (cycle) {
      case BillingCycle.monthly:
        return '/ mes';
      case BillingCycle.quarterly:
        return '/ 3 meses';
      case BillingCycle.annual:
        return '/ año';
    }
  }

  String savingsCaptionFor(BillingCycle cycle) {
    switch (cycle) {
      case BillingCycle.monthly:
        final perDay = (monthlyPriceArs / 30).round();
        return 'Equivale a ${_formatArs(perDay)} por día';
      case BillingCycle.quarterly:
        final perMonth = (quarterlyPriceArs / 3).round();
        final saved = (monthlyPriceArs * 3) - quarterlyPriceArs;
        return 'Equivale a ${_formatArs(perMonth)} por mes · Ahorrás ${_formatArs(saved)}';
      case BillingCycle.annual:
        final perMonth = (annualPriceArs / 12).round();
        final saved = (monthlyPriceArs * 12) - annualPriceArs;
        return 'Equivale a ${_formatArs(perMonth)} por mes · Ahorrás ${_formatArs(saved)}';
    }
  }

  static String _formatArs(int amount) {
    final str = amount.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < str.length; i++) {
      final posFromEnd = str.length - i;
      buffer.write(str[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('.');
      }
    }
    return '\$$buffer';
  }

  static const List<SubscriptionPlan> all = [
    SubscriptionPlan(
      id: 'basico',
      firestorePlan: 'standard',
      name: 'Básico',
      tagline: 'Para empezar a mirar sin gastar de más',
      maxDevices: 1,
      monthlyPriceArs: 3990,
      quarterlyPriceArs: 10770,
      annualPriceArs: 39900,
      features: [
        'Canales argentinos y latinoamericanos estables',
        'Radios en vivo para escuchar todo el día',
        'Todas las configuraciones y preferencias guardadas',
        'Calidad y seguridad profesional',
        '1 dispositivo',
      ],
    ),
    SubscriptionPlan(
      id: 'futbol',
      firestorePlan: 'standard',
      name: 'Fútbol',
      tagline: 'Para no perderte ningún partido',
      badge: 'Más elegido',
      isFeatured: true,
      maxDevices: 2,
      monthlyPriceArs: 6990,
      quarterlyPriceArs: 18870,
      annualPriceArs: 69900,
      features: [
        'Todo lo del plan Básico',
        'Packs de fútbol completos',
        'Agenda de partidos y datos en vivo',
        'Elegí tu club favorito y seguí equipos y ligas',
        'Calidad estable en cada partido',
        '2 dispositivos',
      ],
    ),
    SubscriptionPlan(
      id: 'premium',
      firestorePlan: 'vip',
      name: 'Premium',
      tagline: 'Lo mejor de Pivote, sin dejar nada afuera',
      badge: 'Todo incluido',
      maxDevices: 3,
      monthlyPriceArs: 9990,
      quarterlyPriceArs: 26970,
      annualPriceArs: 99900,
      features: [
        'Todo lo del plan Fútbol',
        'Canales exclusivos',
        'Canales internacionales',
        'Acceso anticipado a nuevos canales y servidores para eventos',
        '3 dispositivos',
        'Soporte prioritario',
      ],
    ),
  ];
}
