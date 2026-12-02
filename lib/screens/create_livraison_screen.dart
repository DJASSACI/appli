import 'dart:convert';
import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';

class CreateLivraisonScreen extends StatefulWidget {
  // Paramètres de préremplissage (tous facultatifs -> compatibilité avec les appels existants).
  // Utilisés pour les commandes promotionnelles ouvertes depuis l'espace administrateur.
  final String? initialOrderId;
  final String? initialBuyerName;
  final String? initialBuyerPhone;
  final String? initialCommune;
  final String? initialQuartier;
  final double? initialDeliveryLat;
  final double? initialDeliveryLon;
  final String? initialPackageDescription;
  final String? initialReturnTo;

  const CreateLivraisonScreen({
    super.key,
    this.initialOrderId,
    this.initialBuyerName,
    this.initialBuyerPhone,
    this.initialCommune,
    this.initialQuartier,
    this.initialDeliveryLat,
    this.initialDeliveryLon,
    this.initialPackageDescription,
    this.initialReturnTo,
  });

  @override
  State<CreateLivraisonScreen> createState() => _CreateLivraisonScreenState();
}

class _CreateLivraisonScreenState extends State<CreateLivraisonScreen> {
  @override
  void initState() {
    super.initState();
    final user = Provider.of<AuthProvider>(context, listen: false).user;
    if (user != null) {
      _senderName.text = '${user.nom} ${user.prenom}'.trim();
      _senderPhone.text = user.numero;
      _senderCommune.text = user.address;
    }
    // Préremplissage optionnel (commande promotionnelle) : uniquement les infos disponibles.
    final w = widget;
    if (w.initialOrderId != null && w.initialOrderId!.trim().isNotEmpty) {
      _orderId.text = w.initialOrderId!.trim();
    }
    if (w.initialBuyerName != null) _buyerName.text = w.initialBuyerName!;
    if (w.initialBuyerPhone != null) _buyerPhone.text = w.initialBuyerPhone!;
    if (w.initialCommune != null) _deliveryCommune.text = w.initialCommune!;
    if (w.initialQuartier != null) _deliveryQuartier.text = w.initialQuartier!;
    if (w.initialPackageDescription != null) {
      _packageDescription.text = w.initialPackageDescription!;
    }
    if (w.initialDeliveryLat != null && w.initialDeliveryLon != null) {
      _deliveryLat = w.initialDeliveryLat;
      _deliveryLon = w.initialDeliveryLon;
      _destinationReady = true;
    }
  }
  final _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;
  bool _isLocating = false;
  bool _pickupReady = false;
  bool _destinationReady = false;

  String _vehicleType = 'moto';
  static const Map<String, Map<String, num>> _vehicleRates = {
    'moto': {'base': 1000, 'includedKm': 3, 'perKm': 200},
    'voiture': {'base': 3500, 'includedKm': 3, 'perKm': 300},
    'velo': {'base': 500, 'includedKm': 2, 'perKm': 100},
  };
  static const Map<String, String> _vehicleLabels = {
    'moto': 'Moto',
    'voiture': 'Voiture',
    'velo': 'Vélo',
  };
  static const Map<String, IconData> _vehicleIcons = {
    'moto': Icons.two_wheeler,
    'voiture': Icons.directions_car,
    'velo': Icons.pedal_bike,
  };
  static const List<String> _vehicleTypes = ['moto', 'voiture', 'velo'];

