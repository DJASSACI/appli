import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../screens/splash_screen.dart';
import '../utils/route_history.dart';
import '../screens/login_screen.dart';
import '../screens/register_screen.dart';
import '../screens/forgot_password_screen.dart';
import '../screens/reset_password_screen.dart';
import '../screens/change_password_screen.dart';
import '../screens/home_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/product_detail_screen.dart';
import '../models/product.dart';

import '../screens/cart_screen.dart';

// keep existing imports only

import '../screens/sell_screen.dart';
import '../screens/seller_screen.dart';
import '../screens/my_products_screen.dart';
import '../screens/my_orders_screen.dart';
import '../screens/my_seller_orders_screen.dart';
import '../screens/order_detail_screen.dart';
import '../screens/admin_dashboard_screen.dart';
import '../screens/admin_livreur_applications_screen.dart';
import '../screens/seller_detail_screen.dart';
import '../models/order.dart';
import '../providers/cart_provider.dart';
import '../providers/chat_provider.dart';
import '../screens/chat_screen.dart';
import '../screens/boutiques_screen.dart';
import '../screens/categories_screen.dart';
import '../screens/privacy_policy_screen.dart';
import '../screens/followers_screen.dart';
import '../screens/following_screen.dart';
import '../screens/certification_info_form_screen.dart';
import '../screens/livreur_registration_screen.dart';
import '../screens/seller_livraisons_screen.dart';
import '../screens/create_livraison_screen.dart';
import '../screens/seller_livraison_detail_screen.dart';
import '../screens/livreur_missions_screen.dart';
import '../screens/livreur_commissions_screen.dart';
import '../screens/livreur_history_screen.dart';
import '../screens/livraison_detail_screen.dart';
import '../screens/certified_list_screen.dart';
import '../screens/admin_promotion_form_screen.dart';
import '../screens/admin_orders_screen.dart';
import '../screens/admin_delivered_orders_screen.dart';
import '../screens/admin_users_screen.dart';
import '../screens/admin_products_screen.dart';
import '../screens/admin_audit_log_screen.dart';
import '../screens/admin_team_purchases_screen.dart';
import '../screens/admin_savings_plans_screen.dart';
import '../screens/admin_livraisons_screen.dart';
import '../screens/admin_livreur_commissions_screen.dart';
import '../screens/admin_notifications_screen.dart';
import '../screens/my_team_purchases_screen.dart';
import '../screens/my_savings_plans_screen.dart';
import '../screens/promotion_screen.dart';
import '../screens/promotion_detail_screen.dart';
import '../screens/promotion_savings_screen.dart';
import '../screens/team_purchase_screen.dart';
import '../screens/team_hub_screen.dart';
import '../screens/team_chat_screen.dart';
import '../screens/services_screen.dart';
import '../screens/mawa_chat_screen.dart';
import '../screens/notifications_screen.dart';
import '../models/promotion.dart';
import '../models/promotion_savings.dart';
import '../models/team_purchase.dart';

// Router configuration

