import 'package:uuid/uuid.dart';

class VaultItem {
  final String id;
  final String serviceName;
  final String domain;
  final String username;
  final String phone;
  final String password;
  final String notes;
  final bool isFavorite;
  final String? iconBase64;
  final DateTime? deletedAt;

  VaultItem({
    String? id,
    required this.serviceName,
    required this.domain,
    required this.username,
    this.phone = '',
    required this.password,
    this.notes = '',
    this.isFavorite = false,
    this.iconBase64,
    this.deletedAt,
  }) : id = id ?? const Uuid().v4();

  bool get isDeleted => deletedAt != null;

  int get daysUntilPermanentDelete {
    if (deletedAt == null) return 30;
    final elapsed = DateTime.now().difference(deletedAt!).inDays;
    return (30 - elapsed).clamp(0, 30);
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'serviceName': serviceName,
      'domain': domain,
      'username': username,
      'phone': phone,
      'password': password,
      'notes': notes,
      'isFavorite': isFavorite,
      if (iconBase64 != null) 'iconBase64': iconBase64,
      if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
    };
  }

  factory VaultItem.fromJson(Map<String, dynamic> json) {
    return VaultItem(
      id: json['id'],
      serviceName: json['serviceName'],
      domain: json['domain'],
      username: json['username'],
      phone: json['phone'] ?? '',
      password: json['password'],
      notes: json['notes'] ?? '',
      isFavorite: json['isFavorite'] ?? false,
      iconBase64: json['iconBase64'] as String?,
      deletedAt: json['deletedAt'] != null ? DateTime.tryParse(json['deletedAt'] as String) : null,
    );
  }

  VaultItem copyWith({
    String? serviceName,
    String? domain,
    String? username,
    String? phone,
    String? password,
    String? notes,
    bool? isFavorite,
    String? iconBase64,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
  }) {
    return VaultItem(
      id: id,
      serviceName: serviceName ?? this.serviceName,
      domain: domain ?? this.domain,
      username: username ?? this.username,
      phone: phone ?? this.phone,
      password: password ?? this.password,
      notes: notes ?? this.notes,
      isFavorite: isFavorite ?? this.isFavorite,
      iconBase64: iconBase64 ?? this.iconBase64,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    );
  }
}
