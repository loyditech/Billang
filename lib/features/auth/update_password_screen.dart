import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';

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

  static const _inputColor = Color(0xFFFFFDFA);

  static const _bodyStyle = TextStyle(
    fontFamily: 'Inter',
    color: BillangColors.ink,
  );

  @override
  void dispose() {
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    if (_busy) return;

    if (!_updated && !_formKey.currentState!.validate()) {
      return;
    }

    if (!_updated && widget.client.auth.currentSession == null) {
      showBillangNotice(
        context,
        'Your recovery session has expired. '
        'Please request a new reset link.',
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
        'Password updated successfully. '
        'Please log in with your new password.',
      );

      await widget.client.auth.signOut(scope: SignOutScope.local);

      if (!mounted) return;

      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (error) {
      if (!mounted) return;

      showBillangNotice(
        context,
        _updated
            ? 'Password updated. Please try '
                  'returning to Login again.'
            : error.message,
      );
    } catch (_) {
      if (!mounted) return;

      showBillangNotice(
        context,
        _updated
            ? 'Password updated, but could not '
                  'sign out. Please try again.'
            : 'Could not update your password. '
                  'Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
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
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _keyIllustration() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: BillangColors.mint,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: BillangColors.ink, width: 1.8),
        ),
        child: const Center(
          child: Icon(
            Icons.lock_reset_rounded,
            size: 34,
            color: BillangColors.teal,
          ),
        ),
      ),
    );
  }

  Widget _heading() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Create a new password',
          style: TextStyle(
            fontFamily: 'Georgia',
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: BillangColors.ink,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Gumawa ng bagong password para '
          'makabalik sa Billang.',
          style: _bodyStyle.copyWith(
            fontSize: 14,
            height: 1.45,
            color: BillangColors.muted,
          ),
        ),
      ],
    );
  }

  InputDecoration _decoration({
    required String hint,
    required bool hidden,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: _bodyStyle.copyWith(fontSize: 14, color: BillangColors.muted),
      filled: true,
      fillColor: _inputColor,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
      suffixIcon: IconButton(
        tooltip: hidden ? 'Show password' : 'Hide password',
        onPressed: onToggle,
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          color: BillangColors.muted,
          size: 19,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: BillangColors.ink, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: BillangColors.teal, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.red, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.red, width: 2),
      ),
      errorMaxLines: 2,
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        text,
        style: _bodyStyle.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _passwordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('New password'),
        TextFormField(
          controller: _password,
          enabled: !_busy,
          obscureText: _hidden,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
          style: _bodyStyle.copyWith(fontSize: 15),
          decoration: _decoration(
            hint: 'Enter new password',
            hidden: _hidden,
            onToggle: () {
              setState(() => _hidden = !_hidden);
            },
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Enter your new password.';
            }

            if (value.length < 8) {
              return 'Use at least 8 characters.';
            }

            return null;
          },
        ),
      ],
    );
  }

  Widget _confirmPasswordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Confirm new password'),
        TextFormField(
          controller: _confirmPassword,
          enabled: !_busy,
          obscureText: _confirmHidden,
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.done,
          style: _bodyStyle.copyWith(fontSize: 15),
          decoration: _decoration(
            hint: 'Re-enter your password',
            hidden: _confirmHidden,
            onToggle: () {
              setState(() {
                _confirmHidden = !_confirmHidden;
              });
            },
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
          onFieldSubmitted: (_) => _updatePassword(),
        ),
      ],
    );
  }

  Widget _passwordTip() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: BillangColors.mint,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: BillangColors.ink, width: 1.4),
      ),
      child: Text.rich(
        TextSpan(
          style: _bodyStyle.copyWith(fontSize: 12, height: 1.5),
          children: const [
            TextSpan(
              text: 'Tip: ',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            TextSpan(
              text:
                  'Use at least 8 characters and '
                  'choose a password you do not '
                  'use for other accounts.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _updateButton() {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: FilledButton(
        onPressed: _busy ? null : _updatePassword,
        style: FilledButton.styleFrom(
          backgroundColor: BillangColors.teal,
          foregroundColor: Colors.white,
          elevation: 0,
          side: const BorderSide(color: BillangColors.ink, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: _busy
            ? const SizedBox(
                width: 21,
                height: 21,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Text(
                _updated ? 'Return to Log in' : 'Update password',
                style: _bodyStyle.copyWith(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: BillangColors.cream,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 30, 22, 18),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 48)
                        .clamp(0.0, double.infinity)
                        .toDouble(),
                  ),
                  child: IntrinsicHeight(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _keyIllustration(),
                          const SizedBox(height: 20),
                          _heading(),
                          const SizedBox(height: 26),
                          if (!_updated) ...[
                            _passwordField(),
                            const SizedBox(height: 16),
                            _confirmPasswordField(),
                            const SizedBox(height: 20),
                          ] else ...[
                            const Text(
                              'Your password has been '
                              'successfully updated.',
                              style: TextStyle(
                                color: BillangColors.teal,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                          _updateButton(),
                          const SizedBox(height: 16),
                          if (!_updated) _passwordTip(),
                          const SizedBox(height: 30),
                          const Spacer(),
                          if (!_updated)
                            TextButton(
                              onPressed: _busy ? null : _cancelRecovery,
                              child: Text(
                                'Cancel and return to Log in',
                                style: _bodyStyle.copyWith(
                                  fontSize: 13,
                                  color: BillangColors.teal,
                                  fontWeight: FontWeight.w700,
                                  decoration: TextDecoration.underline,
                                  decorationColor: BillangColors.teal,
                                ),
                              ),
                            ),
                          Text(
                            'Keep your Billang account secure.',
                            textAlign: TextAlign.center,
                            style: _bodyStyle.copyWith(
                              fontSize: 12,
                              color: BillangColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
