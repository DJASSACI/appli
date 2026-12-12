import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/livraison.dart';
import '../services/api_service.dart';
import '../services/livraison_location_socket.dart';

class SellerLivraisonDetailScreen extends StatefulWidget {
  final String id;
  const SellerLivraisonDetailScreen({super.key, required this.id});

  @override
  State<SellerLivraisonDetailScreen> createState() => _SellerLivraisonDetailScreenState();
}

class _SellerLivraisonDetailScreenState extends State<SellerLivraisonDetailScreen> {
  static const Color _orange = Color(0xFFF47721);
  static const Color _dark = Color(0xFF171717);

  bool _isLoading = true;
  String? _error;
  Livraison? _livraison;
  String? _code;
  String? _codeExpiresAt;
  String? _codeError;
  bool _isActionLoading = false;
  final LivraisonLocationSocket _locSocket = LivraisonLocationSocket();

  @override
  void initState() {
    super.initState();
    _load();
    _initFeeSocket();
  }

  @override
  void dispose() {
    _locSocket.dispose();
    super.dispose();
  }

  // Actualisation automatique sur evenements Socket.IO de negociation des frais.
  Future<void> _initFeeSocket() async {
    _locSocket.onFeeEvent = (_) {
      if (!mounted || _isLoading || _isActionLoading) return;
      _load();
    };
    await _locSocket.connect(widget.id);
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
        setState(() {
          _livraison = Livraison.fromJson(Map<String, dynamic>.from(response.data['livraison']));
          _isLoading = false;
        });
        // Affichage automatique du code (aucune action vendeur requise).
        _loadCode();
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

  Future<void> _loadCode() async {
    try {
      final response = await ApiService.instance.getSellerConfirmationCode(widget.id);
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() {
          _code = response.data['code']?.toString();
          _codeExpiresAt = response.data['expiresAt']?.toString();
          _codeError = null;
        });
      } else {
        final msg = (response.data is Map && response.data['error'] != null)
            ? response.data['error'].toString()
            : 'Code indisponible';
        setState(() {
          _code = null;
          _codeError = msg;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _code = null;
          _codeError = 'Erreur réseau';
        });
      }
    }
  }

  static String? _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _callPhone(String? phone, {required String missingMsg}) async {
    final p = phone?.trim() ?? '';
    if (p.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(missingMsg)));
      }
      return;
    }
    final uri = Uri.parse('tel:$p');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d\'ouvrir le composeur')));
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
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F5),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _dark,
        elevation: 0,
        title: const Text('Détail livraison', style: TextStyle(fontWeight: FontWeight.w700)),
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
                          _InfoCard(
                            livraison: _livraison!,
                            onCallBuyer: () => _callPhone(_livraison!.buyerPhone, missingMsg: 'Numéro du destinataire indisponible'),
                          ),
                          if (_livraison!.assignedLivreurId != null) ...[
                            const SizedBox(height: 16),
                            _LivreurCard(
                              livraison: _livraison!,
                              onCall: () => _callPhone(_livraison!.livreurPhone, missingMsg: 'Numéro du livreur indisponible'),
                            ),
                          ],
                          if (_isActionLoading) ...[
                            const SizedBox(height: 16),
                            const Center(child: CircularProgressIndicator(color: _orange)),
                          ],
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && _livraison!.feeProposalStatus == 'pending') ...[
                            const SizedBox(height: 16),
                            Card(
                              color: const Color(0xFFFFF3E6),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Le livreur propose ${_livraison!.proposedFee ?? _livraison!.deliveryFee ?? ''} FCFA', style: const TextStyle(fontWeight: FontWeight.bold, color: _dark)),
                                    const SizedBox(height: 4),
                                    Text('Proposition ${_livraison!.feeProposalCount ?? 1}/2', style: const TextStyle(color: _dark)),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: () => _feeResponse('accept'), style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 48)), child: const Text('Accepter les frais')),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: () => _feeResponse('reject'), style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 48)), child: const Text('Refuser')),
                          ],
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && _livraison!.feeProposalStatus == 'awaiting_seller') ...[
                            const SizedBox(height: 16),
                            Card(
                              color: const Color(0xFFFFF3E6),
                              child: const Padding(
                                padding: EdgeInsets.all(12),
                                child: Text('Le montant proposé par le livreur a été refusé deux fois. Vous pouvez maintenant indiquer le montant que vous souhaitez payer pour cette livraison. Le livreur devra accepter votre proposition pour poursuivre la livraison.', style: TextStyle(color: _dark)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: _sellerFeeProposal, style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 48)), child: const Text('Fixer mon montant')),
                          ],
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && _livraison!.feeProposalStatus == 'pending_seller_response') ...[
                            const SizedBox(height: 16),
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
                          ],
                          if (!_isActionLoading && _livraison!.status == 'attribuee' && _livraison!.feeProposalStatus == 'accepted') ...[
                            const SizedBox(height: 16),
                            Card(
                              color: const Color(0xFFE8F5E9),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text('Frais acceptés: ${_livraison!.deliveryFee ?? _livraison!.proposedFee ?? _livraison!.sellerProposedFee ?? ''} FCFA', style: const TextStyle(fontWeight: FontWeight.bold, color: _dark)),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (_code != null)
                            _SellerCodeCard(code: _code!, expiresAt: _formatDate(_codeExpiresAt))
                          else if (_codeError != null)
                            _SellerCodeError(message: _codeError!, onRetry: _loadCode),
                        ],
                      ),
                    ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final Livraison livraison;
  final VoidCallback onCallBuyer;
  const _InfoCard({required this.livraison, required this.onCallBuyer});

  @override
  Widget build(BuildContext context) {
    final l = livraison;
    final buyerPhone = l.buyerPhone?.trim() ?? '';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Statut: ${l.status}', style: const TextStyle(fontWeight: FontWeight.w600, color: _SellerLivraisonDetailScreenState._dark)),
          const SizedBox(height: 8),
          Text('Destinataire: ${l.buyerName ?? ''}'),
          Text('Téléphone: ${buyerPhone.isEmpty ? 'Non renseigné' : buyerPhone}'),
          Text('Récupération: ${l.pickupAddress ?? ''}'),
          Text('Destination: ${l.deliveryAddress ?? ''}'),
          Text('Frais: ${l.deliveryFee ?? ''}'),
          const SizedBox(height: 12),
          if (buyerPhone.isNotEmpty)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onCallBuyer,
                style: ElevatedButton.styleFrom(backgroundColor: _SellerLivraisonDetailScreenState._orange, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 46)),
                icon: const Icon(Icons.call),
                label: const Text('Appeler le destinataire'),
              ),
            )
          else
            const Text('Numéro du destinataire indisponible', style: TextStyle(color: _SellerLivraisonDetailScreenState._dark, fontSize: 13)),
        ],
      ),
    );
  }
}

