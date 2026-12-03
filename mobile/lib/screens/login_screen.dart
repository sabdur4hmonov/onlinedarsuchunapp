import 'package:flutter/material.dart';

import '../api/api_error.dart';
import '../api/models.dart';
import '../app_state.dart';
import '../i18n/uz.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.state});

  final AppState state;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.state.notice;
  }

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = _phone.text.trim();
    final password = _password.text;
    if (phone.isEmpty || password.isEmpty) {
      setState(() => _error = S.fillAllFields);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = widget.state.api;
    try {
      final result = await api.login(phone: phone, password: password);
      switch (result) {
        case LoginOk():
          widget.state.loggedIn();
        case BindingRequired(:final message, :final bindingToken):
          if (!mounted) return;
          final confirmed = await _confirmBinding(message);
          if (!confirmed) return; // finally{} resets _busy
          final device = widget.state.device;
          await api.bindDevice(
            bindingToken: bindingToken,
            deviceName: device.deviceName,
            platform: device.platform,
          );
          widget.state.loggedIn();
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on NetworkException {
      if (mounted) setState(() => _error = S.networkError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The backend never binds automatically: the student must agree (max 2 devices).
  Future<bool> _confirmBinding(String message) async {
    final answer = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text(S.bindTitle),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(S.bindCancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(S.bindConfirm)),
        ],
      ),
    );
    return answer ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      S.appTitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 32),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: S.phoneLabel,
                        hintText: S.phoneHint,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _busy ? null : _submit(),
                      decoration: const InputDecoration(
                        labelText: S.passwordLabel,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text(S.loginButton),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
