import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import '../protocol/mensaje.dart';

/// Cliente del Votante: mantiene la conexión TCP con el Master.
///
/// Los mensajes recibidos se publican en [mensajes]. Cuando la conexión se
/// cierra (por el Master, por la red o por [disconnect]) el flujo termina.
class SocketClient {
  Socket? _socket;
  StreamController<Mensaje>? _mensajes;

  bool get conectado => _socket != null;

  Stream<Mensaje> get mensajes =>
      _mensajes?.stream ?? const Stream<Mensaje>.empty();

  /// Conecta con el Master y envía el nombre del votante.
  ///
  /// Lanza [SocketException] si no se puede conectar en [timeout].
  Future<void> connect(
    String host,
    String nombre, {
    int port = kPuertoTcp,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    await disconnect();
    final socket = await Socket.connect(host, port, timeout: timeout);
    socket.setOption(SocketOption.tcpNoDelay, true);
    _socket = socket;
    // Sin broadcast: guarda los mensajes hasta que la UI se suscriba.
    final controlador = StreamController<Mensaje>();
    _mensajes = controlador;

    leerMensajes(socket).listen(
      controlador.add,
      onError: (Object e) => developer.log('Error: $e', name: 'SocketClient'),
      onDone: () {
        if (identical(_socket, socket)) _socket = null;
        socket.destroy();
        controlador.close();
      },
      cancelOnError: true,
    );

    _enviar(Mensaje.unirse(nombre));
  }

  void sendVote(String opcion) => _enviar(Mensaje.voto(opcion));

  void _enviar(Mensaje mensaje) {
    final socket = _socket;
    if (socket == null) throw const SocketException('No hay conexión activa');
    socket.write('${mensaje.codificar()}\n');
  }

  Future<void> disconnect() async {
    final socket = _socket;
    _socket = null;
    socket?.destroy();
    // No se espera a close(): si nadie escucha, nunca terminaría.
    unawaited(_mensajes?.close());
    _mensajes = null;
  }
}
