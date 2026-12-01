import 'package:flutter/material.dart';

import 'admin_livreur_application_detail_screen.dart';
import '../services/api_service.dart';

class AdminLivreurApplicationsScreen extends StatefulWidget {
  const AdminLivreurApplicationsScreen({super.key});

  @override
  State<AdminLivreurApplicationsScreen> createState() => _AdminLivreurApplicationsScreenState();
}

class _AdminLivreurApplicationsScreenState extends State<AdminLivreurApplicationsScreen> {
  bool _isLoading = true;
  String? _error;
  List<dynamic> _applications = [];
  Map<String, dynamic> _stats = {};
  String _search = '';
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
      final response = await ApiService.instance.get('/api/admin/livreurs/applications', queryParameters: {
        if (_statusFilter != null) 'status': _statusFilter,
        if (_search.isNotEmpty) 'search': _search,
      });
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() {
          _applications = response.data['applications'] ?? [];
          _stats = response.data['stats'] ?? {};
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
      appBar: AppBar(title: const Text('Demandes de livraison')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_error!),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _load, child: const Text('Actualiser')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _stat('Total', _stats['total']),
                          _stat('En attente', _stats['en_attente']),
                          _stat('Acceptées', _stats['acceptee']),
                          _stat('Refusées', _stats['refusee']),
                          _stat('Infos', _stats['infos_demandees']),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        decoration: const InputDecoration(labelText: 'Recherche', border: OutlineInputBorder()),
                        onChanged: (v) {
                          _search = v;
                          _load();
                        },
                      ),
                      const SizedBox(height: 12),
                      DropdownButton<String?>(
                        value: _statusFilter,
                        hint: const Text('Filtre statut'),
                        items: const [
                          DropdownMenuItem(value: null, child: Text('Toutes')),
                          DropdownMenuItem(value: 'en_attente', child: Text('En attente')),
                          DropdownMenuItem(value: 'acceptee', child: Text('Acceptées')),
                          DropdownMenuItem(value: 'refusee', child: Text('Refusées')),
                          DropdownMenuItem(value: 'infos_demandees', child: Text('Informations demandées')),
                        ],
                        onChanged: (v) {
                          _statusFilter = v;
                          _load();
                        },
                      ),
                      const SizedBox(height: 12),
                      if (_applications.isEmpty)
                        const Center(child: Text('Aucune candidature'))
                      else
                        ..._applications.map((a) => Card(
                              child: ListTile(
                                title: Text('${a['prenom'] ?? ''} ${a['nom'] ?? ''}'),
                                subtitle: Text('${a['telephone'] ?? ''} - ${a['ville'] ?? ''} ${a['commune'] ?? ''}'),
                                trailing: Text(a['status']?.toString() ?? ''),
                                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AdminLivreurApplicationDetailScreen(applicationId: a['id'].toString()))),
                              ),
                            )),
                    ],
                  ),
                ),
    );
  }

  Widget _stat(String label, dynamic value) {
    return Chip(label: Text('$label: ${value ?? 0}'));
  }
}