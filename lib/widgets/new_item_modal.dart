import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/vault_item.dart';
import '../providers/vault_provider.dart';
import '../services/favicon_service.dart';
import '../services/password_generator_service.dart';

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
  late final TextEditingController _phoneController;
  late final TextEditingController _passwordController;
  late final TextEditingController _notesController;
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _serviceController = TextEditingController(text: widget.existingItem?.serviceName ?? '');
    _domainController = TextEditingController(text: widget.existingItem?.domain ?? '');
    _usernameController = TextEditingController(text: widget.existingItem?.username ?? '');
    _phoneController = TextEditingController(text: widget.existingItem?.phone ?? '');
    _passwordController = TextEditingController(text: widget.existingItem?.password ?? '');
    _notesController = TextEditingController(text: widget.existingItem?.notes ?? '');
    _passwordController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _serviceController.dispose();
    _domainController.dispose();
    _usernameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _notesController.dispose();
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
        phone: _phoneController.text.trim(),
        password: _passwordController.text,
        notes: _notesController.text.trim(),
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
        width: 470,
        padding: const EdgeInsets.all(28),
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
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _serviceController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Service Name (e.g. ProtonMail)',
                    prefixIcon: Icon(Icons.title, color: Colors.grey),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _domainController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Domain (e.g. protonmail.com)',
                    prefixIcon: Icon(Icons.language, color: Colors.grey),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _usernameController,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Username / Email',
                    prefixIcon: Icon(Icons.person_outline, color: Colors.grey),
                  ),
                  validator: (val) {
                    if ((val == null || val.trim().isEmpty) &&
                        _phoneController.text.trim().isEmpty) {
                      return 'Enter an Email/Username or Phone number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phoneController,
                  style: const TextStyle(color: Colors.white),
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number (optional)',
                    prefixIcon: Icon(Icons.phone_outlined, color: Colors.grey),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.vpn_key_outlined, color: Colors.grey),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            color: Colors.grey,
                            size: 19,
                          ),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                        if (!isEditing && _passwordController.text.isEmpty)
                          IconButton(
                            tooltip: 'Generate strong password',
                            icon: const Icon(Icons.auto_fix_high_rounded, color: Color(0xFFD4AF37), size: 19),
                            onPressed: () {
                              setState(() {
                                _passwordController.text = PasswordGeneratorService.generate(length: 20);
                                _obscurePassword = false;
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                  validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _notesController,
                  style: const TextStyle(color: Colors.white),
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description / Notes (optional)',
                    prefixIcon: Icon(Icons.notes_rounded, color: Colors.grey),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 24),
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
                        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        isEditing ? 'Save Changes' : 'Create Item',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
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
