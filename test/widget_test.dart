import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:votacionlocal/main.dart';

void main() {
  testWidgets('La pantalla inicial muestra los dos roles', (tester) async {
    await tester.pumpWidget(const VotacionApp());

    expect(find.text('Entrar como Master'), findsOneWidget);
    expect(find.text('Entrar como Votante'), findsOneWidget);
  });

  testWidgets('El Master no puede abrir la votación con menos de 2 opciones', (
    tester,
  ) async {
    await tester.pumpWidget(const VotacionApp());
    await tester.tap(find.text('Entrar como Master'));
    await tester.pumpAndSettle();

    FilledButton boton() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Abrir votación'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
    );

    expect(boton().onPressed, isNull);

    final campoOpcion = find.widgetWithText(TextField, 'Nueva opción');
    for (final opcion in ['Pizza', 'Sushi']) {
      await tester.enterText(campoOpcion, opcion);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
    }

    expect(find.text('Pizza'), findsOneWidget);
    expect(find.text('Sushi'), findsOneWidget);
    expect(boton().onPressed, isNotNull);
  });

  testWidgets('La pantalla del Votante se pinta en un móvil estrecho', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const VotacionApp());
    await tester.tap(find.text('Entrar como Votante'));
    // Sin pumpAndSettle: el indicador de búsqueda gira indefinidamente.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(tester.takeException(), isNull);
    expect(find.text('Tu nombre'), findsOneWidget);
    expect(find.text('Unirse'), findsOneWidget);
  });
}
