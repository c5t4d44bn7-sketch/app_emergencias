import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
// Dirección fija de tu servidor en AWS (sin http:// ni puerto)
const String servidorIp = "34.253.186.253";
const String pacienteId = "PAC-IPHONE-01";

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

// --- PANTALLA 1: INICIO LIMPIO CON LOS DOS BOTONES SOS ---
class SelectorRolScreen extends StatelessWidget {
  const SelectorRolScreen({super.key});

  void _irAPantallaEmergencia(BuildContext context, bool esTercero) {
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
      appBar: AppBar(
        title: const Text('Sistema de Emergencias 112'),
        actions: [
          IconButton(
            tooltip: 'Mi Perfil Médico',
            icon: const Icon(Icons.medical_information),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => PerfilMedicoScreen(
                    pacienteId: pacienteId,
                    apiUrl: "http://$servidorIp:8000", // Ajusta el puerto si es necesario
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.health_and_safety, size: 80, color: Colors.red),
            const SizedBox(height: 12),
            const Text(
              'Asistencia Médica Inmediata',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 36),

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
              onPressed: () => _irAPantallaEmergencia(context, false),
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
              onPressed: () => _irAPantallaEmergencia(context, true),
            ),

            const Divider(height: 48),

            // BOTÓN 3: ACCESO SANITARIO
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.medical_services, size: 28),
              label: const Text('MODO SANITARIO (Guardia)', style: TextStyle(fontSize: 16)),
              onPressed: () {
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

// --- PERFIL MÉDICO DEL PACIENTE ---
class PerfilMedicoScreen extends StatelessWidget {
  const PerfilMedicoScreen({
    super.key,
    required this.pacienteId,
    required this.apiUrl,
  });

  final String pacienteId;
  final String apiUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi Perfil Médico'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.medical_information,
              size: 72, color: Colors.red),
          const SizedBox(height: 12),
          Text(
            'Paciente: $pacienteId',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 24),
          const ListTile(
            leading: Icon(Icons.favorite),
            title: Text('Antecedentes'),
            subtitle: Text('Hipertensión arterial'),
          ),
          const ListTile(
            leading: Icon(Icons.warning_amber),
            title: Text('Alergias'),
            subtitle: Text('Penicilina'),
          ),
          const SizedBox(height: 16),
          Text(
            'Servidor: $apiUrl',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        ],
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
// 1. Función para descargar y abrir el PDF en el dispositivo del sanitario
Future<void> abrirInformePaciente(
  BuildContext context,
  String apiUrl,
  int informeId,
  String nombreArchivo,
) async {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('Descargando informe: $nombreArchivo...')),
  );

  try {
    final url = Uri.parse('$apiUrl/api/v1/informes/$informeId/descargar');
    final res = await http.get(url);

    if (res.statusCode == 200) {
      final dir = Directory.systemTemp;
      final file = File('${dir.path}/$nombreArchivo');
      await file.writeAsBytes(res.bodyBytes);
      await launchUrl(
        Uri.file(file.path),
        mode: LaunchMode.externalApplication,
      );
    } else {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error al descargar el informe PDF')),
        );
      }
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error de red: $e')),
      );
    }
  }
}

// 2. Widget reutilizable para insertar dentro de la tarjeta de alerta del sanitario
class SeccionInformesAlerta extends StatelessWidget {
  final List<dynamic> informesPdf;
  final bool esTercero;
  final String apiUrl;

  const SeccionInformesAlerta({
    super.key,
    required this.informesPdf,
    required this.esTercero,
    required this.apiUrl,
  });

  @override
  Widget build(BuildContext context) {
    if (esTercero || informesPdf.isEmpty) {
      return const SizedBox.shrink(); // No muestra nada si es tercero o no hay PDFs
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        const Text(
          'Informes Médicos del Paciente:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: informesPdf.map((inf) {
            return ActionChip(
              avatar: const Icon(Icons.picture_as_pdf, color: Colors.red, size: 18),
              label: Text(inf['nombre_archivo']),
              onPressed: () => abrirInformePaciente(
                context,
                apiUrl,
                inf['id'],
                inf['nombre_archivo'],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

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