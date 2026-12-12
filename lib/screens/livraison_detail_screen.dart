import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/livraison.dart';
import '../providers/auth_provider.dart';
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

class LivraisonDetailScreen extends StatefulWidget {
  final String id;
  const LivraisonDetailScreen({super.key, required this.id});

  @override
  State<LivraisonDetailScreen> createState() => _LivraisonDetailScreenState();
}

class _LivraisonDetailScreenState extends State<LivraisonDetailScreen> {
  static const Color _orange = Color(0xFFF47721);
  static const Color _orangeLight = Color(0xFFFFB15C);
  static const Color _background = Color(0xFFF8F7F5);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _dark = Color(0xFF171717);

  bool _isLoading = true;
  String? _error;
  Livraison? _livraison;
  Map<String, dynamic>? _raw;
  bool _isActionLoading = false;
  // Code de confirmation automatique (acheteur d'une commande Promotion uniquement).
  String? _buyerCode;
  String? _buyerCodeMessage;

  final LivraisonLocationSocket _locSocket = LivraisonLocationSocket();
  double? _liveLat;
  double? _liveLon;
  String? _liveRecordedAt;
  bool _locConnected = false;
  Timer? _freshnessTicker;

  @override
  void initState() {
    super.initState();
    _load();
    _initLocation();
    _startFreshnessTicker();
  }

