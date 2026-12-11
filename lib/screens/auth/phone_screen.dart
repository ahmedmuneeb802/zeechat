import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/transitions.dart';
import '../../data/countries.dart';
import '../../models/models.dart';
import '../../services/backend/backend.dart';
import '../../widgets/common.dart';
import 'otp_screen.dart';
import 'password_screen.dart';

/// Step 1: enter and validate the phone number.
class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  Country _country = countries.first;
  final _ctrl = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final check = checkPhone(_ctrl.text, _country);
    if (!check.valid) {
      HapticFeedback.heavyImpact();
      setState(() => _error = check.error);
      return;
    }
    setState(() => _error = null);
    if (!context.read<ZeeBackend>().isDemo) {
      Navigator.of(context).push(Routes.sharedAxis(PasswordScreen(phone: check.e164!)));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Is this the correct number?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(prettyPhone(check.e164!), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          const Text("Demo mode: your 6-digit code will appear on this screen."),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Edit')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes, send code')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final req = await context.read<ZeeBackend>().sendOtp(check.e164!);
      if (!mounted) return;
      Navigator.of(context).push(Routes.sharedAxis(OtpScreen(request: req)));
    } on BackendException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Could not send the code. Check your internet and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCountry() async {
    final c = await showModalBottomSheet<Country>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CountrySheet(),
    );
    if (c != null) setState(() => _country = c);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          children: [
            Text('Enter your phone number',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Text(context.read<ZeeBackend>().isDemo
                    ? 'Zeechat checks the number and shows a demo code.'
                    : 'Friends find you with this number. Zeechat checks that it is a valid number.',
                style: TextStyle(color: p.textMuted, height: 1.4)),
            const SizedBox(height: 28),
            Pressable(
              onTap: _pickCountry,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  Text(_country.flag, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_country.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
                  Icon(Icons.keyboard_arrow_down_rounded, color: p.textMuted),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Container(
                width: 86,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(18)),
                child: Text(_country.dialCode, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 +\-]'))],
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: 1),
                  onChanged: (_) => _error == null ? null : setState(() => _error = null),
                  onSubmitted: (_) => _next(),
                  decoration: InputDecoration(
                    hintText: _country.iso.name == 'PK' ? '300 1234567' : 'Phone number',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: _error == null ? BorderSide.none : const BorderSide(color: AppColors.danger, width: 1.5),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: _error == null ? BorderSide.none : const BorderSide(color: AppColors.danger, width: 1.5),
                    ),
                  ),
                ),
              ),
            ]),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              child: _error == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(children: [
                        const Icon(Icons.error_rounded, color: AppColors.danger, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_error!,
                              style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
                        ),
                      ]),
                    ),
            ),
            const SizedBox(height: 36),
            _busy
                ? const Center(child: CircularProgressIndicator())
                : PrimaryButton(label: 'Next', icon: Icons.arrow_forward_rounded, onTap: _next),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.lock_rounded, size: 14, color: p.textMuted),
              const SizedBox(width: 6),
              Text('Only people who know your number can find you', style: TextStyle(color: p.textMuted, fontSize: 12)),
            ]),
          ],
        ),
      ),
    );
  }
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet();

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final list = countries.where((c) => c.name.toLowerCase().contains(_q.toLowerCase())).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(hintText: 'Search country', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => ListTile(
              leading: Text(list[i].flag, style: const TextStyle(fontSize: 24)),
              title: Text(list[i].name),
              trailing: Text(list[i].dialCode, style: TextStyle(color: Palette.of(context).textMuted)),
              onTap: () => Navigator.pop(context, list[i]),
            ),
          ),
        ),
      ]),
    );
  }
}
