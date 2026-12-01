import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../protocol/mensaje.dart';
import '../services/discovery_service.dart';
import '../services/socket_client.dart';
import '../widgets/resultados_view.dart';

enum _Paso {
  conectar,
  conectando,
  votar,
  enviando,
  votado,
  resultados,
  desconectado,
}

class VoterScreen extends StatefulWidget {
  const VoterScreen({super.key});

  @override
  State<VoterScreen> createState() => _VoterScreenState();
}

class _VoterScreenState extends State<VoterScreen> {
  final SocketClient _cliente = SocketClient();
  final _nombreController = TextEditingController();
  final _ipController = TextEditingController();
  StreamSubscription<Mensaje>? _suscripcion;

  _Paso _paso = _Paso.conectar;
  bool _buscando = false;
  List<MasterEncontrado> _encontrados = [];

  // Conexión actual (para reintentar).
  String? _host;
  int _puerto = kPuertoTcp;

  String _titulo = '';
  List<String> _opciones = [];
  String? _seleccionada;
  String _motivoDesconexion = '';
  bool _terminadoPorMaster = false;

  // Resultados recibidos al cerrar.
  Map<String, int> _recuento = {};
  int _participantes = 0;

  @override
  void initState() {
    super.initState();
    _buscar();
  }

  @override
  void dispose() {
    _suscripcion?.cancel();
    _cliente.disconnect();
    _nombreController.dispose();
    _ipController.dispose();
    super.dispose();
  }

