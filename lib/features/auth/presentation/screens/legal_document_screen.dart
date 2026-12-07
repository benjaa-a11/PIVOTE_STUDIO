import 'package:flutter/material.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/features/auth/presentation/widgets/auth_components.dart';

class LegalDocumentScreen extends StatelessWidget {
  final String title;
  final String updatedAt;
  final String intro;
  final List<LegalSectionData> sections;

  const LegalDocumentScreen({
    super.key,
    required this.title,
    required this.updatedAt,
    required this.intro,
    required this.sections,
  });

  static LegalDocumentScreen privacy() {
    return const LegalDocumentScreen(
      title: 'Política de Privacidad',
      updatedAt: '7 de diciembre de 2026',
      intro:
          'En Pivote respetamos tu privacidad. Esta política explica de forma clara qué datos tratamos, por qué lo hacemos y cómo los protegemos cuando usás la aplicación.',
      sections: [
        LegalSectionData(
          heading: '1. Responsable y contacto',
          body:
              'Pivote es la aplicación responsable del tratamiento de los datos descritos en este documento. Para consultas sobre privacidad o el uso de tus datos, podés escribirnos desde la sección de soporte dentro de la app.',
        ),
        LegalSectionData(
          heading: '2. Datos que recopilamos',
          body:
              'Recopilamos únicamente la información necesaria para crear y proteger tu cuenta y para brindarte el servicio:',
          bullets: [
            'Datos de cuenta: nombre, apellido, correo electrónico y contraseña. La contraseña se gestiona mediante Firebase Authentication y no se almacena en texto plano.',
            'Código de acceso: el código PVT-XXXX-XXXX-XXXX utilizado para registrar la cuenta y validar la invitación.',
            'Datos técnicos del dispositivo: identificador técnico vinculado a la cuenta, modelo, versión del sistema y de la app, necesarios para aplicar el límite de dispositivos y la seguridad de la sesión.',
            'Uso dentro de la app: favoritos, historial de visualización, preferencias de fútbol y notificaciones, para personalizar tu experiencia.',
            'Diagnóstico y notificaciones: registros de errores y, si lo autorizás, el token de notificaciones push para enviarte avisos de partidos y novedades.',
          ],
        ),
        LegalSectionData(
          heading: '3. Para qué usamos tus datos',
          bullets: [
            'Crear, autenticar y administrar tu cuenta.',
            'Validar códigos de acceso y controlar el estado de la suscripción (activa, pendiente, vencida o revocada).',
            'Aplicar el límite de dispositivos vinculados y proteger la seguridad de tu acceso.',
            'Guardar tus preferencias y mostrarte contenido, recordatorios y notificaciones relevantes.',
            'Mejorar el rendimiento, detectar errores y prevenir usos indebidos del servicio.',
          ],
        ),
        LegalSectionData(
          heading: '4. Base de tratamiento',
          body:
              'Tratamos tus datos para ejecutar el servicio que solicitás al crear una cuenta, para cumplir obligaciones legítimas de seguridad y, cuando corresponde, sobre la base de tu consentimiento (por ejemplo, notificaciones).',
        ),
        LegalSectionData(
          heading: '5. Almacenamiento y terceros',
          body:
              'Pivote utiliza servicios de Google Firebase (Authentication, Cloud Firestore y Cloud Messaging) para autenticación, almacenamiento de datos y envío de notificaciones. Estos proveedores procesan la información en nuestro nombre bajo sus propias medidas de seguridad. No vendemos ni alquilamos tus datos personales a terceros con fines comerciales.',
        ),
        LegalSectionData(
          heading: '6. Conservación',
          body:
              'Conservamos tus datos mientras tu cuenta permanezca activa o sea necesaria para prestarte el servicio. Si solicitás la eliminación de tu cuenta, borraremos o anonimizaremos tus datos personales, salvo aquellos que debamos conservar por motivos legales o de seguridad.',
        ),
        LegalSectionData(
          heading: '7. Seguridad',
          body:
              'Aplicamos medidas técnicas y organizativas razonables para proteger tu información: comunicaciones cifradas (TLS/HTTPS), contraseñas gestionadas por Firebase Authentication y reglas de acceso en la base de datos. Ningún sistema es completamente infalible, por eso también te recomendamos usar una contraseña segura y no compartirla.',
        ),
        LegalSectionData(
          heading: '8. Tus derechos',
          body:
              'Podés solicitar el acceso, la corrección o la eliminación de tus datos personales, así como retirar tu consentimiento para notificaciones desde los ajustes del dispositivo o de la app. Para ejercer estos derechos, contactanos por los canales de soporte disponibles en Pivote.',
        ),
        LegalSectionData(
          heading: '9. Menores de edad',
          body:
              'Pivote no está dirigido a menores de 13 años. Si tomamos conocimiento de que se registró un menor sin la autorización correspondiente, tomaremos medidas para eliminar la cuenta y sus datos asociados.',
        ),
        LegalSectionData(
          heading: '10. Cambios a esta política',
          body:
              'Podemos actualizar esta política cuando sea necesario. Publicaremos la versión vigente dentro de la app e indicaremos la fecha de última actualización. El uso continuado del servicio después de un cambio implica la aceptación de la política actualizada.',
        ),
      ],
    );
  }