  // Actualise l'affichage du temps écoulé sans nouvelle position Socket.IO.
  // Un seul timer, annulé dans dispose(); setState uniquement si une position
  // récente est affichée et que le suivi n'est pas terminé.
  void _startFreshnessTicker() {
    _freshnessTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final terminal = _livraison != null &&
          (_livraison!.status == 'livree' || _livraison!.status == 'annulee');
      if (_liveRecordedAt != null && !terminal) {
        setState(() {});
      }
    });
  }

  Future<void> _initLocation() async {
    _locSocket.onConnected = () {
      if (mounted) setState(() => _locConnected = true);
    };
    _locSocket.onDisconnected = () {
      if (mounted) setState(() => _locConnected = false);
    };
    _locSocket.onLocation = (u) {
      if (!mounted) return;
      setState(() {
        _liveLat = u.latitude;
        _liveLon = u.longitude;
        _liveRecordedAt = u.recordedAt;
      });
    };
    _locSocket.onFeeEvent = (_) {
      if (!mounted || _isLoading || _isActionLoading) return;
      _load();
    };
    await _locSocket.connect(widget.id);
    // Fallback HTTP: dernière position connue.
    try {
      final r = await ApiService.instance.getLivraisonLocation(widget.id);
      if (!mounted) return;
      if (r.statusCode == 200 && r.data is Map && r.data['location'] is Map) {
        final loc = Map<String, dynamic>.from(r.data['location'] as Map);
        final lat = (loc['latitude'] as num?)?.toDouble();
        final lon = (loc['longitude'] as num?)?.toDouble();
        if (lat != null && lon != null) {
          setState(() {
            _liveLat ??= lat;
            _liveLon ??= lon;
            _liveRecordedAt ??= loc['recordedAt']?.toString();
          });
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _freshnessTicker?.cancel();
    _locSocket.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await ApiService.instance.getLivraisonDetail(widget.id);
      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = response.data['livraison'] as Map<String, dynamic>? ?? {};
        setState(() {
          _raw = data;
          _livraison = Livraison.fromJson(data);
          _isLoading = false;
          if (_liveLat == null && _livraison!.livreurLatitude != null && _livraison!.livreurLongitude != null) {
            _liveLat = _livraison!.livreurLatitude;
            _liveLon = _livraison!.livreurLongitude;
            _liveRecordedAt ??= _livraison!.livreurRecordedAt;
          }
        });
        _loadBuyerCode();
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

  // Récupère le code de confirmation UNIQUEMENT pour l'acheteur d'une commande Promotion.
  // 403/404 -> aucune carte ; 400 -> message explicatif ; réseau -> reste de la page intact.
  Future<void> _loadBuyerCode() async {
    final livraison = _livraison;
    if (livraison == null || livraison.orderId == null) return;
    try {
      final r = await ApiService.instance.getBuyerConfirmationCode(widget.id);
      if (!mounted) return;
      if (r.statusCode == 200 && r.data is Map && r.data['code'] != null) {
        setState(() {
          _buyerCode = r.data['code'].toString();
          _buyerCodeMessage = null;
        });
      } else if (r.statusCode == 400) {
        final msg = (r.data is Map && r.data['error'] != null)
            ? r.data['error'].toString()
            : 'Code indisponible';
        setState(() {
          _buyerCode = null;
          _buyerCodeMessage = msg;
        });
      } else {
        // 403 / 404 / autre : ne pas afficher de carte.
        setState(() {
          _buyerCode = null;
          _buyerCodeMessage = null;
        });
      }
    } catch (_) {
      // Erreur réseau : conserver le reste de la page, ne pas afficher de faux code.
      if (!mounted) return;
      setState(() {
        _buyerCode = null;
        _buyerCodeMessage = null;
      });
    }
  }

  Future<void> _pickup() async {
    if (_isActionLoading) return;
    final confirm = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Confirmer'), content: const Text('Colis récupéré ?'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Non')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Oui'))]));
    if (confirm != true) return;
    setState(() => _isActionLoading = true);
    try {
      await ApiService.instance.put('/api/livraisons/${widget.id}/pickup');
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Future<void> _inProgress() async {
    if (_isActionLoading) return;
    setState(() => _isActionLoading = true);
    try {
      await ApiService.instance.put('/api/livraisons/${widget.id}/in-progress');
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Future<void> _cancel() async {
    if (_isActionLoading) return;
    final confirm = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Annuler'), content: const Text('Annuler cette mission ?'), actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Non')), TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Oui'))]));
    if (confirm != true) return;
    setState(() => _isActionLoading = true);
    try {
      await ApiService.instance.put('/api/livraisons/${widget.id}/cancel');
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Future<void> _confirmDelivery() async {
    if (_isActionLoading) return;
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Code de confirmation'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'Code 6 chiffres'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(c, controller.text.trim()), child: const Text('Valider')),
        ],
      ),
    );
    if (code == null || code.length != 6) return;
    setState(() => _isActionLoading = true);
    try {
      await ApiService.instance.post('/api/livraisons/${widget.id}/confirm-delivery', data: {'code': code});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Livraison confirmée')));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Future<void> _feeResponse(String decision) async {
    if (_isActionLoading) return;
    setState(() => _isActionLoading = true);
    try {
      final response = await ApiService.instance.put('/api/livraisons/${widget.id}/fee-response', data: {'decision': decision});
      if (!mounted) return;
      final data = response.data;
      final msg = (data is Map && data['success'] == true)
          ? (decision == 'accept' ? 'Frais acceptés' : 'Proposition refusée')
          : ((data is Map && data['error'] != null) ? data['error'].toString() : 'Réponse impossible.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load();
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      final msg = (data is Map && data['error'] != null) ? data['error'].toString() : 'Impossible de contacter le serveur.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de contacter le serveur. Vérifiez votre connexion.')));
        await _load();
      }
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Future<void> _sellerFeeProposal() async {
    if (_isActionLoading) return;
    final controller = TextEditingController();
    final amount = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Fixer le montant'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Montant (FCFA)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () {
              final v = int.tryParse(controller.text.trim());
              if (v != null && v > 0) Navigator.of(ctx).pop(v);
            },
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
    if (amount == null || !mounted) return;
    setState(() => _isActionLoading = true);
    try {
      final response = await ApiService.instance.post('/api/livraisons/${widget.id}/seller-fee-proposal', data: {'amount': amount});
      if (!mounted) return;
      final data = response.data;
      final msg = (data is Map && data['success'] == true)
          ? 'Montant de $amount FCFA envoyé au livreur'
          : ((data is Map && data['error'] != null) ? data['error'].toString() : 'Envoi impossible.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load();
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      final msg = (data is Map && data['error'] != null) ? data['error'].toString() : 'Impossible de contacter le serveur.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de contacter le serveur. Vérifiez votre connexion.')));
        await _load();
      }
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = Provider.of<AuthProvider>(context, listen: false).user?.id.toString();
    final isSeller = _livraison != null && currentUserId != null && _livraison!.sellerId != null && currentUserId == _livraison!.sellerId;
    final isAssignedLivreur = _livraison != null && currentUserId != null && _livraison!.assignedLivreurId != null && currentUserId == _livraison!.assignedLivreurId;
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _white,
        foregroundColor: _dark,
        elevation: 0,
        title: const Text('Détail mission', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : _error != null
              ? Center(child: Text(_error!))
              : _livraison == null
                  ? const Center(child: Text('Introuvable'))
                  : RefreshIndicator(
                      color: _orange,
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _StatusCard(livraison: _livraison!),
                          if (_buyerCode != null) ...[
                            const SizedBox(height: 16),
                            _BuyerConfirmationCodeCard(code: _buyerCode!),
                          ],
                          if (_buyerCode == null && _buyerCodeMessage != null) ...[
                            const SizedBox(height: 16),
                            _BuyerConfirmationCodeMessage(message: _buyerCodeMessage!),
                          ],
                          const SizedBox(height: 16),
                          _LivreurMapCard(
                            livraison: _livraison!,
                            liveLat: _liveLat,
                            liveLon: _liveLon,
                            recordedAt: _liveRecordedAt,
                            connected: _locConnected,
                          ),
                          const SizedBox(height: 16),
                          _Timeline(status: _livraison!.status),
                          const SizedBox(height: 16),
                          if (_livraison!.assignedLivreurId != null) ...[
                            _LivreurBlock(livraison: _livraison!),
                            const SizedBox(height: 16),
                          ],
                          _InfoCard(livraison: _livraison!),
                          const SizedBox(height: 16),
                          _HistorySection(raw: _raw),
                          const SizedBox(height: 16),
                          if (_isActionLoading) const Center(child: CircularProgressIndicator(color: _orange)),
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && isSeller && _livraison!.feeProposalStatus == 'pending') ...[
                            Card(
                              color: const Color(0xFFFFF3E6),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Le livreur propose ${_livraison!.proposedFee ?? _livraison!.deliveryFee ?? ''} FCFA', style: const TextStyle(fontWeight: FontWeight.bold, color: _dark)),
                                    const SizedBox(height: 4),
                                    Text('Proposition ${ _livraison!.feeProposalCount ?? 1}/2', style: const TextStyle(color: _dark)),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: () => _feeResponse('accept'), style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: _white, minimumSize: const Size(double.infinity, 48)), child: const Text('Accepter les frais')),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: () => _feeResponse('reject'), style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: _white, minimumSize: const Size(double.infinity, 48)), child: const Text('Refuser')),
                            const SizedBox(height: 8),
                          ],
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && isSeller && _livraison!.feeProposalStatus == 'awaiting_seller') ...[
                            Card(
                              color: const Color(0xFFFFF3E6),
                              child: const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text('Le montant proposé par le livreur a été refusé deux fois. Vous pouvez maintenant indiquer le montant que vous souhaitez payer pour cette livraison. Le livreur devra accepter votre proposition pour poursuivre la livraison.', style: TextStyle(color: _dark)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: _sellerFeeProposal, style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: _white, minimumSize: const Size(double.infinity, 48)), child: const Text('Fixer mon montant')),
                            const SizedBox(height: 8),
                          ],
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && isSeller && _livraison!.feeProposalStatus == 'pending_seller_response') ...[
                            Card(
                              color: const Color(0xFFFFF3E6),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Vous avez proposé ${_livraison!.sellerProposedFee ?? ''} FCFA', style: const TextStyle(fontWeight: FontWeight.bold, color: _dark)),
                                    const SizedBox(height: 4),
                                    const Text('En attente de la réponse du livreur', style: TextStyle(color: _dark)),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && isSeller && _livraison!.feeProposalStatus == 'accepted') ...[
                            Card(
                              color: const Color(0xFFE8F5E9),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text('Frais acceptés: ${_livraison!.deliveryFee ?? _livraison!.proposedFee ?? _livraison!.sellerProposedFee ?? ''} FCFA', style: const TextStyle(fontWeight: FontWeight.bold, color: _dark)),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && _livraison!.deliveryFeeStatus != 'a_calculer') ...[
                            if (isAssignedLivreur) ...[
                              ElevatedButton(onPressed: _pickup, style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: _white, minimumSize: const Size(double.infinity, 48)), child: const Text('Colis récupéré')),
                              const SizedBox(height: 8),
                            ],
                            ElevatedButton(onPressed: _cancel, style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: _white, minimumSize: const Size(double.infinity, 48)), child: const Text('Annuler')),
                            const SizedBox(height: 8),
                          ],
                          if (!_isActionLoading && isAssignedLivreur && _livraison!.status == 'recuperee') ...[
                            ElevatedButton(onPressed: _inProgress, style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: _white, minimumSize: const Size(double.infinity, 48)), child: const Text('Commencer la livraison')),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: _confirmDelivery, style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: _white, minimumSize: const Size(double.infinity, 48)), child: const Text('Confirmer la réception')),
                          ],
                          if (!_isActionLoading && isAssignedLivreur && _livraison!.status == 'en_cours')
                            ElevatedButton(onPressed: _confirmDelivery, style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: _white, minimumSize: const Size(double.infinity, 48)), child: const Text('Confirmer la réception')),
          const SizedBox(height: 24),
                        ],
                      ),
                    ),
    );
  }
}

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
      return _LivraisonDetailScreenState._orangeLight;
    case 'attribuee':
    case 'recuperee':
    case 'en_cours':
      return _LivraisonDetailScreenState._orange;
    case 'livree':
      return const Color(0xFF2E7D32);
    case 'annulee':
      return const Color(0xFFC62828);
    default:
      return _LivraisonDetailScreenState._dark;
  }
}