  double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180;
    final dLon = (lon2 - lon1) * math.pi / 180;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180) *
            math.cos(lat2 * math.pi / 180) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  int? _estimateFee() {
    if (_pickupLat == null || _pickupLon == null || _deliveryLat == null || _deliveryLon == null) {
      return null;
    }
    final dist = _haversineKm(_pickupLat!, _pickupLon!, _deliveryLat!, _deliveryLon!);
    if (dist.isNaN || dist < 0) return null;
    final rate = _vehicleRates[_vehicleType]!;
    final perKm = rate['perKm']!;
    final base = rate['base']!;
    final includedKm = rate['includedKm']!;
    if (dist <= includedKm) return base.toInt();
    return (base + (dist - includedKm) * perKm).round();
  }

  final _senderName = TextEditingController();
  final _senderPhone = TextEditingController();
  final _senderCommune = TextEditingController();
  final _senderQuartier = TextEditingController();
  final _senderRepere = TextEditingController();

  final _buyerName = TextEditingController();
  final _buyerPhone = TextEditingController();
  final _pickupAddress = TextEditingController();
  final _deliveryCommune = TextEditingController();
  final _deliveryQuartier = TextEditingController();
  final _deliveryRepere = TextEditingController();
  final _packageDescription = TextEditingController();
  final _orderId = TextEditingController();

  double? _pickupLat;
  double? _pickupLon;
  double? _deliveryLat;
  double? _deliveryLon;

  static const Color _orangePrimary = Color(0xFFF47721);
  static const Color _dark = Color(0xFF171717);

  Future<void> _useMyLocation() async {
    setState(() => _isLocating = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Permission localisation refusée')));
        return;
      }
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('GPS désactivé. Activez la localisation.')));
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      setState(() {
        _pickupLat = pos.latitude;
        _pickupLon = pos.longitude;
        _pickupReady = true;
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Position récupérée')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur localisation: $e')));
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  DateTime? _lastGeocode;

  Future<void> _geocodeDestination() async {
    final now = DateTime.now();
    if (_lastGeocode != null && now.difference(_lastGeocode!).inMilliseconds < 1000) {
      await Future.delayed(const Duration(milliseconds: 1000));
    }
    _lastGeocode = DateTime.now();
    final parts = [
      _deliveryQuartier.text.trim(),
      _deliveryCommune.text.trim(),
      _deliveryRepere.text.trim(),
      'Abidjan',
      'Côte d\'Ivoire',
    ].where((e) => e.isNotEmpty).join(', ');
    if (parts.trim().isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Renseignez commune et quartier')));
      return;
    }
    try {
      final uri = Uri.parse('https://nominatim.openstreetmap.org/search').replace(queryParameters: {
        'q': parts,
        'format': 'json',
        'limit': '5',
      });
      final res = await http.get(uri, headers: {'User-Agent': 'DJASSACI/1.0 (livraison)'});
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final list = jsonDecode(res.body) as List<dynamic>;
      if (list.isEmpty) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Aucune position trouvée. Vérifiez l\'adresse.')));
        return;
      }
      if (!mounted) return;
      final chosen = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (c) => SimpleDialog(
          title: const Text('Choisir la position'),
          children: list.map((e) {
            final m = e as Map<String, dynamic>;
            return SimpleDialogOption(
              onPressed: () => Navigator.pop(c, m),
              child: Text(m['display_name']?.toString() ?? ''),
            );
          }).toList(),
        ),
      );
      if (chosen == null) return;
      final lat = double.tryParse(chosen['lat']?.toString() ?? '');
      final lon = double.tryParse(chosen['lon']?.toString() ?? '');
      if (lat == null || lon == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Coordonnées invalides')));
        return;
      }
      setState(() {
        _deliveryLat = lat;
        _deliveryLon = lon;
        _destinationReady = true;
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Position destination confirmée')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur géocodage: $e')));
    }
  }
  Future<void> _useSharedPosition() async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Position partagée'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'Coller le lien ou les coordonnées'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, controller.text.trim()), child: const Text('Valider')),
        ],
      ),
    );
    if (text == null || text.isEmpty) return;
    final regex = RegExp(r'(-?\d{1,3}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)');
    final match = regex.firstMatch(text);
    if (match == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Coordonnées introuvables dans le texte')));
      return;
    }
    final lat = double.tryParse(match.group(1)!);
    final lon = double.tryParse(match.group(2)!);
    if (lat == null || lon == null) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Coordonnées invalides')));
      return;
    }
    setState(() {
      _deliveryLat = lat;
      _deliveryLon = lon;
      _destinationReady = true;
    });
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Position destination récupérée')));
  }

  Future<(double, double)?> _geocodeFirst(String query) async {
    try {
      final uri = Uri.parse('https://nominatim.openstreetmap.org/search').replace(queryParameters: {
        'q': query,
        'format': 'json',
        'limit': '1',
      });
      final res = await http.get(uri, headers: {'User-Agent': 'DJASSACI/1.0 (livraison)'});
      if (res.statusCode != 200) return null;
      final list = jsonDecode(res.body) as List<dynamic>;
      if (list.isEmpty) return null;
      final m = list.first as Map<String, dynamic>;
      final lat = double.tryParse(m['lat']?.toString() ?? '');
      final lon = double.tryParse(m['lon']?.toString() ?? '');
      if (lat == null || lon == null) return null;
      return (lat, lon);
    } catch (_) {
      return null;
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_pickupReady || _pickupLat == null || _pickupLon == null) {
      final latLon = await _geocodeFirst('${_senderQuartier.text}, ${_senderCommune.text}, ${_senderRepere.text}, Abidjan, Côte d\'Ivoire');
      if (latLon == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Position expéditeur introuvable')));
        return;
      }
      _pickupLat = latLon.$1;
      _pickupLon = latLon.$2;
      _pickupReady = true;
    }
    if (!_destinationReady || _deliveryLat == null || _deliveryLon == null) {
      final latLon = await _geocodeFirst('${_deliveryQuartier.text}, ${_deliveryCommune.text}, ${_deliveryRepere.text}, Abidjan, Côte d\'Ivoire');
      if (latLon != null) {
        _deliveryLat = latLon.$1;
        _deliveryLon = latLon.$2;
        _destinationReady = true;
      }
    }
    setState(() => _isSubmitting = true);
    try {
      final deliveryAddress = '${_deliveryCommune.text.trim()} - ${_deliveryQuartier.text.trim()} - ${_deliveryRepere.text.trim()}'.trim();
      final data = {
        'buyerName': _buyerName.text.trim(),
        'buyerPhone': _buyerPhone.text.trim(),
        'pickupAddress': _pickupAddress.text.trim().isEmpty ? 'Position GPS' : _pickupAddress.text.trim(),
        'pickupLatitude': _pickupLat,
        'pickupLongitude': _pickupLon,
        'deliveryAddress': deliveryAddress,
        'deliveryLatitude': _deliveryLat,
        'deliveryLongitude': _deliveryLon,
        'packageDescription': _packageDescription.text.trim(),
        'vehicleType': _vehicleType,
      };
      if (_orderId.text.trim().isNotEmpty) data['orderId'] = _orderId.text.trim();
      final response = await ApiService.instance.createLivraison(data);
      if (!mounted) return;
      if (response.statusCode == 201) {
        final created = response.data?['livraison'] as Map<String, dynamic>?;
        final status = created?['deliveryFeeStatus']?.toString();
        final feeIsNull = created?['deliveryFee'] == null;
        if (status == 'a_calculer' || feeIsNull) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Position du destinataire non déterminée'),
              content: const Text('Votre livraison a bien été créée. Contactez le livreur afin qu\'il évalue la distance et vous communique les frais de livraison avant la prise en charge du colis.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
              ],
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Livraison créée')));
        }
        if (!mounted) return;
        context.go(widget.initialReturnTo ?? '/seller/livraisons');
      } else {
        throw Exception(response.data?['error'] ?? 'Échec');
      }
    } catch (e) {
      if (!mounted) return;
      // 409 : une livraison active existe déjà -> ne pas créer de doublon,
      // proposer d'ouvrir la livraison existante si l'identifiant est fourni.
      if (e is DioException && e.response?.statusCode == 409) {
        final data409 = e.response?.data;
        final livraisonId =
            (data409 is Map) ? data409['livraisonId']?.toString() : null;
        final open = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Livraison déjà existante'),
            content: Text(livraisonId != null
                ? 'Une livraison active existe déjà pour cette commande. Voulez-vous ouvrir la livraison existante ?'
                : 'Une livraison active existe déjà pour cette commande.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Rester')),
              if (livraisonId != null)
                TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Ouvrir')),
            ],
          ),
        );
        if (open == true && livraisonId != null && livraisonId.isNotEmpty) {
          if (!mounted) return;
          context.push('/livraison/$livraisonId');
        }
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _buildEstimateBanner() {
    final fee = _estimateFee();
    if (fee == null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFF8F7F5), borderRadius: BorderRadius.circular(12)),
        child: Row(children: const [
          Icon(Icons.info_outline, color: _orangePrimary, size: 20),
          SizedBox(width: 8),
          Expanded(child: Text('Les frais seront calculés ultérieurement (destination non géolocalisée).', style: TextStyle(color: _dark))),
        ]),
      );
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _orangePrimary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.payments, color: _orangePrimary, size: 20),
            const SizedBox(width: 8),
            Text('Estimation : $fee FCFA', style: const TextStyle(color: _orangePrimary, fontWeight: FontWeight.bold, fontSize: 16)),
          ]),
          const SizedBox(height: 4),
          const Text('Montant estimatif. Le backend calcule le montant définitif.', style: TextStyle(color: _dark, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController c, {bool required = true, TextInputType? keyboardType, IconData? icon}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: icon != null ? Icon(icon, color: _orangePrimary) : null,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: _orangePrimary)),
        ),
        validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'Obligatoire' : null : null,
      ),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Icon(icon, color: _orangePrimary), const SizedBox(width: 8), Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _dark))]),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F5),
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/profile')),
        backgroundColor: Colors.white,
        foregroundColor: _dark,
        elevation: 0,
        title: const Text('Créer une livraison', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _section('Récupération du colis', Icons.my_location, [
              ElevatedButton.icon(
                onPressed: _isLocating ? null : _useMyLocation,
                icon: const Icon(Icons.gps_fixed),
                label: Text(_isLocating ? 'Localisation...' : (_pickupReady ? 'Position récupérée' : 'Utiliser ma localisation')),
                style: ElevatedButton.styleFrom(backgroundColor: _orangePrimary, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 48)),
              ),
              const SizedBox(height: 8),
              _field('Repère de récupération (optionnel)', _pickupAddress, required: false, icon: Icons.place),
            ]),
            _section('Expéditeur', Icons.person_pin_circle, [
              _field('Nom et prénom', _senderName, icon: Icons.person),
              _field('Téléphone', _senderPhone, keyboardType: TextInputType.phone, icon: Icons.phone),
              _field('Commune', _senderCommune, icon: Icons.location_city),
              _field('Quartier', _senderQuartier, icon: Icons.home),
              _field('Repère / indication', _senderRepere, required: false, icon: Icons.place),
              ElevatedButton.icon(
                onPressed: _isLocating ? null : _useMyLocation,
                icon: const Icon(Icons.gps_fixed),
                label: Text(_isLocating ? 'Localisation...' : (_pickupReady ? 'Position récupérée' : 'Utiliser ma position GPS')),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _orangePrimary, side: const BorderSide(color: _orangePrimary), minimumSize: const Size(double.infinity, 48)),
              ),
            ]),
            _section('Où livrer le colis ?', Icons.location_on, [
              _field('Nom du destinataire', _buyerName, icon: Icons.person),
              _field('Téléphone du destinataire', _buyerPhone, keyboardType: TextInputType.phone, icon: Icons.phone),
              _field('Commune', _deliveryCommune, icon: Icons.location_city),
              _field('Quartier', _deliveryQuartier, icon: Icons.home),
              _field('Repère / indication', _deliveryRepere, required: false, icon: Icons.place),
              ElevatedButton.icon(
                onPressed: _geocodeDestination,
                icon: const Icon(Icons.search),
                label: const Text('Localiser la destination'),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: _orangePrimary, side: const BorderSide(color: _orangePrimary), minimumSize: const Size(double.infinity, 48)),
              ),
            ]),
            _section('Moyen de transport', Icons.two_wheeler, [
              Row(
                children: _vehicleTypes.map((type) {
                  final selected = _vehicleType == type;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _vehicleType = type),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: selected ? _orangePrimary.withValues(alpha: 0.12) : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: selected ? _orangePrimary : Colors.grey.shade300, width: selected ? 2 : 1),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_vehicleIcons[type], size: 30, color: selected ? _orangePrimary : _dark),
                              const SizedBox(height: 6),
                              Text(_vehicleLabels[type] ?? type, style: TextStyle(color: selected ? _orangePrimary : _dark, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Icon(selected ? Icons.check_circle : Icons.circle_outlined, size: 16, color: selected ? _orangePrimary : Colors.grey),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              _buildEstimateBanner(),
            ]),
            _section('Informations du colis', Icons.inventory_2, [
              _field('Description du colis', _packageDescription, required: false, icon: Icons.description),
              _field('orderId (optionnel)', _orderId, required: false, icon: Icons.receipt_long),
            ]),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(backgroundColor: _orangePrimary, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
              child: _isSubmitting ? const CircularProgressIndicator(color: Colors.white) : const Text('Créer la livraison', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}