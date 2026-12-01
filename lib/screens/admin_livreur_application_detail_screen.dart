import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';

class AdminLivreurApplicationDetailScreen extends StatefulWidget {
  final String applicationId;
  const AdminLivreurApplicationDetailScreen({super.key, required this.applicationId});

  @override
  State<AdminLivreurApplicationDetailScreen> createState() => _AdminLivreurApplicationDetailScreenState();
}

class _AdminLivreurApplicationDetailScreenState extends State<AdminLivreurApplicationDetailScreen> {
  Map<String, dynamic>? _app;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await ApiService.instance.get('/api/admin/livreurs/applications/${widget.applicationId}');
      if (res.statusCode == 200) {
        setState(() { _app = res.data['application'] ?? res.data; _loading = false; });
      } else {
        setState(() { _error = res.data?['error'] ?? 'Erreur'; _loading = false; });
      }
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<String?> _documentUrl(String type) async {
    if (type == 'profile') {
      final personal = (_app?['personal'] as Map<String, dynamic>?) ?? {};
      final v = personal['profilePhoto'];
      if (v is String && v.isNotEmpty) return v;
    }
    try {
      final res = await ApiService.instance.get('/api/admin/livreurs/applications/${widget.applicationId}/document-url', queryParameters: {'type': type});
      if (res.statusCode == 200) return res.data['url']?.toString();
    } catch (_) {}
    return null;
  }

  Future<void> _approve() async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Accepter ?'), actions: [TextButton(onPressed: ()=>Navigator.pop(c,false),child:const Text('Annuler')), TextButton(onPressed: ()=>Navigator.pop(c,true),child:const Text('Confirmer'))]));
    if (ok != true) return;
    await ApiService.instance.post('/api/admin/livreurs/applications/${widget.applicationId}/approve', data: {});
    if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Accepté'))); Navigator.pop(context); }
  }

  Future<void> _reject() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Motif de refus'), content: TextField(controller: ctrl), actions: [TextButton(onPressed: ()=>Navigator.pop(c,false),child:const Text('Annuler')), TextButton(onPressed: ()=>Navigator.pop(c,true),child:const Text('Confirmer'))]));
    if (ok != true) return;
    await ApiService.instance.post('/api/admin/livreurs/applications/${widget.applicationId}/reject', data: {'reason': ctrl.text.trim()});
    if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Refusé'))); Navigator.pop(context); }
  }

  Future<void> _requestInfo() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(title: const Text('Documents manquants'), content: TextField(controller: ctrl), actions: [TextButton(onPressed: ()=>Navigator.pop(c,false),child:const Text('Annuler')), TextButton(onPressed: ()=>Navigator.pop(c,true),child:const Text('Confirmer'))]));
    if (ok != true) return;
    await ApiService.instance.post('/api/admin/livreurs/applications/${widget.applicationId}/request-info', data: {'message': ctrl.text.trim()});
    if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Demande envoyée'))); Navigator.pop(context); }
  }

  Widget _doc(String label, String type) {
    return FutureBuilder<String?>(
      future: _documentUrl(type),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
        final url = snap.data;
        if (url == null) return Text('$label : absent');
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => showDialog(context: context, builder: (c) => Dialog(child: InteractiveViewer(child: CachedNetworkImage(imageUrl: url)))),
            child: CachedNetworkImage(imageUrl: url, height: 120, placeholder: (_, __) => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())), errorWidget: (_, __, ___) => const Text('Erreur chargement')),
          ),
        ]);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null) return Scaffold(appBar: AppBar(title: const Text('Dossier')), body: Center(child: Text(_error!)));
    final a = _app ?? {};
    final personal = a['personal'] ?? {};
    final vehicle = a['vehicle'] ?? {};
    return Scaffold(
      appBar: AppBar(title: const Text('Dossier livreur')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Nom: ${personal['nom'] ?? ''} ${personal['prenom'] ?? ''}'),
          Text('Téléphone: ${personal['telephone'] ?? ''}'),
          Text('Ville: ${personal['ville'] ?? ''}'),
          Text('Commune: ${personal['commune'] ?? ''}'),
          Text('Zone: ${vehicle['workZone'] ?? ''}'),
          Text('Type: ${vehicle['type'] ?? ''}'),
          Text('Marque: ${vehicle['brand'] ?? ''}'),
          Text('Immatriculation: ${vehicle['plate'] ?? ''}'),
          const SizedBox(height: 12),
          _doc('Photo de profil', 'profile'),
          _doc('Pièce d\'identité', 'identity'),
          _doc('Permis', 'license'),
          _doc('Véhicule', 'vehicle'),
          ...((_app?['documents']?['others'] as List?) ?? []).asMap().entries.map((e) {
            final url = e.value?.toString();
            if (url == null || url.isEmpty) return const SizedBox.shrink();
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Autre justificatif n°${e.key + 1}'),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => showDialog(context: context, builder: (c) => Dialog(child: InteractiveViewer(child: CachedNetworkImage(imageUrl: url)))),
                child: CachedNetworkImage(imageUrl: url, height: 120, placeholder: (_, __) => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())), errorWidget: (_, __, ___) => const Text('Erreur chargement')),
              ),
              const SizedBox(height: 12),
            ]);
          }),
          const SizedBox(height: 12),
          Row(children: [
            ElevatedButton(onPressed: _approve, child: const Text('Accepter')),
            const SizedBox(width: 8),
            ElevatedButton(onPressed: _reject, child: const Text('Refuser')),
            const SizedBox(width: 8),
            ElevatedButton(onPressed: _requestInfo, child: const Text('Demander infos')),
          ]),
        ],
      ),
    );
  }
}