  void _mostrarMensaje(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _buscar() async {
    setState(() => _buscando = true);
    try {
      final encontrados = await DiscoveryService.buscar();
      if (mounted) setState(() => _encontrados = encontrados);
    } on SocketException catch (e) {
      _mostrarMensaje('No se pudo buscar en la red: ${e.message}');
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  void _conectarManual() {
    final texto = _ipController.text.trim();
    if (texto.isEmpty) {
      _mostrarMensaje('Escribe la IP que muestra el Master.');
      return;
    }
    // Admite "192.168.1.34" o "192.168.1.34:4040".
    final partes = texto.split(':');
    final puerto = partes.length > 1 ? int.tryParse(partes[1]) : kPuertoTcp;
    if (InternetAddress.tryParse(partes[0]) == null || puerto == null) {
      _mostrarMensaje('La IP no es válida. Ej: 192.168.1.34');
      return;
    }
    _conectar(partes[0], puerto);
  }

  Future<void> _conectar(String host, int puerto) async {
    _terminadoPorMaster = false;
    final nombre = _nombreController.text.trim();
    if (nombre.isEmpty) {
      _mostrarMensaje('Escribe tu nombre antes de unirte.');
      return;
    }
    FocusScope.of(context).unfocus();
    _host = host;
    _puerto = puerto;
    setState(() => _paso = _Paso.conectando);

    await _suscripcion?.cancel();
    try {
      await _cliente.connect(host, nombre, port: puerto);
    } on SocketException {
      _mostrarMensaje(
        'No se pudo conectar con $host. Comprueba que estáis '
        'en la misma wifi y que la votación sigue abierta.',
      );
      if (mounted) setState(() => _paso = _Paso.conectar);
      return;
    }
    _suscripcion = _cliente.mensajes.listen(_procesar, onDone: _alDesconectar);
  }

  void _procesar(Mensaje mensaje) {
    if (!mounted) return;
    try {
      switch (mensaje.tipo) {
        case TipoMensaje.bienvenida:
          setState(() {
            _titulo = mensaje.texto('titulo');
            _opciones = mensaje.listaTextos('opciones');
            _seleccionada = null;
            _paso = mensaje.booleano('yaHaVotado') ? _Paso.votado : _Paso.votar;
          });
        case TipoMensaje.confirmacion:
          final ok = mensaje.booleano('ok');
          final yaVotado = mensaje.datos['codigo'] == 'yaHaVotado';
          if (!ok) _mostrarMensaje(mensaje.texto('mensaje'));
          setState(() => _paso = ok || yaVotado ? _Paso.votado : _Paso.votar);
        case TipoMensaje.error:
          _motivoDesconexion = mensaje.texto('mensaje');
          _mostrarMensaje(_motivoDesconexion);
        case TipoMensaje.resultados:
          setState(() {
            _titulo = mensaje.texto('titulo');
            _recuento = mensaje.recuento;
            _participantes = (mensaje.datos['participantes'] as num).toInt();
            _paso = _Paso.resultados;
          });
        case TipoMensaje.fin:
          _motivoDesconexion = 'El Master ha terminado la votación.';
          _terminadoPorMaster = true;
      }
    } on FormatException {
      // Mensaje mal formado: se ignora.
    }
  }

  void _alDesconectar() {
    if (!mounted) return;
    setState(() {
      switch (_paso) {
        case _Paso.resultados:
          break; // Ya tenemos lo que necesitábamos.
        case _Paso.conectando:
          // Rechazado al unirse (nombre en uso, votación cerrada…).
          _motivoDesconexion = '';
          _paso = _Paso.conectar;
        default:
          if (_motivoDesconexion.isEmpty) {
            _motivoDesconexion = 'Se ha perdido la conexión con el Master.';
          }
          _paso = _Paso.desconectado;
      }
    });
  }

  Future<void> _reintentar() async {
    _motivoDesconexion = '';
    if (_host != null) await _conectar(_host!, _puerto);
  }

  Future<void> _volverAlInicio() async {
    await _suscripcion?.cancel();
    await _cliente.disconnect();
    setState(() {
      _motivoDesconexion = '';
      _paso = _Paso.conectar;
    });
    _buscar();
  }

  Future<void> _votar() async {
    final opcion = _seleccionada;
    if (opcion == null) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.how_to_vote_outlined),
        title: Text('¿Votar "$opcion"?'),
        content: const Text(
          'Tu voto es secreto y no se puede cambiar una vez enviado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Revisar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Votar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      _cliente.sendVote(opcion);
      setState(() => _paso = _Paso.enviando);
    } on SocketException {
      _alDesconectar();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _titulo.isEmpty || _paso == _Paso.conectar
              ? 'Unirse a una votación'
              : _titulo,
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: KeyedSubtree(
                key: ValueKey(_paso),
                child: switch (_paso) {
                  _Paso.conectar => _buildConectar(),
                  _Paso.conectando => const _Estado(
                    cargando: true,
                    titulo: 'Conectando…',
                  ),
                  _Paso.votar || _Paso.enviando => _buildVotar(),
                  _Paso.votado => const _Estado(
                    icono: Icons.verified_outlined,
                    titulo: 'Voto registrado',
                    texto:
                        'Tu voto es secreto. Los resultados aparecerán '
                        'aquí cuando el Master cierre la votación.',
                    cargando: true,
                  ),
                  _Paso.resultados => _buildResultados(),
                  _Paso.desconectado => _buildDesconectado(),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Conectar ----------

  Widget _buildConectar() {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _nombreController,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          textCapitalization: TextCapitalization.words,
          maxLength: 30,
          decoration: const InputDecoration(
            labelText: 'Tu nombre',
            helperText: 'El Master verá tu nombre, pero no lo que votas.',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'Votaciones en tu red',
                style: tema.textTheme.titleMedium,
              ),
            ),
            if (_buscando)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              IconButton(
                tooltip: 'Buscar de nuevo',
                onPressed: _buscar,
                icon: const Icon(Icons.refresh),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_encontrados.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(Icons.wifi_find, size: 40, color: esquema.outline),
                  const SizedBox(height: 8),
                  Text(
                    _buscando
                        ? 'Buscando votaciones abiertas…'
                        : 'No se ha encontrado ninguna votación. Comprueba '
                              'que estás en la misma wifi que el Master o '
                              'escribe su IP abajo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: esquema.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        for (final m in _encontrados)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: esquema.primaryContainer,
                  child: const Icon(Icons.how_to_vote),
                ),
                title: Text(m.titulo),
                subtitle: Text(
                  '${m.host} · ${m.participantes} '
                  '${m.participantes == 1 ? 'participante' : 'participantes'}',
                ),
                trailing: const Icon(Icons.login),
                onTap: () => _conectar(m.host, m.puerto),
              ),
            ),
          ),
        const SizedBox(height: 24),
        Text('O conéctate por IP', style: tema.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _ipController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onSubmitted: (_) => _conectarManual(),
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                decoration: const InputDecoration(
                  labelText: 'IP del Master',
                  hintText: '192.168.1.34',
                  prefixIcon: Icon(Icons.lan_outlined),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 56,
              child: FilledButton.tonal(
                onPressed: _conectarManual,
                child: const Text('Unirse'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------- Votar ----------

  Widget _buildVotar() {
    final esquema = Theme.of(context).colorScheme;
    final enviando = _paso == _Paso.enviando;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Elige una opción',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              for (final opcion in _opciones)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _TarjetaOpcion(
                    texto: opcion,
                    seleccionada: _seleccionada == opcion,
                    onTap: enviando
                        ? null
                        : () => setState(() => _seleccionada = opcion),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_outline, size: 16, color: esquema.outline),
                  const SizedBox(width: 4),
                  Text(
                    'Tu voto es anónimo',
                    style: TextStyle(color: esquema.outline),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _seleccionada == null || enviando ? null : _votar,
            icon: enviando
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send),
            label: const Text('Enviar voto'),
          ),
        ),
      ],
    );
  }

  // ---------- Resultados / desconexión ----------

  Widget _buildResultados() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ResultadosView(
          titulo: _titulo,
          recuento: _recuento,
          participantes: _participantes,
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.home_outlined),
          label: const Text('Volver al inicio'),
        ),
      ],
    );
  }

  Widget _buildDesconectado() {
    return _Estado(
      icono: Icons.wifi_off,
      titulo: 'Desconectado',
      texto: _terminadoPorMaster
          ? _motivoDesconexion
          : '$_motivoDesconexion\nSi la votación sigue abierta puedes volver '
                'a entrar con el mismo nombre; si ya votaste, tu voto se '
                'mantiene.',
      acciones: [
        if (!_terminadoPorMaster) ...[
          FilledButton.icon(
            onPressed: _reintentar,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
          const SizedBox(height: 8),
        ],
        TextButton(
          onPressed: _volverAlInicio,
          child: const Text('Buscar otra votación'),
        ),
      ],
    );
  }
}

