import 'dart:io';

import 'package:flutter/material.dart';

import '../controllers/vote_controller.dart';
import '../services/discovery_service.dart';
import '../services/socket_server.dart';
import '../widgets/resultados_view.dart';

class MasterScreen extends StatefulWidget {
  const MasterScreen({super.key});

  @override
  State<MasterScreen> createState() => _MasterScreenState();
}

class _MasterScreenState extends State<MasterScreen> {
  final VoteController _controller = VoteController();
  late final SocketServer _server = SocketServer(_controller);

  final _tituloController = TextEditingController();
  final _opcionController = TextEditingController();
  final _opcionFocus = FocusNode();
  final List<String> _opciones = [];

  List<String> _ips = [];
  bool _arrancando = false;

  @override
  void dispose() {
    _server.stop();
    _controller.dispose();
    _tituloController.dispose();
    _opcionController.dispose();
    _opcionFocus.dispose();
    super.dispose();
  }

  void _mostrarMensaje(String texto) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  void _anadirOpcion() {
    final texto = _opcionController.text.trim();
    if (texto.isEmpty) return;
    if (_opciones.any((o) => o.toLowerCase() == texto.toLowerCase())) {
      _mostrarMensaje('Esa opción ya está en la lista.');
      return;
    }
    setState(() => _opciones.add(texto));
    _opcionController.clear();
    _opcionFocus.requestFocus();
  }

  Future<void> _abrirVotacion() async {
    if (_opciones.length < 2) {
      _mostrarMensaje('Añade al menos 2 opciones.');
      return;
    }
    setState(() => _arrancando = true);
    try {
      _controller.iniciar(_tituloController.text, _opciones);
      await _server.start();
      _ips = await DiscoveryService.ipsLocales();
    } on SocketException catch (e) {
      _controller.reiniciar();
      _mostrarMensaje(
        'No se pudo abrir el servidor: ${e.message}. '
        '¿Hay otra votación abierta en este dispositivo?',
      );
    } finally {
      if (mounted) setState(() => _arrancando = false);
    }
  }

