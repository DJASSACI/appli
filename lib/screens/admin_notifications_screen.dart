import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../services/api_service.dart';
import '../widgets/back_arrow.dart';

class AdminNotificationsScreen extends StatefulWidget {
  const AdminNotificationsScreen({super.key});

  @override
  State<AdminNotificationsScreen> createState() => _AdminNotificationsScreenState();
}

class _AdminNotificationsScreenState extends State<AdminNotificationsScreen> {
  static const Color _orange = Color(0xFFF47721);
  static const Color _dark = Color(0xFF171717);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _muted = Color(0xFF777777);
  static const Color _border = Color(0xFFEAE6E1);

  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  int _unreadCount = 0;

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
      final response = await ApiService.instance.getAdminNotifications();
      final data = response.data;
      if (data is Map) {
        final raw = data['notifications'];
        _items = (raw is List)
            ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
            : [];
        final uc = data['unreadCount'];
        _unreadCount = uc is num ? uc.toInt() : int.tryParse(uc?.toString() ?? '') ?? 0;
      }
    } catch (e) {
      _error = 'Impossible de charger les notifications.';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markRead(Map<String, dynamic> n) async {
    final id = n['id'];
    if (id == null) return;
    try {
      await ApiService.instance.markAdminNotificationRead(id);
      if (!mounted) return;
      setState(() {
        n['read'] = true;
        _unreadCount = _items.where((e) => e['read'] == false).length;
      });
    } catch (_) {}
  }

  Future<void> _markAllRead() async {
    try {
      await ApiService.instance.markAllAdminNotificationsRead();
      if (!mounted) return;
      setState(() {
        for (final n in _items) {
          n['read'] = true;
        }
        _unreadCount = 0;
      });
    } catch (_) {}
  }

  String _fmtDate(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final d = dt.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  String _actorLabel(Map<String, dynamic> n) {
    final data = n['data'];
    if (data is Map) {
      final role = data['actorRole']?.toString();
      if (role != null && role.isNotEmpty && role != 'null') return role;
    }
    return 'Système';
  }

  IconData _iconFor(String? type) {
    switch (type) {
      case 'admin_livreur_application':
        return Icons.person_add_alt_1_outlined;
      case 'admin_commission_created':
      case 'admin_commission_paid':
      case 'admin_commission_payment_failed':
        return Icons.payments_outlined;
      case 'admin_livraison_created':
      case 'admin_livraison_cancelled':
        return Icons.local_shipping_outlined;
      case 'admin_payment_reconciliation':
        return Icons.warning_amber_outlined;
      default:
        return Icons.notifications_none_outlined;
    }
  }

  void _openDetail(Map<String, dynamic> n) {
    final data = n['data'];
    final entityId = (data is Map) ? data['entityId']?.toString() : null;
    final type = n['type']?.toString() ?? '';
    String? route;
    if (type.contains('commission')) {
      route = '/admin/livreur-commissions';
    } else if (type.contains('livraison')) {
      route = '/admin/livraisons';
    } else if (type.contains('livreur_application')) {
      route = '/admin/livreur-applications';
    }
    if (route != null) {
      context.push(route);
    } else if (entityId != null) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(n['title']?.toString() ?? 'Notification'),
          content: Text('${n['message']?.toString() ?? ''}\n\nRéférence : $entityId'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F5),
      appBar: AppBar(
        leading: const BackArrow(),
        backgroundColor: _white,
        foregroundColor: _dark,
        elevation: 0,
        title: Text(
          'Notifications administratives${_unreadCount > 0 ? ' ($_unreadCount)' : ''}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh, color: _orange), onPressed: _load),
          TextButton(
            onPressed: _unreadCount > 0 ? _markAllRead : null,
            child: const Text('Tout marquer lu', style: TextStyle(color: _orange)),
          ),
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
              : _items.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.notifications_none_outlined, size: 56, color: _muted),
                          SizedBox(height: 12),
                          Text('Aucune notification pour le moment.', style: TextStyle(color: _muted)),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: _orange,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _items.length,
                        itemBuilder: (context, index) {
                          final n = _items[index];
                          final isRead = n['read'] == true;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: isRead ? _white : const Color(0xFFFFF3E8),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _border),
                            ),
                            child: ListTile(
                              leading: Icon(_iconFor(n['type']?.toString()), color: _orange),
                              title: Text(
                                n['title']?.toString() ?? 'Notification',
                                style: TextStyle(fontWeight: isRead ? FontWeight.w500 : FontWeight.w700, color: _dark),
                              ),
                              subtitle: Text(
                                '${n['message']?.toString() ?? ''}\n'
                                '${_fmtDate(n['createdAt']?.toString())} • ${_actorLabel(n)}'
                                '${n['type'] != null ? ' • ${n['type']}' : ''}',
                                style: const TextStyle(color: _muted),
                              ),
                              isThreeLine: true,
                              trailing: isRead ? null : const Icon(Icons.circle, size: 10, color: _orange),
                              onTap: () {
                                _markRead(n);
                                _openDetail(n);
                              },
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