String? _formatDate(String? iso) {
  if (iso == null || iso.isEmpty) return null;
  final dt = DateTime.tryParse(iso);
  if (dt == null) return null;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
}

/// Âge de la position par rapport à [now]. Les dates futures sont bornées à 0
/// (aucun affichage trompeur). Retourne null si [recordedAt] est absent/invalide.
Duration? _positionAge(String? recordedAt, DateTime now) {
  if (recordedAt == null || recordedAt.isEmpty) return null;
  final dt = DateTime.tryParse(recordedAt);
  if (dt == null) return null;
  if (dt.isAfter(now)) return Duration.zero;
  return now.difference(dt);
}

/// Durée écoulée lisible (ex. « 45 s », « 5 min 12 s », « 2 h 3 min »).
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

class _StatusCard extends StatelessWidget {
  final Livraison livraison;
  const _StatusCard({required this.livraison});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(livraison.status);
    final date = _formatDate(livraison.createdAt);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _LivraisonDetailScreenState._white, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('Livraison #${livraison.id}', style: const TextStyle(fontWeight: FontWeight.bold, color: _LivraisonDetailScreenState._dark))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
            child: Text(_statusLabel(livraison.status), style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
          ),
        ]),
        if (date != null) ...[
          const SizedBox(height: 6),
          Text('Créée le $date', style: const TextStyle(color: Colors.grey, fontSize: 12)),
        ],
      ]),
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
      decoration: BoxDecoration(color: _LivraisonDetailScreenState._white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Progression', style: TextStyle(fontWeight: FontWeight.bold, color: _LivraisonDetailScreenState._dark)),
          const SizedBox(height: 12),
          if (cancelled)
            Row(children: const [
              Icon(Icons.cancel, color: Color(0xFFC62828)),
              SizedBox(width: 8),
              Text('Livraison annulée', style: TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w600)),
            ])
          else
            ..._steps.asMap().entries.map((entry) {
              final index = entry.key;
              final label = entry.value;
              final done = current >= index;
              final active = current == index;
              final color = done ? _LivraisonDetailScreenState._orange : const Color(0xFFD9D6D2);
              return _TimelineRow(
                label: label,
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
                  border: active ? Border.all(color: _LivraisonDetailScreenState._orangeLight, width: 3) : null,
                ),
                child: done
                    ? const Icon(Icons.check, size: 14, color: _LivraisonDetailScreenState._white)
                    : null,
              ),
              if (!isLast) Expanded(child: Container(width: 2, color: done ? _LivraisonDetailScreenState._orange : const Color(0xFFD9D6D2))),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                label,
                style: TextStyle(
                  color: done ? _LivraisonDetailScreenState._dark : Colors.grey,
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

class _LivreurBlock extends StatelessWidget {
  final Livraison livraison;
  const _LivreurBlock({required this.livraison});

  @override
  Widget build(BuildContext context) {
    final nom = livraison.livreurNom;
    final phone = livraison.livreurPhone;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _LivraisonDetailScreenState._white, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: const [
          Icon(Icons.delivery_dining, color: _LivraisonDetailScreenState._orange),
          SizedBox(width: 8),
          Text('Livreur attribué', style: TextStyle(fontWeight: FontWeight.bold, color: _LivraisonDetailScreenState._dark)),
        ]),
        const SizedBox(height: 8),
        Text('Nom: ${nom ?? 'Non renseigné'}', style: const TextStyle(color: _LivraisonDetailScreenState._dark)),
        const SizedBox(height: 4),
        Text('Téléphone: ${phone ?? 'Non renseigné'}', style: const TextStyle(color: _LivraisonDetailScreenState._dark)),
        if (phone != null && phone.isNotEmpty) ...[
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () => launchUrl(Uri.parse('tel:$phone')),
            style: ElevatedButton.styleFrom(backgroundColor: _LivraisonDetailScreenState._orange, foregroundColor: _LivraisonDetailScreenState._white, minimumSize: const Size(double.infinity, 46)),
            icon: const Icon(Icons.call),
            label: const Text('Appeler le livreur'),
          ),
        ],
      ]),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final Livraison livraison;
  const _InfoCard({required this.livraison});

  @override
  Widget build(BuildContext context) {
    final l = livraison;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _LivraisonDetailScreenState._white, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Expéditeur: ${l.sellerName ?? ''}'),
        Text('Téléphone expéditeur: ${l.sellerPhone ?? ''}'),
        if ((l.sellerPhone ?? '').isNotEmpty)
          ElevatedButton.icon(onPressed: () => launchUrl(Uri.parse('tel:${l.sellerPhone}')), icon: const Icon(Icons.call), label: const Text('Appeler l\'expéditeur')),
        const SizedBox(height: 8),
        Text('Client: ${l.buyerName ?? ''}'),
        Text('Téléphone: ${l.buyerPhone ?? ''}'),
        if ((l.buyerPhone ?? '').isNotEmpty)
          ElevatedButton.icon(onPressed: () => launchUrl(Uri.parse('tel:${l.buyerPhone}')), icon: const Icon(Icons.call), label: const Text('Appeler le destinataire')),
        const SizedBox(height: 8),
        Text('Récupération: ${l.pickupAddress ?? ''}'),
        Text('Destination: ${l.deliveryAddress ?? ''}'),
        const SizedBox(height: 8),
        Row(children: [
          Icon(vehicleIconFor(l.vehicleType), size: 18, color: _LivraisonDetailScreenState._orange),
          const SizedBox(width: 6),
          Text('Véhicule: ${vehicleLabelFor(l.vehicleType)}'),
        ]),
        const SizedBox(height: 8),
        Text('Frais: ${l.deliveryFee ?? ''}'),
      ]),
    );
  }
}

