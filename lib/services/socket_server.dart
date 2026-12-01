import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import '../controllers/vote_controller.dart';
import '../protocol/mensaje.dart';

/// Servidor del Master: acepta votantes por TCP y responde a las búsquedas
/// por UDP broadcast para que lo encuentren en la red local.
class SocketServer {
  final VoteController voteController;
  final int puertoTcp;
  final int puertoDescubrimiento;
  final bool descubrimiento;

  /// Tiempo máximo que un cliente puede estar conectado sin identificarse.
  final Duration tiempoParaUnirse;

  ServerSocket? _server;
  RawDatagramSocket? _udp;
  final Map<Socket, String?> _clientes = {};

  SocketServer(
    this.voteController, {
    this.puertoTcp = kPuertoTcp,
    this.puertoDescubrimiento = kPuertoDescubrimiento,
    this.descubrimiento = true,
    this.tiempoParaUnirse = const Duration(seconds: 15),
  });

  bool get enMarcha => _server != null;

  /// Puerto TCP real (útil si se arrancó con puerto 0).
  int get puerto => _server?.port ?? puertoTcp;

  /// Puerto UDP real de descubrimiento, o null si no está activo.
  int? get puertoUdp => _udp?.port;

  Future<void> start() async {
    if (_server != null) return;
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, puertoTcp);
    _server!.listen(_atenderCliente);
    _log('Servidor TCP escuchando en el puerto $puerto');

    if (descubrimiento) {
      try {
        _udp = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          puertoDescubrimiento,
          reuseAddress: true,
        );
        _udp!.listen(_responderDescubrimiento);
        _log('Descubrimiento UDP en el puerto ${_udp!.port}');
      } on SocketException catch (e) {
        // Sin descubrimiento la app sigue funcionando con IP manual.
        _log('No se pudo activar el descubrimiento UDP: $e');
      }
    }
  }

  void _responderDescubrimiento(RawSocketEvent evento) {
    if (evento != RawSocketEvent.read) return;
    final datagrama = _udp?.receive();
    if (datagrama == null) return;
    if (utf8.decode(datagrama.data, allowMalformed: true).trim() !=
        kPeticionDescubrimiento) {
      return;
    }
    if (voteController.fase != FaseVotacion.abierta) return;

    final respuesta = jsonEncode({
      'app': 'votacionlocal',
      'titulo': voteController.titulo,
      'puerto': puerto,
      'participantes': voteController.conectados,
    });
    _udp?.send(utf8.encode(respuesta), datagrama.address, datagrama.port);
  }

  void _atenderCliente(Socket cliente) {
    _clientes[cliente] = null;
    _log('Cliente conectado: ${cliente.remoteAddress.address}');

    // Si no se identifica a tiempo, se libera la conexión.
    final temporizador = Timer(tiempoParaUnirse, () {
      if (_clientes.containsKey(cliente) && _clientes[cliente] == null) {
        _rechazar(cliente, 'Tiempo de espera agotado');
      }
    });

    leerMensajes(cliente).listen(
      (mensaje) => _procesar(cliente, mensaje),
      onError: (Object e) => _log('Error en cliente: $e'),
      onDone: () {
        temporizador.cancel();
        _quitarCliente(cliente);
      },
      cancelOnError: true,
    );
  }

  void _procesar(Socket cliente, Mensaje mensaje) {
    try {
      switch (mensaje.tipo) {
        case TipoMensaje.unirse:
          _procesarUnion(cliente, mensaje.texto('nombre'));
        case TipoMensaje.voto:
          _procesarVoto(cliente, mensaje.texto('opcion'));
        default:
          _log('Mensaje desconocido: $mensaje');
      }
    } on FormatException catch (e) {
      _enviar(cliente, Mensaje.error('Mensaje inválido: ${e.message}'));
    }
  }

  void _procesarUnion(Socket cliente, String nombre) {
    if (_clientes[cliente] != null) return; // ya estaba unido

    final resultado = voteController.unirse(nombre);
    if (resultado != ResultadoUnion.aceptado) {
      _rechazar(cliente, resultado.mensaje);
      return;
    }

    _clientes[cliente] = nombre.trim();
    _enviar(
      cliente,
      Mensaje.bienvenida(
        titulo: voteController.titulo,
        opciones: voteController.opciones,
        yaHaVotado: voteController.haVotado(nombre),
      ),
    );
  }

  void _procesarVoto(Socket cliente, String opcion) {
    final nombre = _clientes[cliente];
    final resultado = nombre == null
        ? ResultadoVoto.participanteDesconocido
        : voteController.registerVote(nombre, opcion);
    _enviar(
      cliente,
      Mensaje.confirmacion(
        ok: resultado == ResultadoVoto.aceptado,
        codigo: resultado.name,
        mensaje: resultado.mensaje,
      ),
    );
  }

  /// Envía un error y cierra la conexión de forma ordenada (tras vaciar el
  /// búfer, para que el votante llegue a leer el motivo).
  void _rechazar(Socket cliente, String motivo) {
    _clientes.remove(cliente);
    _enviar(cliente, Mensaje.error(motivo));
    cliente.close().catchError((_) => cliente);
  }

  void _quitarCliente(Socket cliente) {
    final nombre = _clientes.remove(cliente);
    if (nombre != null) voteController.desconectar(nombre);
    cliente.destroy();
  }

  /// Cierra la votación y envía los resultados a todos los conectados.
  void cerrarVotacion() {
    voteController.cerrar();
    final mensaje = Mensaje.resultados(
      titulo: voteController.titulo,
      recuento: voteController.getResults(),
      participantes: voteController.totalParticipantes,
    );
    for (final cliente in _clientes.keys.toList()) {
      if (_clientes[cliente] != null) _enviar(cliente, mensaje);
    }
  }

  void _enviar(Socket cliente, Mensaje mensaje) {
    try {
      cliente.write('${mensaje.codificar()}\n');
    } catch (e) {
      // El socket puede haberse cerrado entre medias.
      _log('No se pudo enviar a ${cliente.remoteAddress.address}: $e');
    }
  }

  /// Detiene el servidor avisando a los votantes conectados.
  Future<void> stop() async {
    final clientes = _clientes.keys.toList();
    _clientes.clear();
    for (final cliente in clientes) {
      _enviar(cliente, Mensaje.fin());
      try {
        await cliente.flush().timeout(const Duration(milliseconds: 300));
      } catch (_) {}
      cliente.destroy();
    }
    _udp?.close();
    _udp = null;
    await _server?.close();
    _server = null;
    _log('Servidor detenido');
  }

  void _log(String texto) => developer.log(texto, name: 'SocketServer');
}
