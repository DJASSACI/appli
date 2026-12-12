import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../widgets/back_arrow.dart';

class LivreurCommissionsScreen extends StatefulWidget {
  const LivreurCommissionsScreen({super.key});

  @override
  State<LivreurCommissionsScreen> createState() => _LivreurCommissionsScreenState();
}

class _LivreurCommissionsScreenState extends State<LivreurCommissionsScreen> {
  static const Color _orange = Color(0xFFF47721);
  static const Color _dark = Color(0xFF171717);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _muted = Color(0xFF777777);
  static const Color _border = Color(0xFFEAE6E1);

  bool _isLoading = true;
  bool _isPaying = false;
  String? _error;
  Map<String, dynamic>? _data;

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
      final response = await ApiService.instance.getMyLivreurCommissions();
      final data = response.data;
      if (data is Map) {
        _data = Map<String, dynamic>.from(data);
      }
    } catch (e) {
      _error = 'Impossible de charger vos commissions.';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  int _int(dynamic v) => _num(v).round();

  String _fmt(double v) => '${v.toStringAsFixed(0)} FCFA';

  String _statusLabel(String? status) {
    switch (status) {
      case 'payee':
        return 'Payée';
      case 'reserve':
        return 'Réservée';
      case 'a_payer':
        return 'À payer';
      default:
        return status ?? '—';
    }
  }

  Future<void> _pay() async {
    if (_isPaying) return;
    final due = _num(_data?['totalDue']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verser ma commission'),
        content: Text('Montant à régler : ${_fmt(due)}\nConfirmer l\'ouverture du paiement GeniusPay ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Payer')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _isPaying = true);
    try {
      final response = await ApiService.instance.payMyLivreurCommissions();
      final data = response.data;
      final checkoutUrlRaw = (data is Map) ? data['checkout_url'] : null;
      final checkoutUrl = checkoutUrlRaw is String ? checkoutUrlRaw.trim() : '';
      final uri = Uri.tryParse(checkoutUrl);
      if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('URL de paiement absente ou invalide.'), backgroundColor: Colors.red),
          );
        }
        return;
      }
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Échec d\'ouverture de GeniusPay. Aucun paiement confirmé.'), backgroundColor: Colors.red),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Page de paiement ouverte. La confirmation dépend du backend.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Initialisation du paiement échouée.'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isPaying = false);
      await _load();
    }
  }

  Widget _statCard(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: _dark)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final commissions = (_data?['commissions'] is List) ? _data!['commissions'] as List : const [];
    final payments = (_data?['payments'] is List) ? _data!['payments'] as List : const [];
    final due = _num(_data?['totalDue']);
    final reservedTotal = _num(_data?['reservedTotal']);
    final reservedCount = _int(_data?['reservedCount']);
    final dueCount = _int(_data?['dueCount']);
    final needsReview = payments.where((p) => p is Map && p['needsReconciliation'] == true).length;
    final hasPending = payments.any((p) => p is Map && p['status'] == 'pending');
    final canPay = due > 0 && !hasPending && !_isPaying;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F5),
      appBar: AppBar(
        leading: const BackArrow(),
        backgroundColor: _white,
        foregroundColor: _dark,
        elevation: 0,
        title: const Text('Mes commissions', style: TextStyle(fontWeight: FontWeight.w700)),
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
                      ElevatedButton(
                        onPressed: _load,
                        style: ElevatedButton.styleFrom(backgroundColor: _orange),
                        child: const Text('Réessayer'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  color: _orange,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (needsReview > 0)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            'Un règlement est en cours de vérification ($needsReview). Votre solde reste à jour après confirmation du backend.',
                            style: const TextStyle(color: _dark, fontSize: 13),
                          ),
                        ),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.5,
                        children: [
                          _statCard('Solde restant à payer', _fmt(due)),
                          _statCard('Total des commissions', _fmt(_num(_data?['totalCommissions']))),
                          _statCard('Total déjà payé', _fmt(_num(_data?['totalPaid']))),
                          _statCard('Livraisons concernées', '${commissions.length}'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Commissions à payer : $dueCount',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              reservedTotal > 0
                                  ? 'Réservées par un paiement en attente : $reservedCount (${_fmt(reservedTotal)})'
                                  : 'Aucun paiement en attente.',
                              style: const TextStyle(color: _muted),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: canPay ? _pay : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _orange,
                            disabledBackgroundColor: _border,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: _isPaying
                              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : Text(hasPending ? 'Paiement en cours…' : 'Verser ma commission (${_fmt(due)})'),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text('Historique des commissions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _dark)),
                      const SizedBox(height: 8),
                      if (commissions.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Text('Aucune commission pour le moment.', style: TextStyle(color: _muted)),
                        )
                      else
                        ...commissions.map((c) {
                          final m = (c is Map) ? Map<String, dynamic>.from(c) : <String, dynamic>{};
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Livraison #${m['livraisonId'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                const SizedBox(height: 2),
                                Text('Frais : ${_fmt(_num(m['deliveryFee']))} • Commission (10 %) : ${_fmt(_num(m['commissionAmount']))}'),
                                Text('Statut : ${_statusLabel(m['status']?.toString())}'),
                                Text(
                                  'Créée le ${m['createdAt']?.toString() ?? '—'}${m['paidAt'] != null ? ' • Payée le ${m['paidAt']}' : ''}',
                                  style: const TextStyle(color: _muted, fontSize: 12),
                                ),
                              ],
                            ),
                          );
                        }),
                      const SizedBox(height: 12),
                      const Text('Historique des règlements', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _dark)),
                      const SizedBox(height: 8),
                      if (payments.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text('Aucun règlement pour le moment.', style: TextStyle(color: _muted)),
                        )
                      else
                        ...payments.map((p) {
                          final m = (p is Map) ? Map<String, dynamic>.from(p) : <String, dynamic>{};
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _border)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Règlement ${_fmt(_num(m['amount']))} — ${m['status']?.toString() ?? '—'}'),
                                Text(
                                  'Créé le ${m['createdAt']?.toString() ?? '—'}${m['confirmedAt'] != null ? ' • Confirmé le ${m['confirmedAt']}' : ''}',
                                  style: const TextStyle(color: _muted, fontSize: 12),
                                ),
                                if (m['needsReconciliation'] == true)
                                  const Text('En cours de vérification', style: TextStyle(color: Colors.orange, fontSize: 12)),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }
}
