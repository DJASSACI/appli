import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

import '../utils/constants.dart';

/// Position temps réel reçue par le vendeur pour une livraison.
class LivraisonLocationUpdate {
  final String livraisonId;
  final double latitude;
  final double longitude;
  final num? accuracy;
  final String? recordedAt;
  LivraisonLocationUpdate({
    required this.livraisonId,
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.recordedAt,
  });
}

/// Écoute Socket.IO des positions du livreur pour UNE livraison.
/// Le serveur n'autorise que le vendeur propriétaire, l'admin et le livreur affecté.
class LivraisonLocationSocket {
  static const _storage = FlutterSecureStorage();

  IO.Socket? _socket;
  String? _jwt;
  String? _livraisonId;
  bool _disposed = false;

  void Function(LivraisonLocationUpdate)? onLocation;
  void Function()? onConnected;
  void Function()? onDisconnected;

  /// Événements de négociation des frais émis globalement par le serveur
  /// (livraison_fee_proposed, livraison_fee_accepted, livraison_fee_rejected,
  /// livraison_fee_awaiting_seller, livraison_seller_fee_proposed) et de
  /// libération de mission (livraison_available), filtrés sur la livraison
  /// suivie : simple signal de rechargement pour l'écran ouvert.
  void Function(String livraisonId)? onFeeEvent;

  bool get isConnected => _socket?.connected == true;

  Future<String?> _readJwt() async {
    if (_jwt != null && _jwt!.trim().isNotEmpty) return _jwt;
    try {
      final t = await _storage.read(key: 'token');
      if (t != null && t.trim().isNotEmpty) _jwt = t.trim();
    } catch (_) {}
    return _jwt;
  }

  Future<bool> connect(String livraisonId, {String? token}) async {
    if (_disposed) return false;
    if (token != null && token.trim().isNotEmpty) _jwt = token.trim();
    final jwt = await _readJwt();
    if (jwt == null || jwt.isEmpty) return false;
    _livraisonId = livraisonId;

    if (_socket != null) {
      try {
        _socket!.auth = {'token': jwt};
        _socket!.emit('join_livraison', {'livraisonId': livraisonId});
      } catch (_) {}
      if (_socket!.connected == true) return true;
      try {
        _socket!.connect();
      } catch (_) {}
      return true;
    }

    _socket = IO.io(
      baseUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': jwt})
          .enableReconnection()
          .setReconnectionAttempts(10)
          .build(),
    );

    _socket!.onConnect((_) {
      onConnected?.call();
      _socket!.emit('join_livraison', {'livraisonId': livraisonId});
    });
    _socket!.on('livraison_location', (data) {
      try {
        final m = Map<String, dynamic>.from(data as Map);
        final lat = (m['latitude'] as num).toDouble();
        final lon = (m['longitude'] as num).toDouble();
        if (m['livraisonId']?.toString() != livraisonId) return;
        onLocation?.call(LivraisonLocationUpdate(
          livraisonId: livraisonId,
          latitude: lat,
          longitude: lon,
          accuracy: m['accuracy'] is num ? m['accuracy'] as num : null,
          recordedAt: m['recordedAt']?.toString(),
        ));
      } catch (_) {}
    });
    void onFeeEventSignal(dynamic data) {
      try {
        final m = data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
        if (m['livraisonId']?.toString() != livraisonId) return;
        onFeeEvent?.call(livraisonId);
      } catch (_) {}
    }

    _socket!.on('livraison_fee_proposed', onFeeEventSignal);
    _socket!.on('livraison_fee_accepted', onFeeEventSignal);
    _socket!.on('livraison_fee_rejected', onFeeEventSignal);
    _socket!.on('livraison_fee_awaiting_seller', onFeeEventSignal);
    _socket!.on('livraison_seller_fee_proposed', onFeeEventSignal);
    _socket!.on('livraison_available', onFeeEventSignal);
    _socket!.onDisconnect((_) => onDisconnected?.call());
    _socket!.connect();
    return true;
  }

  void disconnect() {
    try {
      if (_livraisonId != null) _socket?.emit('leave_livraison', {'livraisonId': _livraisonId});
    } catch (_) {}
    _socket?.dispose();
    _socket = null;
    _livraisonId = null;
  }

  void dispose() {
    _disposed = true;
    disconnect();
  }
}