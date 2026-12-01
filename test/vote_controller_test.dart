import 'package:flutter_test/flutter_test.dart';
import 'package:votacionlocal/controllers/vote_controller.dart';

void main() {
  late VoteController controller;

  setUp(() {
    controller = VoteController()..iniciar('Cena', ['Pizza', 'Sushi', 'Tapas']);
  });

  group('iniciar', () {
    test('exige al menos dos opciones distintas', () {
      expect(
        () => VoteController().iniciar('X', ['A', ' a ', '']),
        throwsArgumentError,
      );
    });

    test('normaliza opciones y abre la votación', () {
      final c = VoteController()..iniciar('  ', [' A ', 'B', 'b', 'C']);
      expect(c.opciones, ['A', 'B', 'C']);
      expect(c.titulo, 'Votación');
      expect(c.fase, FaseVotacion.abierta);
      expect(c.getResults(), {'A': 0, 'B': 0, 'C': 0});
    });
  });

  group('unirse', () {
    test('rechaza nombres vacíos y duplicados conectados', () {
      expect(controller.unirse('   '), ResultadoUnion.nombreVacio);
      expect(controller.unirse('Ana'), ResultadoUnion.aceptado);
      expect(controller.unirse(' ana '), ResultadoUnion.nombreEnUso);
      expect(controller.conectados, 1);
    });

    test('permite reconectar con el mismo nombre tras desconectar', () {
      controller.unirse('Ana');
      controller.desconectar('Ana');
      expect(controller.conectados, 0);
      expect(controller.unirse('Ana'), ResultadoUnion.aceptado);
      expect(controller.conectados, 1);
      expect(controller.totalParticipantes, 1);
    });

    test('no admite participantes si la votación no está abierta', () {
      controller.cerrar();
      expect(controller.unirse('Ana'), ResultadoUnion.votacionNoAbierta);
    });
  });

  group('registerVote', () {
    setUp(() {
      controller
        ..unirse('Ana')
        ..unirse('Luis');
    });

    test('cuenta el voto y marca al participante', () {
      expect(controller.registerVote('Ana', 'Sushi'), ResultadoVoto.aceptado);
      expect(controller.getResults()['Sushi'], 1);
      expect(controller.totalVotos, 1);
      expect(controller.haVotado('Ana'), isTrue);
      expect(controller.haVotado('Luis'), isFalse);
    });

    test('impide votar dos veces, también tras reconectar', () {
      controller.registerVote('Ana', 'Sushi');
      expect(controller.registerVote('Ana', 'Pizza'), ResultadoVoto.yaHaVotado);

      controller.desconectar('Ana');
      controller.unirse('ANA');
      expect(controller.registerVote('ana', 'Pizza'), ResultadoVoto.yaHaVotado);
      expect(controller.totalVotos, 1);
    });

    test('rechaza opciones inválidas y desconocidos', () {
      expect(
        controller.registerVote('Ana', 'Paella'),
        ResultadoVoto.opcionInvalida,
      );
      expect(
        controller.registerVote('Eva', 'Pizza'),
        ResultadoVoto.participanteDesconocido,
      );
      expect(controller.haVotado('Ana'), isFalse);
    });

    test('rechaza votos con la votación cerrada', () {
      controller.cerrar();
      expect(
        controller.registerVote('Ana', 'Pizza'),
        ResultadoVoto.votacionNoAbierta,
      );
    });

    test('el voto es secreto: el participante no guarda su opción', () {
      controller.registerVote('Ana', 'Tapas');
      final ana = controller.participantes.firstWhere((p) => p.nombre == 'Ana');
      // Participante solo expone nombre, conectado y haVotado.
      expect(ana.haVotado, isTrue);
      expect(controller.getResults(), {'Pizza': 0, 'Sushi': 0, 'Tapas': 1});
    });
  });

  test('ganadoras detecta empates', () {
    controller
      ..unirse('Ana')
      ..unirse('Luis')
      ..unirse('Eva');
    expect(controller.ganadoras, isEmpty);
    controller
      ..registerVote('Ana', 'Pizza')
      ..registerVote('Luis', 'Sushi');
    expect(controller.ganadoras, ['Pizza', 'Sushi']);
    controller.registerVote('Eva', 'Sushi');
    expect(controller.ganadoras, ['Sushi']);
  });

  test('notifica a los oyentes en cada cambio', () {
    var avisos = 0;
    controller.addListener(() => avisos++);
    controller
      ..unirse('Ana')
      ..registerVote('Ana', 'Pizza')
      ..desconectar('Ana')
      ..cerrar()
      ..reiniciar();
    expect(avisos, 5);
    expect(controller.fase, FaseVotacion.preparando);
  });
}
