import 'dart:async';
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';

import 'api_service.dart';

/// États du suivi GPS (foreground uniquement).
enum LivraisonTrackingStatus {
  idle,
  starting,
  active,
  waitingLocation,
  permissionDenied,
  serviceDisabled,
  error,
}

/// Suivi GPS du livreur en temps réel, au premier plan uniquement.
///
/// - Démarre quand une mission active est affectée (attribuee / recuperee / en_cours).
/// - Actualise la position environ toutes les 12 secondes pendant un déplacement.
/// - Évite les envois inutiles lorsque le livreur est immobile (< 10 m).
/// - Ne transmet jamais de position inventée : en cas d'échec GPS, statut explicite.
/// - Aucun suivi en arrière-plan (nécessite configuration/permissions dédiées non incluses).
class LivraisonTrackingService {
  LivraisonTrackingService._();
  static final LivraisonTrackingService instance = LivraisonTrackingService._();

  static const Duration _interval = Duration(seconds: 12);
  static const double _minMoveMeters = 10.0;

  Timer? _timer;
  String? _livraisonId;
  double? _lastSentLat;
  double? _lastSentLon;
  bool _busy = false;

  LivraisonTrackingStatus status = LivraisonTrackingStatus.idle;
  void Function(LivraisonTrackingStatus)? onStatus;

  bool get isRunning => _timer != null;

  void _setStatus(LivraisonTrackingStatus s) {
    status = s;
    onStatus?.call(s);
  }

  /// Démarre le suivi pour une livraison active. Idempotent.
  Future<void> start(String livraisonId) async {
    if (livraisonId.isEmpty) return;
    if (_timer != null && _livraisonId == livraisonId) return;
    stop();
    _livraisonId = livraisonId;
    _lastSentLat = null;
    _lastSentLon = null;
    _setStatus(LivraisonTrackingStatus.starting);

    final perm = await _ensurePermission();
    if (perm == null) return; // statut déjà positionné

    _setStatus(LivraisonTrackingStatus.waitingLocation);
    await _sendOnce();
    _timer = Timer.periodic(_interval, (_) => _sendOnce());
  }

  /// Arrête le suivi (fin / annulation / libération de mission).
  void stop() {
    _timer?.cancel();
    _timer = null;
    _livraisonId = null;
    _lastSentLat = null;
    _lastSentLon = null;
    _busy = false;
    if (status != LivraisonTrackingStatus.idle) _setStatus(LivraisonTrackingStatus.idle);
  }

  /// null = OK ; sinon statut d'erreur positionné et null retourné.
  Future<LivraisonTrackingStatus?> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _setStatus(LivraisonTrackingStatus.serviceDisabled);
      return LivraisonTrackingStatus.serviceDisabled;
    }
    LocationPermission p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
      _setStatus(LivraisonTrackingStatus.permissionDenied);
      return LivraisonTrackingStatus.permissionDenied;
    }
    return null;
  }

  Future<void> _sendOnce() async {
    if (_busy) return;
    final id = _livraisonId;
    if (id == null) return;
    _busy = true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _setStatus(LivraisonTrackingStatus.serviceDisabled);
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 20));

      final lat = pos.latitude;
      final lon = pos.longitude;
      if (!lat.isFinite || !lon.isFinite) {
        _setStatus(LivraisonTrackingStatus.waitingLocation);
        return;
      }

      // Éviter les transmissions inutiles si immobile.
      if (_lastSentLat != null && _lastSentLon != null) {
        final moved = Geolocator.distanceBetween(_lastSentLat!, _lastSentLon!, lat, lon);
        if (moved < _minMoveMeters) {
          _setStatus(LivraisonTrackingStatus.active);
          return;
        }
      }

      final recordedAt = DateTime.now().toUtc().toIso8601String();
      final accuracy = pos.accuracy.isFinite ? pos.accuracy : null;
      await ApiService.instance.updateLivreurLocation(
        lat,
        lon,
        livraisonId: id,
        accuracy: accuracy,
        recordedAt: recordedAt,
      );
      _lastSentLat = lat;
      _lastSentLon = lon;
      _setStatus(LivraisonTrackingStatus.active);
    } catch (e) {
      // Ne pas inventer de position : on reste en attente.
      _setStatus(LivraisonTrackingStatus.waitingLocation);
    } finally {
      _busy = false;
    }
  }

  /// Distance approximative parcue (debug/tests), non utilisée pour l'affichage.
  static double haversineKm(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLon = (lon2 - lon1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) * math.cos(lat2 * math.pi / 180.0) * math.sin(dLon / 2) * math.sin(dLon / 2);
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}