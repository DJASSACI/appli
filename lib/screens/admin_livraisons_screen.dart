import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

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

class _LivraisonDetailAdmin extends StatelessWidget {
  final Livraison livraison;
  final Map<String, dynamic>? raw;
  const _LivraisonDetailAdmin({required this.livraison, required this.raw});

  @override
  Widget build(BuildContext context) {
    final l = livraison;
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
      body: ListView(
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
          _Timeline(status: l.status),
          const SizedBox(height: 12),
          _History(raw: raw),
        ],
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

class _History extends StatelessWidget {
  final Map<String, dynamic>? raw;
  const _History({required this.raw});

  static const _actionLabels = {
    'created': 'Livraison créée',
    'accepted': 'Livreur attribué',
    'picked_up': 'Colis récupéré',
    'in_progress': 'Livraison en cours',
    'delivered': 'Livraison terminée',
    'cancelled': 'Livraison annulée',
    'unassigned_by_livreur': 'Livreur désassigné',
  };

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
            final by = e['by']?.toString();
            final reason = e['reason']?.toString();
            final label = _actionLabels[action] ?? action;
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
                  if (by != null || (reason != null && reason.isNotEmpty))
                    Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Text(
                        [if (by != null) 'Acteur: $by', if (reason != null && reason.isNotEmpty) 'Motif: $reason'].join(' - '),
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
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