import 'dart:async';
import 'dart:convert';

/// Puerto TCP en el que el Master acepta a los votantes.
const int kPuertoTcp = 4040;

/// Puerto UDP en el que el Master responde a las búsquedas en la red.
const int kPuertoDescubrimiento = 4041;

/// Petición que envía un Votante por broadcast para encontrar votaciones.
const String kPeticionDescubrimiento = 'VOTACION_LOCAL_DISCOVER_V1';

/// Tipos de mensaje del protocolo.
///
/// El protocolo es JSON delimitado por saltos de línea sobre TCP: cada línea
/// es un objeto con un campo `tipo` y sus datos.
abstract final class TipoMensaje {
  // Votante → Master
  static const unirse = 'unirse';
  static const voto = 'voto';

  // Master → Votante
  static const bienvenida = 'bienvenida';
  static const confirmacion = 'confirmacion';
  static const error = 'error';
  static const resultados = 'resultados';
  static const fin = 'fin';
}

class Mensaje {
  final String tipo;
  final Map<String, dynamic> datos;

  const Mensaje(this.tipo, [this.datos = const {}]);

  // ----- Votante → Master -----

  factory Mensaje.unirse(String nombre) =>
      Mensaje(TipoMensaje.unirse, {'nombre': nombre});

  /// El voto solo lleva la opción: el Master sabe quién lo envía por la
  /// conexión, pero nunca guarda la relación nombre → opción.
  factory Mensaje.voto(String opcion) =>
      Mensaje(TipoMensaje.voto, {'opcion': opcion});

  // ----- Master → Votante -----

  factory Mensaje.bienvenida({
    required String titulo,
    required List<String> opciones,
    required bool yaHaVotado,
  }) => Mensaje(TipoMensaje.bienvenida, {
    'titulo': titulo,
    'opciones': opciones,
    'yaHaVotado': yaHaVotado,
  });

  /// [codigo] identifica el resultado (p. ej. `yaHaVotado`) para que el
  /// Votante no dependa del texto, que es solo para mostrar.
  factory Mensaje.confirmacion({
    required bool ok,
    required String codigo,
    required String mensaje,
  }) => Mensaje(TipoMensaje.confirmacion, {
    'ok': ok,
    'codigo': codigo,
    'mensaje': mensaje,
  });

  factory Mensaje.error(String mensaje) =>
      Mensaje(TipoMensaje.error, {'mensaje': mensaje});

  factory Mensaje.resultados({
    required String titulo,
    required Map<String, int> recuento,
    required int participantes,
  }) => Mensaje(TipoMensaje.resultados, {
    'titulo': titulo,
    // Lista de pares para conservar el orden de las opciones.
    'recuento': [
      for (final e in recuento.entries) {'opcion': e.key, 'votos': e.value},
    ],
    'participantes': participantes,
  });

  factory Mensaje.fin() => const Mensaje(TipoMensaje.fin);

  // ----- Accesos tipados -----

  String texto(String clave) {
    final valor = datos[clave];
    if (valor is! String) {
      throw FormatException('Campo "$clave" ausente o no es texto');
    }
    return valor;
  }

  bool booleano(String clave) => datos[clave] == true;

  List<String> listaTextos(String clave) {
    final valor = datos[clave];
    if (valor is! List) {
      throw FormatException('Campo "$clave" ausente o no es una lista');
    }
    return valor.map((e) => e.toString()).toList();
  }

  /// Recuento de un mensaje de [TipoMensaje.resultados], en orden.
  Map<String, int> get recuento {
    final lista = datos['recuento'];
    if (lista is! List) throw const FormatException('Recuento inválido');
    return {
      for (final e in lista.cast<Map<String, dynamic>>())
        e['opcion'] as String: (e['votos'] as num).toInt(),
    };
  }

  // ----- Serialización -----

  String codificar() => jsonEncode({...datos, 'tipo': tipo});

  static Mensaje decodificar(String linea) {
    final json = jsonDecode(linea);
    if (json is! Map<String, dynamic> || json['tipo'] is! String) {
      throw FormatException('Mensaje sin tipo: $linea');
    }
    final datos = Map<String, dynamic>.of(json)..remove('tipo');
    return Mensaje(json['tipo'] as String, datos);
  }

  @override
  String toString() => 'Mensaje($tipo, $datos)';
}

/// Convierte el flujo de bytes de un socket en mensajes.
///
/// Usa [LineSplitter] para que no importe cómo TCP trocee los datos: un
/// paquete puede traer medio mensaje o varios a la vez. Las líneas que no se
/// pueden decodificar se descartan.
Stream<Mensaje> leerMensajes(Stream<List<int>> bytes) => utf8.decoder
    .bind(bytes)
    .transform(const LineSplitter())
    .where((linea) => linea.trim().isNotEmpty)
    .transform(
      StreamTransformer<String, Mensaje>.fromHandlers(
        handleData: (linea, sink) {
          try {
            sink.add(Mensaje.decodificar(linea));
          } on FormatException {
            // Línea corrupta o de otro programa: se ignora.
          }
        },
      ),
    );
