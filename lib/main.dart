import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// Variable global editable desde la pantalla inicial
String servidorIp = "192.168.1.101:8000";

void main() {
  runApp(const EmergenciasApp());
}

class EmergenciasApp extends StatelessWidget {
  const EmergenciasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Red Emergencias 112',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.red, useMaterial3: true),
      home: const SelectorRolScreen(),
    );
  }
}

// --- PANTALLA 1: SELECTOR DE ROL E IP DEL SERVIDOR ---
class SelectorRolScreen extends StatefulWidget {
  const SelectorRolScreen({super.key});

  @override
  State<SelectorRolScreen> createState() => _SelectorRolScreenState();
}

class _SelectorRolScreenState extends State<SelectorRolScreen> {
  final TextEditingController _ipController = TextEditingController(text: servidorIp);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sistema de Emergencias')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.health_and_safety, size: 80, color: Colors.red),
            const SizedBox(height: 20),
            TextField(
              controller: _ipController,
              decoration: const InputDecoration(
                labelText: 'IP del Servidor (ej. 192.168.1.38:8000)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.dns),
              ),
              onChanged: (valor) => servidorIp = valor.trim(),
            ),
            const SizedBox(height: 30),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 20),
              ),
              icon: const Icon(Icons.sos, size: 30),
              label: const Text('MODO PACIENTE (SOS)', style: TextStyle(fontSize: 18)),
              onPressed: () {
                servidorIp = _ipController.text.trim();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PacienteScreen()),
                );
              },
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 20),
              ),
              icon: const Icon(Icons.medical_services, size: 30),
              label: const Text('MODO SANITARIO (Guardia)', style: TextStyle(fontSize: 18)),
              onPressed: () {
                servidorIp = _ipController.text.trim();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SanitarioScreen()),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}


// --- PANTALLA 2: APP DEL PACIENTE ---
class PacienteScreen extends StatefulWidget {
  const PacienteScreen({super.key});

  @override
  State<PacienteScreen> createState() => _PacienteScreenState();
}

class _PacienteScreenState extends State<PacienteScreen> {
  final TextEditingController _sintomasController = TextEditingController();
  bool _enviando = false;
  String _estadoMensaje = "";

  Future<void> _activarEmergencia() async {
    setState(() {
      _enviando = true;
      _estadoMensaje = "Obteniendo ubicación GPS exacta...";
    });

    try {
      // 1. Pedir permisos y obtener GPS del iPhone
      LocationPermission permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }
      Position posicion = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() => _estadoMensaje = "Alertando al sanitario más cercano...");

      // 2. Enviar alerta al servidor FastAPI
      final respuesta = await http.post(
        Uri.parse("http://$servidorIp/api/v1/emergencia"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "paciente_id": "PAC-IPHONE-01",
          "nombre_paciente": "Usuario iPhone",
          "ubicacion": {
            "latitud": posicion.latitude,
            "longitud": posicion.longitude,
          },
          "sintomas_texto": _sintomasController.text.isEmpty
              ? "Emergencia activada sin texto"
              : _sintomasController.text,
          "antecedentes": "Historial sincronizado desde perfil"
        }),
      );

      if (respuesta.statusCode == 200) {
        final datos = jsonDecode(respuesta.body);
        setState(() {
          _estadoMensaje =
              "✅ Asignado: ${datos['sanitario_asignado']} (${datos['distancia_km']} km).\nLlamando al 112...";
        });
      }

      // 3. Lanzar llamada telefónica nativa al 112 (activa AML en iOS)
      final Uri urlLlamada = Uri(scheme: 'tel', path: '112');
      if (await canLaunchUrl(urlLlamada)) {
        await launchUrl(urlLlamada);
      }
    } catch (e) {
      setState(() => _estadoMensaje = "Error de conexión: $e");
    } finally {
      setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Emergencia Paciente')),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: _sintomasController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Describe qué ocurre (opcional)',
                hintText: 'Ej: Dolor fuerte en el pecho, mareo...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 30),
            GestureDetector(
              onTap: _enviando ? null : _activarEmergencia,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  color: Colors.red.shade700,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(color: Colors.red.withOpacity(0.4), blurRadius: 20, spreadRadius: 5)
                  ],
                ),
                child: Center(
                  child: _enviando
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'SOS\n112',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 30),
            Text(
              _estadoMensaje,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

// --- PANTALLA 3: APP DEL SANITARIO (TIEMPO REAL) ---
class SanitarioScreen extends StatefulWidget {
  const SanitarioScreen({super.key});

  @override
  State<SanitarioScreen> createState() => _SanitarioScreenState();
}

class _SanitarioScreenState extends State<SanitarioScreen> {
  late WebSocketChannel _channel;
  Map<String, dynamic>? _emergenciaActiva;
  String _informeIA = "Esperando análisis de Nemotron 3 Ultra...";

  @override
  void initState() {
    super.initState();
    // Conectar en vivo como Dra. Laura Gómez (SAN-01)
    _channel = WebSocketChannel.connect(
      Uri.parse("ws://$servidorIp/ws/sanitario/SAN-01"),
    );

    _channel.stream.listen((mensaje) {
      final data = jsonDecode(mensaje);
      setState(() {
        if (data["tipo"] == "NUEVA_EMERGENCIA") {
          _emergenciaActiva = data;
          _informeIA = "⏳ Nemotron 3 Ultra analizando síntomas...";
        } else if (data["tipo"] == "INFORME_IA") {
          _informeIA = data["resumen_ia"];
        }
      });
    });
  }

  Future<void> _abrirMapaHaciaPaciente(double lat, double lon) async {
    // Abre Apple Maps en iPhone con ruta directa
    final Uri appleMapsUrl = Uri.parse("https://apple.com");
    if (await canLaunchUrl(appleMapsUrl)) {
      await launchUrl(appleMapsUrl, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void dispose() {
    _channel.sink.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Guardia Sanitaria (SAN-01)')),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: _emergenciaActiva == null
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.radar, size: 70, color: Colors.green),
                    SizedBox(height: 16),
                    Text('🟢 En guardia activa\nEsperando avisos cercanos...',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
                  ],
                ),
              )
            : Card(
                color: Colors.red.shade50,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "🚨 EMERGENCIA #${_emergenciaActiva!['alerta_id']} (${_emergenciaActiva!['distancia_km']} km)",
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.red.shade900),
                      ),
                      const SizedBox(height: 10),
                      Text("Paciente: ${_emergenciaActiva!['paciente']}", style: const TextStyle(fontSize: 16)),
                      Text("Síntomas: ${_emergenciaActiva!['sintomas']}", style: const TextStyle(fontSize: 16)),
                      const Divider(height: 24),
const Text("🩺 Triaje Nemotron 3 Ultra:", style: TextStyle(fontWeight: FontWeight.bold)),
const SizedBox(height: 6),
Text(_informeIA),
const SizedBox(height: 20),
ElevatedButton.icon(
style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white),
icon: const Icon(Icons.navigation),
label: const Text("ABRIR RUTA EN APPLE MAPS"),
onPressed: () => _abrirMapaHaciaPaciente(
_emergenciaActiva!['latitud'],
_emergenciaActiva!['longitud'],
),
)
],
),
),
),
),
);
}
}