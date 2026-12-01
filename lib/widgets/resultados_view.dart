import 'package:flutter/material.dart';

/// Resultados de la votación con barras de porcentaje.
class ResultadosView extends StatelessWidget {
  final String titulo;
  final Map<String, int> recuento;
  final int participantes;

  const ResultadosView({
    super.key,
    required this.titulo,
    required this.recuento,
    required this.participantes,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final total = recuento.values.fold(0, (a, b) => a + b);
    final maximo = recuento.values.isEmpty
        ? 0
        : recuento.values.reduce((a, b) => a > b ? a : b);
    final ganadoras = total == 0
        ? <String>[]
        : [
            for (final e in recuento.entries)
              if (e.value == maximo) e.key,
          ];
    // Ordenadas de más a menos votos.
    final filas = recuento.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: tema.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(
                  total == 0
                      ? Icons.inbox_outlined
                      : ganadoras.length > 1
                      ? Icons.balance
                      : Icons.emoji_events,
                  size: 40,
                  color: tema.colorScheme.onPrimaryContainer,
                ),
                const SizedBox(height: 8),
                Text(
                  total == 0
                      ? 'Nadie ha votado'
                      : ganadoras.length > 1
                      ? 'Empate: ${ganadoras.join(', ')}'
                      : ganadoras.single,
                  textAlign: TextAlign.center,
                  style: tema.textTheme.headlineSmall?.copyWith(
                    color: tema.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$titulo · $total ${total == 1 ? 'voto' : 'votos'} de '
                  '$participantes ${participantes == 1 ? 'participante' : 'participantes'}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tema.colorScheme.onPrimaryContainer),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        for (final fila in filas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _BarraResultado(
              opcion: fila.key,
              votos: fila.value,
              total: total,
              ganadora: ganadoras.contains(fila.key),
            ),
          ),
      ],
    );
  }
}

class _BarraResultado extends StatelessWidget {
  final String opcion;
  final int votos;
  final int total;
  final bool ganadora;

  const _BarraResultado({
    required this.opcion,
    required this.votos,
    required this.total,
    required this.ganadora,
  });

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final fraccion = total == 0 ? 0.0 : votos / total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                opcion,
                style: TextStyle(
                  fontWeight: ganadora ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            Text('$votos · ${(fraccion * 100).round()} %'),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: fraccion),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, valor, _) => LinearProgressIndicator(
              value: valor,
              minHeight: 14,
              color: ganadora ? esquema.primary : esquema.secondary,
              backgroundColor: esquema.surfaceContainerHighest,
            ),
          ),
        ),
      ],
    );
  }
}
