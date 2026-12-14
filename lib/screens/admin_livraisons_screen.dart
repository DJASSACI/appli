import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/livraison.dart';
import '../services/api_service.dart';
import '../services/livraison_location_socket.dart';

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
const Color _kWhite = Color(0xFFFFFFFF);

String _statusLabel(String status) {
  switch (_normalizedStatus(status)) {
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

Color _statusColor(String status) {
  switch (_normalizedStatus(status)) {
    case 'en_attente_livreur':
      return _kOrangeLight;
    case 'attribuee':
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

int _statusStep(String status) {
  switch (_normalizedStatus(status)) {
    case 'en_attente_livreur':
      return 0;
    case 'attribuee':
      return 1;
    case 'recuperee':
      return 2;
    case 'en_cours':
      return 3;
    case 'livree':
      return 4;
    default:
      return -1;
  }
}

String? _formatDate(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  final dt = DateTime.tryParse(iso);
  if (dt == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
}

// --- Supervision admin (affichage uniquement, aucune ecriture) ---

// Anciens statuts normalises pour l'affichage uniquement ; le statut
// enregistre en base n'est jamais modifie.
String _normalizedStatus(String status) => status == 'en_attente' ? 'en_attente_livreur' : status;

const Set<String> _knownStatuses = {
  'en_attente_livreur',
  'attribuee',
  'recuperee',
  'en_cours',
  'livree',
  'annulee',
};

// Negociation des frais active (statuts renvoyes par le backend).
bool _isNegotiating(Livraison l) =>
    ['pending', 'pending_seller_response', 'awaiting_seller'].contains(l.feeProposalStatus);

String _fmtAmount(num? v) {
  if (v == null) return 'Non disponible';
  return v == v.roundToDouble() ? '${v.toInt()}' : '$v';
}

String _fold(String s) {
  var out = s.toLowerCase();
  const map = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'å': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'î': 'i', 'ï': 'i',
    'ô': 'o', 'ö': 'o',
    'ù': 'u', 'û': 'u', 'ü': 'u',
    'ç': 'c', 'ÿ': 'y',
  };
  map.forEach((k, v) => out = out.replaceAll(k, v));
  return out;
}

String _feeSummary(Livraison l) {
  if (l.feeAgreedSource != null && l.deliveryFee != null) {
    final who = l.feeAgreedSource == 'vendeur' ? 'proposés par le vendeur' : 'proposés par le livreur';
    return 'Frais acceptés : ${_fmtAmount(l.deliveryFee)} FCFA ($who)';
  }
  if (_isNegotiating(l)) {
    final p = l.feeProposalStatus == 'pending_seller_response' ? l.sellerProposedFee : l.proposedFee;
    return p != null ? 'Frais en négociation : proposition ${_fmtAmount(p)} FCFA' : 'Frais en négociation';
  }
  if (l.deliveryFee != null) return '${_fmtAmount(l.deliveryFee)} FCFA';
  if (l.deliveryFeeStatus == 'a_calculer') return 'Frais à calculer';
  return 'Non disponible';
}

bool _matchesAlert(Livraison l, String key) {
  final st = _normalizedStatus(l.status);
  switch (key) {
    case 'pending24':
      if (st != 'en_attente_livreur') return false;
      final dt = DateTime.tryParse(l.createdAt ?? '');
      return dt != null && DateTime.now().difference(dt) > const Duration(hours: 24);
    case 'pendingNoLivreur':
      return st == 'en_attente_livreur' && (l.assignedLivreurId == null || l.assignedLivreurId!.isEmpty);
    case 'negotiation':
      return _isNegotiating(l);
    case 'gps':
      if (st != 'recuperee' && st != 'en_cours') return false;
      final age = _positionAge(l.livreurRecordedAt, DateTime.now());
      return age == null || age > const Duration(minutes: 10);
    case 'anomaly':
      if (!_knownStatuses.contains(st)) return true;
      return l.deliveryFeeStatus == 'a_calculer' && (st == 'recuperee' || st == 'en_cours' || st == 'livree');
    default:
      return false;
  }
}

String _proposalStatusLabel(String? s) {
  switch (s) {
    case 'pending':
      return 'En attente';
    case 'accepted':
      return 'Acceptée';
    case 'rejected':
      return 'Refusée';
    case 'invalidated':
      return 'Invalidée';
    default:
      return s ?? 'Non disponible';
  }
}

String _commissionStatusLabel(String? s) {
  switch (s) {
    case 'payee':
      return 'Payée';
    case 'reserve':
      return 'Réservée';
    case 'a_payer':
      return 'À payer';
    case 'confirmed':
      return 'Confirmée';
    case 'pending':
      return 'En attente';
    case 'failed':
      return 'Échouée';
    default:
      return s ?? 'Non disponible';
  }
}

String _feeStatusLabel(String? s) {
  switch (s) {
    case 'calcule':
      return 'Calculé';
    case 'a_calculer':
      return 'À calculer';
    default:
      return s ?? 'Non disponible';
  }
}

String _negotiationStatusLabel(String? s) {
  switch (s) {
    case 'pending':
      return 'Proposition du livreur en attente de réponse';
    case 'awaiting_seller':
      return 'En attente du montant du vendeur';
    case 'pending_seller_response':
      return 'Proposition du vendeur en attente du livreur';
    case 'accepted':
      return 'Frais acceptés';
    case 'rejected':
      return 'Proposition refusée';
    case 'released':
      return 'Libérée';
    default:
      return s ?? 'Non disponible';
  }
}

class _StatusFilter {
  final String label;
  final String? value;
  const _StatusFilter(this.label, this.value);
}

const List<_StatusFilter> _filters = [
  _StatusFilter('Toutes', null),
  _StatusFilter("En attente d'un livreur", 'en_attente_livreur'),
  _StatusFilter('Attribuées', 'attribuee'),
  _StatusFilter('En négociation des frais', '__negotiation__'),
  _StatusFilter('Récupérées', 'recuperee'),
  _StatusFilter('En cours', 'en_cours'),
  _StatusFilter('Terminées', 'livree'),
  _StatusFilter('Annulées', 'annulee'),
];

class AdminLivraisonsScreen extends StatefulWidget {
  const AdminLivraisonsScreen({super.key});

  @override
  State<AdminLivraisonsScreen> createState() => _AdminLivraisonsScreenState();
}

class _AdminLivraisonsScreenState extends State<AdminLivraisonsScreen> {
  bool _isLoading = true;
  String? _error;
  List<Livraison> _list = [];
  Map<String, Map<String, dynamic>> _raw = {};
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String? _statusFilter;
  String? _vehicleFilter;
  String _periodFilter = 'toutes';
  String? _alertFilter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await ApiService.instance.getAdminLivraisons();
      if (!mounted) return;
      if (response.statusCode == 200) {
        final list = response.data['livraisons'] as List? ?? [];
        final parsed = <Livraison>[];
        final raw = <String, Map<String, dynamic>>{};
        for (final e in list) {
          final m = Map<String, dynamic>.from(e as Map);
          final lv = Livraison.fromJson(m);
          parsed.add(lv);
          raw[lv.id] = m;
        }
        setState(() {
          _list = parsed;
          _raw = raw;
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

  Map<String, int> get _counts {
    final c = <String, int>{
      'total': _list.length,
      'en_attente_livreur': 0,
      'attribuee': 0,
      'recuperee': 0,
      'en_cours': 0,
      'livree': 0,
      'annulee': 0,
      'negotiation': 0,
    };
    for (final l in _list) {
      final st = _normalizedStatus(l.status);
      if (c.containsKey(st)) c[st] = c[st]! + 1;
      if (_isNegotiating(l)) c['negotiation'] = c['negotiation']! + 1;
    }
    return c;
  }

  // Alertes calculees depuis les donnees recues (masquees si compteur a zero).
  List<Map<String, dynamic>> get _alerts {
    final defs = <String, String>{
      'pending24': 'En attente depuis plus de 24 h',
      'pendingNoLivreur': 'En attente sans livreur',
      'negotiation': 'Négociations actives',
      'gps': 'GPS absent ou ancien (> 10 min)',
      'anomaly': 'Anomalies détectées',
    };
    final out = <Map<String, dynamic>>[];
    defs.forEach((key, label) {
      final n = _list.where((l) => _matchesAlert(l, key)).length;
      if (n > 0) out.add({'key': key, 'label': label, 'count': n});
    });
    return out;
  }

  bool get _hasActiveFilters =>
      _statusFilter != null || _vehicleFilter != null || _periodFilter != 'toutes' || _alertFilter != null || _query.isNotEmpty;

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _statusFilter = null;
      _vehicleFilter = null;
      _periodFilter = 'toutes';
      _alertFilter = null;
    });
  }

  List<Livraison> get _filtered {
    final q = _fold(_query.trim());
    final now = DateTime.now();
    final items = _list.where((l) {
      final st = _normalizedStatus(l.status);
      if (_statusFilter == '__negotiation__') {
        if (!_isNegotiating(l)) return false;
      } else if (_statusFilter != null && st != _statusFilter) {
        return false;
      }
      if (_alertFilter != null && !_matchesAlert(l, _alertFilter!)) return false;
      if (_vehicleFilter == '__unknown__') {
        if (l.vehicleType != null && ['moto', 'voiture', 'velo'].contains(l.vehicleType)) return false;
      } else if (_vehicleFilter != null && l.vehicleType != _vehicleFilter) {
        return false;
      }
      if (_periodFilter != 'toutes') {
        final dt = DateTime.tryParse(l.createdAt ?? '');
        if (dt == null) return false;
        if (_periodFilter == 'aujourd_hui' && !(dt.year == now.year && dt.month == now.month && dt.day == now.day)) return false;
        if (_periodFilter == '7j' && dt.isBefore(now.subtract(const Duration(days: 7)))) return false;
        if (_periodFilter == '30j' && dt.isBefore(now.subtract(const Duration(days: 30)))) return false;
      }
      if (q.isNotEmpty) {
        final hay = _fold([
          l.id,
          l.sellerName ?? '',
          l.buyerName ?? '',
          l.livreurNom ?? '',
          l.sellerPhone ?? '',
          l.buyerPhone ?? '',
          l.livreurPhone ?? '',
        ].join(' '));
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    // Livraisons recentes en premier (createdAt descendant, updatedAt en repli).
    items.sort((a, b) {
      final da = DateTime.tryParse(a.createdAt ?? '') ?? DateTime.tryParse(a.updatedAt ?? '');
      final db = DateTime.tryParse(b.createdAt ?? '') ?? DateTime.tryParse(b.updatedAt ?? '');
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return db.compareTo(da);
    });
    return items;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kWhite,
        foregroundColor: _kBlack,
        elevation: 0,
        title: const Text('Gestion des livraisons', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(_kOrange)))
          : _error != null
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(_error!),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: const Text('Réessayer')),
                ]))
              : RefreshIndicator(
                  color: _kOrange,
                  onRefresh: _load,
                  child: Column(
                    children: [
                      _Counters(
                        counts: _counts,
                        selectedFilter: _alertFilter == null ? _statusFilter : '__alert__',
                        onTap: (value) => setState(() {
                          _statusFilter = value;
                          _alertFilter = null;
                        }),
                      ),
                      if (_alerts.isNotEmpty)
                        SizedBox(
                          height: 42,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                            children: _alerts.map((a) {
                              final key = a['key'] as String;
                              final selected = _alertFilter == key;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _alertFilter = selected ? null : key;
                                    if (!selected) _statusFilter = null;
                                  }),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: selected ? _kOrange : const Color(0xFFFFF3E0),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: _kOrangeLight),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.warning_amber_rounded, size: 15, color: selected ? _kWhite : _kOrange),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${a['label']} (${a['count']})',
                                          style: TextStyle(color: selected ? _kWhite : _kBlack, fontWeight: FontWeight.w600, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: TextField(
                          controller: _searchController,
                          onChanged: (v) => setState(() => _query = v),
                          decoration: InputDecoration(
                            hintText: 'Rechercher (identifiant, noms, téléphones)',
                            prefixIcon: const Icon(Icons.search, color: _kOrange),
                            filled: true,
                            fillColor: _kWhite,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String?>(
                                key: ValueKey('vehicle_$_vehicleFilter'),
                                initialValue: _vehicleFilter,
                                decoration: InputDecoration(
                                  isDense: true,
                                  filled: true,
                                  fillColor: _kWhite,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                ),
                                hint: const Text('Tous véhicules'),
                                items: const [
                                  DropdownMenuItem<String?>(value: null, child: Text('Tous véhicules')),
                                  DropdownMenuItem<String?>(value: 'moto', child: Text('Moto')),
                                  DropdownMenuItem<String?>(value: 'voiture', child: Text('Voiture')),
                                  DropdownMenuItem<String?>(value: 'velo', child: Text('Vélo')),
                                  DropdownMenuItem<String?>(value: '__unknown__', child: Text('Non renseigné')),
                                ],
                                onChanged: (v) => setState(() => _vehicleFilter = v),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                key: ValueKey('period_$_periodFilter'),
                                initialValue: _periodFilter,
                                decoration: InputDecoration(
                                  isDense: true,
                                  filled: true,
                                  fillColor: _kWhite,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                                ),
                                items: const [
                                  DropdownMenuItem<String>(value: 'toutes', child: Text('Toutes périodes')),
                                  DropdownMenuItem<String>(value: 'aujourd_hui', child: Text("Aujourd'hui")),
                                  DropdownMenuItem<String>(value: '7j', child: Text('7 derniers jours')),
                                  DropdownMenuItem<String>(value: '30j', child: Text('30 derniers jours')),
                                ],
                                onChanged: (v) => setState(() => _periodFilter = v ?? 'toutes'),
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          children: _filters.map((f) {
                            final selected = _alertFilter == null && _statusFilter == f.value;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(f.label),
                                selected: selected,
                                onSelected: (_) => setState(() {
                                  _statusFilter = f.value;
                                  _alertFilter = null;
                                }),
                                selectedColor: _kOrange,
                                labelStyle: TextStyle(color: selected ? _kWhite : _kBlack),
                                backgroundColor: _kWhite,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      if (_hasActiveFilters)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: TextButton.icon(
                              onPressed: _resetFilters,
                              icon: const Icon(Icons.filter_alt_off, size: 16, color: _kOrange),
                              label: const Text('Réinitialiser les filtres', style: TextStyle(color: _kOrange)),
                            ),
                          ),
                        ),
                      Expanded(child: _buildList()),
                    ],
                  ),
                ),
    );
  }

  Widget _buildList() {
    final items = _filtered;
    if (items.isEmpty) {
      return ListView(children: const [SizedBox(height: 80), Center(child: Text('Aucune livraison'))]);
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final l = items[index];
        return _LivraisonCard(livraison: l, onTap: () => _openDetail(l));
      },
    );
  }

  void _openDetail(Livraison l) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _LivraisonDetailAdmin(livraison: l, raw: _raw[l.id]),
    ));
  }
}

