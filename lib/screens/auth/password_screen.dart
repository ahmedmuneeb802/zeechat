import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/countries.dart';
import '../../models/models.dart';
import '../../services/backend/backend.dart';
import '../../widgets/common.dart';

/// Live sign-in on the free Firebase plan: phone number + password.
class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key, required this.phone});
  final String phone;

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final _pw = TextEditingController();
  bool _create = true;
  bool _hide = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_create && _pw.text.length < 8) {
      setState(() => _error = 'Use at least 8 characters');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<ZeeBackend>().signInWithPassword(widget.phone, _pw.text, create: _create);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on BackendException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Sign-in failed. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), children: [
          Text(_create ? 'Create your account' : 'Welcome back',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(prettyPhone(widget.phone), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
          const SizedBox(height: 20),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('New account')),
              ButtonSegment(value: false, label: Text('I have an account')),
            ],
            selected: {_create},
            onSelectionChanged: (v) => setState(() {
              _create = v.first;
              _error = null;
            }),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _pw,
            obscureText: _hide,
            autofillHints: [_create ? AutofillHints.newPassword : AutofillHints.password],
            onSubmitted: (_) => _go(),
            decoration: InputDecoration(
              hintText: 'Password',
              prefixIcon: const Icon(Icons.lock_rounded),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _hide = !_hide),
                icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 26),
          _busy
              ? const Center(child: CircularProgressIndicator())
              : PrimaryButton(label: _create ? 'Create account' : 'Sign in', onTap: _go),
          const SizedBox(height: 16),
          Text(
            'This version has no WhatsApp or SMS code, so nobody checks that you own this number, '
            'and a forgotten password can’t be reset in the app.',
            style: TextStyle(color: p.textMuted, fontSize: 12.5, height: 1.4),
          ),
        ]),
      ),
    );
  }
}
