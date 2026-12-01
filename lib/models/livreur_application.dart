class LivreurApplication {
  final String id;
  final String userId;
  final Map<String, dynamic> personal;
  final Map<String, dynamic> vehicle;
  final Map<String, dynamic> documents;
  final String status;
  final bool isActive;
  final bool isAvailable;
  final String? submittedAt;
  final Map<String, dynamic>? decision;

  LivreurApplication({
    required this.id,
    required this.userId,
    required this.personal,
    required this.vehicle,
    required this.documents,
    required this.status,
    required this.isActive,
    required this.isAvailable,
    this.submittedAt,
    this.decision,
  });

  factory LivreurApplication.fromJson(Map<String, dynamic> json) {
    return LivreurApplication(
      id: json['id']?.toString() ?? '',
      userId: json['userId']?.toString() ?? '',
      personal: (json['personal'] is Map) ? Map<String, dynamic>.from(json['personal']) : {},
      vehicle: (json['vehicle'] is Map) ? Map<String, dynamic>.from(json['vehicle']) : {},
      documents: (json['documents'] is Map) ? Map<String, dynamic>.from(json['documents']) : {},
      status: json['status']?.toString() ?? '',
      isActive: json['isActive'] == true,
      isAvailable: json['isAvailable'] == true,
      submittedAt: json['submittedAt']?.toString(),
      decision: (json['decision'] is Map) ? Map<String, dynamic>.from(json['decision']) : null,
    );
  }
}