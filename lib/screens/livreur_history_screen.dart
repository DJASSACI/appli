import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/livraison.dart';
import '../services/api_service.dart';

class LivreurHistoryScreen extends StatefulWidget {
  const LivreurHistoryScreen({super.key});

  @override
  State<LivreurHistoryScreen> createState() => _LivreurHistoryScreenState();
}

class _LivreurHistoryScreenState extends State<LivreurHistoryScreen> {
  static const Color _orange = Color(0xFFF47721);
  static const Color _orangeLight = Color(0xFFFFB15C);
  static const Color _background = Color(0xFFF8F7F5);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _dark = Color(0xFF171717);
  static const Color _muted = Color(0xFF8A8A8A);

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
      final response = await ApiService.instance.getLivreurHistory();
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
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _white,
        foregroundColor: _dark,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: _orange),
          onPressed: () => context.go('/livreur/missions'),
        ),
        title: const Text('Mon historique de livraisons', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh, color: _orange)),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_error!),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _load,
                        style: ElevatedButton.styleFrom(backgroundColor: _orange),
                        child: const Text('Actualiser'),
                      ),
                    ],
                  ),
                )
              : _list.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.history, size: 48, color: _orangeLight),
                          SizedBox(height: 12),
                          Text("Vous n'avez pas encore effectué de livraison.", style: TextStyle(color: _muted)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      color: _orange,
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _list.length,
                        itemBuilder: (context, index) => _HistoryCard(livraison: _list[index]),
                      ),
                    ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final Livraison livraison;
  const _HistoryCard({required this.livraison});

  static const Color _orange = Color(0xFFF47721);
  static const Color _dark = Color(0xFF171717);
  static const Color _muted = Color(0xFF8A8A8A);

  String get _statusLabel {
    switch (livraison.status) {
      case 'en_attente_livreur':
        return 'En attente de livreur';
      case 'attribuee':
        return 'Attribuée';
      case 'recuperee':
        return 'Colis récupéré';
      case 'en_cours':
        return 'En cours de livraison';
      case 'livree':
        return 'Livrée';
      case 'annulee':
        return 'Annulée';
      default:
        return livraison.status;
    }
  }

  Color get _statusColor {
    switch (livraison.status) {
      case 'en_attente_livreur':
        return _muted;
      case 'attribuee':
        return const Color(0xFF1976D2);
      case 'recuperee':
        return const Color(0xFF5E35B1);
      case 'en_cours':
        return _orange;
      case 'livree':
        return const Color(0xFF2E7D32);
      case 'annulee':
        return const Color(0xFFC62828);
      default:
        return _muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasFee = livraison.deliveryFee != null;
    final pkg = (livraison.packageDescription != null && livraison.packageDescription!.trim().isNotEmpty)
        ? livraison.packageDescription!.trim()
        : 'Colis';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.inventory_2, color: _orange),
                const SizedBox(width: 8),
                Expanded(child: Text(pkg, style: const TextStyle(fontWeight: FontWeight.bold, color: _dark))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _statusLabel,
                    style: TextStyle(color: _statusColor, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.my_location, size: 16, color: _muted),
              const SizedBox(width: 6),
              Expanded(child: Text('Départ: ${livraison.pickupAddress ?? ''}', style: const TextStyle(color: _dark))),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.location_on, size: 16, color: _muted),
              const SizedBox(width: 6),
              Expanded(child: Text('Destination: ${livraison.deliveryAddress ?? ''}', style: const TextStyle(color: _dark))),
            ]),
            if (hasFee) ...[
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.payments, size: 16, color: _orange),
                const SizedBox(width: 6),
                Text('${livraison.deliveryFee} FCFA', style: const TextStyle(color: _orange, fontWeight: FontWeight.bold)),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}