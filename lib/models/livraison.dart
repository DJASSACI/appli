class Livraison {
  final String id;
  final String? sellerId;
  final String? sellerName;
  final String? sellerPhone;
  final String? buyerName;
  final String? buyerPhone;
  final String? pickupAddress;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final String? deliveryAddress;
  final double? deliveryLatitude;
  final double? deliveryLongitude;
  final String? packageDescription;
  final String? vehicleType;
  final dynamic appliedRate;
  final num? deliveryFee;
  final num? distance;
  final String status;
  final String? assignedLivreurId;
  final String? assignedAt;
  final String? livreurNom;
  final String? livreurPhone;
  final String? createdAt;
  final String? updatedAt;
  final dynamic orderId;
  final num? proposedFee;
  final String? proposedBy;
  final String? proposalAt;
  final String? feeProposalStatus;
  final int? feeProposalCount;
  final String? deliveryFeeStatus;
  final String? feeAgreedAt;
  final String? feeAgreedBy;
  final String? feeAgreedSource;
  final List<dynamic>? feeProposals;
  final num? sellerProposedFee;
  final String? sellerFeeProposalAt;
  final String? sellerFeeProposalStatus;
  final String? sellerFeeRespondedAt;
  final double? livreurLatitude;
  final double? livreurLongitude;
  final num? livreurAccuracy;
  final String? livreurRecordedAt;

  Livraison({
    required this.id,
    this.sellerId,
    this.sellerName,
    this.sellerPhone,
    this.buyerName,
    this.buyerPhone,
    this.pickupAddress,
    this.pickupLatitude,
    this.pickupLongitude,
    this.deliveryAddress,
    this.deliveryLatitude,
    this.deliveryLongitude,
    this.packageDescription,
    this.vehicleType,
    this.appliedRate,
    this.deliveryFee,
    this.distance,
    required this.status,
    this.assignedLivreurId,
    this.assignedAt,
    this.livreurNom,
    this.livreurPhone,
    this.createdAt,
    this.updatedAt,
    this.orderId,
    this.proposedFee,
    this.proposedBy,
    this.proposalAt,
    this.feeProposalStatus,
    this.feeProposalCount,
    this.deliveryFeeStatus,
    this.feeAgreedAt,
    this.feeAgreedBy,
    this.feeAgreedSource,
    this.feeProposals,
    this.sellerProposedFee,
    this.sellerFeeProposalAt,
    this.sellerFeeProposalStatus,
    this.sellerFeeRespondedAt,
    this.livreurLatitude,
    this.livreurLongitude,
    this.livreurAccuracy,
    this.livreurRecordedAt,
  });

  factory Livraison.fromJson(Map<String, dynamic> json) {
    double? d(v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse(v.toString()));
    dynamic lastPos = json['lastPosition'];
    double? lp(k) => (lastPos is Map && lastPos[k] != null) ? d(lastPos[k]) : null;
    return Livraison(
      id: json['id']?.toString() ?? '',
      sellerId: json['sellerId']?.toString(),
      sellerName: json['sellerName']?.toString(),
      sellerPhone: json['sellerPhone']?.toString(),
      buyerName: json['buyerName']?.toString(),
      buyerPhone: json['buyerPhone']?.toString(),
      pickupAddress: json['pickupAddress']?.toString(),
      pickupLatitude: d(json['pickupLatitude']),
      pickupLongitude: d(json['pickupLongitude']),
      deliveryAddress: json['deliveryAddress']?.toString(),
      deliveryLatitude: d(json['deliveryLatitude']),
      deliveryLongitude: d(json['deliveryLongitude']),
      packageDescription: json['packageDescription']?.toString(),
      vehicleType: json['vehicleType']?.toString(),
      appliedRate: json['appliedRate'],
      deliveryFee: json['deliveryFee'] is num ? json['deliveryFee'] as num : num.tryParse(json['deliveryFee']?.toString() ?? ''),
      distance: json['distance'] is num ? json['distance'] as num : num.tryParse(json['distance']?.toString() ?? ''),
      status: json['status']?.toString() ?? '',
      assignedLivreurId: json['assignedLivreurId']?.toString(),
      assignedAt: json['assignedAt']?.toString(),
      livreurNom: json['livreurNom']?.toString(),
      livreurPhone: json['livreurPhone']?.toString(),
      createdAt: json['createdAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
      orderId: json['orderId'],
      proposedFee: json['proposedFee'] is num ? json['proposedFee'] as num : num.tryParse(json['proposedFee']?.toString() ?? ''),
      proposedBy: json['proposedBy']?.toString(),
      proposalAt: json['proposalAt']?.toString(),
      feeProposalStatus: json['feeProposalStatus']?.toString(),
      feeProposalCount: json['feeProposalCount'] is int ? json['feeProposalCount'] as int : int.tryParse(json['feeProposalCount']?.toString() ?? ''),
      deliveryFeeStatus: json['deliveryFeeStatus']?.toString(),
      feeAgreedAt: json['feeAgreedAt']?.toString(),
      feeAgreedBy: json['feeAgreedBy']?.toString(),
      feeAgreedSource: json['feeAgreedSource']?.toString(),
      feeProposals: json['feeProposals'] is List ? json['feeProposals'] as List : null,
      sellerProposedFee: json['sellerProposedFee'] is num ? json['sellerProposedFee'] as num : num.tryParse(json['sellerProposedFee']?.toString() ?? ''),
      sellerFeeProposalAt: json['sellerFeeProposalAt']?.toString(),
      sellerFeeProposalStatus: json['sellerFeeProposalStatus']?.toString(),
      sellerFeeRespondedAt: json['sellerFeeRespondedAt']?.toString(),
      livreurLatitude: lp('latitude'),
      livreurLongitude: lp('longitude'),
      livreurAccuracy: json['lastPosition'] is Map && json['lastPosition']['accuracy'] is num ? json['lastPosition']['accuracy'] as num : null,
      livreurRecordedAt: json['lastPosition'] is Map ? json['lastPosition']['recordedAt']?.toString() : null,
    );
  }
}