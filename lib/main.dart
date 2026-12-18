import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

// Variable global editable desde la pantalla inicial
String servidorIp = "192.168.1.38:8000";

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

// --- PANTALLA 1: INICIO CON LOS DOS BOTONES DIFERENCIADOS ---
class SelectorRolScreen extends StatefulWidget {
  const SelectorRolScreen({super.key});

  @override
  State<SelectorRolScreen> createState() => _SelectorRolScreenState();
}

class _SelectorRolScreenState extends State<SelectorRolScreen> {
  final TextEditingController _ipController = TextEditingController(text: servidorIp);

  void _irAPantallaEmergencia(bool esTercero) {
    servidorIp = _ipController.text.trim();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PacienteScreen(esTercero: esTercero),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sistema de Emergencias 112')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.health_and_safety, size: 70, color: Colors.red),
            const SizedBox(height: 16),
            TextField(
              controller: _ipController,
              decoration: const InputDecoration(
                labelText: 'IP del Servidor (ej. 192.168.1.38:8000)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.dns),
                isDense: true,
              ),
              onChanged: (valor) => servidorIp = valor.trim(),
            ),
            const SizedBox(height: 28),

            // BOTÓN 1: SOY EL AFECTADO
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.person_pin_circle, size: 32),
              label: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SOS - SOY EL AFECTADO',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  Text('Envía mi GPS y mi ficha médica personal',
                      style: TextStyle(fontSize: 12, color: Colors.white70)),
                ],
              ),
              onPressed: () => _irAPantallaEmergencia(false),
            ),

            const SizedBox(height: 18),

            // BOTÓN 2: ALERTA POR OTRA PERSONA
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange.shade800,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.group_add, size: 32),
              label: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SOS - POR OTRA PERSONA',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  Text('Avisa por un tercero (sin usar mis datos médicos)',
                      style: TextStyle(fontSize: 12, color: Colors.white70)),
                ],
              ),
              onPressed: () => _irAPantallaEmergencia(true),
            ),

            const Divider(height: 44),

            // BOTÓN 3: ACCESO SANITARIO
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.medical_services, size: 28),
              label: const Text('MODO SANITARIO (Guardia)', style: TextStyle(fontSize: 16)),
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

// --- PANTALLA 2: ENVÍO DE EMERGENCIA (ADAPTADA A AFECTADO O TERCERO) ---
class PacienteScreen extends StatefulWidget {
  final bool esTercero;
  const PacienteScreen({super.key, required this.esTercero});

  @override
  State<PacienteScreen> createState() => _PacienteScreenState();
}

class _PacienteScreenState extends State<PacienteScreen> {
  final TextEditingController _sintomasController = TextEditingController();
  bool _enviando = false;
  String _estadoMensaje = "";

  // Chips rápidos para emergencias por terceros o dificultad al escribir
  final List<String> _opcionesRapidas = [
    "Inconsciente",
    "No respira / Dificultad",
    "Dolor pecho / Ictus",
    "Caída / Traumatismo",
    "Sangrado abundante"
  ];
  final Set<String> _seleccionadas = {};

  Future<void> _activarEmergencia() async {
    setState(() {
      _enviando = true;
      _estadoMensaje = "Obteniendo ubicación GPS exacta...";
    });

    try {
      LocationPermission permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        permiso = await Geolocator.requestPermission();
      }
      Position posicion = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() => _estadoMensaje = "Alertando al sanitario más cercano...");

      // Combinar chips seleccionados + texto escrito
      List<String> detalles = [..._seleccionadas];
      if (_sintomasController.text.trim().isNotEmpty) {
        detalles.add(_sintomasController.text.trim());
      }
      String textoFinalSintomas = detalles.isEmpty
          ? (widget.esTercero ? "Emergencia por tercero sin detalles" : "Emergencia sin detalles")
          : detalles.join(" | ");

