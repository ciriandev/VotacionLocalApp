// Simula varios votantes conectándose a un Master.
//
// Útil para probar la app con un solo dispositivo:
//   dart run tool/votantes_demo.dart <ip-del-master> [nombre=opción ...]
//
// Ejemplo:
//   dart run tool/votantes_demo.dart 192.168.1.34 Ana=1 Luis=2 Marta=1 Javi
//
// La opción es el número (empezando en 1) de la opción a votar; si se omite,
// el votante se une pero no vota.
import 'dart:async';
import 'dart:io';

import 'package:votacionlocal/protocol/mensaje.dart';
import 'package:votacionlocal/services/socket_client.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      'Uso: dart run tool/votantes_demo.dart <ip> [nombre=opción ...]',
    );
    exit(64);
  }
  final host = args.first;
  final votantes = args.length > 1
      ? args.skip(1).toList()
      : ['Ana=1', 'Luis=2', 'Marta=1', 'Javi'];

  final terminados = <Future<void>>[];
  for (final v in votantes) {
    final partes = v.split('=');
    terminados.add(
      _votante(
        host,
        partes[0],
        partes.length > 1 ? int.parse(partes[1]) : null,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }
  await Future.wait(terminados);
}

Future<void> _votante(String host, String nombre, int? opcion) async {
  final cliente = SocketClient();
  await cliente.connect(host, nombre);
  await for (final m in cliente.mensajes) {
    switch (m.tipo) {
      case TipoMensaje.bienvenida:
        stdout.writeln('$nombre se ha unido a "${m.texto('titulo')}"');
        final opciones = m.listaTextos('opciones');
        if (opcion != null && !m.booleano('yaHaVotado')) {
          await Future<void>.delayed(const Duration(seconds: 2));
          cliente.sendVote(opciones[opcion - 1]);
        }
      case TipoMensaje.confirmacion:
        stdout.writeln('$nombre: ${m.texto('mensaje')}');
      case TipoMensaje.error:
        stdout.writeln('$nombre rechazado: ${m.texto('mensaje')}');
      case TipoMensaje.resultados:
        stdout.writeln('$nombre recibe resultados: ${m.recuento}');
        await cliente.disconnect();
      case TipoMensaje.fin:
        stdout.writeln('$nombre: el Master ha terminado');
    }
  }
}
