import 'package:flutter/material.dart';

import 'app_settings.dart';

/// Form for entering the S3 bucket + IAM credentials. Returns the saved
/// [AppSettings] via [Navigator.pop] so the app can rebuild its S3 client.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.initial});

  final AppSettings initial;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _region;
  late final TextEditingController _bucket;
  late final TextEditingController _accessKey;
  late final TextEditingController _secretKey;
  late final TextEditingController _prefix;
  late final TextEditingController _poll;
  bool _obscureSecret = true;

  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    _region = TextEditingController(text: s.region);
    _bucket = TextEditingController(text: s.bucket);
    _accessKey = TextEditingController(text: s.accessKey);
    _secretKey = TextEditingController(text: s.secretKey);
    _prefix = TextEditingController(text: s.prefix);
    _poll = TextEditingController(text: s.pollSeconds.toString());
  }

  @override
  void dispose() {
    _region.dispose();
    _bucket.dispose();
    _accessKey.dispose();
    _secretKey.dispose();
    _prefix.dispose();
    _poll.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final settings = AppSettings(
      region: _region.text,
      bucket: _bucket.text,
      accessKey: _accessKey.text,
      secretKey: _secretKey.text,
      prefix: _prefix.text,
      pollSeconds: int.tryParse(_poll.text.trim()) ?? 2,
    );
    await settings.save();
    if (mounted) Navigator.of(context).pop(settings);
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                TextFormField(
                  controller: _bucket,
                  decoration: const InputDecoration(
                    labelText: 'S3 bucket name',
                    helperText: 'Avoid dots in the name (TLS hostnames).',
                  ),
                  validator: _required,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _region,
                  decoration: const InputDecoration(
                    labelText: 'AWS region',
                    hintText: 'us-east-1',
                  ),
                  validator: _required,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _accessKey,
                  decoration:
                      const InputDecoration(labelText: 'Access key ID'),
                  autocorrect: false,
                  enableSuggestions: false,
                  validator: _required,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _secretKey,
                  obscureText: _obscureSecret,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'Secret access key',
                    suffixIcon: IconButton(
                      icon: Icon(_obscureSecret
                          ? Icons.visibility
                          : Icons.visibility_off),
                      onPressed: () =>
                          setState(() => _obscureSecret = !_obscureSecret),
                    ),
                  ),
                  validator: _required,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _prefix,
                  decoration: const InputDecoration(
                    labelText: 'Key prefix (optional)',
                    hintText: 'cannes/',
                    helperText: 'Folder inside the bucket. Leave blank for root.',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _poll,
                  decoration: const InputDecoration(
                    labelText: 'Poll interval (seconds)',
                  ),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    if (n == null || n < 1) return 'Enter a whole number ≥ 1';
                    return null;
                  },
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: _save,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
