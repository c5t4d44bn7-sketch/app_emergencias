import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:http_parser/http_parser.dart';

class PerfilMedicoScreen extends StatefulWidget {
  final String pacienteId;
  final String apiUrl; // Ej: "http://34.253.186.253" (sin barra al final)

  const PerfilMedicoScreen({
    super.key,
    required this.pacienteId,
    required this.apiUrl,
  });

  @override
  State<PerfilMedicoScreen> createState() => _PerfilMedicoScreenState();
}

class _PerfilMedicoScreenState extends State<PerfilMedicoScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nombreCtrl = TextEditingController();
  final _alergiasCtrl = TextEditingController();
  final _medicacionCtrl = TextEditingController();

  String _grupoSanguineo = 'O+';
  final List<String> _grupos = [
    'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Desconocido'
  ];

  List<dynamic> _informes = [];
  bool _cargando = true;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _alergiasCtrl.dispose();
    _medicacionCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarPerfil() async {
    try {
      final url = Uri.parse('${widget.apiUrl}/api/v1/perfil-medico/${widget.pacienteId}');
      final res = await http.get(url);

      if (res.statusCode == 200) {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data['perfil'] != null) {
          final perfil = data['perfil'];
          _nombreCtrl.text = perfil['nombre_completo'] ?? '';
          final grupoBd = perfil['grupo_sanguineo'] ?? 'O+';
          _grupoSanguineo = _grupos.contains(grupoBd) ? grupoBd : 'O+';
          _alergiasCtrl.text = perfil['alergias'] ?? '';
          _medicacionCtrl.text = perfil['medicacion'] ?? '';
        }
        setState(() {
          _informes = data['informes'] ?? [];
          _cargando = false;
        });
      } else {
        setState(() => _cargando = false);
        _mostrarMensaje('Error al cargar perfil (${res.statusCode})');
      }
    } catch (e) {
      setState(() => _cargando = false);
      _mostrarMensaje('Error de conexión: $e');
    }
  }

  Future<void> _guardarPerfil() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _guardando = true);

    try {
      final url = Uri.parse('${widget.apiUrl}/api/v1/perfil-medico');
      final res = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'paciente_id': widget.pacienteId,
          'nombre_completo': _nombreCtrl.text.trim(),
          'grupo_sanguineo': _grupoSanguineo,
          'alergias': _alergiasCtrl.text.trim(),
          'medicacion': _medicacionCtrl.text.trim(),
        }),
      );

      if (res.statusCode == 200) {
        _mostrarMensaje('Perfil médico guardado correctamente');
      } else {
        _mostrarMensaje('Error al guardar el perfil (${res.statusCode})');
      }
    } catch (e) {
      _mostrarMensaje('Error de red al guardar: $e');
    } finally {
      setState(() => _guardando = false);
    }
  }

  Future<void> _adjuntarPdfs() async {
    try {
      final List<PlatformFile> files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (files.isEmpty) return;

      _mostrarMensaje('Subiendo informes PDF...');
      int subidosOk = 0;

      for (final file in files) {
        final filePath = file.path;
        if (filePath == null) continue;

        final uri = Uri.parse(
          '${widget.apiUrl}/api/v1/perfil-medico/${widget.pacienteId}/informes',
        );
        final request = http.MultipartRequest('POST', uri);
        request.files.add(
          await http.MultipartFile.fromPath(
            'archivo',
            filePath,
            contentType: MediaType('application', 'pdf'),
          ),
        );

        final streamedResponse = await request.send();
        if (streamedResponse.statusCode == 200) {
          subidosOk++;
        } else {
          final respBody = await streamedResponse.stream.bytesToString();
          _mostrarMensaje('Error (${streamedResponse.statusCode}) en ${file.name}: $respBody');
        }
      }

      if (subidosOk > 0) {
        _mostrarMensaje('$subidosOk informe(s) subido(s) correctamente');
        await _cargarPerfil();
      }
    } catch (e) {
      _mostrarMensaje('Error al seleccionar archivo: $e');
    }
  }

  Future<void> _abrirPdf(int informeId, String nombreArchivo) async {
    _mostrarMensaje('Descargando $nombreArchivo...');
    try {
      final url = Uri.parse('${widget.apiUrl}/api/v1/informes/$informeId/descargar');
      final res = await http.get(url);

      if (res.statusCode == 200) {
        final nombreSeguro = nombreArchivo.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$nombreSeguro');
        await file.writeAsBytes(res.bodyBytes);

        final resultado = await OpenFilex.open(file.path);
        if (resultado.type != ResultType.done) {
          _mostrarMensaje('No se pudo abrir el PDF: ${resultado.message}');
        }
      } else {
        _mostrarMensaje('No se pudo descargar el informe (${res.statusCode})');
      }
    } catch (e) {
      _mostrarMensaje('Error al abrir el PDF: $e');
    }
  }

  Future<void> _eliminarInforme(int informeId) async {
    try {
      final url = Uri.parse('${widget.apiUrl}/api/v1/informes/$informeId');
      final res = await http.delete(url);
      if (res.statusCode == 200) {
        _mostrarMensaje('Informe eliminado');
        await _cargarPerfil();
      } else {
        _mostrarMensaje('Error al eliminar (${res.statusCode})');
      }
    } catch (e) {
      _mostrarMensaje('Error de red al eliminar: $e');
    }
  }

  void _mostrarMensaje(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(texto)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi Perfil Médico'),
        backgroundColor: Colors.redAccent,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre completo',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Introduce tu nombre completo' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _grupoSanguineo,
                decoration: const InputDecoration(
                  labelText: 'Grupo sanguíneo',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.bloodtype, color: Colors.red),
                ),
                items: _grupos
                    .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                    .toList(),
                onChanged: (val) => setState(() => _grupoSanguineo = val!),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _alergiasCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Alergias conocidas',
                  hintText: 'Ej. Penicilina, frutos secos, látex...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.warning_amber_rounded, color: Colors.orange),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _medicacionCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Medicación habitual',
                  hintText: 'Ej. Enalapril 10mg (mañana), Sintrom...',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.medication),
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _guardando ? null : _guardarPerfil,
                icon: _guardando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save),
                label: Text(_guardando ? 'Guardando...' : 'Guardar Perfil Médico'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
              const Divider(height: 40),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Informes Médicos (PDF)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  OutlinedButton.icon(
                    onPressed: _adjuntarPdfs,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Adjuntar PDF'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_informes.isEmpty)
                const Text(
                  'No hay informes médicos adjuntos.',
style: TextStyle(color: Colors.grey),
)
else
ListView.builder(
shrinkWrap: true,
physics: const NeverScrollableScrollPhysics(),
itemCount: _informes.length,
itemBuilder: (context, index) {
final inf = _informes[index];
return Card(
child: ListTile(
onTap: () => _abrirPdf(inf['id'], inf['nombre_archivo']),
leading: const Icon(Icons.picture_as_pdf, color: Colors.red, size: 32),
title: Text(
inf['nombre_archivo'],
maxLines: 1,
overflow: TextOverflow.ellipsis,
),
subtitle: Text('Subido: ${inf['fecha_subida']}'),
trailing: Row(
mainAxisSize: MainAxisSize.min,
children: [
IconButton(
tooltip: 'Ver / Descargar PDF',
icon: const Icon(Icons.visibility, color: Colors.blueAccent),
onPressed: () => _abrirPdf(inf['id'], inf['nombre_archivo']),
),
IconButton(
tooltip: 'Eliminar PDF',
icon: const Icon(Icons.delete_outline, color: Colors.grey),
onPressed: () => _eliminarInforme(inf['id']),
),
],
),
),
);
},
),
],
),
),
),
);
}
}