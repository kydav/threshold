import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:threshold/core/services/analytics_service.dart';
import 'package:threshold/core/services/data_service.dart';
import 'package:threshold/features/auth/data/auth_service.dart';
import 'package:threshold/features/auth/data/user_profile.dart';
import 'package:threshold/features/auth/presentation/brokerage_step.dart';
import 'package:threshold/features/auth/presentation/info_step.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _pageController = PageController();
  int _step = 0;
  bool _loading = false;
  String? _error;

  // Step 1 — account
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscure = true;

  // Step 2 — brokerage
  final _brokerageNameCtrl = TextEditingController();
  final _brokerageAddressCtrl = TextEditingController();
  final _brokerageCityStateZipCtrl = TextEditingController();
  final _agentPhoneCtrl = TextEditingController();
  String? _state;
  bool _isMultiPersonFirm = true;
  bool _isBuyerAgency = true;
  // Oklahoma-specific (shown when state == 'Oklahoma')
  final _agentLicenseCtrl = TextEditingController();
  final _brokerageLicenseCtrl = TextEditingController();
  final _managingBrokerNameCtrl = TextEditingController();
  final _managingBrokerPhoneCtrl = TextEditingController();
  final _managingBrokerEmailCtrl = TextEditingController();

  @override
  void dispose() {
    _pageController.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _brokerageNameCtrl.dispose();
    _brokerageAddressCtrl.dispose();
    _brokerageCityStateZipCtrl.dispose();
    _agentPhoneCtrl.dispose();
    _agentLicenseCtrl.dispose();
    _brokerageLicenseCtrl.dispose();
    _managingBrokerNameCtrl.dispose();
    _managingBrokerPhoneCtrl.dispose();
    _managingBrokerEmailCtrl.dispose();
    super.dispose();
  }

  String? _validateStep() {
    if (_step == 0) {
      if (_nameCtrl.text.trim().isEmpty) return 'Full name is required.';
      if (!_emailCtrl.text.contains('@')) return 'Enter a valid email.';
      if (_passwordCtrl.text.length < 6) return 'Password must be 6+ chars.';
    } else {
      if (_brokerageNameCtrl.text.trim().isEmpty) {
        return 'Brokerage name is required.';
      }
      if (_agentPhoneCtrl.text.trim().isEmpty) return 'Phone is required.';
      if (_state == null) return 'Please select your state.';
    }
    return null;
  }

  Future<void> _next() async {
    final err = _validateStep();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() => _error = null);
    if (_step == 0) {
      setState(() => _step = 1);
      unawaited(
        _pageController.animateToPage(
          1,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        ),
      );
    } else {
      // Agents in states without a built-in form use their own; tell them
      // how, then proceed with account creation after they dismiss.
      final selectedState = _state ?? '';
      if (!kSupportedStates.contains(selectedState)) {
        if (!mounted) return;
        await showModalBottomSheet<void>(
          context: context,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => _UnsupportedStateSheet(state: selectedState),
        );
        if (!mounted) return;
      }
      unawaited(_submit());
    }
  }

  Future<void> _submit() async {
    // Capture all ref-dependent values before any await — the router navigates
    // away (disposing this widget) as soon as signUp triggers the auth state
    // change, so ref becomes invalid after the first suspension point.
    // profileNotifier is provider-scoped (not widget-scoped) so it stays
    // valid after disposal and we can set the profile directly after the save.
    final authService = ref.read(authServiceProvider);
    final dataService = ref.read(dataServiceProvider);
    final profileNotifier = ref.read(userProfileProvider.notifier);
    // The router outlives this screen, so it can still open the walkthrough.
    final router = GoRouter.of(context);
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text;
    final displayName = _nameCtrl.text.trim();
    final brokerageName = _brokerageNameCtrl.text.trim();
    final brokerageAddress = _brokerageAddressCtrl.text.trim();
    final brokerageCityStateZip = _brokerageCityStateZipCtrl.text.trim();
    final phone = _agentPhoneCtrl.text.trim();
    final state = _state ?? '';
    final isMultiPersonFirm = _isMultiPersonFirm;
    final isBuyerAgency = _isBuyerAgency;
    final agentLicenseNumber = _agentLicenseCtrl.text.trim();
    final brokerageLicenseNumber = _brokerageLicenseCtrl.text.trim();
    final managingBrokerName = _managingBrokerNameCtrl.text.trim();
    final managingBrokerPhone = _managingBrokerPhoneCtrl.text.trim();
    final managingBrokerEmail = _managingBrokerEmailCtrl.text.trim();

    setState(() => _loading = true);
    try {
      await authService.signUp(
        email: email,
        password: password,
        displayName: displayName,
      );
      // Widget is likely disposed after this point — use only captured values.
      final uid = authService.currentUser!.uid;
      final profile = UserProfile(
        uid: uid,
        email: email,
        firstName: displayName.split(' ').first,
        lastName: displayName.split(' ').skip(1).join(' '),
        brokerageName: brokerageName,
        brokerageAddress: brokerageAddress,
        brokerageCityStateZip: brokerageCityStateZip,
        phone: phone,
        state: state,
        isMultiPersonFirm: isMultiPersonFirm,
        isBuyerAgency: isBuyerAgency,
        agentLicenseNumber: agentLicenseNumber,
        brokerageLicenseNumber: brokerageLicenseNumber,
        managingBrokerName: managingBrokerName,
        managingBrokerPhone: managingBrokerPhone,
        managingBrokerEmail: managingBrokerEmail,
      );
      await dataService.saveUserProfile(profile);
      // Set directly — profileLoaderProvider raced ahead before the save
      // completed and got null. The notifier is provider-scoped so this is
      // safe after widget disposal.
      profileNotifier.state = profile;
      AnalyticsService.signUp(state: state);
      // A new agent sees how Threshold works, as after Google/Apple setup.
      router.go('/welcome?first=1');
    } on Exception catch (e) {
      debugPrint('signup _submit error: $e');
      if (mounted) setState(() => _error = _friendlyError(e.toString()));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        leading:
            _step == 1
                ? IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () {
                    setState(() {
                      _step = 0;
                      _error = null;
                    });
                    _pageController.animateToPage(
                      0,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                    );
                  },
                )
                : null,
        title: Text(_step == 0 ? 'Create account' : 'Your brokerage'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: (_step + 1) / 2,
            backgroundColor: cs.surfaceContainerHighest,
            color: cs.primary,
          ),
        ),
      ),
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          InfoStep(
            nameCtrl: _nameCtrl,
            emailCtrl: _emailCtrl,
            passwordCtrl: _passwordCtrl,
            obscure: _obscure,
            next: _next,
            obscureCallback: () => setState(() => _obscure = !_obscure),
          ),
          BrokerageStep(
            brokerageNameCtrl: _brokerageNameCtrl,
            brokerageAddressCtrl: _brokerageAddressCtrl,
            brokerageCityStateZipCtrl: _brokerageCityStateZipCtrl,
            agentPhoneCtrl: _agentPhoneCtrl,
            state: _state,
            isMultiPersonFirm: _isMultiPersonFirm,
            isBuyerAgency: _isBuyerAgency,
            stateCallback: (val) => setState(() => _state = val),
            multiPersonFirmCallback:
                (val) => setState(() => _isMultiPersonFirm = val),
            buyerAgencyCallback: (val) => setState(() => _isBuyerAgency = val),
            agentLicenseCtrl: _agentLicenseCtrl,
            brokerageLicenseCtrl: _brokerageLicenseCtrl,
            managingBrokerNameCtrl: _managingBrokerNameCtrl,
            managingBrokerPhoneCtrl: _managingBrokerPhoneCtrl,
            managingBrokerEmailCtrl: _managingBrokerEmailCtrl,
          ),
        ],
      ),

      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + keyboard),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: cs.error),
                  textAlign: TextAlign.center,
                ),
              ),
            FilledButton(
              onPressed: _loading ? null : _next,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child:
                  _loading
                      ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : Text(_step == 0 ? 'Next' : 'Create account'),
            ),
            if (_step == 0) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => context.go('/login'),
                child: const Text('Already have an account? Log in'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _friendlyError(String raw) {
    if (raw.contains('email-already-in-use')) {
      return 'An account with that email already exists.';
    }
    if (raw.contains('weak-password')) {
      return 'Password is too weak. Use at least 6 characters.';
    }
    return 'Sign-up failed. Please try again.';
  }
}

class _UnsupportedStateSheet extends StatelessWidget {
  const _UnsupportedStateSheet({required this.state});
  final String state;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Bring your $state form',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Text(
            "Threshold doesn't have a built-in $state form, and you don't "
            'need one. Scan or upload the buyer agreement you already use. '
            'Threshold finds every field, and your buyers sign it on your '
            'phone.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Tap + or "My forms" on the home screen to add it.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: cs.primary,
            ),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }
}
