import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/orders_provider.dart';
import '../models/order.dart';
import '../services/api_service.dart';
import '../utils/constants.dart';
import '../widgets/back_arrow.dart';

class AdminOrdersScreen extends StatefulWidget {
  const AdminOrdersScreen({super.key});

  @override
  State<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends State<AdminOrdersScreen> {
  bool _isLoading = true;
  String _statusFilter = 'tous';

  // Critère fiable de détection promotionnelle, cohérent avec le backend Phase 1 :
  // un article dont l'id est présent dans les promotions et absent des produits.
  Set<String> _promotionIds = {};
  Set<String> _productIds = {};

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    try {
      setState(() => _isLoading = true);
      final ordersProvider = Provider.of<OrdersProvider>(context, listen: false);
      await ordersProvider.fetchOrders();
      await _loadCatalogIds();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Charge les identifiants de promotions et de produits pour la détection.
  /// En cas d'échec, les ensembles restent vides (fallback : comportement classique).
  Future<void> _loadCatalogIds() async {
    try {
      final api = ApiService.instance;
      final promotionIds = <String>{};
      final productIds = <String>{};
      final promos = await api.get('/api/promotions');
      if (promos.statusCode == 200 && promos.data is List) {
        for (final p in (promos.data as List)) {
          if (p is Map && p['id'] != null) promotionIds.add(p['id'].toString());
        }
      }
      final products = await api.get(endpointProducts);
      if (products.statusCode == 200 && products.data is List) {
        for (final p in (products.data as List)) {
          if (p is Map && p['id'] != null) productIds.add(p['id'].toString());
        }
      }
      if (!mounted) return;
      setState(() {
        _promotionIds = promotionIds;
        _productIds = productIds;
      });
    } catch (_) {
      // Détection indisponible : on conserve le comportement classique.
    }
  }

  bool _isPromotionOrder(Order order) {
    if (_promotionIds.isEmpty) return false;
    for (final art in order.articles) {
      if (art is Map) {
        final product = art['product'];
        final rawId = art['id'] ?? (product is Map ? product['id'] : null);
        final aid = rawId?.toString();
        if (aid != null &&
            _promotionIds.contains(aid) &&
            !_productIds.contains(aid)) {
          return true;
        }
      }
    }
    return false;
  }

  void _openCreateLivraison(Order order) {
    final firstArticle = (order.articles.isNotEmpty && order.articles.first is Map)
        ? order.articles.first as Map<String, dynamic>
        : <String, dynamic>{};
    final productName = (firstArticle['name'] ?? '').toString();
    final buyerName =
        order.nomLivraison.isNotEmpty ? order.nomLivraison : order.nomCompte;
    final buyerPhone =
        order.telLivraison.isNotEmpty ? order.telLivraison : order.numeroPaiement;
    final extra = <String, dynamic>{
      'orderId': order.id,
      'buyerName': buyerName,
      'buyerPhone': buyerPhone,
      'commune': order.villeCommune,
      'quartier': order.quartier,
      'deliveryLatitude': order.buyerLat,
      'deliveryLongitude': order.buyerLng,
      'packageDescription': productName,
      'returnTo': '/admin/orders',
    };
    context.push('/livraison/create', extra: extra);
  }

  Future<void> _deliverOrder(int orderId) async {
    try {
      final ordersProvider = Provider.of<OrdersProvider>(context, listen: false);
      await ordersProvider.updateOrderStatus(orderId, 'livree');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Commande marquée comme livrée'), backgroundColor: Colors.green),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  List<Order> _filteredOrders(List<Order> orders) {
    if (_statusFilter == 'tous') return orders;
    return orders.where((o) => o.statut == _statusFilter).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const BackArrow(),
        title: const Text('Toutes les commandes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.home),
            onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Consumer<OrdersProvider>(
              builder: (context, ordersProvider, child) {
                if (ordersProvider.orders.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: _loadOrders,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 200),
                        Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey),
                              SizedBox(height: 16),
                              Text('Aucune commande', style: TextStyle(fontSize: 18)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

return RefreshIndicator(
                   onRefresh: _loadOrders,
                   child: Column(
                     children: [
                       Padding(
                         padding: const EdgeInsets.all(12),
                         child: DropdownButtonFormField<String>(
                           value: _statusFilter,
                           decoration: const InputDecoration(
                             labelText: 'Filtrer par statut',
                             border: OutlineInputBorder(),
                           ),
                           items: const [
                             DropdownMenuItem(value: 'tous', child: Text('Tous')),
                             DropdownMenuItem(value: 'payée', child: Text('Payée')),
                             DropdownMenuItem(value: 'échouée', child: Text('Échouée')),
                             DropdownMenuItem(value: 'livree', child: Text('Livrée')),
                           ],
                           onChanged: (v) => setState(() => _statusFilter = v ?? 'tous'),
                         ),
                       ),
                       Expanded(
                         child: ListView.builder(
                           padding: const EdgeInsets.all(16),
                           itemCount: _filteredOrders(ordersProvider.orders).length,
                           itemBuilder: (context, index) {
                             final order = _filteredOrders(ordersProvider.orders)[index];
                      final firstArticle = order.articles.isNotEmpty
                          ? order.articles.first as Map<String, dynamic>
                          : <String, dynamic>{};
                      final isPayee = order.statut == 'payée';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ExpansionTile(
                          leading: CircleAvatar(
                            child: Text('${order.total.toStringAsFixed(0)}FCFA'),
                          ),
                          title: Text('Commande #${order.id}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Acheteur: ${order.utilisateurId} - ${order.nomCompte ?? 'N/A'}'),
                              Text('Vendeur: ${order.seller ?? 'N/A'} - ${firstArticle['vendeurNom'] ?? 'N/A'} (${firstArticle['vendeurCompte'] ?? ''})'),
                              Text('Statut: ${order.statut.toUpperCase()} | Vendeur: ${order.statutVendeur?.toUpperCase() ?? 'N/A'}'),
                              Text('Paiement: ${order.methodePaiement ?? ''} - ${order.numeroPaiement ?? ''}'),
                              Text('Date: ${order.date}'),
                            ],
                          ),
                          trailing: isPayee
                              ? ElevatedButton.icon(
                                  onPressed: () => _isPromotionOrder(order)
                                      ? _openCreateLivraison(order)
                                      : _deliverOrder(order.id),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  ),
                                  icon: const Icon(Icons.local_shipping, size: 18),
                                  label: const Text('Livrer', style: TextStyle(fontSize: 12)),
                                )
                              : order.statut == 'livree'
                                  ? const Text('Livrée', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold))
                                  : Text(order.statut.toUpperCase()),
                          children: [
                            ...order.articles.map<Widget>((art) {
                              final item = art as Map<String, dynamic>;
                              return ListTile(
                                dense: true,
                                leading: CircleAvatar(
                                  backgroundImage: NetworkImage(item['image'] ?? ''),
                                  onBackgroundImageError: (_, __) => const Icon(Icons.image_not_supported),
                                ),
                                title: Text(item['name'] ?? 'N/A'),
                                subtitle: Text('${item['quantite'] ?? 1} x ${(item['price'] ?? 0).toStringAsFixed(0)} FCFA'),
                              );
                            }).toList(),
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'Livraison: ${order.nomLivraison ?? 'N/A'}, ${order.telLivraison ?? ''}, ${order.villeCommune ?? ''}, ${order.quartier ?? ''}',
                                style: const TextStyle(fontStyle: FontStyle.italic),
                              ),
                            ),
                          ],
                        ),
                      );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    }
  }