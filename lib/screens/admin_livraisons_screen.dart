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

Color _statusColor(String status) {
  switch (status) {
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
  switch (status) {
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

class _StatusFilter {
  final String label;
  final String? value;
  const _StatusFilter(this.label, this.value);
}

const List<_StatusFilter> _filters = [
  _StatusFilter('Toutes', null),
  _StatusFilter("En attente d'un livreur", 'en_attente_livreur'),
  _StatusFilter('Attribuées', 'attribuee'),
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
  String _query = '';
  String? _statusFilter;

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
    };
    for (final l in _list) {
      if (c.containsKey(l.status)) c[l.status] = c[l.status]! + 1;
    }
    return c;
  }

  List<Livraison> get _filtered {
    final q = _query.trim().toLowerCase();
    return _list.where((l) {
      if (_statusFilter != null && l.status != _statusFilter) return false;
      if (q.isNotEmpty && !l.id.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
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
                      _Counters(counts: _counts),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: TextField(
                          onChanged: (v) => setState(() => _query = v),
                          decoration: InputDecoration(
                            hintText: 'Rechercher par identifiant',
                            prefixIcon: const Icon(Icons.search, color: _kOrange),
                            filled: true,
                            fillColor: _kWhite,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          children: _filters.map((f) {
                            final selected = _statusFilter == f.value;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(f.label),
                                selected: selected,
                                onSelected: (_) => setState(() => _statusFilter = f.value),
                                selectedColor: _kOrange,
                                labelStyle: TextStyle(color: selected ? _kWhite : _kBlack),
                                backgroundColor: _kWhite,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              ),
                            );
                          }).toList(),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: items.map((l) => _LivraisonCard(livraison: l, onTap: () => _openDetail(l))).toList(),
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
  const _Counters({required this.counts});

  @override
  Widget build(BuildContext context) {
    final items = <List<dynamic>>[
      ['Total', counts['total'], _kBlack],
      ['En attente', counts['en_attente_livreur'], _kOrangeLight],
      ['Attribuées', counts['attribuee'], _kOrange],
      ['Récupérées', counts['recuperee'], _kOrange],
      ['En cours', counts['en_cours'], _kOrange],
      ['Terminées', counts['livree'], const Color(0xFF2E7D32)],
      ['Annulées', counts['annulee'], const Color(0xFFC62828)],
    ];
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.6,
      children: items.map((it) {
        final label = it[0] as String;
        final value = it[1] as int;
        final color = it[2] as Color;
        return Container(
          decoration: BoxDecoration(color: _kWhite, borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$value', style: TextStyle(color: color, fontSize: 28, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(color: _kBlack, fontSize: 13)),
            ],
          ),
        );
      }).toList(),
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
              _InfoRow(icon: Icons.storefront_outlined, text: 'Expéditeur: ${l.sellerName ?? "Non renseigné"}'),
              _InfoRow(icon: Icons.person_outline, text: 'Destinataire: ${l.buyerName ?? "Non renseigné"}'),
              if ((l.livreurNom ?? '').isNotEmpty)
                _InfoRow(icon: Icons.delivery_dining, text: 'Livreur: ${l.livreurNom}'),
              const SizedBox(height: 6),
              _InfoRow(icon: Icons.location_on_outlined, text: l.pickupAddress ?? 'Récupération non renseignée'),
              _InfoRow(icon: Icons.flag_outlined, text: l.deliveryAddress ?? 'Destination non renseignée'),
              _InfoRow(icon: vehicleIconFor(l.vehicleType), text: vehicleLabelFor(l.vehicleType)),
              const SizedBox(height: 8),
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
    _freshnessTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final terminal = _livraison.status == 'livree' || _livraison.status == 'annulee';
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
    final created = _formatDate(l.createdAt);
    final assigned = _formatDate(l.assignedAt);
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
            _Section(title: 'Expéditeur', children: [
              _Row(label: 'Nom', value: l.sellerName),
              _Row(label: 'Téléphone', value: l.sellerPhone),
            ]),
            const SizedBox(height: 12),
            _Section(title: 'Destinataire', children: [
              _Row(label: 'Nom', value: l.buyerName),
              _Row(label: 'Téléphone', value: l.buyerPhone),
            ]),
            const SizedBox(height: 12),
            _Section(title: 'Livraison', children: [
              _Row(label: 'Identifiant', value: l.id),
              _Row(label: 'Véhicule', value: vehicleLabelFor(l.vehicleType)),
              _Row(label: 'Récupération', value: l.pickupAddress),
              _Row(label: 'Destination', value: l.deliveryAddress),
              _Row(label: 'Description colis', value: l.packageDescription),
              _Row(label: 'Distance', value: l.distance != null ? '${l.distance}' : null),
              _Row(label: 'Frais', value: l.deliveryFee != null ? '${l.deliveryFee} FCFA' : null),
              _Row(label: 'Statut', value: _statusLabel(l.status)),
              _Row(label: 'Date de création', value: created),
            ]),
            const SizedBox(height: 12),
            if (l.assignedLivreurId != null) ...[
              _Section(title: 'Livreur', children: [
                _Row(label: 'Nom', value: l.livreurNom),
                _Row(label: 'Téléphone', value: l.livreurPhone),
                _Row(label: "Date d'attribution", value: assigned),
                if ((l.livreurPhone ?? '').isNotEmpty)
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
            ],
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
          Expanded(child: Text((value == null || value!.isEmpty) ? 'Non renseigné' : value!, style: const TextStyle(color: _kBlack))),
        ],
      ),
    );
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
    final hasPos = liveLat != null && liveLon != null;
    final active = ['attribuee', 'recuperee', 'en_cours'].contains(l.status);
    final terminal = l.status == 'livree' || l.status == 'annulee';

    final now = DateTime.now();
    final age = _positionAge(recordedAt, now);
    final stale = hasPos && age != null && age.inSeconds > 60;

    String stateLabel;
    Color stateColor;
    if (l.status == 'livree') {
      stateLabel = 'Livraison terminée';
      stateColor = const Color(0xFF2E7D32);
    } else if (l.status == 'annulee') {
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
    'picked_up': 'Colis récupéré',
    'in_progress': 'Livraison en cours',
    'unassigned_by_livreur': 'Mission libérée par le livreur',
    'cancelled': 'Livraison annulée',
    'delivered': 'Livraison terminée',
  };

  String _actor(Map e) {
    final parts = <String>[];
    final prevNom = e['previousLivreurNom']?.toString();
    final newNom = e['newLivreurNom']?.toString();
    if (prevNom != null && prevNom.isNotEmpty) parts.add('Ancien livreur: $prevNom');
    if (newNom != null && newNom.isNotEmpty) parts.add('Nouveau livreur: $newNom');
    final by = e['by']?.toString();
    if (by != null && by.isNotEmpty && parts.isEmpty) parts.add('Acteur: $by');
    return parts.join(' - ');
  }

  @override
  Widget build(BuildContext context) {
    final history = raw?['history'];
    if (history is! List || history.isEmpty) return const SizedBox.shrink();
    final entries = history.whereType<Map>().toList().reversed.toList();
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
            final details = <String>[
              if (actor.isNotEmpty) actor,
              if (amount != null && amount.isNotEmpty) 'Montant: $amount FCFA',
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