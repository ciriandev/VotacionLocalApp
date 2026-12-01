import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:votacionlocal/controllers/vote_controller.dart';
import 'package:votacionlocal/protocol/mensaje.dart';
import 'package:votacionlocal/services/discovery_service.dart';
import 'package:votacionlocal/services/socket_client.dart';
import 'package:votacionlocal/services/socket_server.dart';

/// Votante de prueba que guarda en cola los mensajes recibidos.
class _Votante {
  final cliente = SocketClient();
  final _cola = StreamController<Mensaje>();
  late final StreamIterator<Mensaje> _it = StreamIterator(_cola.stream);
  final cerrado = Completer<void>();

  Future<void> conectar(int puerto, String nombre) async {
    await cliente.connect('127.0.0.1', nombre, port: puerto);
    cliente.mensajes.listen(
      _cola.add,
      onDone: () {
        if (!cerrado.isCompleted) cerrado.complete();
      },
    );
  }

  Future<Mensaje> siguiente() async {
    final hay = await _it.moveNext().timeout(const Duration(seconds: 3));
    if (!hay) throw StateError('Conexión cerrada');
    return _it.current;
  }
}

void main() {
  group('Mensaje', () {
    test('codifica y decodifica ida y vuelta', () {
      final original = Mensaje.bienvenida(
        titulo: 'Cena',
        opciones: ['A', 'B'],
        yaHaVotado: false,
      );
      final copia = Mensaje.decodificar(original.codificar());
      expect(copia.tipo, TipoMensaje.bienvenida);
      expect(copia.texto('titulo'), 'Cena');
      expect(copia.listaTextos('opciones'), ['A', 'B']);
      expect(copia.booleano('yaHaVotado'), isFalse);
    });

    test('conserva el orden del recuento', () {
      final m = Mensaje.decodificar(
        Mensaje.resultados(
          titulo: 'X',
          recuento: {'Zeta': 2, 'Alfa': 1},
          participantes: 3,
        ).codificar(),
      );
      expect(m.recuento.keys, ['Zeta', 'Alfa']);
      expect(m.recuento['Zeta'], 2);
    });

    test('rechaza JSON sin tipo', () {
      expect(() => Mensaje.decodificar('{"a":1}'), throwsFormatException);
    });

    test('leerMensajes rearma mensajes troceados e ignora basura', () async {
      final a = Mensaje.voto('Pizza').codificar();
      final b = Mensaje.unirse('Ana').codificar();
      final texto = '$a\nbasura\n$b\n';
      final trozos = [
        utf8.encode(texto.substring(0, 5)),
        utf8.encode(texto.substring(5, 30)),
        utf8.encode(texto.substring(30)),
      ];
      final mensajes = await leerMensajes(Stream.fromIterable(trozos)).toList();
      expect(mensajes.map((m) => m.tipo), [
        TipoMensaje.voto,
        TipoMensaje.unirse,
      ]);
    });
  });

  group('Master y votantes por TCP', () {
    late VoteController controller;
    late SocketServer server;

    setUp(() async {
      controller = VoteController()..iniciar('Cena', ['Pizza', 'Sushi']);
      server = SocketServer(controller, puertoTcp: 0, puertoDescubrimiento: 0);
      await server.start();
    });

    tearDown(() => server.stop());

    test(
      'flujo completo: unirse, votar, rechazar duplicado y resultados',
      () async {
        final ana = _Votante();
        final luis = _Votante();
        await ana.conectar(server.puerto, 'Ana');
        await luis.conectar(server.puerto, 'Luis');

        final bienvenida = await ana.siguiente();
        expect(bienvenida.tipo, TipoMensaje.bienvenida);
        expect(bienvenida.listaTextos('opciones'), ['Pizza', 'Sushi']);
        expect(bienvenida.booleano('yaHaVotado'), isFalse);
        await luis.siguiente();
        expect(controller.conectados, 2);

        ana.cliente.sendVote('Sushi');
        final ok = await ana.siguiente();
        expect(ok.tipo, TipoMensaje.confirmacion);
        expect(ok.booleano('ok'), isTrue);

        ana.cliente.sendVote('Pizza');
        final duplicado = await ana.siguiente();
        expect(duplicado.booleano('ok'), isFalse);
        expect(duplicado.datos['codigo'], 'yaHaVotado');

        luis.cliente.sendVote('Sushi');
        expect((await luis.siguiente()).booleano('ok'), isTrue);
        expect(controller.totalVotos, 2);

        server.cerrarVotacion();
        for (final v in [ana, luis]) {
          final r = await v.siguiente();
          expect(r.tipo, TipoMensaje.resultados);
          expect(r.recuento, {'Pizza': 0, 'Sushi': 2});
        }
        await ana.cliente.disconnect();
        await luis.cliente.disconnect();
      },
    );

    test('rechaza un nombre ya conectado y cierra esa conexión', () async {
      final ana = _Votante();
      await ana.conectar(server.puerto, 'Ana');
      await ana.siguiente();

      final impostora = _Votante();
      await impostora.conectar(server.puerto, 'ana');
      final error = await impostora.siguiente();
      expect(error.tipo, TipoMensaje.error);
      await impostora.cerrado.future.timeout(const Duration(seconds: 3));
      expect(controller.conectados, 1);
      await ana.cliente.disconnect();
    });

    test(
      'detecta desconexiones y no deja votar de nuevo al reconectar',
      () async {
        final ana = _Votante();
        await ana.conectar(server.puerto, 'Ana');
        await ana.siguiente();
        ana.cliente.sendVote('Pizza');
        await ana.siguiente();

        await ana.cliente.disconnect();
        await _esperarHasta(() => controller.conectados == 0);

        final otraVez = _Votante();
        await otraVez.conectar(server.puerto, 'Ana');
        final bienvenida = await otraVez.siguiente();
        expect(bienvenida.booleano('yaHaVotado'), isTrue);
        await otraVez.cliente.disconnect();
      },
    );

    test('al detener el servidor los votantes reciben "fin"', () async {
      final ana = _Votante();
      await ana.conectar(server.puerto, 'Ana');
      await ana.siguiente();
      await server.stop();
      expect((await ana.siguiente()).tipo, TipoMensaje.fin);
      await ana.cerrado.future.timeout(const Duration(seconds: 3));
    });

    test('responde al descubrimiento por UDP', () async {
      final encontrados = await DiscoveryService.buscar(
        puerto: server.puertoUdp!,
        destinos: [InternetAddress.loopbackIPv4],
        espera: const Duration(milliseconds: 500),
      );
      expect(encontrados, hasLength(1));
      expect(encontrados.single.titulo, 'Cena');
      expect(encontrados.single.puerto, server.puerto);
    });
  });
}

Future<void> _esperarHasta(bool Function() condicion) async {
  final limite = DateTime.now().add(const Duration(seconds: 3));
  while (!condicion()) {
    if (DateTime.now().isAfter(limite)) fail('Condición no alcanzada');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