  Future<void> _cerrarVotacion() async {
    final pendientes = _controller.totalParticipantes - _controller.totalVotos;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: const Text('¿Cerrar la votación?'),
        content: Text(
          pendientes > 0
              ? '${pendientes == 1 ? 'Falta 1 participante' : 'Faltan $pendientes participantes'} '
                    'por votar. Si cierras ahora ya no podrán hacerlo.'
              : 'Se enviarán los resultados a todos los votantes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar y ver resultados'),
          ),
        ],
      ),
    );
    if (confirmar == true) _server.cerrarVotacion();
  }

  Future<void> _nuevaVotacion() async {
    await _server.stop();
    _controller.reiniciar();
  }

  Future<bool> _confirmarSalida() async {
    if (_controller.fase != FaseVotacion.abierta) return true;
    final salir = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Salir de la votación?'),
        content: const Text(
          'La votación sigue abierta. Si sales se desconectará a todos '
          'los votantes y se perderán los votos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Seguir'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    return salir == true;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final fase = _controller.fase;
        return PopScope(
          canPop: fase != FaseVotacion.abierta,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final navigator = Navigator.of(context);
            if (await _confirmarSalida()) navigator.pop();
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(switch (fase) {
                FaseVotacion.preparando => 'Nueva votación',
                FaseVotacion.abierta => 'Votación abierta',
                FaseVotacion.cerrada => 'Resultados',
              }),
            ),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: switch (fase) {
                    FaseVotacion.preparando => _buildPreparacion(),
                    FaseVotacion.abierta => _buildAbierta(),
                    FaseVotacion.cerrada => _buildResultados(),
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------- Preparación ----------

  Widget _buildPreparacion() {
    final esquema = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _tituloController,
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Pregunta o título',
                  hintText: 'Ej: ¿Dónde cenamos el viernes?',
                  prefixIcon: Icon(Icons.title),
                ),
              ),
              const SizedBox(height: 24),
              Text('Opciones', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              TextField(
                controller: _opcionController,
                focusNode: _opcionFocus,
                onTapOutside: (_) =>
                    FocusManager.instance.primaryFocus?.unfocus(),
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _anadirOpcion(),
                decoration: InputDecoration(
                  labelText: 'Nueva opción',
                  prefixIcon: const Icon(Icons.add_circle_outline),
                  suffixIcon: IconButton(
                    tooltip: 'Añadir opción',
                    icon: const Icon(Icons.add),
                    onPressed: _anadirOpcion,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_opciones.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Añade al menos dos opciones para poder abrir la votación.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: esquema.onSurfaceVariant),
                  ),
                ),
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorder: (desde, hasta) => setState(() {
                  if (hasta > desde) hasta--;
                  _opciones.insert(hasta, _opciones.removeAt(desde));
                }),
                children: [
                  for (final (i, opcion) in _opciones.indexed)
                    Padding(
                      key: ValueKey(opcion),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: ReorderableDragStartListener(
                            index: i,
                            child: CircleAvatar(
                              backgroundColor: esquema.secondaryContainer,
                              child: Text('${i + 1}'),
                            ),
                          ),
                          title: Text(opcion),
                          trailing: IconButton(
                            tooltip: 'Quitar',
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                setState(() => _opciones.removeAt(i)),
                          ),
                        ),
                      ),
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
            onPressed: _arrancando || _opciones.length < 2
                ? null
                : _abrirVotacion,
            icon: _arrancando
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow),
            label: const Text('Abrir votación'),
          ),
        ),
      ],
    );
  }

  // ---------- Votación abierta ----------

  Widget _buildAbierta() {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final participantes = _controller.participantes;
    final total = _controller.totalParticipantes;
    final votos = _controller.totalVotos;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                _controller.titulo,
                style: tema.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Card(
                color: esquema.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.wifi_tethering,
                        size: 32,
                        color: esquema.onPrimaryContainer,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _ips.isEmpty
                                  ? 'Sin red local detectada'
                                  : _ips.join('  ·  '),
                              style: tema.textTheme.titleLarge?.copyWith(
                                color: esquema.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Los votantes la encontrarán al buscar en la red '
                              'o escribiendo esta IP.',
                              style: TextStyle(
                                color: esquema.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Indicador(
                      icono: Icons.people_alt_outlined,
                      valor: '${_controller.conectados}',
                      etiqueta: 'Conectados',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _Indicador(
                      icono: Icons.how_to_vote_outlined,
                      valor: '$votos / $total',
                      etiqueta: 'Votos recibidos',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : votos / total,
                  minHeight: 8,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Text('Participantes', style: tema.textTheme.titleMedium),
                  const Spacer(),
                  Icon(Icons.lock_outline, size: 16, color: esquema.outline),
                  const SizedBox(width: 4),
                  Text(
                    'Voto secreto',
                    style: TextStyle(color: esquema.outline),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (participantes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        'Esperando a los votantes…',
                        style: TextStyle(color: esquema.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              for (final p in participantes) _FilaParticipante(p),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _cerrarVotacion,
            icon: const Icon(Icons.lock_outline),
            label: const Text('Cerrar votación'),
          ),
        ),
      ],
    );
  }

  // ---------- Resultados ----------

  Widget _buildResultados() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ResultadosView(
                titulo: _controller.titulo,
                recuento: _controller.getResults(),
                participantes: _controller.totalParticipantes,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _nuevaVotacion,
            icon: const Icon(Icons.replay),
            label: const Text('Nueva votación'),
          ),
        ),
      ],
    );
  }
}

class _Indicador extends StatelessWidget {
  final IconData icono;
  final String valor;
  final String etiqueta;

  const _Indicador({
    required this.icono,
    required this.valor,
    required this.etiqueta,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icono, color: tema.colorScheme.primary),
            const SizedBox(height: 8),
            Text(
              valor,
              style: tema.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              etiqueta,
              style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilaParticipante extends StatelessWidget {
  final Participante participante;

  const _FilaParticipante(this.participante);

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final p = participante;
    return Opacity(
      opacity: p.conectado ? 1 : 0.55,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: CircleAvatar(
          backgroundColor: p.haVotado
              ? esquema.primaryContainer
              : esquema.surfaceContainerHighest,
          child: Text(p.nombre.characters.first.toUpperCase()),
        ),
        title: Text(p.nombre),
        subtitle: p.conectado ? null : const Text('Desconectado'),
        trailing: p.haVotado
            ? Chip(
                avatar: Icon(Icons.check_circle, color: esquema.primary),
                label: const Text('Ha votado'),
              )
            : const Chip(
                avatar: Icon(Icons.hourglass_empty),
                label: Text('Pendiente'),
              ),
      ),
    );
  }
}
