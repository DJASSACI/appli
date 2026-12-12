import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/orders_provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../utils/constants.dart';
import 'package:go_router/go_router.dart';
import '../widgets/back_arrow.dart';
import 'package:url_launcher/url_launcher.dart';

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  static const Color _orangePrimary = Color(0xFFF47721);
  static const Color _orangeSecondary = Color(0xFFFFB15C);
  static const Color _textDark = Color(0xFF171717);
  static const Color _offWhite = Color(0xFFF8F7F5);
  static const Color _white = Color(0xFFFFFFFF);
  static const Color _textMuted = Color(0xFF777777);
  static const Color _borderSoft = Color(0xFFEAE6E1);

  // Détection promotionnelle (cohérente Phase 2/backend) : id ? promotions && ? products.
  Set<String> _promotionIds = {};
  Set<String> _productIds = {};
  // orderId -> livraisonId (null = aucune livraison). Clé absente = non encore résolu.
  final Map<String, String?> _livraisonByOrder = {};
  String? _selectedStatusFilter;
  static const List<Map<String, String?>> _statusFilters = [
    {'label': 'Toutes', 'value': null},
    {'label': 'En attente', 'value': 'en_attente'},
    {'label': 'Payées', 'value': 'payée'},
    {'label': 'Échouées', 'value': 'échouée'},
    {'label': 'Livrées', 'value': 'livree'},
    {'label': 'Livraison confirmée', 'value': 'livraison_confirmee'},
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      await authProvider.loadCurrentUser();
      final ordersProvider = Provider.of<OrdersProvider>(context, listen: false);
      await ordersProvider.fetchMyOrders();
      await _loadCatalog();
      await _resolveLivraisons(ordersProvider.orders);
      // Marquer les notifications de commandes comme lues Ã  l'ouverture de la page
      await NotificationService().markAllOrderRead();
    });
  }

  Future<void> _loadCatalog() async {
    try {
      final api = ApiService.instance;
      final promoIds = <String>{};
      final prodIds = <String>{};
      final promos = await api.get('/api/promotions');
      if (promos.statusCode == 200 && promos.data is List) {
        for (final p in (promos.data as List)) {
          if (p is Map && p['id'] != null) promoIds.add(p['id'].toString());
        }
      }
      final products = await api.get(endpointProducts);
      if (products.statusCode == 200 && products.data is List) {
        for (final p in (products.data as List)) {
          if (p is Map && p['id'] != null) prodIds.add(p['id'].toString());
        }
      }
      if (!mounted) return;
      setState(() {
        _promotionIds = promoIds;
        _productIds = prodIds;
      });
    } catch (_) {
      // Catalogue indisponible : aucune commande ne sera traitée comme promotionnelle.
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

  Future<void> _resolveLivraisons(List<Order> orders) async {
    final api = ApiService.instance;
    final resolved = <String, String?>{};
    for (final o in orders) {
      if (!_isPromotionOrder(o)) continue;
      try {
        final r = await api.getLivraisonByOrder(o.id);
        final data = r.data;
        final livraison = (data is Map) ? data['livraison'] : null;
        resolved[o.id.toString()] =
            (livraison is Map && livraison['id'] != null) ? livraison['id'].toString() : null;
      } on DioException catch (e) {
        // 404 (pas de livraison) / 403 / 401 -> aucune livraison affichable.
        final code = e.response?.statusCode;
        resolved[o.id.toString()] = null;
        if (code != 404 && code != 403 && code != 401) {
          // Autre erreur: on marque tout de même non résolu côté UI (null).
        }
      } catch (_) {
        resolved[o.id.toString()] = null;
      }
    }
    if (!mounted) return;
    setState(() {
      _livraisonByOrder
        ..clear()
        ..addAll(resolved);
    });
  }

  Future<void> _markReceived(int orderId) async {
    try {
      await ApiService().put('/api/orders/$orderId/received');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Colis reÃ§u!'), backgroundColor: Colors.green),
      );
      Provider.of<OrdersProvider>(context, listen: false).fetchMyOrders();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  bool _hasDeliveryInfo(Order order) {
    return (order.nomLivraison?.isNotEmpty == true) &&
           (order.telLivraison?.isNotEmpty == true) &&
           (order.villeCommune?.isNotEmpty == true) &&
           (order.quartier?.isNotEmpty == true);
  }

  Future<void> _showDeliveryForm(Order order) async {
    final nomController = TextEditingController(text: order.nomLivraison ?? '');
    final telController = TextEditingController(text: order.telLivraison ?? '');
    final villeController = TextEditingController(text: order.villeCommune ?? '');
    final quartierController = TextEditingController(text: order.quartier ?? '');

    final formKey = GlobalKey<FormState>();

    InputDecoration _fieldDecoration(String label, IconData icon) => InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: _textMuted),
          prefixIcon: Icon(icon, color: _orangePrimary),
          filled: true,
          fillColor: _offWhite,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _borderSoft),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _borderSoft),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _orangePrimary, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.red),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.red),
          ),
        );

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _white,
        surfaceTintColor: _white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Coordonner la livraison',
          style: TextStyle(color: _textDark, fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nomController,
                  decoration: _fieldDecoration('Nom de livraison *', Icons.person),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: telController,
                  decoration: _fieldDecoration('NumÃ©ro de tÃ©lÃ©phone *', Icons.phone),
                  keyboardType: TextInputType.phone,
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: villeController,
                  decoration: _fieldDecoration('Ville / Commune *', Icons.location_city),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: quartierController,
                  decoration: _fieldDecoration('Quartier *', Icons.location_on),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requis' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            style: TextButton.styleFrom(foregroundColor: _textMuted),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;

              Navigator.pop(dialogContext);

              try {
                final data = {
                  'nomLivraison': nomController.text.trim(),
                  'telLivraison': telController.text.trim(),
                  'villeCommune': villeController.text.trim(),
                  'quartier': quartierController.text.trim(),
                };
                await Provider.of<OrdersProvider>(context, listen: false).updateDeliveryInfo(order.id, data);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Informations de livraison enregistrÃ©es'), backgroundColor: Colors.green),
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _orangePrimary,
              foregroundColor: _white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Valider', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Future<void> _reportProblem(Order order) async {
    // Informations rÃ©elles de la commande sÃ©lectionnÃ©e (aucune valeur inventÃ©e).
    final productNames = <String>[];
    final vendeurNames = <String>{};
    for (final art in order.articles) {
      final map = art is Map ? Map<String, dynamic>.from(art) : <String, dynamic>{};
      Map<String, dynamic> productData;
      if (map['product'] is Map) {
        productData = Map<String, dynamic>.from(map['product'] as Map);
      } else {
        productData = Map<String, dynamic>.from(map);
      }
      final product = Product.fromJson(productData);
      if (product.name.trim().isNotEmpty) {
        productNames.add(product.name.trim());
      }
      final vendeurNom = (product.vendeurNom ?? '').trim();
      if (vendeurNom.isNotEmpty) {
        vendeurNames.add(vendeurNom);
      }
    }
    final produit = productNames.isEmpty ? 'Non disponible' : productNames.join(', ');
    final vendeur = vendeurNames.isEmpty ? 'Non disponible' : vendeurNames.join(', ');
    final montant = '${order.total.toStringAsFixed(0)} FCFA';
    final statut = order.statut.trim().isEmpty ? 'Non disponible' : order.statut;

    final message = 'Bonjour, je souhaite signaler un problÃ¨me concernant une commande effectuÃ©e sur DJASSACI.\n\n'
        '- NumÃ©ro de commande : ${order.id}\n'
        '- Produit : $produit\n'
        '- Vendeur : $vendeur\n'
        '- Montant : $montant\n'
        '- Statut : $statut\n\n'
        'Description du problÃ¨me :\n'
        'Je souhaite obtenir de l\'assistance concernant cette commande.\n\n'
        'Merci de m\'aider Ã  rÃ©soudre ce problÃ¨me.';

    final encodedMessage = Uri.encodeComponent(message);
    final whatsappUri = Uri.parse(
      'https://wa.me/2250715926401?text=$encodedMessage',
    );

    try {
      // Tente WhatsApp (app) ; fallback navigateur/WhatsApp Web si indisponible.
      final openedExternal = await launchUrl(
        whatsappUri,
        mode: LaunchMode.externalApplication,
      );
      if (openedExternal) return;

      final openedFallback = await launchUrl(
        whatsappUri,
        mode: LaunchMode.platformDefault,
      );
      if (openedFallback) return;

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible d\'ouvrir WhatsApp. Veuillez rÃ©essayer.'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _offWhite,
      appBar: AppBar(
        backgroundColor: _white,
        foregroundColor: _textDark,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: _white,
        leading: const BackArrow(),
        title: const Text(
          'Mes commandes',
          style: TextStyle(color: _textDark, fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.home_rounded, color: _textDark),
            onPressed: () => context.go('/home'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _borderSoft),
        ),
      ),
      body: Consumer<OrdersProvider>(
        builder: (context, ordersProvider, child) {
          if (ordersProvider.isLoading) {
            return const Center(child: CircularProgressIndicator(color: _orangePrimary));
          }

          final allOrders = ordersProvider.orders;
          final filteredOrders = _selectedStatusFilter == null
              ? allOrders
              : allOrders.where((o) => o.statut == _selectedStatusFilter).toList();

          if (allOrders.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: _orangePrimary.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.receipt_long_outlined, size: 38, color: _orangePrimary.withValues(alpha: 0.7)),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Aucune commande',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: _textDark),
                  ),
                ],
              ),
            );
          }

          if (filteredOrders.isEmpty && _selectedStatusFilter != null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.filter_list_off, size: 40, color: _textMuted),
                  SizedBox(height: 12),
                  Text('Aucune commande pour ce filtre', style: TextStyle(color: _textMuted, fontSize: 15)),
                ],
              ),
            );
          }

          return Column(
            children: [
              SizedBox(
                height: 46,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  itemCount: _statusFilters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final f = _statusFilters[i];
                    final value = f['value'];
                    final count = value == null
                        ? allOrders.length
                        : allOrders.where((o) => o.statut == value).length;
                    final selected = _selectedStatusFilter == value;
                    return ChoiceChip(
                      label: Text('${f['label']} ($count)'),
                      selected: selected,
                      selectedColor: _orangePrimary,
                      backgroundColor: _white,
                      labelStyle: TextStyle(color: selected ? _white : _textDark, fontWeight: FontWeight.w600),
                      onSelected: (_) => setState(() => _selectedStatusFilter = value),
                    );
                  },
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  itemCount: filteredOrders.length,
                  itemBuilder: (context, index) {
                    final order = filteredOrders[index];
              final hasDeliveryInfo = _hasDeliveryInfo(order);
              final isPayee = order.statut == 'payée';
              final showCoordinateButton = isPayee && !hasDeliveryInfo;

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _borderSoft),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _orangePrimary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '\$${order.total.toStringAsFixed(0)}',
                        style: const TextStyle(color: _orangePrimary, fontWeight: FontWeight.w700, fontSize: 11),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    title: Text(
                      'Commande #${order.id}',
                      style: const TextStyle(color: _textDark, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    trailing: Wrap(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chat, color: _orangePrimary),
                          tooltip: 'Chat Vendeur',
                          onPressed: () {
                            final firstArt = order.articles.isNotEmpty ? order.articles.first as Map : {};
                            final productData = Map<String, dynamic>.from(firstArt);
                            final product = Product.fromJson(productData);
                            final sellerId = int.tryParse(order.seller ?? '0') ?? 0;
                            final sellerName = product.vendeurNom ?? 'Vendeur';
                            context.push('/chat/$sellerId', extra: {'name': sellerName});
                          },
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _StatusBadge(label: 'Statut: ${order.statut.toUpperCase()}', color: _orangePrimary),
                              _StatusBadge(label: 'Vendeur: ${order.statutVendeur?.toUpperCase() ?? "N/A"}', color: _textMuted),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(order.date, style: const TextStyle(color: _textMuted, fontSize: 12)),
                          if (hasDeliveryInfo) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: _offWhite,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _borderSoft),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Livraison: ${order.nomLivraison}', style: const TextStyle(color: _textDark, fontSize: 13, fontWeight: FontWeight.w500)),
                                  const SizedBox(height: 2),
                                  Text('Tel: ${order.telLivraison ?? ''}', style: const TextStyle(color: _textMuted, fontSize: 12)),
                                  Text('Ville: ${order.villeCommune ?? ''}', style: const TextStyle(color: _textMuted, fontSize: 12)),
                                  Text('Quartier: ${order.quartier ?? ''}', style: const TextStyle(color: _textMuted, fontSize: 12)),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    children: [
                    const Divider(height: 20, color: _borderSoft),
                    ...order.articles.map<Widget>((art) {
                      Map<String, dynamic> productData;
                      if ((art as Map)['product'] != null) {
                        productData = Map<String, dynamic>.from((art as Map)['product']);
                      } else {
                        productData = Map<String, dynamic>.from(art as Map);
                      }
                      final product = Product.fromJson(productData);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _offWhite,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _borderSoft),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.network(
                                product.image,
                                width: 52,
                                height: 52,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 52,
                                  height: 52,
                                  color: _white,
                                  child: Icon(Icons.image_not_supported_outlined, color: _textMuted.withValues(alpha: 0.7)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name,
                                    style: const TextStyle(color: _textDark, fontWeight: FontWeight.w600, fontSize: 14),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${art['quantite'] ?? 1}x ${product.price.toStringAsFixed(0)} FCFA',
                                    style: const TextStyle(color: _orangePrimary, fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    if (_isPromotionOrder(order)) ...[
                      (() {
                        final livId = _livraisonByOrder[order.id.toString()];
                        if (livId != null && livId.isNotEmpty) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: ElevatedButton.icon(
                              onPressed: () => context.push('/livraison/$livId'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _orangePrimary,
                                foregroundColor: _white,
                                elevation: 0,
                                minimumSize: const Size(double.infinity, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.local_shipping_rounded),
                              label: const Text('Suivre ma livraison', style: TextStyle(fontWeight: FontWeight.w600)),
                            ),
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                            decoration: BoxDecoration(
                              color: _offWhite,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _borderSoft),
                            ),
                            child: Row(
                              children: const [
                                Icon(Icons.hourglass_empty, color: _textMuted, size: 20),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Livraison en préparation',
                                    style: TextStyle(color: _textMuted, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      })(),
                    ],
                    if (showCoordinateButton)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ElevatedButton.icon(
                          onPressed: () => _showDeliveryForm(order),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _orangePrimary,
                            foregroundColor: _white,
                            elevation: 0,
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.local_shipping_rounded),
                          label: const Text('Coordonner la livraison', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    if (order.statut == 'livraison_confirmee')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: ElevatedButton.icon(
                          onPressed: () => _markReceived(order.id),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF22C55E),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.check_circle_rounded),
                          label: const Text('Colis ReÃ§u', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: ElevatedButton.icon(
                        onPressed: () => _reportProblem(order),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _orangeSecondary,
                          foregroundColor: _textDark,
                          elevation: 0,
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.report_problem_rounded),
                        label: const Text('Signaler un problème', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ), // ListView.builder
      ), // Expanded
    ], // Column children
  ); // Column
  }, // builder
  ), // Consumer
); // Scaffold body? 
  }
}

class _StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
