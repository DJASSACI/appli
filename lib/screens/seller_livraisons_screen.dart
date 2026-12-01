import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/livraison.dart';
import '../services/api_service.dart';

IconData vehicleIconFor(String? type) {
  switch (type) {
    case 'moto':
      return Icons.two_wheeler;
    case 'voiture':
      return Icons.directions_car;
    case 'velo':
      return Icons.pedal_bike;
    default:
      return Icons.local_shipping;
  }
}

String vehicleLabelFor(String? type) {
  switch (type) {
    case 'moto':
      return 'Moto';
    case 'voiture':
      return 'Voiture';
    case 'velo':
      return 'Vélo';
    default:
      return 'Véhicule non renseigné';
  }
}

const Color _kOrange = Color(0xFFF47721);
const Color _kOrangeLight = Color(0xFFFFB15C);
const Color _kBlack = Color(0xFF171717);
const Color _kBg = Color(0xFFF8F7F5);

String livraisonStatusLabel(String status) {
  switch (status) {
    case 'en_attente_livreur':
      return "En attente d'un livreur";
    case 'attribuee':
      return 'Livreur attribué';
    case 'recuperee':
      return 'Colis récupéré';
    case 'en_cours':
      return 'Livraison en cours';
    case 'livree':
      return 'Livraison terminée';
    case 'annulee':
      return 'Livraison annulée';
    default:
      return status.isEmpty ? 'Statut inconnu' : status;
  }
}

Color livraisonStatusColor(String status) {
  switch (status) {
    case 'en_attente_livreur':
      return _kOrangeLight;
    case 'attribuee':
      return _kOrange;
    case 'recuperee':
    case 'en_cours':
      return _kOrange;
    case 'livree':
      return const Color(0xFF2E7D32);
    case 'annulee':
      return const Color(0xFFC62828);
    default:
      return _kBlack;
  }
}

String? formatLivraisonDate(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  final dt = DateTime.tryParse(iso);
  if (dt == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
}

class SellerLivraisonsScreen extends StatefulWidget {
  const SellerLivraisonsScreen({super.key});

  @override
  State<SellerLivraisonsScreen> createState() => _SellerLivraisonsScreenState();
}

class _SellerLivraisonsScreenState extends State<SellerLivraisonsScreen> {
  bool _isLoading = true;
  String? _error;
  List<Livraison> _list = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await ApiService.instance.getMyLivraisons();
      if (!mounted) return;
      if (response.statusCode == 200) {
        final list = response.data['livraisons'] as List? ?? [];
        final seen = <String>{};
        final mapped = <Livraison>[];
        for (final e in list) {
          final lv = Livraison.fromJson(Map<String, dynamic>.from(e));
          if (seen.add(lv.id)) mapped.add(lv);
        }
        setState(() {
          _list = mapped;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = 'Erreur serveur';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Erreur réseau';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/profile')),
        title: const Text('Mes livraisons'),
        backgroundColor: Colors.white,
        foregroundColor: _kBlack,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/livraison/create'),
        backgroundColor: _kOrange,
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(_kOrange)))
          : _error != null
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: const Text('Actualiser'))]))
              : RefreshIndicator(
                  color: _kOrange,
                  onRefresh: _load,
                  child: _list.isEmpty
                      ? ListView(children: const [SizedBox(height: 120), Center(child: Text('Aucune livraison'))])
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: _list.map((l) => _LivraisonCard(livraison: l)).toList(),
                        ),
                ),
    );
  }
}

class _LivraisonCard extends StatelessWidget {
  final Livraison livraison;
  const _LivraisonCard({required this.livraison});

  @override
  Widget build(BuildContext context) {
    final l = livraison;
    final date = formatLivraisonDate(l.createdAt);
    final color = livraisonStatusColor(l.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 0,
      color: Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.push('/seller/livraison/${l.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Livraison #${l.id}', style: const TextStyle(fontWeight: FontWeight.bold, color: _kBlack))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                    child: Text(livraisonStatusLabel(l.status), style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _InfoRow(icon: Icons.location_on_outlined, text: l.pickupAddress ?? 'Adresse de récupération non renseignée'),
              const SizedBox(height: 6),
              _InfoRow(icon: Icons.flag_outlined, text: l.deliveryAddress ?? 'Adresse de destination non renseignée'),
              _InfoRow(icon: vehicleIconFor(l.vehicleType), text: vehicleLabelFor(l.vehicleType)),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.payments_outlined, size: 16, color: _kOrange),
                  const SizedBox(width: 6),
                  Text(l.deliveryFee != null ? '${l.deliveryFee} FCFA' : 'Frais non renseignés', style: const TextStyle(color: _kBlack)),
                  const Spacer(),
                  if (date != null) Text(date, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: _kOrangeLight),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: const TextStyle(color: _kBlack))),
      ],
    );
  }
}