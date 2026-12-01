# ✅ TODO – Votación Local App

Lista de tareas y funcionalidades planificadas para la app Flutter de votación en red local.

---

## 🧱 Estructura base del proyecto

- [x] Crear proyecto Flutter
- [x] Subir a repositorio de GitHub
- [x] Añadir `.gitignore` y `LICENSE`
- [x] Pantalla de selección de rol (Master / Votante)

---

## 🔧 Funcionalidades principales

- [x] Crear sesión de votación como Master
- [x] Introducir opciones de voto
- [x] Servidor socket TCP para recibir conexiones de votantes
- [x] Votante detecta y se conecta al Master en la red
- [x] Votante introduce su nombre y vota (una sola vez)
- [x] Enviar confirmación de voto al Master
- [x] Mostrar en tiempo real:
  - [x] Número de votantes conectados
  - [x] Número de votos recibidos
- [x] Mostrar resultados al finalizar la votación

---

## 🎨 Interfaz de usuario

- [x] UI para introducir opciones de voto (Master)
- [x] UI para votar (Votante)
- [x] Indicadores de conexión/voto en progreso
- [x] Mostrar resultados (gráfica o lista)

---

## 🧪 Técnicas y pruebas

- [x] Pruebas de extremo a extremo con dos emuladores Android
- [x] Corregir pantalla del Votante en blanco en móviles (botón con ancho infinito)
- [ ] Pruebas con dos dispositivos reales en red local
- [x] Tests de controlador, protocolo e integración con sockets
- [x] Compatibilidad con Android
- [ ] Compatibilidad con iOS (opcional)
- [x] Manejo de errores en conexión
- [x] Evitar votos duplicados

---

## 📝 Pendientes futuros

- [ ] Guardar resultados localmente
- [ ] Exportar o compartir los resultados
- [ ] Recordar el nombre del votante entre sesiones
- [ ] Código QR con la IP del Master
- [x] Autodescubrimiento del Master (UDP broadcast en lugar de `multicast_dns`)
- [ ] Empaquetado para distribución (APK o IPA)