class _LivreurMapCard extends StatelessWidget {
  final Livraison livraison;
  final double? liveLat;
  final double? liveLon;
  final String? recordedAt;
  final bool connected;
  const _LivreurMapCard({
    required this.livraison,
    required this.liveLat,
    required this.liveLon,
    required this.recordedAt,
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
      stateColor = _LivraisonDetailScreenState._orange;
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
          child: Icon(Icons.local_shipping, color: stale ? Colors.grey : _LivraisonDetailScreenState._orange, size: 32)),
    ];

    LatLng center;
    if (hasPos) {
      center = LatLng(liveLat!, liveLon!);
    } else if (l.pickupLatitude != null && l.pickupLongitude != null) {
      center = LatLng(l.pickupLatitude!, l.pickupLongitude!);
    } else if (l.deliveryLatitude != null && l.deliveryLongitude != null) {
      center = LatLng(l.deliveryLatitude!, l.deliveryLongitude!);
    } else {
      center = const LatLng(5.3600, -4.0083); // Abidjan (vue neutre, non inventée)
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: _LivraisonDetailScreenState._white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.my_location, color: _LivraisonDetailScreenState._orange, size: 20),
            const SizedBox(width: 8),
            const Expanded(child: Text('Suivi du livreur', style: TextStyle(fontWeight: FontWeight.bold, color: _LivraisonDetailScreenState._dark))),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Icon(Icons.circle, size: 10, color: stateColor),
            const SizedBox(width: 6),
            Expanded(child: Text(stateLabel, style: TextStyle(color: stateColor, fontWeight: FontWeight.w600))),
          ]),
          if (hasPos && recordedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              stale
                  ? 'Dernière position reçue à ${_formatDate(recordedAt) ?? recordedAt} (il y a ${_formatElapsed(age)})'
                  : 'Dernière position reçue à ${_formatDate(recordedAt) ?? recordedAt}',
              style: TextStyle(color: Colors.grey, fontSize: 12, fontWeight: stale ? FontWeight.w600 : FontWeight.w400),
            ),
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
              child: const Text(
                '© OpenStreetMap contributors',
                style: TextStyle(color: Colors.grey, fontSize: 10),
              ),
            ),
          ),
          if (!hasPos && active) ...[
            const SizedBox(height: 8),
            const Text("La position du livreur n'est pas encore disponible.", style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
          if (terminal) ...[
            const SizedBox(height: 8),
            const Text('Le suivi est arrêté.', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

class _HistorySection extends StatelessWidget {
  final Map<String, dynamic>? raw;
  const _HistorySection({required this.raw});

  static const _actionLabels = {
    'accepted': 'Livreur attribué',
    'picked_up': 'Colis récupéré',
    'in_progress': 'Livraison en cours',
    'delivered': 'Livraison terminée',
    'cancelled': 'Livraison annulée',
    'unassigned_by_livreur': 'Livreur désassigné',
    'fee_proposed': 'Frais proposés par le livreur',
    'fee_accepted': 'Frais acceptés par le vendeur',
    'fee_rejected': 'Proposition de frais refusée',
    'fee_rejected_released': 'Proposition refusée, livreur libéré',
    'fee_rejected_wait_seller': 'Proposition refusée, en attente du vendeur',
    'seller_fee_proposed': 'Le vendeur a proposé un montant',
    'seller_fee_accepted': 'Le livreur a accepté le montant du vendeur',
    'seller_fee_rejected_released': 'Montant refusé par le livreur, mission libérée',
  };

  @override
  Widget build(BuildContext context) {
    final history = raw?['history'];
    if (history is! List || history.isEmpty) {
      return const SizedBox.shrink();
    }
    final entries = history.whereType<Map>().toList().reversed.toList();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _LivraisonDetailScreenState._white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Historique', style: TextStyle(fontWeight: FontWeight.bold, color: _LivraisonDetailScreenState._dark)),
          const SizedBox(height: 8),
          ...entries.map((e) {
            final action = e['action']?.toString() ?? '';
            final at = _formatDate(e['at']?.toString());
            final label = _actionLabels[action] ?? action;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.circle, size: 8, color: _LivraisonDetailScreenState._orangeLight),
                  const SizedBox(width: 8),
                  Expanded(child: Text(label, style: const TextStyle(color: _LivraisonDetailScreenState._dark))),
                  if (at != null) Text(at, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _BuyerConfirmationCodeCard extends StatelessWidget {
  final String code;
  const _BuyerConfirmationCodeCard({required this.code});

  @override
  Widget build(BuildContext context) {
    const orange = _LivraisonDetailScreenState._orange;
    const dark = _LivraisonDetailScreenState._dark;
    return Card(
      color: const Color(0xFFFFF3E6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Code de confirmation',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: dark)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    code,
                    style: const TextStyle(
                        fontSize: 34, fontWeight: FontWeight.w800, color: orange, letterSpacing: 4),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Code copié')),
                    );
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copier'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: orange, foregroundColor: Colors.white, elevation: 0),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Communiquez ce code au livreur lorsque vous recevez votre colis.',
              style: TextStyle(color: dark, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _BuyerConfirmationCodeMessage extends StatelessWidget {
  final String message;
  const _BuyerConfirmationCodeMessage({required this.message});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFFFF3E6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: _LivraisonDetailScreenState._dark),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message,
                  style: const TextStyle(color: _LivraisonDetailScreenState._dark, fontSize: 13)),
            ),
          ],
        ),
      ),
    );
  }
}