class _Counters extends StatelessWidget {
  final Map<String, int> counts;
  final String? selectedFilter;
  final ValueChanged<String?> onTap;
  const _Counters({required this.counts, required this.selectedFilter, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // [compteur, libelle, couleur, valeur de filtre associee]
    final items = <List<dynamic>>[
      ['total', 'Total', _kBlack, null],
      ['en_attente_livreur', "En attente d'un livreur", _kOrangeLight, 'en_attente_livreur'],
      ['attribuee', 'Attribuées', _kOrange, 'attribuee'],
      ['negotiation', 'En négociation des frais', _kOrange, '__negotiation__'],
      ['recuperee', 'Colis récupérés', _kOrange, 'recuperee'],
      ['en_cours', 'En cours', _kOrange, 'en_cours'],
      ['livree', 'Livrées', const Color(0xFF2E7D32), 'livree'],
      ['annulee', 'Annulées', const Color(0xFFC62828), 'annulee'],
    ];
    return SizedBox(
      height: 104,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        itemCount: items.length,
        itemBuilder: (context, index) {
          final key = items[index][0] as String;
          final label = items[index][1] as String;
          final color = items[index][2] as Color;
          final value = items[index][3] as String?;
          final selected = selectedFilter == value;
          return Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: () => onTap(value),
              child: Container(
                width: 132,
                decoration: BoxDecoration(
                  color: _kWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: selected ? _kOrange : Colors.transparent, width: 2),
                ),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('${counts[key] ?? 0}', style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 2),
                    Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _kBlack, fontSize: 12)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LivraisonCard extends StatelessWidget {
  final Livraison livraison;
  final VoidCallback onTap;
  const _LivraisonCard({required this.livraison, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l = livraison;
    final color = _statusColor(l.status);
    final date = _formatDate(l.createdAt);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 0,
      color: _kWhite,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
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
                    child: Text(_statusLabel(l.status), style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _InfoRow(icon: Icons.storefront_outlined, text: 'Expéditeur: ${l.sellerName ?? "Non disponible"}${(l.sellerPhone ?? '').isNotEmpty ? ' • ${l.sellerPhone}' : ''}'),
              _InfoRow(icon: Icons.person_outline, text: 'Destinataire: ${l.buyerName ?? "Non disponible"}${(l.buyerPhone ?? '').isNotEmpty ? ' • ${l.buyerPhone}' : ''}'),
              if ((l.livreurNom ?? '').isNotEmpty)
                _InfoRow(icon: Icons.delivery_dining, text: 'Livreur: ${l.livreurNom}${(l.livreurPhone ?? '').isNotEmpty ? ' • ${l.livreurPhone}' : ''}'),
              if ((l.livreurNom ?? '').isEmpty &&
                  (l.assignedLivreurId == null || l.assignedLivreurId!.isEmpty) &&
                  _normalizedStatus(l.status) != 'livree' &&
                  _normalizedStatus(l.status) != 'annulee')
                const Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Icon(Icons.person_off_outlined, size: 16, color: Color(0xFFC62828)),
                      SizedBox(width: 6),
                      Text('Sans livreur', style: TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              _InfoRow(icon: Icons.location_on_outlined, text: l.pickupAddress ?? 'Récupération : Non disponible'),
              _InfoRow(icon: Icons.flag_outlined, text: l.deliveryAddress ?? 'Destination : Non disponible'),
              _InfoRow(icon: vehicleIconFor(l.vehicleType), text: vehicleLabelFor(l.vehicleType)),
              if (l.distance != null)
                _InfoRow(icon: Icons.straighten, text: 'Distance : ${_fmtAmount(l.distance)} km'),
              if (_isNegotiating(l))
                const Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Icon(Icons.handshake_outlined, size: 16, color: _kOrange),
                      SizedBox(width: 6),
                      Text('Négociation des frais en cours', style: TextStyle(color: _kOrange, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.payments_outlined, size: 16, color: _kOrange),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_feeSummary(l), style: const TextStyle(color: _kBlack))),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: _kOrangeLight),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(color: _kBlack))),
        ],
      ),
    );
  }
}

