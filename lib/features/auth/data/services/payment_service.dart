import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:pivote/features/auth/data/models/subscription_plan.dart';

enum CheckoutLaunchMode {
  mercadoPagoCheckoutPro,
  mercadoPagoAliasRedirect,
  aliasCopiedOnly,
}

class CheckoutLaunchResult {
  final CheckoutLaunchMode mode;
  final String? checkoutId;
  final String? invitationCode;
  final String? errorMessage;

  const CheckoutLaunchResult({
    required this.mode,
    this.checkoutId,
    this.invitationCode,
    this.errorMessage,
  });

  bool get launchedExternally =>
      mode == CheckoutLaunchMode.mercadoPagoCheckoutPro ||
      mode == CheckoutLaunchMode.mercadoPagoAliasRedirect;
}

class PaymentStatusResult {
  final String status; // 'pending' | 'approved' | 'rejected'
  final String? invitationCode;

  const PaymentStatusResult({
    required this.status,
    this.invitationCode,
  });

  bool get isApproved => status == 'approved';
}

/// Servicio de checkout y redirección automática a Mercado Pago (`benjaferrer10`).
///
/// - Si `kPaymentApiUrl` está configurado (Cloudflare Worker de pagos + webhook MP),
///   genera una preferencia oficial de Mercado Pago Checkout Pro y redirige al link
///   de pago, habilitando verificación automática y envío del código al Gmail.
/// - Como respaldo inmediato, copia el alias `benjaferrer10` al portapapeles y
///   redirige automáticamente a la app o web de Mercado Pago.
class PaymentService {
  PaymentService._();

  /// Alias oficial de Mercado Pago para pagos de Pivote.
  static const String mercadoPagoAlias = 'benjaferrer10';

  /// Endpoint opcional del Cloudflare Worker (`--dart-define=PIVOTE_PAYMENT_API_URL=...`).
  static const String _configuredApiUrl = String.fromEnvironment(
    'PIVOTE_PAYMENT_API_URL',
    defaultValue: '',
  );

  static bool get hasBackendCheckout => _configuredApiUrl.trim().isNotEmpty;

  static Future<void> copyAlias() async {
    await Clipboard.setData(const ClipboardData(text: mercadoPagoAlias));
  }

  /// Inicia el pago del [plan] para [buyerEmail] y [cycle], redirigiendo a Mercado Pago.
  static Future<CheckoutLaunchResult> startMercadoPagoCheckout({
    required SubscriptionPlan plan,
    required BillingCycle cycle,
    required String buyerEmail,
    http.Client? client,
  }) async {
    final cleanEmail = buyerEmail.trim().toLowerCase();
    final amountArs = plan.priceFor(cycle);

    // Copiar siempre el alias `benjaferrer10` como facilidad inmediata
    try {
      await copyAlias();
    } catch (_) {}

    // 1. Si hay backend Checkout Pro configurado, crear preferencia oficial
    final apiBase = _configuredApiUrl.trim();
    if (apiBase.isNotEmpty) {
      final httpClient = client ?? http.Client();
      try {
        final uri = Uri.parse(
          '${apiBase.endsWith('/') ? apiBase.substring(0, apiBase.length - 1) : apiBase}/api/checkout/create',
        );
        final response = await httpClient
            .post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'planId': plan.id,
                'firestorePlan': plan.firestorePlan,
                'maxDevices': plan.maxDevices,
                'cycleId': cycle.id,
                'durationDays': cycle.days,
                'amountArs': amountArs,
                'buyerEmail': cleanEmail,
                'alias': mercadoPagoAlias,
              }),
            )
            .timeout(const Duration(seconds: 12));

        if (response.statusCode >= 200 && response.statusCode < 300) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final initPoint = data['initPoint']?.toString();
          final checkoutId = data['checkoutId']?.toString();

          if (initPoint != null && initPoint.isNotEmpty) {
            final launched = await _launchExternalUrl(initPoint);
            if (launched) {
              return CheckoutLaunchResult(
                mode: CheckoutLaunchMode.mercadoPagoCheckoutPro,
                checkoutId: checkoutId,
              );
            }
          }
        }
      } catch (e) {
        debugPrint('⚠️ PaymentService Checkout Pro fallback a alias: $e');
      } finally {
        if (client == null) httpClient.close();
      }
    }

    // 2. Redirección automática a la app o web de Mercado Pago con alias `benjaferrer10`
    final launched = await _openMercadoPagoAppOrWeb();
    return CheckoutLaunchResult(
      mode: launched
          ? CheckoutLaunchMode.mercadoPagoAliasRedirect
          : CheckoutLaunchMode.aliasCopiedOnly,
    );
  }

  /// Consulta al backend si el webhook ya confirmó el pago y emitió el código.
  static Future<PaymentStatusResult?> checkPaymentStatus({
    required String checkoutId,
    http.Client? client,
  }) async {
    final apiBase = _configuredApiUrl.trim();
    if (apiBase.isEmpty || checkoutId.trim().isEmpty) return null;

    final httpClient = client ?? http.Client();
    try {
      final base = apiBase.endsWith('/')
          ? apiBase.substring(0, apiBase.length - 1)
          : apiBase;
      final uri = Uri.parse(
        '$base/api/checkout/status?checkoutId=${Uri.encodeQueryComponent(checkoutId)}',
      );
      final response =
          await httpClient.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return PaymentStatusResult(
          status: (data['status'] ?? 'pending').toString(),
          invitationCode: data['invitationCode']?.toString(),
        );
      }
    } catch (e) {
      debugPrint('⚠️ PaymentService checkPaymentStatus: $e');
    } finally {
      if (client == null) httpClient.close();
    }
    return null;
  }

  static Future<bool> _openMercadoPagoAppOrWeb() async {
    const candidates = [
      'mercadopago://home',
      'https://www.mercadopago.com.ar/home',
    ];
    for (final raw in candidates) {
      if (await _launchExternalUrl(raw)) {
        return true;
      }
    }
    return false;
  }

  static Future<bool> _launchExternalUrl(String rawUrl) async {
    try {
      final uri = Uri.parse(rawUrl);
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
