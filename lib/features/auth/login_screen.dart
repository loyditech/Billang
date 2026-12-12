import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';

import 'onboarding.dart' show SignUpScreen;
import 'reset_password_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.client,
    this.initialEmail,
    this.onSignUp,
    this.onForgotPassword,
    this.onGoogleSignIn,
  });

  final SupabaseClient? client;
  final String? initialEmail;
  final VoidCallback? onSignUp;
  final VoidCallback? onForgotPassword;
  final Future<void> Function()? onGoogleSignIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

  late final _email = TextEditingController(text: widget.initialEmail);

  final _password = TextEditingController();

  bool _hidden = true;
  bool _busy = false;

  static const _inputColor = Color(0xFFFFFDFA);

  static const _bodyStyle = TextStyle(
    fontFamily: 'Inter',
    color: BillangColors.ink,
  );

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy) return;

    if (!_formKey.currentState!.validate()) return;

    final client = widget.client;

    if (client == null) {
      showBillangNotice(context, 'Connect Billang to Supabase to continue.');
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() => _busy = true);

    try {
      final result = await client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );

      if (!mounted) return;

      if (result.session != null) {
        _password.clear();

        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        showBillangNotice(
          context,
          'Unable to start your session. Please try again.',
        );
      }
    } on AuthException catch (error) {
      if (!mounted) return;

      showBillangNotice(context, error.message);
    } catch (_) {
      if (!mounted) return;

      showBillangNotice(context, 'Could not connect. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _googleSignIn() async {
    if (_busy) return;

    final client = widget.client;

    if (client == null) {
      showBillangNotice(context, 'Connect Billang to Supabase to continue.');
      return;
    }

    setState(() => _busy = true);

    try {
      final action = widget.onGoogleSignIn;

      if (action != null) {
        await action();
      } else {
        await client.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: (kIsWeb
              ? Uri.base.resolve('/').toString()
              : 'billang://auth-callback'),
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        showBillangNotice(context, error.message);
      }
    } catch (_) {
      if (mounted) {
        showBillangNotice(context, 'Could not continue with Google.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  InputDecoration _decoration({required String hint, Widget? suffixIcon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: _bodyStyle.copyWith(fontSize: 14, color: BillangColors.muted),
      filled: true,
      fillColor: _inputColor,
      isDense: true,
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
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

  Widget _backButton() {
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 38,
        height: 38,
        child: OutlinedButton(
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            backgroundColor: _inputColor,
            foregroundColor: BillangColors.ink,
            side: const BorderSide(color: BillangColors.ink, width: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
          child: const Icon(Icons.arrow_back_rounded, size: 20),
        ),
      ),
    );
  }

  Widget _heading() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Welcome back',
          style: TextStyle(
            fontFamily: 'Georgia',
            fontSize: 30,
            fontWeight: FontWeight.w700,
            color: BillangColors.ink,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          'Balik tayo sa bills at hatian mo.',
          style: _bodyStyle.copyWith(fontSize: 14, color: BillangColors.muted),
        ),
      ],
    );
  }

  Widget _emailField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Email address'),
        TextFormField(
          controller: _email,
          enabled: !_busy,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          style: _bodyStyle.copyWith(fontSize: 15),
          decoration: _decoration(hint: 'name@email.com'),
          validator: (value) {
            final email = value?.trim() ?? '';

            if (email.isEmpty) {
              return 'Enter your email address.';
            }

            if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
              return 'Enter a valid email address.';
            }

            return null;
          },
        ),
      ],
    );
  }

  Widget _passwordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Password'),
        TextFormField(
          controller: _password,
          enabled: !_busy,
          obscureText: _hidden,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.password],
          style: _bodyStyle.copyWith(fontSize: 15),
          decoration: _decoration(
            hint: 'Enter your password',
            suffixIcon: IconButton(
              tooltip: _hidden ? 'Show password' : 'Hide password',
              onPressed: () {
                setState(() => _hidden = !_hidden);
              },
              icon: Icon(
                _hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 19,
                color: BillangColors.muted,
              ),
            ),
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Enter your password.';
            }

            return null;
          },
          onFieldSubmitted: (_) => _login(),
        ),
      ],
    );
  }

  Widget _forgotPassword() {
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton(
        onPressed: _busy
            ? null
            : () {
                final action = widget.onForgotPassword;

                if (action != null) {
                  action();
                } else {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ResetPasswordScreen(
                        client: widget.client,
                        initialEmail: _email.text.trim(),
                      ),
                    ),
                  );
                }
              },
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 8),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(
          'Forgot password?',
          style: _bodyStyle.copyWith(
            fontSize: 13,
            color: BillangColors.teal,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _loginButton() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: _busy ? null : _login,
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
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Text(
                'Log in',
                style: _bodyStyle.copyWith(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }

  Widget _divider() {
    return Row(
      children: [
        const Expanded(
          child: Divider(color: Color(0xFFD5C8B6), thickness: 1.5),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Text(
            'or',
            style: _bodyStyle.copyWith(
              fontSize: 13,
              color: BillangColors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Expanded(
          child: Divider(color: Color(0xFFD5C8B6), thickness: 1.5),
        ),
      ],
    );
  }

  Widget _socialButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: OutlinedButton(
        onPressed: _busy ? null : onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: _inputColor,
          foregroundColor: BillangColors.ink,
          side: const BorderSide(color: BillangColors.ink, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          label,
          style: _bodyStyle.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _footer() {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          "Don't have an account? ",
          style: _bodyStyle.copyWith(fontSize: 13, color: BillangColors.muted),
        ),
        GestureDetector(
          onTap: _busy
              ? null
              : () {
                  final action = widget.onSignUp;

                  if (action != null) {
                    action();
                  } else {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute<void>(
                        builder: (_) => SignUpScreen(client: widget.client),
                      ),
                    );
                  }
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Sign up',
              style: _bodyStyle.copyWith(
                fontSize: 13,
                color: BillangColors.teal,
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.underline,
                decorationColor: BillangColors.teal,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BillangColors.cream,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 36)
                      .clamp(0.0, double.infinity)
                      .toDouble(),
                ),
                child: IntrinsicHeight(
                  child: AutofillGroup(
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _backButton(),
                          const SizedBox(height: 18),
                          _heading(),
                          const SizedBox(height: 26),
                          _emailField(),
                          const SizedBox(height: 15),
                          _passwordField(),
                          _forgotPassword(),
                          const SizedBox(height: 10),
                          _loginButton(),
                          const SizedBox(height: 20),
                          _divider(),
                          const SizedBox(height: 20),
                          _socialButton(
                            label: 'Continue with Google',
                            onPressed: _googleSignIn,
                          ),
                          const SizedBox(height: 30),
                          const Spacer(),
                          _footer(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