class _LivraisonDetailAdmin extends StatefulWidget {
  final Livraison livraison;
  final Map<String, dynamic>? raw;
  const _LivraisonDetailAdmin({required this.livraison, required this.raw});

  @override
  State<_LivraisonDetailAdmin> createState() => _LivraisonDetailAdminState();
}

class _LivraisonDetailAdminState extends State<_LivraisonDetailAdmin> {
  final LivraisonLocationSocket _locSocket = LivraisonLocationSocket();
  late Livraison _livraison;
  Map<String, dynamic>? _raw;
  double? _liveLat;
  double? _liveLon;
  String? _liveRecordedAt;
  num? _liveAccuracy;
  bool _locConnected = false;
  bool _refreshing = false;
  Timer? _freshnessTicker;
  Map<String, dynamic>? _commission;
  Map<String, dynamic>? _commissionPayment;
  bool _commissionLoaded = false;
  bool _commissionFailed = false;

  @override
  void initState() {
    super.initState();
    _livraison = widget.livraison;
    _raw = widget.raw;
    final l = _livraison;
    _liveLat = l.livreurLatitude;
    _liveLon = l.livreurLongitude;
    _liveRecordedAt = l.livreurRecordedAt;
    _initLocation();
    _loadCommission();
    _freshnessTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final st = _normalizedStatus(_livraison.status);
      final terminal = st == 'livree' || st == 'annulee';
      if (_liveRecordedAt != null && !terminal) setState(() {});
    });
  }

  Future<void> _initLocation() async {
    _locSocket.onConnected = () { if (mounted) setState(() => _locConnected = true); };
    _locSocket.onDisconnected = () { if (mounted) setState(() => _locConnected = false); };
    _locSocket.onLocation = (u) {
      if (!mounted) return;
      setState(() {
        _liveLat = u.latitude;
        _liveLon = u.longitude;
        _liveRecordedAt = u.recordedAt;
        _liveAccuracy = u.accuracy;
      });
    };
    try {
      await _locSocket.connect(_livraison.id);
    } catch (_) {
      if (mounted) setState(() => _locConnected = false);
    }
    await _refreshLocation();
  }

  // Commission DJASSACI de cette livraison, via l'endpoint admin existant.
  // Le montant affiche est celui enregistre par le backend ; il n'est
  // jamais recalcule dans Flutter. Echec reseau : section "Non disponible".
  Future<void> _loadCommission() async {
    try {
      final r = await ApiService.instance.getAdminLivreurCommissions();
      if (!mounted) return;
      if (r.statusCode != 200 || r.data is! Map) {
        if (mounted) setState(() => _commissionFailed = true);
        return;
      }
      final data = Map<String, dynamic>.from(r.data as Map);
      Map<String, dynamic>? found;
      final commissions = data['commissions'];
      if (commissions is List) {
        for (final e in commissions) {
          if (e is Map && e['livraisonId']?.toString() == _livraison.id.toString()) {
            found = Map<String, dynamic>.from(e);
            break;
          }
        }
      }
      Map<String, dynamic>? payment;
      final pid = found?['paymentId']?.toString();
      final payments = data['payments'];
      if (pid != null && pid.isNotEmpty && payments is List) {
        for (final e in payments) {
          if (e is Map && e['id']?.toString() == pid) {
            payment = Map<String, dynamic>.from(e);
            break;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _commission = found;
        _commissionPayment = payment;
        _commissionLoaded = true;
        _commissionFailed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _commissionLoaded = true;
          _commissionFailed = true;
        });
      }
    }
  }

  // Recharge TOUTES les informations (statut, livreur, parties, frais,
  // historique) via GET /api/livraisons/:id, puis la derniere position GPS.
  Future<void> _refreshAll() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final r = await ApiService.instance.getLivraisonDetail(_livraison.id);
      if (!mounted) return;
      if (r.statusCode == 200 && r.data is Map && r.data['livraison'] is Map) {
        final data = Map<String, dynamic>.from(r.data['livraison'] as Map);
        final fresh = Livraison.fromJson(data);
        setState(() {
          _raw = data;
          _livraison = fresh;
          if (_liveLat == null && fresh.livreurLatitude != null && fresh.livreurLongitude != null) {
            _liveLat = fresh.livreurLatitude;
            _liveLon = fresh.livreurLongitude;
            _liveRecordedAt ??= fresh.livreurRecordedAt;
          }
        });
      }
    } catch (_) {
      // Conserver l'etat courant en cas d'echec.
    } finally {
      await _loadCommission();
      await _refreshLocation();
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _refreshLocation() async {
    try {
      final r = await ApiService.instance.getLivraisonLocation(_livraison.id);
      if (!mounted) return;
      if (r.statusCode == 200 && r.data is Map && r.data['location'] is Map) {
        final loc = Map<String, dynamic>.from(r.data['location'] as Map);
        final lat = (loc['latitude'] as num?)?.toDouble();
        final lon = (loc['longitude'] as num?)?.toDouble();
        if (lat != null && lon != null) {
          setState(() {
            _liveLat = lat;
            _liveLon = lon;
            _liveRecordedAt ??= loc['recordedAt']?.toString();
            _liveAccuracy = loc['accuracy'] is num ? loc['accuracy'] as num : _liveAccuracy;
          });
        }
      }
    } catch (_) {
      // Conserver la dernière position connue en cas d'échec réseau.
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  void dispose() {
    _freshnessTicker?.cancel();
    _locSocket.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = _livraison;
    final st = _normalizedStatus(l.status);
    final created = _formatDate(l.createdAt);
    final updated = _formatDate(l.updatedAt);
    final assigned = _formatDate(l.assignedAt);
    final pickupCoords = (l.pickupLatitude != null && l.pickupLongitude != null) ? '${l.pickupLatitude}, ${l.pickupLongitude}' : null;
    final deliveryCoords = (l.deliveryLatitude != null && l.deliveryLongitude != null) ? '${l.deliveryLatitude}, ${l.deliveryLongitude}' : null;
    String? rateLabel;
    final ar = l.appliedRate;
    if (ar is Map && ar.isNotEmpty) {
      final parts = <String>[];
      if (ar['base'] is num) parts.add('Base ${_fmtAmount(ar['base'] as num)} FCFA');
      if (ar['includedKm'] is num) parts.add('${_fmtAmount(ar['includedKm'] as num)} km inclus');
      if (ar['perKm'] is num) parts.add('${_fmtAmount(ar['perKm'] as num)} FCFA/km');
      rateLabel = parts.isEmpty ? null : parts.join(' • ');
    }
    String? prevLivreurLabel;
    final hist = _raw?['history'];
    if (hist is List) {
      for (final e in hist) {
        if (e is Map && e['action']?.toString() == 'reassigned') {
          final nom = e['previousLivreurNom']?.toString() ?? '';
          final pid = e['previousLivreurId']?.toString() ?? '';
          prevLivreurLabel = nom.isNotEmpty ? nom : (pid.isNotEmpty ? pid : prevLivreurLabel);
        }
      }
    }
    final hasLivreur = !((l.assignedLivreurId == null || l.assignedLivreurId!.isEmpty) && (l.livreurNom == null || l.livreurNom!.isEmpty));
    final agreementSource = l.feeAgreedSource == 'livreur'
        ? 'Proposition du livreur acceptée'
        : l.feeAgreedSource == 'vendeur'
            ? 'Proposition du vendeur acceptée'
            : (l.deliveryFeeStatus == 'calcule' && l.deliveryFee != null ? 'Tarif automatique' : null);
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kWhite,
        foregroundColor: _kBlack,
        elevation: 0,
        title: const Text('Détail livraison', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: RefreshIndicator(
        color: _kOrange,
        onRefresh: _refreshAll,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Section(title: 'Informations générales', children: [
              _Row(label: 'Identifiant', value: l.id),
              _Row(label: 'Statut', value: _statusLabel(st)),
              _Row(label: 'Date de création', value: created),
              _Row(label: 'Dernière modification', value: updated),
              if (l.orderId != null) _Row(label: 'Commande associée', value: l.orderId.toString()),
            ]),
            const SizedBox(height: 12),
            _Section(title: 'Expéditeur', children: [
              _Row(label: 'Nom', value: l.sellerName),
              _Row(label: 'Téléphone', value: l.sellerPhone),
              _Row(label: 'Adresse de ramassage', value: l.pickupAddress),
              _Row(label: 'Coordonnées de ramassage', value: pickupCoords),
            ]),
            const SizedBox(height: 12),
            _Section(title: 'Destinataire', children: [
              _Row(label: 'Nom', value: l.buyerName),
              _Row(label: 'Téléphone', value: l.buyerPhone),
              _Row(label: 'Adresse de destination', value: l.deliveryAddress),
              _Row(label: 'Coordonnées GPS', value: deliveryCoords),
            ]),
            const SizedBox(height: 12),
            _Section(title: 'Livraison', children: [
              _Row(label: 'Véhicule', value: vehicleLabelFor(l.vehicleType)),
              _Row(label: 'Description colis', value: l.packageDescription),
              _Row(label: 'Distance', value: l.distance != null ? '${_fmtAmount(l.distance)} km' : null),
            ]),
            const SizedBox(height: 12),
            _Section(title: 'Informations financières', children: [
              _Row(label: 'Distance', value: l.distance != null ? '${_fmtAmount(l.distance)} km' : null),
              _Row(label: 'Véhicule', value: vehicleLabelFor(l.vehicleType)),
              _Row(label: 'Tarif automatique initial', value: rateLabel),
              _Row(label: 'Statut des frais', value: _feeStatusLabel(l.deliveryFeeStatus)),
              _Row(
                label: l.feeAgreedSource != null ? 'Montant final convenu' : 'Montant des frais',
                value: l.deliveryFee != null ? '${_fmtAmount(l.deliveryFee)} FCFA' : null,
              ),
              _Row(label: "Source de l'accord", value: agreementSource),
              _Row(label: "Date de l'accord", value: _formatDate(l.feeAgreedAt)),
              _Row(label: 'État de la négociation', value: _negotiationStatusLabel(l.feeProposalStatus)),
              _Row(label: 'Proposition du livreur', value: l.proposedFee != null ? '${_fmtAmount(l.proposedFee)} FCFA' : null),
              _Row(label: 'Date de la proposition', value: _formatDate(l.proposalAt)),
              _Row(label: 'Proposition du vendeur', value: l.sellerProposedFee != null ? '${_fmtAmount(l.sellerProposedFee)} FCFA' : null),
              _Row(label: 'Date (vendeur)', value: _formatDate(l.sellerFeeProposalAt)),
              _Row(
                label: 'Nombre de propositions du livreur',
                value: (l.feeProposalCount ?? l.feeProposals?.length)?.toString(),
              ),
              _FeeProposalsList(livraison: l),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Frais payés directement au livreur par le client. La commission DJASSACI est prélevée ensuite au livreur (voir section « Commission DJASSACI »).',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            _CommissionSection(commission: _commission, payment: _commissionPayment, loaded: _commissionLoaded, failed: _commissionFailed),
            const SizedBox(height: 12),
            _Section(title: 'Livreur', children: [
              if (hasLivreur) ...[
                _Row(label: 'Nom', value: l.livreurNom),
                _Row(label: 'Téléphone', value: l.livreurPhone),
                _Row(label: 'Identifiant', value: l.assignedLivreurId),
                _Row(label: "Date d'attribution", value: assigned),
              ] else ...[
                const Text('Aucun livreur attribué actuellement.', style: TextStyle(color: _kBlack)),
                if (st != 'livree' && st != 'annulee')
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('Sans livreur', style: TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w600)),
                  ),
              ],
              if ((prevLivreurLabel ?? '').isNotEmpty) _Row(label: 'Ancien livreur', value: prevLivreurLabel),
              if (hasLivreur && (l.livreurPhone ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ElevatedButton.icon(
                    onPressed: () => launchUrl(Uri.parse('tel:${l.livreurPhone}')),
                    style: ElevatedButton.styleFrom(backgroundColor: _kOrange, foregroundColor: _kWhite, minimumSize: const Size(double.infinity, 46)),
                    icon: const Icon(Icons.call),
                    label: const Text('Appeler le livreur'),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            _AdminMapCard(
              livraison: l,
              liveLat: _liveLat,
              liveLon: _liveLon,
              recordedAt: _liveRecordedAt,
              accuracy: _liveAccuracy,
              connected: _locConnected,
            ),
            const SizedBox(height: 12),
            _Timeline(status: l.status),
            const SizedBox(height: 12),
            _History(raw: _raw),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _kWhite, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: _kBlack)),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String? value;
  const _Row({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 130, child: Text('$label:', style: const TextStyle(color: Colors.grey))),
          Expanded(child: Text((value == null || value!.isEmpty) ? 'Non disponible' : value!, style: const TextStyle(color: _kBlack))),
        ],
      ),
    );
  }
}

class _FeeProposalsList extends StatelessWidget {
  final Livraison livraison;
  const _FeeProposalsList({required this.livraison});

  @override
  Widget build(BuildContext context) {
    final raw = livraison.feeProposals;
    if (raw == null || raw.isEmpty) return const SizedBox.shrink();
    final entries = raw.whereType<Map>().toList();
    if (entries.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Propositions du livreur', style: TextStyle(fontWeight: FontWeight.w600, color: _kBlack)),
          const SizedBox(height: 6),
          ...entries.map((p) {
            final amount = p['amount'] is num ? _fmtAmount(p['amount'] as num) : (p['amount']?.toString() ?? 'Non disponible');
            final status = _proposalStatusLabel(p['status']?.toString());
            final at = _formatDate(p['at']?.toString());
            final respondedAt = _formatDate(p['respondedAt']?.toString());
            final invalidated = p['status']?.toString() == 'invalidated';
            final reason = p['invalidatedReason']?.toString() == 'livreur_remplace' ? ' (livreur remplacé)' : '';
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '• $amount FCFA — $status$reason'
                '${at != null ? ' • proposée le $at' : ''}'
                '${respondedAt != null ? ' • réponse le $respondedAt' : ''}'
                '${invalidated && p['invalidatedAt'] != null ? ' • invalidée le ${_formatDate(p['invalidatedAt']?.toString()) ?? p['invalidatedAt']}' : ''}',
                style: const TextStyle(color: _kBlack, fontSize: 13),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _CommissionSection extends StatelessWidget {
  final Map<String, dynamic>? commission;
  final Map<String, dynamic>? payment;
  final bool loaded;
  final bool failed;
  const _CommissionSection({required this.commission, required this.payment, required this.loaded, required this.failed});

  @override
  Widget build(BuildContext context) {
    if (!loaded) {
      return const _Section(title: 'Commission DJASSACI', children: [
        _Row(label: 'Statut', value: 'Chargement…'),
      ]);
    }
    if (failed && commission == null) {
      return const _Section(title: 'Commission DJASSACI', children: [
        _Row(label: 'Commission', value: 'Non disponible'),
      ]);
    }
    if (commission == null) {
      return const _Section(title: 'Commission DJASSACI', children: [
        Text('Aucune commission enregistrée pour cette livraison.', style: TextStyle(color: _kBlack)),
      ]);
    }
    final c = commission!;
    final rateRaw = c['rate'];
    final rate = rateRaw is num ? '${_fmtAmount(rateRaw * 100)} %' : null;
    final amount = c['commissionAmount'] is num ? '${_fmtAmount(c['commissionAmount'] as num)} FCFA' : c['commissionAmount']?.toString();
    final feeSnapshot = c['deliveryFee'] is num ? '${_fmtAmount(c['deliveryFee'] as num)} FCFA' : c['deliveryFee']?.toString();
    return _Section(title: 'Commission DJASSACI', children: [
      _Row(label: 'Référence', value: c['id']?.toString()),
      _Row(label: 'Taux', value: rate),
      _Row(label: 'Montant de la commission', value: amount),
      _Row(label: 'Statut', value: _commissionStatusLabel(c['status']?.toString())),
      _Row(label: 'Frais de livraison (enregistrés)', value: feeSnapshot),
      _Row(label: 'Date de création', value: _formatDate(c['createdAt']?.toString())),
      _Row(label: 'Payée le', value: _formatDate(c['paidAt']?.toString())),
      if ((c['paymentId']?.toString() ?? '').isNotEmpty)
        _Row(label: 'Réf. paiement', value: c['paymentId']?.toString()),
      if (payment != null)
        _Row(
          label: 'Paiement associé',
          value: '${_commissionStatusLabel(payment!['status']?.toString())}'
              '${(payment!['transactionRef']?.toString() ?? '').isNotEmpty ? ' • Réf. ${payment!['transactionRef']}' : ''}',
        ),
      const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text(
          'Commission prélevée au livreur par DJASSACI après livraison confirmée. Les frais de livraison sont payés directement au livreur.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ),
    ]);
  }
}

class _Timeline extends StatelessWidget {
  final String status;
  const _Timeline({required this.status});

  static const _steps = [
    "En attente d'un livreur",
    'Livreur attribué',
    'Colis récupéré',
    'Livraison en cours',
    'Livraison terminée',
  ];

  @override
  Widget build(BuildContext context) {
    final current = _statusStep(status);
    final cancelled = status == 'annulee';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _kWhite, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Progression', style: TextStyle(fontWeight: FontWeight.bold, color: _kBlack)),
          const SizedBox(height: 12),
          if (cancelled)
            const Row(children: [
              Icon(Icons.cancel, color: Color(0xFFC62828)),
              SizedBox(width: 8),
              Text('Livraison annulée', style: TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w600)),
            ])
          else
            ..._steps.asMap().entries.map((entry) {
              final index = entry.key;
              final done = current >= index;
              final active = current == index;
              final color = done ? _kOrange : const Color(0xFFD9D6D2);
              return _TimelineRow(
                label: entry.value,
                color: color,
                done: done,
                active: active,
                isLast: index == _steps.length - 1,
              );
            }),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  final String label;
  final Color color;
  final bool done;
  final bool active;
  final bool isLast;
  const _TimelineRow({required this.label, required this.color, required this.done, required this.active, required this.isLast});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  border: active ? Border.all(color: _kOrangeLight, width: 3) : null,
                ),
                child: done ? const Icon(Icons.check, size: 14, color: _kWhite) : null,
              ),
              if (!isLast) Expanded(child: Container(width: 2, color: done ? _kOrange : const Color(0xFFD9D6D2))),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                label,
                style: TextStyle(
                  color: done ? _kBlack : Colors.grey,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Duration? _positionAge(String? recordedAt, DateTime now) {
  if (recordedAt == null || recordedAt.isEmpty) return null;
  final dt = DateTime.tryParse(recordedAt);
  if (dt == null) return null;
  if (dt.isAfter(now)) return Duration.zero;
  return now.difference(dt);
}

String _formatElapsed(Duration d) {
  final s = d.inSeconds;
  if (s < 60) return '$s s';
  final m = d.inMinutes;
  final rs = s % 60;
  if (m < 60) return rs == 0 ? '$m min' : '$m min $rs s';
  final h = d.inHours;
  final rm = m % 60;
  return rm == 0 ? '$h h' : '$h h $rm min';
}

class _AdminMapCard extends StatelessWidget {
  final Livraison livraison;
  final double? liveLat;
  final double? liveLon;
  final String? recordedAt;
  final num? accuracy;
  final bool connected;
  const _AdminMapCard({
    required this.livraison,
    required this.liveLat,
    required this.liveLon,
    required this.recordedAt,
    required this.accuracy,
    required this.connected,
  });

  @override
  Widget build(BuildContext context) {
    final l = livraison;
    final st = _normalizedStatus(l.status);
    final hasPos = liveLat != null && liveLon != null;
    final active = ['attribuee', 'recuperee', 'en_cours'].contains(st);
    final terminal = st == 'livree' || st == 'annulee';

    final now = DateTime.now();
    final age = _positionAge(recordedAt, now);
    final stale = hasPos && age != null && age.inSeconds > 60;

    String stateLabel;
    Color stateColor;
    if (st == 'livree') {
      stateLabel = 'Livraison terminée';
      stateColor = const Color(0xFF2E7D32);
    } else if (st == 'annulee') {
      stateLabel = 'Livraison annulée';
      stateColor = const Color(0xFFC62828);
    } else if (!hasPos) {
      stateLabel = 'En attente de position';
      stateColor = Colors.grey;
    } else if (stale) {
      stateLabel = 'Position ancienne';
      stateColor = Colors.grey;
    } else {
      stateLabel = 'Position du livreur disponible';
      stateColor = _kOrange;
    }

    final markers = <Marker>[
      if (l.pickupLatitude != null && l.pickupLongitude != null)
        Marker(point: LatLng(l.pickupLatitude!, l.pickupLongitude!), width: 28, height: 28,
          child: const Icon(Icons.inventory_2, color: Colors.blue, size: 28)),
      if (l.deliveryLatitude != null && l.deliveryLongitude != null)
        Marker(point: LatLng(l.deliveryLatitude!, l.deliveryLongitude!), width: 28, height: 28,
          child: const Icon(Icons.flag, color: Colors.red, size: 28)),
      if (hasPos)
        Marker(point: LatLng(liveLat!, liveLon!), width: 32, height: 32,
          child: Icon(Icons.local_shipping, color: stale ? Colors.grey : _kOrange, size: 32)),
    ];

    LatLng center;
    if (hasPos) {
      center = LatLng(liveLat!, liveLon!);
    } else if (l.pickupLatitude != null && l.pickupLongitude != null) {
      center = LatLng(l.pickupLatitude!, l.pickupLongitude!);
    } else if (l.deliveryLatitude != null && l.deliveryLongitude != null) {
      center = LatLng(l.deliveryLatitude!, l.deliveryLongitude!);
    } else {
      center = const LatLng(5.3600, -4.0083);
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _kWhite, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.my_location, color: _kOrange, size: 20),
            const SizedBox(width: 8),
            const Expanded(child: Text('Suivi GPS du livreur', style: TextStyle(fontWeight: FontWeight.bold, color: _kBlack))),
            if (connected)
              const Icon(Icons.wifi, color: Color(0xFF2E7D32), size: 16)
            else
              const Icon(Icons.wifi_off, color: Colors.grey, size: 16),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Icon(Icons.circle, size: 10, color: stateColor),
            const SizedBox(width: 6),
            Expanded(child: Text(stateLabel, style: TextStyle(color: stateColor, fontWeight: FontWeight.w600))),
          ]),
          if ((l.livreurNom ?? '').isNotEmpty) ...[
            const SizedBox(height: 2),
            Text('Livreur: ${l.livreurNom}', style: const TextStyle(color: _kBlack, fontSize: 12)),
          ],
          if (hasPos && recordedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              stale
                  ? 'Dernière position reçue à ${_formatDate(recordedAt) ?? recordedAt} (il y a ${_formatElapsed(age)})'
                  : 'Dernière position reçue à ${_formatDate(recordedAt) ?? recordedAt}',
              style: TextStyle(color: Colors.grey, fontSize: 12, fontWeight: stale ? FontWeight.w600 : FontWeight.w400),
            ),
          ],
          if (hasPos && accuracy != null) ...[
            const SizedBox(height: 2),
            Text('Précision: ${accuracy!.toStringAsFixed(0)} m', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ],
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 220,
              child: FlutterMap(
                options: MapOptions(initialCenter: center, initialZoom: 13, interactionOptions: InteractionOptions(flags: InteractiveFlag.none)),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'ci.djassaci.app',
                  ),
                  if (markers.isNotEmpty) MarkerLayer(markers: markers),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
              child: const Text('© OpenStreetMap contributors', style: TextStyle(color: Colors.grey, fontSize: 10)),
            ),
          ),
          if (l.pickupLatitude != null && l.pickupLongitude != null ||
              l.deliveryLatitude != null && l.deliveryLongitude != null ||
              hasPos) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                if (l.pickupLatitude != null && l.pickupLongitude != null)
                  const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.inventory_2, color: Colors.blue, size: 16),
                    SizedBox(width: 4),
                    Text('Ramassage', style: TextStyle(color: _kBlack, fontSize: 12)),
                  ]),
                if (l.deliveryLatitude != null && l.deliveryLongitude != null)
                  const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.flag, color: Colors.red, size: 16),
                    SizedBox(width: 4),
                    Text('Destination', style: TextStyle(color: _kBlack, fontSize: 12)),
                  ]),
                if (hasPos)
                  const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.local_shipping, color: _kOrange, size: 16),
                    SizedBox(width: 4),
                    Text('Livreur', style: TextStyle(color: _kBlack, fontSize: 12)),
                  ]),
              ],
            ),
          ],
          if (!hasPos && active) ...[
            const SizedBox(height: 8),
            const Text("La position du livreur n'est pas encore disponible.", style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
          if (terminal) ...[
            const SizedBox(height: 8),
            const Text('Suivi arrêté. Dernière position connue affichée.', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  final Map<String, dynamic>? raw;
  const _History({required this.raw});

  static const _actionLabels = {
    'created': 'Livraison créée',
    'accepted': 'Mission acceptée',
    'reassigned': 'Mission réattribuée',
    'fee_proposed': 'Frais proposés par le livreur',
    'fee_accepted': 'Frais acceptés par le vendeur',
    'fee_rejected_wait_seller': 'Proposition refusée',
    'fee_rejected': 'Proposition refusée',
    'seller_fee_proposed': 'Frais proposés par le vendeur',
    'seller_fee_accepted': 'Frais acceptés par le livreur',
    'seller_fee_rejected_released': 'Mission libérée',
    'fee_reset_on_livreur_change': 'Frais réinitialisés (changement de livreur)',
    'picked_up': 'Colis récupéré',
    'in_progress': 'Livraison en cours',
    'unassigned_by_livreur': 'Mission libérée par le livreur',
    'cancelled': 'Livraison annulée',
    'delivered': 'Livraison terminée',
  };

  String _actor(Map e) {
    final parts = <String>[];
    final prevNom = e['previousLivreurNom']?.toString();
    final prevId = e['previousLivreurId']?.toString();
    final newNom = e['newLivreurNom']?.toString();
    if (prevNom != null && prevNom.isNotEmpty) {
      parts.add('Ancien livreur: $prevNom');
    } else if (prevId != null && prevId.isNotEmpty && e['action']?.toString() == 'fee_reset_on_livreur_change') {
      parts.add('Ancien livreur: $prevId');
    }
    if (newNom != null && newNom.isNotEmpty) parts.add('Nouveau livreur: $newNom');
    final by = e['by']?.toString();
    if (by != null && by.isNotEmpty && parts.isEmpty) parts.add('Acteur: $by');
    return parts.join(' - ');
  }

  @override
  Widget build(BuildContext context) {
    final history = raw?['history'];
    if (history is! List || history.isEmpty) return const SizedBox.shrink();
    // Ordre chronologique croissant (l'historique backend est ajoute en fin
    // de liste) ; tri stable par date pour les entrees datees.
    final indexed = history.whereType<Map>().toList().asMap().entries.toList();
    indexed.sort((a, b) {
      final da = DateTime.tryParse(a.value['at']?.toString() ?? '');
      final db = DateTime.tryParse(b.value['at']?.toString() ?? '');
      if (da == null && db == null) return a.key.compareTo(b.key);
      if (da == null) return 1;
      if (db == null) return -1;
      final c = da.compareTo(db);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
    final entries = indexed.map((e) => e.value).toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _kWhite, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Historique', style: TextStyle(fontWeight: FontWeight.bold, color: _kBlack)),
          const SizedBox(height: 8),
          ...entries.map((e) {
            final action = e['action']?.toString() ?? '';
            final at = _formatDate(e['at']?.toString());
            final label = _actionLabels[action] ?? action;
            final actor = _actor(e);
            final amount = e['amount']?.toString();
            final reason = e['reason']?.toString();
            final prevAmount = e['previousAmount']?.toString();
            final prevSource = e['previousSource']?.toString();
            final details = <String>[
              if (actor.isNotEmpty) actor,
              if (amount != null && amount.isNotEmpty) 'Montant: $amount FCFA',
              if (prevAmount != null && prevAmount.isNotEmpty) 'Ancien montant: $prevAmount FCFA',
              if (prevSource != null && prevSource.isNotEmpty) 'Ancienne source: $prevSource',
              if (reason != null && reason.isNotEmpty) 'Motif: $reason',
            ].join(' - ');
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.circle, size: 8, color: _kOrangeLight),
                      const SizedBox(width: 8),
                      Expanded(child: Text(label, style: const TextStyle(color: _kBlack, fontWeight: FontWeight.w500))),
                      if (at != null) Text(at, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                  if (details.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Text(details, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}