import 'vault_item.dart';

class Vault {
  final String name;
  final List<VaultItem> items;

  Vault({
    required this.name,
    required this.items,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'app': 'ENCRY by Shashank Gowda NB',
      'items': items.map((e) => e.toJson()).toList(),
    };
  }

  factory Vault.fromJson(Map<String, dynamic> json) {
    return Vault(
      name: json['name'],
      items: (json['items'] as List<dynamic>)
          .map((e) => VaultItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Vault copyWith({
    String? name,
    List<VaultItem>? items,
  }) {
    return Vault(
      name: name ?? this.name,
      items: items ?? this.items,
    );
  }
}
