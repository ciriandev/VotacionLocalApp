# 🗳️ Votación Local – Flutter App
# 🦊 by CIRIANDEV

Aplicación móvil para hacer **votaciones secretas en tiempo real sin Internet**. Todos los dispositivos se conectan a la **misma red wifi**: uno hace de Master y el resto de votantes. No hay servidores externos ni cuentas, y los votos son anónimos incluso para quien organiza la votación.

<p align="center">
  <img src="docs/capturas/03_master_en_curso.png" width="250" alt="Master con la votación en curso">
  &nbsp;
  <img src="docs/capturas/06_votante_votar.png" width="250" alt="Votante eligiendo opción">
  &nbsp;
  <img src="docs/capturas/04_master_resultados.png" width="250" alt="Resultados">
</p>

## 🔍 ¿Cómo funciona?

Una sola app con dos roles:

- 🧑‍🏫 **Master**: escribe la pregunta y las opciones y abre la votación. Ve en tiempo real quién se ha conectado y quién ha votado (pero **no qué** ha votado). Al cerrar, los resultados se envían a todos.
- 🙋 **Votante**: busca las votaciones abiertas en la red (o escribe la IP del Master), pone su nombre y vota **una sola vez**.

## ✨ Características

- **Descubrimiento automático** del Master por UDP broadcast, con IP manual como alternativa.
- **Voto secreto**: el Master solo guarda el recuento por opción, nunca la relación nombre → voto.
- **Seguimiento en vivo**: participantes conectados, votos recibidos y progreso.
- **Resultados** con porcentajes, ganadora y detección de empates, enviados a todos los votantes.
- **Robustez**: no se puede votar dos veces (ni reconectando), se rechazan nombres duplicados y opciones inválidas, y se avisa al votante si pierde la conexión o el Master termina.
- **Material 3** con tema claro y oscuro.

## 📸 Capturas

| Inicio | Preparar votación | Votación en curso | Resultados |
|:---:|:---:|:---:|:---:|
| <img src="docs/capturas/01_inicio.png" width="180"> | <img src="docs/capturas/02_master_preparar.png" width="180"> | <img src="docs/capturas/03_master_en_curso.png" width="180"> | <img src="docs/capturas/04_master_resultados.png" width="180"> |

| Unirse | Votar | Voto registrado | Resultados | Desconexión |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/capturas/05_votante_unirse.png" width="150"> | <img src="docs/capturas/06_votante_votar.png" width="150"> | <img src="docs/capturas/07_votante_votado.png" width="150"> | <img src="docs/capturas/08_votante_resultados.png" width="150"> | <img src="docs/capturas/09_votante_desconectado.png" width="150"> |

## 🏗️ Arquitectura

```
lib/
├── controllers/vote_controller.dart   # Estado de la votación (ChangeNotifier, sin red)
├── protocol/mensaje.dart              # Mensajes del protocolo y lectura por líneas
├── services/
│   ├── socket_server.dart             # Master: servidor TCP + respuesta al descubrimiento UDP
│   ├── socket_client.dart             # Votante: conexión TCP con el Master
│   └── discovery_service.dart         # Búsqueda de votaciones por broadcast
├── screens/                           # Selección de rol, Master y Votante
└── widgets/resultados_view.dart       # Barras de resultados compartidas
```

### Protocolo

Mensajes **JSON delimitados por salto de línea** sobre TCP (puerto `4040`). Se leen con `LineSplitter`, así que da igual cómo trocee TCP los datos.

| Sentido | Tipo | Datos |
|---|---|---|
| Votante → Master | `unirse` | `nombre` |
| Votante → Master | `voto` | `opcion` (sin nombre: el Master sabe quién es por la conexión) |
| Master → Votante | `bienvenida` | `titulo`, `opciones`, `yaHaVotado` |
| Master → Votante | `confirmacion` | `ok`, `codigo`, `mensaje` |
| Master → Votante | `error` | `mensaje` (y cierra la conexión) |
| Master → Votante | `resultados` | `titulo`, `recuento`, `participantes` |
| Master → Votante | `fin` | El Master ha terminado la sesión |

**Descubrimiento**: el Votante envía `VOTACION_LOCAL_DISCOVER_V1` por UDP broadcast al puerto `4041` (a `255.255.255.255` y al broadcast de su red) y cada Master con una votación abierta responde con su título, puerto y número de participantes.

## 🚀 Puesta en marcha

```bash
flutter pub get
flutter run
```

1. En un dispositivo, entra como **Master**, añade las opciones y pulsa **Abrir votación**.
2. En los demás (misma wifi), entra como **Votante**: la votación aparece en la lista; si no, escribe la IP que muestra el Master.
3. Cuando quieras, el Master pulsa **Cerrar votación** y todos ven los resultados.

> 💡 Algunas redes (wifi de invitados, redes corporativas) aíslan los dispositivos entre sí o bloquean el broadcast. En ese caso usa la IP manual o un punto de acceso del móvil.

### Probar con un solo dispositivo

El script `tool/votantes_demo.dart` simula votantes desde el PC:

```bash
# nombre=número de opción (sin número: se une pero no vota)
dart run tool/votantes_demo.dart 192.168.1.34 Ana=1 Luis=2 Marta=1 Javi
```

Con el Master en un emulador Android, redirige antes el puerto con `adb forward tcp:4040 tcp:4040` y usa `127.0.0.1`. Un segundo emulador puede unirse como votante usando la IP `10.0.2.2`.

## 🧪 Tests

```bash
flutter test
```

24 tests:

- **Controlador**: votos duplicados (también tras reconectar), opciones inválidas, nombres en uso, empates y fases.
- **Protocolo**: serialización y mensajes troceados o corruptos.
- **Integración**: servidor y clientes reales sobre sockets TCP/UDP en loopback (flujo completo, rechazo de nombres, desconexiones, aviso de fin y descubrimiento).
- **Widgets**: pantalla inicial, validación del Master y pantalla del Votante en tamaño móvil.

## 🧰 Tecnologías

- Flutter 3.32 + Dart 3.8
- Sockets TCP y UDP de `dart:io`, sin dependencias externas
- `ChangeNotifier` + `ListenableBuilder` para el estado
- Material 3

## 📌 Estado

✅ **Versión 1.0.0**: funcional y probada de extremo a extremo con dos emuladores Android. Consulta el [CHANGELOG](CHANGELOG.md) y las ideas pendientes en el [TODO](TODO.md).

## 📄 Licencia

Distribuido bajo la licencia incluida en [LICENSE](LICENSE).
