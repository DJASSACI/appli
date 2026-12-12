import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/livraison.dart';
import '../services/api_service.dart';
import '../services/livraison_tracking_service.dart';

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
      return 'Transport non précisé';
  }
}

class LivreurMissionsScreen extends StatefulWidget {
  const LivreurMissionsScreen({super.key});

  @override
  State<LivreurMissionsScreen> createState() => _LivreurMissionsScreenState();
}

class _LivreurMissionsScreenState extends State<LivreurMissionsScreen> with WidgetsBindingObserver {
  static const Color _orange = Color(0xFFF47721);
  static const Color _orangeSecondary = Color(0xFFFFB15C);
  static const Color _background = Color(0xFFF8F7F5);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _dark = Color(0xFF171717);
  static const Color _muted = Color(0xFF777777);

  bool _isLoading = true;
  String? _error;
  List<Livraison> _missions = [];
  bool _isAvailable = false;
  String? _acceptingId;
  String? _proposingId;
  String? _trackMsg;

  // Actualisation automatique (Phase 2)
  static const Duration _autoRefreshInterval = Duration(seconds: 15);
  Timer? _refreshTimer;
  bool _appResumed = true;
  bool _hasLoaded = false;
  bool _loadInFlight = false;
  Future<void>? _loadFuture;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startAutoRefresh();
  }

  @override
  void dispose() {
    _stopAutoRefresh();
    WidgetsBinding.instance.removeObserver(this);
    LivraisonTrackingService.instance.stop();
    super.dispose();
  }

  void _startAutoRefresh() {
    _refreshTimer ??= Timer.periodic(_autoRefreshInterval, (_) => _onAutoRefreshTick());
  }

  void _stopAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  void _onAutoRefreshTick() {
    if (!mounted || !_appResumed) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    _load(silent: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appResumed = true;
      _startAutoRefresh();
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        _load(silent: true);
      }
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden || state == AppLifecycleState.detached) {
      _appResumed = false;
      _stopAutoRefresh();
    }
  }

  String _trackLabel(LivraisonTrackingStatus s) {
    switch (s) {
      case LivraisonTrackingStatus.active:
        return 'Suivi GPS actif — position transmise au vendeur.';
      case LivraisonTrackingStatus.starting:
      case LivraisonTrackingStatus.waitingLocation:
        return 'Suivi GPS en cours de démarrage…';
      case LivraisonTrackingStatus.serviceDisabled:
        return 'GPS désactivé. Activez la localisation pour être suivi.';
      case LivraisonTrackingStatus.permissionDenied:
        return 'Permission de localisation refusée. Autorisez-la dans les réglages.';
      case LivraisonTrackingStatus.error:
        return 'Suivi GPS indisponible pour le moment.';
      case LivraisonTrackingStatus.idle:
        return '';
    }
  }

  void _updateTracking() {
    final active = _assigned.where((m) => ['attribuee', 'recuperee', 'en_cours'].contains(m.status)).toList();
    LivraisonTrackingService.instance.onStatus = (s) {
      if (!mounted) return;
      setState(() => _trackMsg = _trackLabel(s));
    };
    if (active.isEmpty) {
      LivraisonTrackingService.instance.stop();
      if (mounted) setState(() => _trackMsg = '');
      return;
    }
    LivraisonTrackingService.instance.start(active.first.id);
  }

  /// Chargement des missions.
  ///
  /// - [silent] = false : chargement initial / bouton « Actualiser »
  ///   (indicateur plein écran, écran d'erreur si échec).
  /// - [silent] = true : actualisation automatique / post-action
  ///   (aucun masquage de l'écran ; en cas d'échec on conserve la liste
  ///   déjà chargée, le prochain tick réessaiera).
  ///
  /// Anti-doublon : une actualisation silencieuse est ignorée si un
  /// chargement est déjà en cours ; un chargement explicite attend la
  /// requête en cours puis relance pour garantir des données fraîches.
  Future<void> _load({bool silent = false}) async {
    if (_loadInFlight) {
      if (silent) return;
      final pending = _loadFuture;
      if (pending != null) {
        try {
          await pending;
        } catch (_) {}
      }
      if (!mounted) return;
    }
    final future = _doLoad(silent: silent);
    _loadFuture = future;
    await future;
  }

  Future<void> _doLoad({required bool silent}) async {
    _loadInFlight = true;
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final response = await ApiService.instance.getLivreurMissions();
      if (!mounted) return;
      if (response.statusCode == 200) {
        final list = response.data['missions'] as List? ?? [];
        setState(() {
          _missions = list.map((e) => Livraison.fromJson(Map<String, dynamic>.from(e))).toList();
          _isLoading = false;
          _error = null;
          _hasLoaded = true;
        });
        _syncAvailability();
        _updateTracking();
      } else if (!silent || !_hasLoaded) {
        setState(() {
          _error = 'Erreur serveur';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (!silent || !_hasLoaded) {
        setState(() {
          _error = 'Erreur réseau';
          _isLoading = false;
        });
      }
      // Silencieux après un premier chargement réussi : on conserve la
      // liste actuelle plutôt que de vider l'écran sur un échec transitoire.
    } finally {
      _loadInFlight = false;
    }
  }

  Future<void> _syncAvailability() async {
    try {
      final response = await ApiService.instance.getLivreurApplication();
      if (!mounted) return;
      if (response.statusCode == 200) {
        final app = response.data['application'];
        if (app is Map && app['isAvailable'] is bool) {
          setState(() => _isAvailable = app['isAvailable'] as bool);
        }
      }
    } catch (_) {
      // Ne pas inventer d'état: on conserve la valeur courante en cas d'échec.
    }
  }

  Future<void> _toggleAvailability() async {
    try {
      final response = await ApiService.instance.setLivreurAvailability(!_isAvailable);
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() => _isAvailable = response.data['isAvailable'] == true);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
    }
  }

  Future<void> _accept(Livraison m) async {
    if (_acceptingId != null) return;
    setState(() => _acceptingId = m.id);
    try {
      final response = await ApiService.instance.acceptLivraison(m.id);
      if (!mounted) return;
      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Mission acceptée avec succès')));
        await _load(silent: true);
      } else {
        _handleAcceptError(response.statusCode);
        await _load(silent: true);
      }
    } on DioException catch (e) {
      if (!mounted) return;
      _handleAcceptError(e.response?.statusCode);
      await _load(silent: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de contacter le serveur. Vérifiez votre connexion.')));
      await _load(silent: true);
    } finally {
      if (mounted) setState(() => _acceptingId = null);
    }
  }

  void _handleAcceptError(int? status) {
    final String msg;
    switch (status) {
      case 409:
        msg = 'Cette livraison a déjà été attribuée à un autre livreur.';
        break;
      case 403:
        msg = 'Vous n\'êtes pas autorisé à accepter cette mission.';
        break;
      case 404:
        msg = 'Cette mission n\'est plus disponible.';
        break;
      case 500:
        msg = 'Erreur serveur. La mission n\'a pas été acceptée.';
        break;
      default:
        msg = 'Impossible de contacter le serveur. Vérifiez votre connexion.';
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _proposeFee(Livraison m) async {
    if (_proposingId != null) return;
    final controller = TextEditingController(text: m.proposedFee?.toStringAsFixed(0) ?? '');
    final amount = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Proposer les frais'),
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
    setState(() => _proposingId = m.id);
    try {
      final response = await ApiService.instance.post('/api/livraisons/${m.id}/fee-proposal', data: {'amount': amount});
      if (!mounted) return;
      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Proposition de $amount FCFA envoyée au vendeur')));
      } else {
        final data = response.data;
        final msg = (data is Map && data['error'] != null) ? data['error'].toString() : 'Envoi impossible.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
      await _load(silent: true);
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      final msg = (data is Map && data['error'] != null) ? data['error'].toString() : 'Impossible de contacter le serveur.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load(silent: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de contacter le serveur.')));
    } finally {
      if (mounted) setState(() => _proposingId = null);
    }
  }

  Future<void> _sellerFeeResponse(Livraison m, String decision) async {
    if (_proposingId != null) return;
    setState(() => _proposingId = m.id);
    try {
      final response = await ApiService.instance.put('/api/livraisons/${m.id}/seller-fee-response', data: {'decision': decision});
      if (!mounted) return;
      final data = response.data;
      final msg = (data is Map && data['success'] == true)
          ? (decision == 'accept' ? 'Frais acceptés' : 'Montant refusé, mission libérée')
          : ((data is Map && data['error'] != null) ? data['error'].toString() : 'Réponse impossible.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load(silent: true);
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      final msg = (data is Map && data['error'] != null) ? data['error'].toString() : 'Impossible de contacter le serveur.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      await _load(silent: true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible de contacter le serveur.')));
    } finally {
      if (mounted) setState(() => _proposingId = null);
    }
  }

  Future<void> _openMaps(double? lat, double? lon, {String? address}) async {
    if (lat != null && lon != null) {
      // 1) Intent geo: ouvre directement l'application de cartes native.
      // canLaunchUrl n'est volontairement pas utilise en garde: sans
      // declaration <queries> complete il peut repondre false a tort.
      try {
        if (await launchUrl(Uri.parse('geo:$lat,$lon?q=$lat,$lon'), mode: LaunchMode.externalApplication)) return;
      } catch (_) {
        // Repli HTTPS ci-dessous.
      }
      // 2) Repli sur Google Maps dans le navigateur.
      try {
        if (await launchUrl(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon'), mode: LaunchMode.externalApplication)) return;
      } catch (_) {
        // Echec confirme ci-dessous.
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d\'ouvrir la navigation')));
      return;
    }
    if (address != null && address.trim().isNotEmpty) {
      final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(address.trim())}');
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } catch (_) {
        // Echec confirme ci-dessous.
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Impossible d\'ouvrir la navigation')));
      return;
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Adresse de destination indisponible')));
  }

  Future<void> _callPhone(String? phone, {required String role}) async {
    final p = phone?.trim() ?? '';
    if (p.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Numéro $role indisponible')));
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

  List<Livraison> get _available => _missions
      .where((m) => m.status == 'en_attente_livreur' && (m.assignedLivreurId == null || m.assignedLivreurId!.isEmpty))
      .toList();

  List<Livraison> get _assigned => _missions
      .where((m) => !(m.status == 'en_attente_livreur' && (m.assignedLivreurId == null || m.assignedLivreurId!.isEmpty)))
      .toList();

  @override
  Widget build(BuildContext context) {
    final completed = _assigned.where((m) => m.status == 'livree').length;
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/profile')),
        backgroundColor: _white,
        foregroundColor: _dark,
        elevation: 0,
        title: const Text('Espace livreur', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          TextButton.icon(
            onPressed: () => context.push('/livreur/commissions'),
            icon: const Icon(Icons.payments_outlined, color: _orange),
            label: const Text('Mes commissions', style: TextStyle(color: _orange, fontWeight: FontWeight.w600)),
          ),
          TextButton.icon(
            onPressed: () => context.push('/livreur/history'),
            icon: const Icon(Icons.history, color: _orange),
            label: const Text('Mon historique', style: TextStyle(color: _orange, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _orange))
          : _error != null
              ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), const SizedBox(height: 12), ElevatedButton(onPressed: _load, style: ElevatedButton.styleFrom(backgroundColor: _orange), child: const Text('Actualiser'))]))
              : RefreshIndicator(
                  onRefresh: () => _load(silent: true),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(color: _white, borderRadius: BorderRadius.circular(16)),
                        child: Row(
                          children: [
                            const Icon(Icons.delivery_dining, color: _orange, size: 36),
                            const SizedBox(width: 12),
                            const Expanded(child: Text('Bienvenue dans votre espace livreur', style: TextStyle(fontWeight: FontWeight.bold))),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_trackMsg != null && _trackMsg!.isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(12)),
                          child: Row(children: [
                            const Icon(Icons.gps_fixed, color: _orange, size: 20),
                            const SizedBox(width: 8),
                            Expanded(child: Text(_trackMsg!, style: const TextStyle(color: _dark))),
                          ]),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Card(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: SwitchListTile(
                          title: Text(_isAvailable ? 'En ligne' : 'Hors ligne'),
                          subtitle: const Text('Disponibilité pour les missions'),
                          value: _isAvailable,
                          onChanged: (_) => _toggleAvailability(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: _stat('Disponibles', _available.length)),
                          const SizedBox(width: 8),
                          Expanded(child: _stat('Mes missions', _assigned.length)),
                          const SizedBox(width: 8),
                          Expanded(child: _stat('Terminées', completed)),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Section A: missions disponibles
                      Row(
                        children: [
                          Container(width: 4, height: 18, decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(2))),
                          const SizedBox(width: 8),
                          const Text('Missions disponibles', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _dark)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_available.isEmpty)
                        const Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Aucune mission disponible', style: TextStyle(color: _muted))))
                      else
                        ..._available.map((m) => _availableCard(m)),

                      const SizedBox(height: 24),

                      // Section B: mes missions
                      Row(
                        children: [
                          Container(width: 4, height: 18, decoration: BoxDecoration(color: _orangeSecondary, borderRadius: BorderRadius.circular(2))),
                          const SizedBox(width: 8),
                          const Text('Mes missions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _dark)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_assigned.isEmpty)
                        const Center(child: Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Aucune mission attribuée', style: TextStyle(color: _muted))))
                      else
                        ..._assigned.map((m) => _assignedCard(m)),
                    ],
                  ),
                ),
    );
  }

  Widget _availableCard(Livraison m) {
    final bool busy = _acceptingId == m.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: _orangeSecondary, width: 1)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.local_shipping, color: _orange),
                const SizedBox(width: 8),
                Expanded(child: Text(m.sellerName == null || m.sellerName!.isEmpty ? 'Mission à accepter' : 'Mission de ${m.sellerName}', style: const TextStyle(fontWeight: FontWeight.bold, color: _dark))),
              ],
            ),
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.my_location, size: 16, color: _muted),
              const SizedBox(width: 6),
              Expanded(child: Text('Récupération: ${m.pickupAddress ?? 'Position GPS'}', style: const TextStyle(color: _dark))),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.location_on, size: 16, color: _muted),
              const SizedBox(width: 6),
              Expanded(child: Text('Livraison: ${m.deliveryAddress ?? ''}', style: const TextStyle(color: _dark))),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              if (m.distance != null) ...[
                const Icon(Icons.straighten, size: 16, color: _muted),
                const SizedBox(width: 6),
                Text('${m.distance!.toStringAsFixed(1)} km', style: const TextStyle(color: _muted)),
                const SizedBox(width: 12),
              ],
              if (m.deliveryFee != null) ...[
                const Icon(Icons.payments, size: 16, color: _orange),
                const SizedBox(width: 6),
                Text('${m.deliveryFee} FCFA', style: const TextStyle(color: _orange, fontWeight: FontWeight.bold)),
              ],
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Icon(vehicleIconFor(m.vehicleType), size: 16, color: _muted),
              const SizedBox(width: 6),
              Expanded(child: Text(vehicleLabelFor(m.vehicleType), style: const TextStyle(color: _dark))),
            ]),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: busy ? null : () => _accept(m),
                style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: _white, minimumSize: const Size(double.infinity, 46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: _white)) : const Icon(Icons.check),
                label: Text(busy ? 'Acceptation...' : 'Accepter la mission'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _assignedCard(Livraison m) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.local_shipping, color: _orange),
              title: Text(m.buyerName ?? 'Mission'),
              subtitle: Text('${m.pickupAddress ?? ''} → ${m.deliveryAddress ?? ''}\n${m.status}'),
              trailing: Text('${m.deliveryFee ?? ''}'),
              isThreeLine: true,
              onTap: () => context.push('/livraison/${m.id}'),
            ),
            const SizedBox(height: 4),
            Row(children: [
              Icon(vehicleIconFor(m.vehicleType), size: 16, color: _muted),
              const SizedBox(width: 6),
              Expanded(child: Text(vehicleLabelFor(m.vehicleType), style: const TextStyle(color: _dark))),
            ]),
            if (m.status == 'attribuee' || m.status == 'recuperee' || m.status == 'en_cours') ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _callPhone(m.sellerPhone, role: 'de l\'expéditeur'),
                      style: ElevatedButton.styleFrom(backgroundColor: _orange, foregroundColor: _white),
                      icon: const Icon(Icons.call),
                      label: const Text('Appeler l\'expéditeur'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _callPhone(m.buyerPhone, role: 'du destinataire'),
                      style: ElevatedButton.styleFrom(backgroundColor: _orangeSecondary, foregroundColor: _dark),
                      icon: const Icon(Icons.call),
                      label: const Text('Appeler le destinataire'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            if (m.status == 'attribuee' && m.feeProposalStatus == 'pending_seller_response') ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('Le vendeur propose ${m.sellerProposedFee ?? ''} FCFA. Acceptez ou refusez pour poursuivre.', style: const TextStyle(color: _orange, fontWeight: FontWeight.bold)),
              ),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _proposingId == m.id ? null : () => _sellerFeeResponse(m, 'accept'),
                      icon: const Icon(Icons.check),
                      label: const Text('Accepter'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _proposingId == m.id ? null : () => _sellerFeeResponse(m, 'reject'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: _white),
                      icon: const Icon(Icons.close),
                      label: const Text('Refuser'),
                    ),
                  ),
                ],
              ),
            ] else if (m.status == 'attribuee' && m.deliveryFeeStatus == 'a_calculer') ...[
              if (m.feeProposalStatus == 'pending')
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Proposition de ${m.proposedFee ?? m.deliveryFee ?? ''} FCFA en attente de réponse du vendeur', style: const TextStyle(color: _orange, fontWeight: FontWeight.bold)),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('Propositions envoyées: ${m.feeProposalCount ?? 0}/2', style: const TextStyle(color: _muted)),
                ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: (_proposingId == m.id || m.feeProposalStatus == 'pending') ? null : () => _proposeFee(m),
                  icon: _proposingId == m.id ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.request_quote),
                  label: Text(m.feeProposalStatus == 'pending' ? 'En attente de réponse' : 'Proposer les frais'),
                ),
              ),
            ],
            if (m.status != 'recuperee' && m.status != 'en_cours' && m.status != 'livree')
              ElevatedButton.icon(
                onPressed: () => _openMaps(m.pickupLatitude, m.pickupLongitude),
                icon: const Icon(Icons.navigation),
                label: const Text('Aller récupérer le colis'),
              )
            else if (m.status == 'recuperee' || m.status == 'en_cours')
              ElevatedButton.icon(
                onPressed: () => _openMaps(m.deliveryLatitude, m.deliveryLongitude, address: m.deliveryAddress),
                icon: const Icon(Icons.navigation),
                label: const Text('Aller livrer le client'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, int value) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: _orange)), Text(label, style: const TextStyle(color: _muted))]),
      ),
    );
  }
}