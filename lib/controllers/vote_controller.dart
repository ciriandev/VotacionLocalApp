import 'package:flutter/foundation.dart';

enum FaseVotacion { preparando, abierta, cerrada }

/// Participante de la votación visto desde el Master.
///
/// Solo guarda si ha votado, nunca qué ha votado: así el voto es secreto
/// incluso para quien organiza la votación.
class Participante {
  final String nombre;
  bool conectado;
  bool haVotado;

  Participante(this.nombre, {this.conectado = true, this.haVotado = false});
}

enum ResultadoUnion { aceptado, nombreVacio, nombreEnUso, votacionNoAbierta }

enum ResultadoVoto {
  aceptado,
  yaHaVotado,
  opcionInvalida,
  votacionNoAbierta,
  participanteDesconocido,
}

extension ResultadoVotoTexto on ResultadoVoto {
  String get mensaje => switch (this) {
    ResultadoVoto.aceptado => 'Voto registrado correctamente',
    ResultadoVoto.yaHaVotado => 'Ya has votado en esta votación',
    ResultadoVoto.opcionInvalida => 'La opción elegida no existe',
    ResultadoVoto.votacionNoAbierta => 'La votación no está abierta',
    ResultadoVoto.participanteDesconocido => 'Debes unirte antes de votar',
  };
}

extension ResultadoUnionTexto on ResultadoUnion {
  String get mensaje => switch (this) {
    ResultadoUnion.aceptado => 'Te has unido a la votación',
    ResultadoUnion.nombreVacio => 'El nombre no puede estar vacío',
    ResultadoUnion.nombreEnUso => 'Ya hay alguien conectado con ese nombre',
    ResultadoUnion.votacionNoAbierta => 'La votación no está abierta',
  };
}

/// Estado de una votación en el Master. No sabe nada de red: el servidor
/// traduce los mensajes en llamadas a este controlador.
class VoteController extends ChangeNotifier {
  static const int longitudMaximaNombre = 30;

  String _titulo = '';
  List<String> _opciones = [];
  Map<String, int> _recuento = {};
  final Map<String, Participante> _participantes = {};
  FaseVotacion _fase = FaseVotacion.preparando;

  String get titulo => _titulo;
  List<String> get opciones => List.unmodifiable(_opciones);
  FaseVotacion get fase => _fase;

  /// Participantes ordenados alfabéticamente.
  List<Participante> get participantes => _participantes.values.toList()
    ..sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));

  int get conectados => _participantes.values.where((p) => p.conectado).length;
  int get totalParticipantes => _participantes.length;
  int get totalVotos => _recuento.values.fold(0, (a, b) => a + b);

  /// Recuento por opción, en el orden en que se definieron.
  Map<String, int> getResults() => Map.unmodifiable(_recuento);

  /// Opciones con más votos (puede haber empate). Vacía si nadie ha votado.
  List<String> get ganadoras {
    if (totalVotos == 0) return const [];
    final maximo = _recuento.values.reduce((a, b) => a > b ? a : b);
    return [
      for (final e in _recuento.entries)
        if (e.value == maximo) e.key,
    ];
  }

  static String _clave(String nombre) => nombre.trim().toLowerCase();

  /// Normaliza las opciones: quita espacios y duplicados.
  static List<String> normalizarOpciones(Iterable<String> opciones) {
    final vistas = <String>{};
    return [
      for (final o in opciones.map((o) => o.trim()))
        if (o.isNotEmpty && vistas.add(o.toLowerCase())) o,
    ];
  }

  /// Abre una votación nueva. Requiere al menos dos opciones distintas.
  void iniciar(String titulo, List<String> opciones) {
    final limpias = normalizarOpciones(opciones);
    if (limpias.length < 2) {
      throw ArgumentError('Hacen falta al menos 2 opciones distintas');
    }
    _titulo = titulo.trim().isEmpty ? 'Votación' : titulo.trim();
    _opciones = limpias;
    _recuento = {for (final o in limpias) o: 0};
    _participantes.clear();
    _fase = FaseVotacion.abierta;
    notifyListeners();
  }

  /// Da de alta (o reconecta) a un participante.
  ///
  /// Si alguien se desconecta y vuelve con el mismo nombre, recupera su
  /// estado: si ya había votado, no puede volver a votar.
  ResultadoUnion unirse(String nombre) {
    if (_fase != FaseVotacion.abierta) return ResultadoUnion.votacionNoAbierta;
    final limpio = nombre.trim();
    if (limpio.isEmpty) return ResultadoUnion.nombreVacio;

    final existente = _participantes[_clave(limpio)];
    if (existente != null) {
      if (existente.conectado) return ResultadoUnion.nombreEnUso;
      existente.conectado = true;
    } else {
      final recortado = limpio.length > longitudMaximaNombre
          ? limpio.substring(0, longitudMaximaNombre)
          : limpio;
      _participantes[_clave(limpio)] = Participante(recortado);
    }
    notifyListeners();
    return ResultadoUnion.aceptado;
  }

  bool haVotado(String nombre) =>
      _participantes[_clave(nombre)]?.haVotado ?? false;

  void desconectar(String nombre) {
    final p = _participantes[_clave(nombre)];
    if (p == null || !p.conectado) return;
    p.conectado = false;
    notifyListeners();
  }

  /// Registra un voto si el participante existe, no ha votado y la opción es
  /// válida. Solo se incrementa el contador de la opción.
  ResultadoVoto registerVote(String nombre, String opcion) {
    if (_fase != FaseVotacion.abierta) return ResultadoVoto.votacionNoAbierta;
    final p = _participantes[_clave(nombre)];
    if (p == null) return ResultadoVoto.participanteDesconocido;
    if (p.haVotado) return ResultadoVoto.yaHaVotado;
    if (!_recuento.containsKey(opcion)) return ResultadoVoto.opcionInvalida;

    _recuento[opcion] = _recuento[opcion]! + 1;
    p.haVotado = true;
    notifyListeners();
    return ResultadoVoto.aceptado;
  }

  void cerrar() {
    if (_fase != FaseVotacion.abierta) return;
    _fase = FaseVotacion.cerrada;
    notifyListeners();
  }

  void reiniciar() {
    _titulo = '';
    _opciones = [];
    _recuento = {};
    _participantes.clear();
    _fase = FaseVotacion.preparando;
    notifyListeners();
  }
}
