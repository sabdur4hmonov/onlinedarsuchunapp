import 'package:flutter/material.dart';

import '../api/api_error.dart';
import '../api/api_client.dart';
import '../api/models.dart';
import '../i18n/uz.dart';

/// Shown instead of course content while the backend answers `403 consent_required`.
/// `missing` comes from that error (`extra['missing']`).
///
/// NOTE: the consent texts in [S] are placeholders — the final wording must come from a lawyer
/// and match `CONSENT_VERSION` on the backend.
class ConsentPrompt extends StatefulWidget {
  const ConsentPrompt(
      {super.key,
      required this.api,
      required this.missing,
      required this.onGranted});

  static List<String> missingFrom(ApiException error) {
    final missing = error.extra['missing'];
    if (missing is List && missing.isNotEmpty) {
      return missing.map((value) => value.toString()).toList();
    }
    return const [ConsentType.camera, ConsentType.dataProcessing];
  }

  final ApiClient api;
  final List<String> missing;
  final VoidCallback onGranted;

  @override
  State<ConsentPrompt> createState() => _ConsentPromptState();
}

class _ConsentPromptState extends State<ConsentPrompt> {
  bool _busy = false;
  String? _error;

  Future<void> _accept() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      for (final type in widget.missing) {
        await widget.api.grantConsent(type);
      }
      widget.onGranted();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on NetworkException {
      if (mounted) setState(() => _error = S.networkError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(S.consentTitle, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        const Text(S.consentIntro),
        const SizedBox(height: 16),
        if (widget.missing.contains(ConsentType.camera))
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.videocam_outlined),
            title: Text(S.consentCamera),
          ),
        if (widget.missing.contains(ConsentType.dataProcessing))
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.privacy_tip_outlined),
            title: Text(S.consentData),
          ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _accept,
          child: _busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text(S.consentAccept),
        ),
      ],
    );
  }
}