      final respuesta = await http.post(
        Uri.parse("http://$servidorIp/api/v1/emergencia"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "paciente_id": "PAC-IPHONE-01",
          "nombre_paciente": "Usuario iPhone",
          "es_tercero": widget.esTercero,
          "ubicacion": {
            "latitud": posicion.latitude,
            "longitud": posicion.longitude,
          },
          "sintomas_texto": textoFinalSintomas,
          "antecedentes": widget.esTercero
              ? null
              : "Hipertensión arterial, alergia a penicilina"
        }),
      );

      if (respuesta.statusCode == 200) {
        final datos = jsonDecode(respuesta.body);
        setState(() {
          _estadoMensaje =
              "✅ Asignado: ${datos['sanitario_asignado']} (${datos['distancia_km']} km).\nLlamando al 112...";
        });
      }

      // Llamada automática al 112 (activa AML en iPhone)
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
    final Color colorTema = widget.esTercero ? Colors.orange.shade800 : Colors.red.shade700;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: colorTema,
        foregroundColor: Colors.white,
        title: Text(widget.esTercero ? 'Alerta por Otra Persona' : 'Emergencia: Soy el Afectado'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorTema.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colorTema.withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  Icon(widget.esTercero ? Icons.info_outline : Icons.medical_information, color: colorTema),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.esTercero
                          ? "Modo testigo: Se enviará tu GPS actual, pero NO se enviará tu historial médico personal."
                          : "Modo afectado: Se enviará tu GPS junto con tus antecedentes médicos guardados.",
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Selección rápida en 1 toque
            const Align(
              alignment: Alignment.centerLeft,
              child: Text("Selección rápida (toca lo que ocurra):",
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
const SizedBox(height: 8),
Wrap(
spacing: 8,
children: _opcionesRapidas.map((opcion) {
final bool activa = _seleccionadas.contains(opcion);
return FilterChip(
label: Text(opcion),
selected: activa,
selectedColor: colorTema.withOpacity(0.25),
onSelected: (val) {
setState(() {
if (val) {
_seleccionadas.add(opcion);
} else {
_seleccionadas.remove(opcion);
}
});
},
);
}).toList(),
),
const SizedBox(height: 16),
TextField(
controller: _sintomasController,
maxLines: 2,
decoration: InputDecoration(
labelText: widget.esTercero
? 'Detalles de la víctima o lugar exacto (opcional)'
: 'Otros síntomas (opcional)',
hintText: widget.esTercero
? 'Ej: Varón de unos 60 años en el portal 4...'
: 'Ej: Mareo intenso desde hace 5 min...',
border: const OutlineInputBorder(),
),
),
const SizedBox(height: 28),
GestureDetector(
onTap: _enviando ? null : _activarEmergencia,
child: Container(
width: 190,
height: 190,
decoration: BoxDecoration(
color: colorTema,
shape: BoxShape.circle,
boxShadow: [
BoxShadow(color: colorTema.withOpacity(0.4), blurRadius: 20, spreadRadius: 5)
],
),
child: Center(
child: _enviando
? const CircularProgressIndicator(color: Colors.white)
: const Text(
'ENVIAR\nSOS 112',
textAlign: TextAlign.center,
style: TextStyle(
color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
),
),
),
),
const SizedBox(height: 24),
Text(
_estadoMensaje,
textAlign: TextAlign.center,
style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
),
],
),
),
);
}
}
// --- PANTALLA 3: APP DEL SANITARIO (CON DISTINCIÓN DE TESTIGO/PACIENTE) ---
class SanitarioScreen extends StatefulWidget {
const SanitarioScreen({super.key});
@override
State createState() => _SanitarioScreenState();
}
class _SanitarioScreenState extends State {
late WebSocketChannel _channel;
Map<String, dynamic>? _emergenciaActiva;
String _informeIA = "Esperando análisis de Nemotron 3 Ultra...";
@override
void initState() {
super.initState();
_channel = WebSocketChannel.connect(
Uri.parse("ws://$servidorIp/ws/sanitario/SAN-01"),
);
_channel.stream.listen((mensaje) {
final data = jsonDecode(mensaje);
setState(() {
if (data["tipo"] == "NUEVA_EMERGENCIA") {
_emergenciaActiva = data;
_informeIA = "⏳ Nemotron 3 Ultra analizando cuadro clínico...";
} else if (data["tipo"] == "INFORME_IA") {
_informeIA = data["resumen_ia"];
}
});
});
}
Future _abrirMapaHaciaPaciente(double lat, double lon) async {
final Uri appleMapsUrl = Uri.parse("apple.com");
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
final bool esTercero = _emergenciaActiva?['es_tercero'] == true;
return Scaffold(
appBar: AppBar(title: const Text('Guardia Sanitaria (SAN-01)')),
body: SingleChildScrollView(
padding: const EdgeInsets.all(20.0),
child: _emergenciaActiva == null
? const Padding(
padding: EdgeInsets.only(top: 120),
child: Center(
child: Column(
children: [
Icon(Icons.radar, size: 70, color: Colors.green),
SizedBox(height: 16),
Text('🟢 En guardia activa\nEsperando avisos cercanos...',
textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
],
),
),
)
: Card(
color: esTercero ? Colors.orange.shade50 : Colors.red.shade50,
child: Padding(
padding: const EdgeInsets.all(16.0),
child: Column(
crossAxisAlignment: CrossAxisAlignment.stretch,
children: [
Container(
padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
decoration: BoxDecoration(
color: esTercero ? Colors.orange.shade800 : Colors.red.shade800,
borderRadius: BorderRadius.circular(6),
),
child: Text(
esTercero
? "⚠️ AVISO DE TESTIGO / ACOMPAÑANTE"
: "🚨 AVISO DEL PROPIO PACIENTE",
style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
textAlign: TextAlign.center,
),
),
const SizedBox(height: 12),
Text(
"EMERGENCIA #${_emergenciaActiva!['alerta_id']} (${_emergenciaActiva!['distancia_km']} km)",
style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
),
const SizedBox(height: 8),
Text("Afectado: ${_emergenciaActiva!['paciente']}",
style: const TextStyle(fontSize: 15)),
Text("Síntomas: ${_emergenciaActiva!['sintomas']}",
style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
const Divider(height: 24),
const Text("🩺 Triaje Nemotron 3 Ultra:",
style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
const SizedBox(height: 6),
Text(_informeIA),
const SizedBox(height: 20),
ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: Colors.blue, foregroundColor: Colors.white),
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