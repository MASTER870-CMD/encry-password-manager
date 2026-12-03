import 'package:uuid/uuid.dart';

class VaultItem {
  final String id;
  final String serviceName;
  final String domain;
  final String username;
  final String password;
  final String notes;
  final bool isFavorite;
  final String? iconBase64;

  VaultItem({
    String? id,
    required this.serviceName,
    required this.domain,
    required this.username,
    required this.password,
    this.notes = '',
    this.isFavorite = false,
    this.iconBase64,
  }) : id = id ?? const Uuid().v4();

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'serviceName': serviceName,
      'domain': domain,
      'username': username,
      'password': password,
      'notes': notes,
      'isFavorite': isFavorite,
      if (iconBase64 != null) 'iconBase64': iconBase64,
    };
  }

  factory VaultItem.fromJson(Map<String, dynamic> json) {
    return VaultItem(
      id: json['id'],
      serviceName: json['serviceName'],
      domain: json['domain'],
      username: json['username'],
      password: json['password'],
      notes: json['notes'] ?? '',
      isFavorite: json['isFavorite'] ?? false,
      iconBase64: json['iconBase64'] as String?,
    );
  }

  VaultItem copyWith({
    String? serviceName,
    String? domain,
    String? username,
    String? password,
    String? notes,
    bool? isFavorite,
    String? iconBase64,
  }) {
    return VaultItem(
      id: id,
      serviceName: serviceName ?? this.serviceName,
      domain: domain ?? this.domain,
      username: username ?? this.username,
      password: password ?? this.password,
      notes: notes ?? this.notes,
      isFavorite: isFavorite ?? this.isFavorite,
      iconBase64: iconBase64 ?? this.iconBase64,
    );
  }
}
