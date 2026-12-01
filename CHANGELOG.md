# 📦 CHANGELOG

Este archivo documenta los cambios importantes realizados en la app **Votación Local**. Sigue el formato [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

---

## [1.0.0] - 2026-12-01

Primera versión funcional: votación secreta real entre dispositivos de la misma wifi.

### Añadido
- Protocolo propio de mensajes JSON delimitados por línea sobre TCP (`lib/protocol/mensaje.dart`), robusto ante mensajes troceados o agrupados.
- Descubrimiento automático del Master por **UDP broadcast** (puerto 4041); la IP manual sigue disponible como alternativa.
- El Master muestra en tiempo real los participantes conectados, quién ha votado (sin saber qué) y el progreso de votos.
- Cierre de la votación con envío de resultados a todos los votantes, con porcentajes y detección de empates.
- Pantalla del Votante por pasos: buscar o introducir IP, elegir opción con confirmación, esperar y ver resultados.
- Manejo de desconexiones: reconexión con el mismo nombre conservando el estado (no se puede votar dos veces), aviso cuando el Master termina y expulsión de conexiones que no se identifican.
- Rechazo de nombres duplicados, opciones inválidas y votos fuera de plazo.
- Interfaz Material 3 con tema claro/oscuro, reordenación de opciones y confirmación al salir con la votación abierta.
- Script `tool/votantes_demo.dart` para simular votantes desde el PC.
- Tests del controlador, del protocolo, de widgets y de integración con sockets TCP/UDP reales (24 tests).
- Permisos de red en Android (release) y `NSLocalNetworkUsageDescription` en iOS.

### Modificado
- `VoteController` reescrito como `ChangeNotifier` sin dependencias de red; solo guarda el recuento por opción, nunca la relación nombre → voto.
- `SocketServer` y `SocketClient` reescritos a partir del borrador de la 0.3.0.

### Eliminado
- Modelo `VotingOption`, sustituido por el recuento del controlador.

---

## [0.3.0] - 2025-08-04

### Añadido
- Primer borrador de servidor TCP (Master) y cliente TCP (Votante) usando sockets locales.
- Envío de las opciones de votación al conectarse un cliente.
- Preparación de la lógica para recibir votos por red.
- Campo de IP manual en el Votante para conectarse al Master.
- Generación del APK en modo release para pruebas en dispositivos Android reales.

### Modificado
- Refactor de la pantalla del Votante para que pueda recibir dinámicamente las opciones.
- Ajustes en `VoteController` para futuras actualizaciones por red.

### En progreso
- Verificación de la conexión real entre dispositivos
- Envío correcto de votos desde el cliente y su recepción en el servidor
- Manejo de errores y desconexiones

### Notas
- La arquitectura de comunicación está en marcha pero **aún no se ha confirmado funcionalmente** entre dispositivos reales.

---

## [0.2.0] - 2025-08-03

### Añadido
- Simulación de flujo completo de votación entre Master y Votante.
- Pantalla del Master ahora muestra número de votos recibidos y votos por opción.
- Votante solo puede votar una vez.
- Se puede probar todo el flujo usando dos emuladores de Android.

### Modificado
- Estructura de navegación interna para mantener el estado mientras se navega entre pantallas.

### Nota
Este es el último paso antes de comenzar con la implementación de red local real (sockets TCP).


---

## [0.1.0] - 2025-08-02

### Añadido
- Estructura base del proyecto Flutter creada
- Repositorio GitHub inicializado y configurado
- Pantalla de selección de rol (Master / Votante)
- Pantalla para el Master con:
  - Introducción de opciones de voto
  - Control básico del inicio de la votación
- Pantalla para el Votante con:
  - Entrada del nombre
  - Selección de opción y envío del voto (simulado)
  - Lógica para evitar voto doble
- Modelo de datos `VotingOption` para representar opciones de votación
- Navegación entre pantallas con rutas nombradas

### Mejoras internas
- Archivos `.gitignore` y `LICENSE` añadidos
- Separación de pantallas en archivos organizados en `/lib/screens`
- Estructura de modelos en `/lib/models`

### Notas
- Esta versión es puramente local y sin conexión de red
- No se ha implementado lógica real de votación ni sockets TCP
