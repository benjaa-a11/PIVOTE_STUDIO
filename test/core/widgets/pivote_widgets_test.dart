import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/core/theme/app_theme.dart';
import 'package:pivote/core/widgets/pivote_widgets.dart';

Widget _testApp(Widget child) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(
      body: Center(child: child),
    ),
  );
}

void main() {
  group('Pivote core widgets', () {
    testWidgets('primary button invokes its callback', (tester) async {
      var taps = 0;

      await tester.pumpWidget(
        _testApp(
          PivotePrimaryButton(
            label: 'Continuar',
            onPressed: () => taps++,
          ),
        ),
      );

      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(taps, 1);
    });

    testWidgets('loading primary button is disabled', (tester) async {
      await tester.pumpWidget(
        _testApp(
          const PivotePrimaryButton(
            label: 'Guardando',
            onPressed: null,
            loading: true,
          ),
        ),
      );

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('card forwards taps', (tester) async {
      var taps = 0;

      await tester.pumpWidget(
        _testApp(
          PivoteCard(
            onTap: () => taps++,
            child: const Text('Contenido'),
          ),
        ),
      );

      await tester.tap(find.text('Contenido'));
      await tester.pumpAndSettle();

      expect(taps, 1);
    });

    testWidgets('error state exposes its retry action', (tester) async {
      var retries = 0;

      await tester.pumpWidget(
        _testApp(
          PivoteErrorState(
            title: 'No se pudo cargar',
            message: 'Comprobá tu conexión e intentá nuevamente.',
            onRetry: () => retries++,
          ),
        ),
      );

      expect(find.text('No se pudo cargar'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(retries, 1);
    });

    testWidgets('text field accepts input through its controller', (
      tester,
    ) async {
      final controller = TextEditingController();

      await tester.pumpWidget(
        _testApp(
          PivoteTextField(
            controller: controller,
            label: 'Buscar',
            hintText: 'Escribí un nombre',
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), 'Pivote');
      expect(controller.text, 'Pivote');

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  });
}
