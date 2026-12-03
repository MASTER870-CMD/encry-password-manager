import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/vault_item.dart';
import '../providers/vault_provider.dart';
import '../services/favicon_service.dart';

class NewItemModal extends ConsumerStatefulWidget {
  final VaultItem? existingItem;

  const NewItemModal({super.key, this.existingItem});

  @override
  ConsumerState<NewItemModal> createState() => _NewItemModalState();
}

class _NewItemModalState extends ConsumerState<NewItemModal> {
  late final TextEditingController _serviceController;
  late final TextEditingController _domainController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _serviceController = TextEditingController(text: widget.existingItem?.serviceName ?? '');
    _domainController = TextEditingController(text: widget.existingItem?.domain ?? '');
    _usernameController = TextEditingController(text: widget.existingItem?.username ?? '');
    _passwordController = TextEditingController(text: widget.existingItem?.password ?? '');
  }

  @override
  void dispose() {
    _serviceController.dispose();
    _domainController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String _extractDomain(String input) {
    String domain = input.trim();
    if (domain.isEmpty) return '';
    
    domain = domain.replaceAll(RegExp(r'^https?://'), '');
    domain = domain.split('/').first;
    
    if (!domain.contains('.') && domain.isNotEmpty) {
      domain += '.com';
    }
    return domain;
  }

  void _saveItem() async {
    if (_formKey.currentState!.validate()) {
      var parsedDomain = _extractDomain(_domainController.text);
      
      // If domain is empty but service name looks like a URL, extract from service name
      if (parsedDomain.isEmpty && _serviceController.text.contains('.')) {
        parsedDomain = _extractDomain(_serviceController.text);
      }

      String? iconBase64 = widget.existingItem?.iconBase64;
      final domainChanged = widget.existingItem?.domain != parsedDomain;
      if (parsedDomain.isNotEmpty && (iconBase64 == null || domainChanged)) {
        iconBase64 = await FaviconService.fetchIconBase64(parsedDomain);
      }

      final item = VaultItem(
        id: widget.existingItem?.id,
        serviceName: _serviceController.text.trim(),
        domain: parsedDomain,
        username: _usernameController.text.trim(),
        password: _passwordController.text,
        notes: widget.existingItem?.notes ?? '',
        isFavorite: widget.existingItem?.isFavorite ?? false,
        iconBase64: iconBase64,
      );

      await ref.read(vaultProvider.notifier).addOrUpdateItem(item);
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingItem != null;
    
    return Dialog(
      backgroundColor: const Color(0xFF1E1E1E),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF2A2A2A)),
      ),
      child: Container(
        width: 450,
        padding: const EdgeInsets.all(32),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isEditing ? 'Edit Item' : 'Add New Item',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _serviceController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Service Name (e.g. ProtonMail)',
                    prefixIcon: Icon(Icons.title, color: Colors.grey),
                  ),
                  validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _domainController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Domain (e.g. protonmail.com)',
                    prefixIcon: Icon(Icons.language, color: Colors.grey),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _usernameController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Username / Email',
                    prefixIcon: Icon(Icons.person, color: Colors.grey),
                  ),
                  validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.vpn_key, color: Colors.grey),
                  ),
                  validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 32),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                    ),
                    const SizedBox(width: 16),
                    ElevatedButton(
                      onPressed: _saveItem,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(isEditing ? 'Save Changes' : 'Create Item'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