final GoRouter router = GoRouter(
  initialLocation: '/splash',
  routes: [
    GoRoute(
      path: '/splash',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/forgot-password',
      builder: (context, state) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/reset-password',
      builder: (context, state) => const ResetPasswordScreen(),
    ),
    GoRoute(
      path: '/change-password',
      builder: (context, state) => const ChangePasswordScreen(),
    ),

    GoRoute(
      path: '/home',
      builder: (context, state) {
        // Toujours autoriser l’accès à l’accueil.
        // (Le redirect auth peut se déclencher trop tôt pendant la restauration de session.)
        return const HomeScreen();
      },
    ),

GoRoute(
      path: '/product/:id',
      builder: (context, state) {
        return ProductDetailScreen();
      },
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => ProfileScreen(),
    ),
    GoRoute(
      path: '/cart',
      builder: (context, state) => const CartScreen(),
    ),
    GoRoute(
      path: '/sell',
      builder: (context, state) => const SellScreen(),
    ),
    GoRoute(
      path: '/seller/livraisons',
      builder: (context, state) => const SellerLivraisonsScreen(),
    ),
    GoRoute(
      path: '/seller/:name',
      builder: (context, state) {
        final name = state.pathParameters['name']!;
        final sellerId = int.tryParse(state.uri.queryParameters['sellerId'] ?? '');
        return SellerScreen(sellerName: name, sellerId: sellerId);
      },
    ),
    GoRoute(
      path: '/my-products',
      builder: (context, state) => const MyProductsScreen(),
    ),
    GoRoute(
      path: '/my-orders',
      builder: (context, state) => const MyOrdersScreen(),
    ),
    GoRoute(
      path: '/my-seller-orders',
      builder: (context, state) => const MySellerOrdersScreen(),
    ),
    GoRoute(
      path: '/order-detail',
      builder: (context, state) {
        final order = state.extra as Order;
        return OrderDetailScreen(order: order);
      },
    ),
    GoRoute(
      path: '/seller-detail',
      builder: (context, state) {
        final data = state.extra as Map<String, String>;
        return SellerDetailScreen(
          sellerNom: data['sellerNom'] ?? 'Vendeur',
          sellerCompte: data['sellerCompte'] ?? '',
          sellerLocalisation: data['sellerLocalisation'] ?? '',
        );
      },
    ),
    GoRoute(
      path: '/chat/:otherUserId',
      builder: (context, state) {
        final otherUserId = int.parse(state.pathParameters['otherUserId']!);
        return ChatScreen(
          otherUserId: otherUserId,
          otherUserName: (state.extra as Map<String, dynamic>?)?['name'] ?? 'Utilisateur',
        );
      },
    ),
    GoRoute(
      path: '/livraison/create',
      builder: (context, state) {
        final extra = state.extra;
        // Sans extra (ou format inattendu) -> comportement actuel, livraison indépendante.
        if (extra is! Map) return const CreateLivraisonScreen();
        final latRaw = extra['deliveryLatitude'];
        final lonRaw = extra['deliveryLongitude'];
        return CreateLivraisonScreen(
          initialOrderId: extra['orderId']?.toString(),
          initialBuyerName: extra['buyerName']?.toString(),
          initialBuyerPhone: extra['buyerPhone']?.toString(),
          initialCommune: extra['commune']?.toString(),
          initialQuartier: extra['quartier']?.toString(),
          initialDeliveryLat: latRaw is num ? latRaw.toDouble() : null,
          initialDeliveryLon: lonRaw is num ? lonRaw.toDouble() : null,
          initialPackageDescription: extra['packageDescription']?.toString(),
          initialReturnTo: extra['returnTo']?.toString(),
        );
      },
    ),
    GoRoute(
      path: '/livraison/create',
      builder: (context, state) => const CreateLivraisonScreen(),
    ),
    GoRoute(
      path: '/livraison/:id',
      builder: (context, state) =>
          LivraisonDetailScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/seller/livraison/:id',
      builder: (context, state) => SellerLivraisonDetailScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/admin-dashboard',
      builder: (context, state) => const AdminDashboardScreen(),
    ),
    GoRoute(
      path: '/admin/livreur-applications',
      builder: (context, state) => const AdminLivreurApplicationsScreen(),
    ),
    GoRoute(
      path: '/admin/certification-info-form',
      builder: (context, state) => const CertificationInfoFormScreen(),
    ),
    GoRoute(
      path: '/certification-info-form',
      builder: (context, state) => const CertificationInfoFormScreen(),
    ),
    GoRoute(
      path: '/livreur/missions',
      builder: (context, state) => const LivreurMissionsScreen(),
    ),
    GoRoute(
      path: '/livreur/history',
      builder: (context, state) => const LivreurHistoryScreen(),
    ),
    GoRoute(
      path: '/livreur/commissions',
      builder: (context, state) => const LivreurCommissionsScreen(),
    ),
    GoRoute(
      path: '/livreur-registration',
      builder: (context, state) => const LivreurRegistrationScreen(),
    ),
    GoRoute(
      path: '/admin/certified-list',
      builder: (context, state) => const CertifiedListScreen(),
    ),
    GoRoute(
      path: '/admin/promotion-form',
      builder: (context, state) => const AdminPromotionFormScreen(),
    ),
    GoRoute(
      path: '/admin/orders',
      builder: (context, state) => const AdminOrdersScreen(),
    ),
    GoRoute(
      path: '/admin/delivered-orders',
      builder: (context, state) => const AdminDeliveredOrdersScreen(),
    ),
    GoRoute(
      path: '/admin/users',
      builder: (context, state) => const AdminUsersScreen(),
    ),
    GoRoute(
      path: '/admin/products',
      builder: (context, state) => const AdminProductsScreen(),
    ),
    GoRoute(
      path: '/admin/audit-log',
      builder: (context, state) => const AdminAuditLogScreen(),
    ),
    GoRoute(
      path: '/admin/team-purchases',
      builder: (context, state) => const AdminTeamPurchasesScreen(),
    ),
    GoRoute(
      path: '/admin/savings-plans',
      builder: (context, state) => const AdminSavingsPlansScreen(),
    ),
    GoRoute(
      path: '/admin/livraisons',
      builder: (context, state) => const AdminLivraisonsScreen(),
    ),
    GoRoute(
      path: '/admin/livreur-commissions',
      builder: (context, state) => const AdminLivreurCommissionsScreen(),
    ),
    GoRoute(
      path: '/admin/notifications',
      builder: (context, state) => const AdminNotificationsScreen(),
    ),
    GoRoute(
      path: '/my-team-purchases',
      builder: (context, state) => const MyTeamPurchasesScreen(),
    ),
    GoRoute(
      path: '/my-savings-plans',
      builder: (context, state) => const MySavingsPlansScreen(),
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/promotions',
      builder: (context, state) => const PromotionScreen(),
    ),
    GoRoute(
      path: '/services',
      builder: (context, state) => const ServicesScreen(),
    ),
    GoRoute(
      path: '/mawa',
      builder: (context, state) => const MawaChatScreen(),
    ),
    GoRoute(
      path: '/promotion-detail',
      builder: (context, state) {
        final promotion = state.extra as Promotion;
        return PromotionDetailScreen(promotion: promotion);
      },
    ),
    GoRoute(
      path: '/team-hub',
      builder: (context, state) {
        final extra = state.extra;
        final promotion = extra is Promotion ? extra : null;
        if (promotion == null) {
          return const Scaffold(
            body: Center(child: Text('Promotion introuvable pour l\'achat en équipe.')),
          );
        }
        return TeamHubScreen(promotion: promotion);
      },
    ),
    GoRoute(
      path: '/savings/:planId',
      builder: (context, state) {
        final rawId = state.pathParameters['planId'];
        final planId = int.tryParse(rawId ?? '');
        if (planId == null || planId <= 0) {
          return const Scaffold(
            body: Center(child: Text('Identifiant d\'objectif invalide.')),
          );
        }
        final extra = state.extra;
        final initialPlan = extra is PromotionSavingsPlan ? extra : null;
        return PromotionSavingsScreen(planId: planId, initialPlan: initialPlan);
      },
    ),
    GoRoute(
      path: '/team/:id',
      builder: (context, state) {
        final rawId = state.pathParameters['id'];
        final teamId = int.tryParse(rawId ?? '');
        if (teamId == null || teamId <= 0) {
          return const Scaffold(
            body: Center(child: Text('Identifiant d\'équipe invalide.')),
          );
        }
        final extra = state.extra;
        final initialTeam = extra is TeamPurchase ? extra : null;
        return TeamPurchaseScreen(teamId: teamId, initialTeam: initialTeam);
      },
    ),
    GoRoute(
      path: '/team/:id/chat',
      builder: (context, state) {
        final rawId = state.pathParameters['id'];
        final teamId = int.tryParse(rawId ?? '');
        if (teamId == null || teamId <= 0) {
          return const Scaffold(
            body: Center(child: Text('Identifiant d\'équipe invalide.')),
          );
        }
        final extra = state.extra is Map ? Map<String, dynamic>.from(state.extra as Map) : const <String, dynamic>{};
        final title = extra['teamTitle']?.toString();
        final readOnly = extra['readOnly'] == true;
        return TeamChatScreen(teamId: teamId, teamTitle: title, readOnlyHint: readOnly);
      },
    ),
    GoRoute(
      path: '/privacy-policy',
      builder: (context, state) => const PrivacyPolicyScreen(),
    ),
    GoRoute(
      path: '/boutiques',
      builder: (context, state) => const BoutiquesScreen(),
    ),
    GoRoute(
      path: '/categories',
      builder: (context, state) => const CategoriesScreen(),
    ),
    GoRoute(
      path: '/followers/:userId',
      builder: (context, state) {
        final userId = int.parse(state.pathParameters['userId']!);
        final userName = (state.extra as Map<String, dynamic>?)?['userName'] ?? 'Utilisateur';
        return FollowersScreen(userId: userId, userName: userName);
      },
    ),
    GoRoute(
      path: '/following/:userId',
      builder: (context, state) {
        final userId = int.parse(state.pathParameters['userId']!);
        final userName = (state.extra as Map<String, dynamic>?)?['userName'] ?? 'Utilisateur';
        return FollowingScreen(userId: userId, userName: userName);
      },
    ),
  ],
  redirect: (context, state) {
    RouteHistory.add(state.uri.toString());
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    
    // If authenticated and on auth pages, redirect to home
    if (authProvider.isAuthenticated && 
        (state.uri.path == '/login' || state.uri.path == '/register')) {
      return '/home';
    }
    // If we're still loading/restoring session, don't redirect anywhere.
    if (authProvider.isLoading) {
      return null;
    }

    // Routes publiques autorisées même si l’état auth n’est pas encore chargé.
    // Important: /home et /product doivent rester accessibles, car depuis Home tu peux naviguer sur des produits.
    const publicPaths = <String>{
      '/splash',
      '/login',
      '/register',
      '/forgot-password',
      '/reset-password',
      '/change-password',
      '/privacy-policy',
      '/home',
      '/profile',
      '/categories',
      '/product', // fallback (route param peut ne pas matcher exactement)
      '/followers',
      '/following',
    };



    // Si l’utilisateur n’est pas authentifié, on redirige vers /login sauf pour les routes publiques.
    // IMPORTANT: isAuthenticated dépend de _user!=null. Après navigation depuis /home,
    // _user peut être temporairement null le temps de charger/restore la session.
    // Dans ce cas on laisse passer, sinon on envoie vers /login.
    if (!authProvider.isAuthenticated &&
        !publicPaths.contains(state.uri.path) &&
        !state.uri.path.startsWith('/product/') &&
        !state.uri.path.startsWith('/seller/')) {
      return '/login';
    }

    return null;
  },
);
