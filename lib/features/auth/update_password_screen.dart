import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import 'onboarding.dart' show PrimaryButton;

class UpdatePasswordScreen extends StatefulWidget {
  const UpdatePasswordScreen({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<UpdatePasswordScreen> createState() => _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends State<UpdatePasswordScreen> {
  final _formKey = GlobalKey<FormState>();

  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();

  bool _hidden = true;
  bool _confirmHidden = true;
  bool _busy = false;
  bool _updated = false;

  @override
  void dispose() {
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    if (_busy) return;

    if (!_updated && !_formKey.currentState!.validate()) return;

    if (!_updated && widget.client.auth.currentSession == null) {
      showBillangNotice(
        context,
        'Your recovery session has expired. Please request a new reset link.',
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _busy = true);

    try {
      if (!_updated) {
        await widget.client.auth.updateUser(
          UserAttributes(password: _password.text),
        );
        if (!mounted) return;
        setState(() => _updated = true);
        _password.clear();
        _confirmPassword.clear();
      }

      if (!mounted) return;
      showBillangNotice(
        context,
        'Password updated successfully. Please log in with your new password.',
      );

      await widget.client.auth.signOut(scope: SignOutScope.local);
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (error) {
      if (!mounted) return;
      showBillangNotice(
        context,
        _updated
            ? 'Password updated. Please try returning to Login again.'
            : error.message,
      );
    } catch (_) {
      if (!mounted) return;
      showBillangNotice(
        context,
        _updated
            ? 'Password updated, but could not sign out. Please try again.'
            : 'Could not update your password. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRecovery() async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      await widget.client.auth.signOut(scope: SignOutScope.local);
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (_) {
      if (mounted) {
        showBillangNotice(
          context,
          'Could not cancel recovery. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: LayoutBuilder(
                builder: (context, bounds) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: bounds.maxHeight),
                    child: IntrinsicHeight(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 24),
                            const Text(
                              'Create a new password.',
                              style: TextStyle(
                                fontSize: 29,
                                height: 1.12,
                                fontFamily: 'Baloo 2',
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.7,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Gumawa ng bagong password para makabalik sa Billang.',
                              style: TextStyle(fontSize: 13, height: 1.5),
                            ),
                            const SizedBox(height: 28),
                            if (!_updated) ...[
                              _label('New password'),
                              TextFormField(
                                controller: _password,
                                enabled: !_busy,
                                obscureText: _hidden,
                                enableSuggestions: false,
                                autocorrect: false,
                                autofillHints: const [
                                  AutofillHints.newPassword,
                                ],
                                textInputAction: TextInputAction.next,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  hintText: '••••••••',
                                  hintStyle: const TextStyle(
                                    color: BillangColors.muted,
                                    letterSpacing: 2,
                                  ),
                                  suffixIcon: IconButton(
                                    tooltip: _hidden
                                        ? 'Show password'
                                        : 'Hide password',
                                    onPressed: () =>
                                        setState(() => _hidden = !_hidden),
                                    icon: Icon(
                                      _hidden
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      size: 20,
                                    ),
                                  ),
                                ),
                                validator: (value) => (value?.length ?? 0) >= 8
                                    ? null
                                    : 'Use at least 8 characters.',
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    _password.text.length >= 8
                                        ? Icons.check
                                        : Icons.info_outline,
                                    size: 14,
                                    color: BillangColors.teal,
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'At least 8 characters',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: BillangColors.teal,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              _label('Confirm new password'),
                              TextFormField(
                                controller: _confirmPassword,
                                enabled: !_busy,
                                obscureText: _confirmHidden,
                                enableSuggestions: false,
                                autocorrect: false,
                                autofillHints: const [
                                  AutofillHints.newPassword,
                                ],
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _updatePassword(),
                                decoration: InputDecoration(
                                  hintText: '••••••••',
                                  hintStyle: const TextStyle(
                                    color: BillangColors.muted,
                                    letterSpacing: 2,
                                  ),
                                  suffixIcon: IconButton(
                                    tooltip: _confirmHidden
                                        ? 'Show password'
                                        : 'Hide password',
                                    onPressed: () => setState(
                                      () => _confirmHidden = !_confirmHidden,
                                    ),
                                    icon: Icon(
                                      _confirmHidden
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                      size: 20,
                                    ),
                                  ),
                                ),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Confirm your new password.';
                                  }
                                  if (value != _password.text) {
                                    return 'Passwords do not match.';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 18),
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: BillangColors.mint,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: BillangColors.ink,
                                    width: 1.5,
                                  ),
                                ),
                                child: const Text.rich(
                                  TextSpan(
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.45,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: 'Tip: ',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      TextSpan(
                                        text: 'Choose a password you do not use for other accounts.',
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ] else ...[
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: BillangColors.mint,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: BillangColors.teal,
                                    width: 1.5,
                                  ),
                                ),
                                child: const Text(
                                  'Your password has been successfully updated.',
                                  style: TextStyle(
                                    color: BillangColors.teal,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 24),
                            PrimaryButton(
                              onPressed: _busy ? null : _updatePassword,
                              title: _busy
                                  ? 'Please wait…'
                                  : _updated
                                  ? 'Return to Log in'
                                  : 'Update password',
                            ),
                            if (!_updated)
                              Center(
                                child: TextButton(
                                  onPressed: _busy ? null : _cancelRecovery,
                                  child: const Text(
                                    'Cancel and return to Log in',
                                    style: TextStyle(
                                      color: BillangColors.teal,
                                      decoration: TextDecoration.underline,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