class _LivreurCard extends StatelessWidget {
  final Livraison livraison;
  final VoidCallback onCall;
  const _LivreurCard({required this.livraison, required this.onCall});

  @override
  Widget build(BuildContext context) {
    const orange = _SellerLivraisonDetailScreenState._orange;
    const dark = _SellerLivraisonDetailScreenState._dark;
    final nom = (livraison.livreurNom != null && livraison.livreurNom!.trim().isNotEmpty)
        ? livraison.livreurNom!.trim()
        : 'Livreur';
    final phone = livraison.livreurPhone?.trim() ?? '';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: const [
            Icon(Icons.delivery_dining, color: orange),
            SizedBox(width: 8),
            Text('Livreur attribué', style: TextStyle(fontWeight: FontWeight.bold, color: dark)),
          ]),
          const SizedBox(height: 8),
          Text('Nom: $nom', style: const TextStyle(color: dark)),
          const SizedBox(height: 4),
          Text('Téléphone: ${phone.isEmpty ? 'Non renseigné' : phone}', style: const TextStyle(color: dark)),
          const SizedBox(height: 12),
          if (phone.isNotEmpty)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onCall,
                style: ElevatedButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 46)),
                icon: const Icon(Icons.call),
                label: const Text('Appeler mon livreur'),
              ),
            )
          else
            const Text('Numéro du livreur indisponible', style: TextStyle(color: dark, fontSize: 13)),
        ],
      ),
    );
  }
}

class _SellerCodeCard extends StatelessWidget {
  final String code;
  final String? expiresAt;
  const _SellerCodeCard({required this.code, this.expiresAt});

  @override
  Widget build(BuildContext context) {
    const orange = _SellerLivraisonDetailScreenState._orange;
    const dark = _SellerLivraisonDetailScreenState._dark;
    return Card(
      color: const Color(0xFFFFF3E6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Code de validation', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: dark)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    code,
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: orange, letterSpacing: 4),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code copié')));
                  },
                  icon: const Icon(Icons.copy, size: 18),
                  label: const Text('Copier'),
                  style: ElevatedButton.styleFrom(backgroundColor: orange, foregroundColor: Colors.white, elevation: 0),
                ),
              ],
            ),
            if (expiresAt != null) ...[
              const SizedBox(height: 8),
              Text('Expire le $expiresAt', style: const TextStyle(color: dark, fontSize: 13)),
            ],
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

class _SellerCodeError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _SellerCodeError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFFFF3E6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.info_outline, color: _SellerLivraisonDetailScreenState._dark),
            const SizedBox(width: 8),
            Expanded(child: Text(message, style: const TextStyle(color: _SellerLivraisonDetailScreenState._dark, fontSize: 13))),
            TextButton(onPressed: onRetry, child: const Text('Réessayer')),
          ],
        ),
      ),
    );
  }
}