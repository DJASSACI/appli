import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';

class LivreurRegistrationScreen extends StatefulWidget {
  const LivreurRegistrationScreen({super.key});

  @override
  State<LivreurRegistrationScreen> createState() => _LivreurRegistrationScreenState();
}

class _LivreurRegistrationScreenState extends State<LivreurRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;
  bool _isPickingImage = false;

  final _nomController = TextEditingController();
  final _prenomController = TextEditingController();
  final _telephoneController = TextEditingController();
  final _villeController = TextEditingController();
  final _communeController = TextEditingController();
  final _quartierController = TextEditingController();

  String _vehicleType = 'moto';
  final _brandController = TextEditingController();
  final _modelController = TextEditingController();
  final _plateController = TextEditingController();
  final _zoneController = TextEditingController();

  File? _profilePhoto;
  File? _identityPhoto;
  File? _licensePhoto;
  File? _vehiclePhoto;

  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    if (user != null) {
      _nomController.text = user.nom;
      _prenomController.text = user.prenom;
      _telephoneController.text = user.numero;
      _villeController.text = user.address;
    }
  }

  @override
  void dispose() {
    _nomController.dispose();
    _prenomController.dispose();
    _telephoneController.dispose();
    _villeController.dispose();
    _communeController.dispose();
    _quartierController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _plateController.dispose();
    _zoneController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(void Function(File) onPicked) async {
    if (_isPickingImage) return;
    setState(() => _isPickingImage = true);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
      if (picked == null) return;
      final file = File(picked.path);
      if (!await file.exists()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Image introuvable')));
        return;
      }
      setState(() => onPicked(file));
    } on PlatformException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sélection image impossible: ${e.code}')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<String> _uploadUnsigned(File file, String folder) async {
    const cloudName = 'drnoh6zfx';
    const uploadPreset = 'djassa_preset';
    final uri = Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload');
    final request = http.MultipartRequest('POST', uri);
    request.fields['upload_preset'] = uploadPreset;
    request.fields['folder'] = folder;
    request.files.add(await http.MultipartFile.fromPath('file', file.path));
    final response = await request.send();
    final res = await http.Response.fromStream(response);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Upload failed: ${response.statusCode} ${res.body}');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    if (json['secure_url'] == null) throw Exception('Upload failed: secure_url manquant');
    return json['secure_url'].toString();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_confirmed) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Veuillez confirmer les informations')));
      return;
    }
    if (_identityPhoto == null || _vehiclePhoto == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Documents obligatoires manquants')));
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final profileUrl = _profilePhoto != null ? await _uploadUnsigned(_profilePhoto!, 'livreurs/profils') : null;
      final identityUrl = await _uploadUnsigned(_identityPhoto!, 'livreurs/identites');
      final licenseUrl = _licensePhoto != null ? await _uploadUnsigned(_licensePhoto!, 'livreurs/permis') : null;
      final vehicleUrl = await _uploadUnsigned(_vehiclePhoto!, 'livreurs/vehicules');

      final payload = {
        'nom': _nomController.text.trim(),
        'prenom': _prenomController.text.trim(),
        'telephone': _telephoneController.text.trim(),
        'ville': _villeController.text.trim(),
        'commune': _communeController.text.trim(),
        'quartier': _quartierController.text.trim(),
        'profilePhoto': profileUrl,
        'vehicleType': _vehicleType,
        'vehicleBrand': _brandController.text.trim(),
        'vehicleModel': _modelController.text.trim(),
        'vehiclePlate': _plateController.text.trim(),
        'workZone': _zoneController.text.trim(),
        'documents': {
          'identity': identityUrl,
          'license': licenseUrl,
          'vehicle': vehicleUrl,
          'others': <String>[],
        },
        'confirmation': true,
      };

      final response = await ApiService.instance.post('/api/livreurs/apply', data: payload);
      if (!mounted) return;
      if (response.statusCode == 201) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Félicitations ! Votre demande pour devenir livreur DJASSACI a été envoyée avec succès. Notre équipe examinera votre dossier et vous informera de sa décision.')));
        context.go('/profile');
      } else {
        throw Exception(response.data?['error'] ?? 'Échec');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: ${e.toString()}')));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _section(String title, List<Widget> children) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFFF47721))),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController controller, {bool required = true}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'Champ obligatoire' : null : null,
      ),
    );
  }

  Widget _imagePicker(String label, File? file, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: onTap,
            child: Container(
              height: 120,
              width: double.infinity,
              decoration: BoxDecoration(border: Border.all(color: Colors.grey), borderRadius: BorderRadius.circular(8)),
              child: file == null
                  ? const Center(child: Icon(Icons.add_a_photo))
                  : Image.file(file, fit: BoxFit.cover),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/profile')), title: const Text('DEVENIR LIVREUR DJASSACI')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Rejoignez notre réseau de partenaires livreurs. Remplissez les informations ci-dessous pour soumettre votre demande. Notre équipe examinera votre candidature avant de vous donner accès aux missions de livraison.'),
            const SizedBox(height: 16),
            _section('INFORMATIONS PERSONNELLES', [
              _field('Nom', _nomController),
              _field('Prénom', _prenomController),
              _field('Numéro de téléphone', _telephoneController),
              _field('Ville', _villeController),
              _field('Commune', _communeController),
              _field('Quartier de résidence', _quartierController),
              _imagePicker('Photo de profil', _profilePhoto, () => _pickImage((f) => _profilePhoto = f)),
            ]),
            _section('INFORMATIONS SUR LE VÉHICULE', [
              DropdownButtonFormField<String>(
                value: _vehicleType,
                items: const [
                  DropdownMenuItem(value: 'moto', child: Text('Moto')),
                  DropdownMenuItem(value: 'voiture', child: Text('Voiture')),
                  DropdownMenuItem(value: 'velo', child: Text('Vélo')),
                ],
                onChanged: (v) => setState(() => _vehicleType = v ?? 'moto'),
                decoration: const InputDecoration(labelText: 'Type de véhicule', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              _field('Marque du véhicule', _brandController),
              _field('Modèle', _modelController, required: false),
              _field('Numéro d\'immatriculation', _plateController, required: false),
              _field('Zone de livraison souhaitée', _zoneController),
            ]),
            _section('DOCUMENTS JUSTIFICATIFS', [
              _imagePicker('Photo de la pièce d\'identité', _identityPhoto, () => _pickImage((f) => _identityPhoto = f)),
              _imagePicker('Photo du permis de conduire', _licensePhoto, () => _pickImage((f) => _licensePhoto = f)),
              _imagePicker('Photo du véhicule', _vehiclePhoto, () => _pickImage((f) => _vehiclePhoto = f)),
            ]),
            CheckboxListTile(
              value: _confirmed,
              onChanged: (v) => setState(() => _confirmed = v ?? false),
              title: const Text('Je confirme que les informations fournies sont exactes et que les documents transmis m\'appartiennent.'),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submit,
              child: _isSubmitting
                  ? const CircularProgressIndicator()
                  : const Text('SOUMETTRE MA CANDIDATURE'),
            ),
          ],
        ),
      ),
    );
  }
}