  static LegalDocumentScreen terms() {
    return const LegalDocumentScreen(
      title: 'Términos de Servicio',
      updatedAt: '7 de diciembre de 2026',
      intro:
          'Estos términos regulan el uso de Pivote. Al crear una cuenta o usar la aplicación, aceptás las condiciones que se detallan a continuación.',
      sections: [
        LegalSectionData(
          heading: '1. Aceptación',
          body:
              'Al registrarte, iniciar sesión o utilizar Pivote, confirmás que leíste y aceptás estos Términos de Servicio y la Política de Privacidad. Si no estás de acuerdo, no debés usar la aplicación.',
        ),
        LegalSectionData(
          heading: '2. Cuenta y código de acceso',
          bullets: [
            'Para crear una cuenta necesitás un código de acceso válido con formato PVT-XXXX-XXXX-XXXX, provisto por un administrador autorizado.',
            'Debés proporcionar información veraz y mantenerla actualizada.',
            'Tu cuenta es personal e intransferible. Sos responsable de mantener la confidencialidad de tu contraseña y de toda actividad realizada desde tu cuenta.',
            'Está prohibido compartir, revender o ceder tu cuenta o tu código de acceso a terceros.',
          ],
        ),
        LegalSectionData(
          heading: '3. Acceso, vigencia y dispositivos',
          bullets: [
            'El acceso al servicio depende del estado de tu cuenta (pendiente, activa, vencida o revocada) y de la vigencia asignada por la administración.',
            'Cada cuenta puede tener un límite máximo de dispositivos vinculados. Superar ese límite o intentar eludirlo puede impedir el acceso.',
            'La administración puede aprobar, suspender o revocar el acceso ante incumplimientos, vencimientos o motivos de seguridad.',
          ],
        ),
        LegalSectionData(
          heading: '4. Uso permitido',
          body:
              'Pivote se ofrece para uso personal y privado. No está permitido:',
          bullets: [
            'Usar la app con fines ilegales, fraudulentos o no autorizados.',
            'Intentar vulnerar la seguridad, copiar, modificar, descompilar o realizar ingeniería inversa de la aplicación.',
            'Redistribuir, retransmitir o explotar comercialmente el contenido o el acceso al servicio.',
            'Interferir con el funcionamiento normal de la app, de los servidores o de otros usuarios.',
          ],
        ),
        LegalSectionData(
          heading: '5. Contenido y disponibilidad',
          body:
              'Pivote organiza y facilita el acceso a canales y contenidos. La disponibilidad, calidad y programación pueden variar por causas técnicas, de terceros o de conectividad. No garantizamos que el servicio esté libre de interrupciones o errores, aunque trabajamos para mantenerlo estable y seguro.',
        ),
        LegalSectionData(
          heading: '6. Notificaciones',
          body:
              'Si habilitás las notificaciones, Pivote podrá enviarte avisos relacionados con partidos y actividad de la app. Podés desactivarlas en cualquier momento desde la configuración de tu dispositivo o de la aplicación.',
        ),
        LegalSectionData(
          heading: '7. Suspensión y terminación',
          body:
              'Podemos suspender o cancelar el acceso, sin previo aviso, cuando se detecte un uso indebido, incumplimiento de estos términos, vencimiento de la cuenta o riesgo para la seguridad del servicio. También podés dejar de usar la app en cualquier momento.',
        ),
        LegalSectionData(
          heading: '8. Propiedad intelectual',
          body:
              'La marca, el diseño, el software y los elementos propios de Pivote pertenecen a sus respectivos titulares. Estos términos no te otorgan derechos de propiedad sobre la aplicación ni sobre su contenido, más allá del uso personal permitido.',
        ),
        LegalSectionData(
          heading: '9. Limitación de responsabilidad',
          body:
              'En la medida permitida por la ley aplicable, Pivote no será responsable por daños indirectos, pérdida de datos o interrupciones derivadas del uso o la imposibilidad de uso del servicio, ni por contenidos o servicios provistos por terceros.',
        ),
        LegalSectionData(
          heading: '10. Cambios y contacto',
          body:
              'Podemos actualizar estos términos para reflejar cambios en el servicio o en requisitos legales. La versión vigente estará disponible dentro de la app con su fecha de actualización. Si tenés dudas, contactanos por los canales de soporte de Pivote.',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AuthPalette.of(context);

    return AuthStageLayout(
      title: title,
      heroBack: true,
      onBack: () => Navigator.of(context).pop(),
      sheetChildren: [
        Padding(
          padding: const EdgeInsets.only(left: 6, right: 6, bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Última actualización: $updatedAt',
                style: AppFont.primary(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: palette.ink3,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                intro,
                style: AppFont.primary(
                  fontSize: 16,
                  height: 1.65,
                  fontWeight: FontWeight.w400,
                  color: palette.ink,
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < sections.length; i++) ...[
          _LegalBlock(section: sections[i], palette: palette),
          if (i < sections.length - 1) const SizedBox(height: 20),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 28),
          child: AuthMainBtn(
            label: 'Entendido',
            onTap: () => Navigator.of(context).pop(),
          ),
        ),
      ],
    );
  }
}

class LegalSectionData {
  final String heading;
  final String? body;
  final List<String> bullets;

  const LegalSectionData({
    required this.heading,
    this.body,
    this.bullets = const [],
  });
}

class _LegalBlock extends StatelessWidget {
  final LegalSectionData section;
  final AuthPalette palette;

  const _LegalBlock({required this.section, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            section.heading,
            style: AppFont.primary(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.15,
              color: palette.ink,
            ),
          ),
          if (section.body != null) ...[
            const SizedBox(height: 8),
            Text(
              section.body!,
              style: AppFont.primary(
                fontSize: 15.5,
                height: 1.65,
                fontWeight: FontWeight.w400,
                color: palette.ink2,
              ),
            ),
          ],
          if (section.bullets.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final bullet in section.bullets)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: palette.ink3,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        bullet,
                        style: AppFont.primary(
                          fontSize: 15.5,
                          height: 1.65,
                          fontWeight: FontWeight.w400,
                          color: palette.ink2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
