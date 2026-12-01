import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../protocol/mensaje.dart';

/// Votación abierta encontrada en la red.
class MasterEncontrado {
  final String host;
  final int puerto;
  final String titulo;
  final int participantes;

  const MasterEncontrado({
    required this.host,
    required this.puerto,
    required this.titulo,
    required this.participantes,
  });
}

/// Descubrimiento del Master por UDP broadcast.
///
/// El Votante envía [kPeticionDescubrimiento] a la dirección de broadcast y
/// cada Master con una votación abierta responde con su título y puerto.
class DiscoveryService {
  /// Busca votaciones durante [espera].
  ///
  /// [destinos] permite indicar direcciones concretas (por ejemplo en tests);
  /// por defecto se usa el broadcast general y el de cada red local.
  static Future<List<MasterEncontrado>> buscar({
    Duration espera = const Duration(seconds: 2),
    int puerto = kPuertoDescubrimiento,
    List<InternetAddress>? destinos,
  }) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    final encontrados = <String, MasterEncontrado>{};

    socket.listen((evento) {
      if (evento != RawSocketEvent.read) return;
      final datagrama = socket.receive();
      if (datagrama == null) return;
      try {
        final json = jsonDecode(utf8.decode(datagrama.data));
        if (json is! Map || json['app'] != 'votacionlocal') return;
        final host = datagrama.address.address;
        encontrados[host] = MasterEncontrado(
          host: host,
          puerto: (json['puerto'] as num).toInt(),
          titulo: json['titulo'] as String? ?? 'Votación',
          participantes: (json['participantes'] as num?)?.toInt() ?? 0,
        );
      } catch (_) {
        // Respuesta ajena a la app: se ignora.
      }
    });

    final direcciones = destinos ?? await _direccionesBroadcast();
    final peticion = utf8.encode(kPeticionDescubrimiento);
    void enviar() {
      for (final d in direcciones) {
        try {
          socket.send(peticion, d, puerto);
        } on SocketException {
          // Algunas interfaces no permiten broadcast; se prueba con el resto.
        }
      }
    }

    // Se repite la petición por si se pierde algún datagrama.
    enviar();
    final reintento = Timer(espera ~/ 3, enviar);
    await Future<void>.delayed(espera);
    reintento.cancel();
    socket.close();
    return encontrados.values.toList();
  }

  /// Broadcast general más el de cada red IPv4 privada (suponiendo /24, que
  /// es lo habitual en redes domésticas).
  static Future<List<InternetAddress>> _direccionesBroadcast() async {
    final direcciones = <String>{'255.255.255.255'};
    for (final ip in await ipsLocales()) {
      final partes = ip.split('.');
      direcciones.add('${partes[0]}.${partes[1]}.${partes[2]}.255');
    }
    return direcciones.map(InternetAddress.new).toList();
  }

  /// Direcciones IPv4 privadas de este dispositivo, la wifi primero.
  static Future<List<String>> ipsLocales() async {
    final List<NetworkInterface> interfaces;
    try {
      interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    } on SocketException {
      return const [];
    }
    final ips = <String>[];
    for (final interfaz in interfaces) {
      for (final dir in interfaz.addresses) {
        if (!dir.isLoopback && _esPrivada(dir.address)) {
          final esWifi = interfaz.name.toLowerCase().contains(
            RegExp('wlan|wi-?fi|en0'),
          );
          esWifi ? ips.insert(0, dir.address) : ips.add(dir.address);
        }
      }
    }
    return ips;
  }

  static bool _esPrivada(String ip) {
    final p = ip.split('.').map(int.parse).toList();
    return p[0] == 10 ||
        (p[0] == 172 && p[1] >= 16 && p[1] <= 31) ||
        (p[0] == 192 && p[1] == 168);
  }
}