class _TarjetaOpcion extends StatelessWidget {
  final String texto;
  final bool seleccionada;
  final VoidCallback? onTap;

  const _TarjetaOpcion({
    required this.texto,
    required this.seleccionada,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: seleccionada ? esquema.primaryContainer : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: seleccionada ? esquema.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: onTap,
        leading: Icon(
          seleccionada ? Icons.radio_button_checked : Icons.radio_button_off,
          color: seleccionada ? esquema.primary : esquema.outline,
        ),
        title: Text(
          texto,
          style: TextStyle(
            fontWeight: seleccionada ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

/// Pantalla de estado centrada (cargando, voto registrado, desconectado…).
class _Estado extends StatelessWidget {
  final IconData? icono;
  final String titulo;
  final String? texto;
  final bool cargando;
  final List<Widget> acciones;

  const _Estado({
    this.icono,
    required this.titulo,
    this.texto,
    this.cargando = false,
    this.acciones = const [],
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (icono != null)
              Icon(icono, size: 72, color: tema.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              titulo,
              textAlign: TextAlign.center,
              style: tema.textTheme.headlineSmall,
            ),
            if (texto != null) ...[
              const SizedBox(height: 8),
              Text(
                texto!,
                textAlign: TextAlign.center,
                style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
              ),
            ],
            if (cargando) ...[
              const SizedBox(height: 24),
              const Center(child: CircularProgressIndicator()),
            ],
            if (acciones.isNotEmpty) const SizedBox(height: 24),
            ...acciones,
          ],
        ),
      ),
    );
  }
}
