import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../widgets/back_arrow.dart';

class AdminLivreurCommissionsScreen extends StatefulWidget {
  const AdminLivreurCommissionsScreen({super.key});

  @override
  State<AdminLivreurCommissionsScreen> createState() => _AdminLivreurCommissionsScreenState();
}

class _AdminLivreurCommissionsScreenState extends State<AdminLivreurCommissionsScreen> {
  static const Color _orange = Color(0xFFF47721);
  static const Color _dark = Color(0xFF171717);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _muted = Color(0xFF777777);
  static const Color _border = Color(0xFFEAE6E1);

  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _filter = 'Tous';

  static const List<String> _filters = [
    'Tous',
    'Avec solde à payer',
    'Entièrement réglés',
    'Paiement en attente',
    'Vérification nécessaire',
  ];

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
      final response = await ApiService.instance.getAdminLivreurCommissions();
      final data = response.data;
      if (data is Map) {
        _data = Map<String, dynamic>.from(data);
      }
    } catch (e) {
      _error = 'Impossible de charger les commissions livreurs.';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  String _fmt(double v) => '${v.toStringAsFixed(0)} FCFA';

  List<Map<String, dynamic>> _list(String key) {
    final v = _data?[key];
    if (v is List) {
      return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    return [];
  }

  String _statusLabel(String? s) {
    switch (s) {
      case 'payee':
        return 'Payée';
      case 'reserve':
        return 'Réservée';
      case 'a_payer':
        return 'À payer';
      case 'confirmed':
        return 'Confirmé';
      case 'pending':
        return 'En attente';
      case 'failed':
        return 'Échoué';
      case 'cancelled':
        return 'Annulé';
      default:
        return s ?? '—';
    }
  }

  Map<String, Map<String, dynamic>> _livreurIndex() {
    final map = <String, Map<String, dynamic>>{};
    for (final l in _list('livreurs')) {
      final id = l['livreurUserId']?.toString();
      if (id != null) map[id] = l;
    }
    return map;
  }

  String _livreurName(Map<String, dynamic> info) {
    final prenom = info['prenom']?.toString() ?? '';
    final nom = info['nom']?.toString() ?? '';
    final full = ('$prenom $nom').trim();
    return full.isNotEmpty ? full : 'Livreur #${info['livreurUserId'] ?? '—'}';
  }

  // Regroupement par livreur avec agrégats calculés depuis les commissions retournées.
  List<Map<String, dynamic>> _grouped() {
    final commissions = _list('commissions');
    final payments = _list('payments');
    final index = _livreurIndex();
    final groups = <String, Map<String, dynamic>>{};
    Map<String, dynamic> groupFor(String uid) {
      return groups.putIfAbsent(uid, () {
        final info = index[uid] ?? <String, dynamic>{'livreurUserId': uid};
        return {
          'info': info,
          'commissions': <Map<String, dynamic>>[],
          'payments': <Map<String, dynamic>>[],
          'generated': 0.0,
          'paid': 0.0,
          'due': 0.0,
          'reserved': 0.0,
          'hasPending': false,
          'needsReview': false,
        };
      });
    }

    for (final c in commissions) {
      final uid = c['livreurUserId']?.toString() ?? '?';
      final g = groupFor(uid);
      (g['commissions'] as List<Map<String, dynamic>>).add(c);
      final amt = _num(c['commissionAmount']);
      g['generated'] = (g['generated'] as double) + amt;
      if (c['status'] == 'payee') {
        g['paid'] = (g['paid'] as double) + amt;
      } else if (c['status'] == 'a_payer') {
        g['due'] = (g['due'] as double) + amt;
      } else if (c['status'] == 'reserve') {
        g['reserved'] = (g['reserved'] as double) + amt;
      }
    }
    for (final p in payments) {
      final uid = p['livreurUserId']?.toString() ?? '?';
      final g = groupFor(uid);
      (g['payments'] as List<Map<String, dynamic>>).add(p);
      if (p['status'] == 'pending') g['hasPending'] = true;
      if (p['needsReconciliation'] == true) g['needsReview'] = true;
    }
    return groups.values.toList();
  }

  List<Map<String, dynamic>> _filtered() {
    final q = _query.trim().toLowerCase();
    return _grouped().where((g) {
      final info = g['info'] as Map<String, dynamic>;
      if (q.isNotEmpty) {
        final hay = '${info['prenom'] ?? ''} ${info['nom'] ?? ''} ${info['telephone'] ?? ''} ${info['livreurUserId'] ?? ''}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      switch (_filter) {
        case 'Avec solde à payer':
          return ((g['due'] as double) + (g['reserved'] as double)) > 0;
        case 'Entièrement réglés':
          return (g['generated'] as double) > 0 && ((g['due'] as double) + (g['reserved'] as double)) == 0;
        case 'Paiement en attente':
          return g['hasPending'] == true;
        case 'Vérification nécessaire':
          return g['needsReview'] == true;
        default:
          return true;
      }
    }).toList();
  }

  List<Map<String, dynamic>> _anomalies() {
    final payments = _list('payments');
    final commissions = _list('commissions');
    final paymentIds = payments.map((p) => p['id']?.toString()).toSet();
    final out = <Map<String, dynamic>>[];
    for (final p in payments) {
      if (p['status'] == 'pending') {
        out.add({'type': 'Paiement en attente', 'payment': p});
      }
      if (p['needsReconciliation'] == true) {
        out.add({'type': 'Vérification nécessaire', 'payment': p});
      }
      if (p['amountMismatch'] == true) {
        out.add({'type': 'Montant incorrect', 'payment': p});
      }
    }
    for (final c in commissions) {
      if (c['status'] == 'reserve') {
        final pid = c['paymentId']?.toString();
        if (pid == null || !paymentIds.contains(pid)) {
          out.add({'type': 'Réserve orpheline', 'commission': c});
        }
      }
    }
    return out;
  }

  void _openDetail(Map<String, dynamic> group) {
    final info = group['info'] as Map<String, dynamic>;
    final commissions = (group['commissions'] as List<Map<String, dynamic>>);
    final payments = (group['payments'] as List<Map<String, dynamic>>);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          builder: (context, scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundImage: (info['avatarUrl'] is String && (info['avatarUrl'] as String).isNotEmpty)
                          ? NetworkImage(info['avatarUrl'] as String)
                          : null,
                      child: (info['avatarUrl'] == null || (info['avatarUrl'] as String).isEmpty)
                          ? const Icon(Icons.person, color: _orange)
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_livreurName(info), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                          Text('Téléphone : ${info['telephone'] ?? '—'}', style: const TextStyle(color: _muted)),
                          Text('Identifiant : ${info['livreurUserId'] ?? '—'}', style: const TextStyle(color: _muted)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Générées : ${_fmt(group['generated'] as double)} • Payées : ${_fmt(group['paid'] as double)} • Restant dû : ${_fmt(((group['due'] as double) + (group['reserved'] as double)))}'),
                Text('Livraisons concernées : ${commissions.length}'),
                const SizedBox(height: 16),
                const Text('Commissions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (commissions.isEmpty)
                  const Text('Aucune commission.', style: TextStyle(color: _muted))
                else
                  ...commissions.map((c) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'Livraison #${c['livraisonId'] ?? '—'} • Frais ${_fmt(_num(c['deliveryFee']))} • Commission ${_fmt(_num(c['commissionAmount']))} • ${_statusLabel(c['status']?.toString())}'
                          '${c['paidAt'] != null ? ' • ${c['paidAt']}' : ''}'
                          '${c['paymentId'] != null ? ' • Paiement ${c['paymentId']}' : ''}',
                        ),
                      )),
                const SizedBox(height: 12),
                const Text('Règlements', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (payments.isEmpty)
                  const Text('Aucun règlement.', style: TextStyle(color: _muted))
                else
                  ...payments.map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '${_fmt(_num(p['amount']))} • ${_statusLabel(p['status']?.toString())} • Réf. ${p['transactionRef'] ?? '—'}'
                          ' • ${(p['commissionIds'] is List) ? (p['commissionIds'] as List).length : 0} commission(s)'
                          '${p['needsReconciliation'] == true ? ' • Vérification nécessaire' : ''}',
                        ),
                      )),
              ],
            );
          },
        );
      },
    );
  }

  Widget _stat(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _dark)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final payments = _list('payments');
    final pendingCount = payments.where((p) => p['status'] == 'pending').length;
    final reviewCount = payments.where((p) => p['needsReconciliation'] == true).length;
    final livreurCount = _grouped().length;
    final anomalies = _anomalies();
    final visible = _filtered();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F5),
      appBar: AppBar(
        leading: const BackArrow(),
        backgroundColor: _white,
        foregroundColor: _dark,
        elevation: 0,
        title: const Text('Commissions livreurs', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh, color: _orange), onPressed: _load),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_error!, style: const TextStyle(color: _dark)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _load, style: ElevatedButton.styleFrom(backgroundColor: _orange), child: const Text('Réessayer')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  color: _orange,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.6,
                        children: [
                          _stat('Total généré', _fmt(_num(_data?['totalCommissions']))),
                          _stat('Total payé', _fmt(_num(_data?['totalPaid']))),
                          _stat('Restant à payer', _fmt(_num(_data?['totalDue']))),
                          _stat('Livreurs concernés', '$livreurCount'),
                          _stat('Paiements en attente', '$pendingCount'),
                          _stat('Vérification nécessaire', '$reviewCount'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _searchController,
                        decoration: const InputDecoration(
                          hintText: 'Rechercher (nom, prénom, téléphone, ID)...',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: _filters.map((f) {
                          final selected = _filter == f;
                          return ChoiceChip(
                            label: Text(f),
                            selected: selected,
                            selectedColor: _orange,
                            onSelected: (_) => setState(() => _filter = f),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                      const Text('Livreurs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _dark)),
                      const SizedBox(height: 8),
                      if (visible.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Text('Aucune commission ne correspond à votre recherche.', style: TextStyle(color: _muted)),
                        )
                      else
                        ...visible.map((g) {
                          final info = g['info'] as Map<String, dynamic>;
                          final remaining = (g['due'] as double) + (g['reserved'] as double);
                          final String state;
                          if (g['needsReview'] == true) {
                            state = 'Vérification nécessaire';
                          } else if (g['hasPending'] == true) {
                            state = 'Paiement en attente';
                          } else if (remaining > 0) {
                            state = 'Solde à payer';
                          } else {
                            state = 'Entièrement réglé';
                          }
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundImage: (info['avatarUrl'] is String && (info['avatarUrl'] as String).isNotEmpty)
                                    ? NetworkImage(info['avatarUrl'] as String)
                                    : null,
                                child: (info['avatarUrl'] == null || (info['avatarUrl'] as String).isEmpty)
                                    ? const Icon(Icons.person, color: _orange)
                                    : null,
                              ),
                              title: Text(_livreurName(info), style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                'Téléphone : ${info['telephone'] ?? '—'}\n'
                                'Livraisons : ${(g['commissions'] as List).length} • Généré : ${_fmt(g['generated'] as double)}\n'
                                'Payé : ${_fmt(g['paid'] as double)} • Restant : ${_fmt(remaining)}\n'
                                'État : $state',
                              ),
                              isThreeLine: true,
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _openDetail(g),
                            ),
                          );
                        }),
                      const SizedBox(height: 8),
                      const Text('Anomalies à superviser', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _dark)),
                      const SizedBox(height: 8),
                      if (anomalies.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text('Aucune anomalie détectée.', style: TextStyle(color: _muted)),
                        )
                      else
                        ...anomalies.map((a) {
                          final p = a['payment'] as Map<String, dynamic>?;
                          final c = a['commission'] as Map<String, dynamic>?;
                          final text = p != null
                              ? 'Paiement ${p['id'] ?? '—'} • ${_fmt(_num(p['amount']))} • ${_statusLabel(p['status']?.toString())}${p['needsReconciliation'] == true ? ' • vérification' : ''}${p['amountMismatch'] == true ? ' • montant incorrect' : ''}'
                              : 'Commission ${c?['id'] ?? '—'} réservée sans paiement valide';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(12)),
                            child: Text('${a['type']} : $text', style: const TextStyle(color: _dark)),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }
}
