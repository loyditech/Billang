import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import 'onboarding.dart' show PrimaryButton, SignUpScreen;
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

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy || !_formKey.currentState!.validate()) return;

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
      if (mounted) showBillangNotice(context, error.message);
    } catch (_) {
      if (mounted) {
        showBillangNotice(context, 'Could not connect. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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
          redirectTo: kIsWeb
              ? Uri.base.resolve('/').toString()
              : 'billang://auth-callback',
        );
      }
    } on AuthException catch (error) {
      if (mounted) showBillangNotice(context, error.message);
    } catch (_) {
      if (mounted) {
        showBillangNotice(context, 'Could not continue with Google.');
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
    return Scaffold(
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
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: IconButton(
                                tooltip: 'Back',
                                onPressed: _busy
                                    ? null
                                    : () => Navigator.of(context).maybePop(),
                                icon: const Icon(Icons.arrow_back, size: 22),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Welcome back.',
                              style: TextStyle(
                                fontSize: 32,
                                fontFamily: 'Baloo 2',
                                height: 1.12,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.7,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Balik tayo sa bills at hatian mo.',
                              style: TextStyle(fontSize: 13, height: 1.5),
                            ),
                            const SizedBox(height: 28),
                            _label('Email'),
                            TextFormField(
                              controller: _email,
                              enabled: !_busy,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                hintText: 'dan.reyes@email.com',
                              ),
                              validator: (value) =>
                                  RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                      .hasMatch(value?.trim() ?? '')
                                  ? null
                                  : 'Enter a valid email address.',
                            ),
                            const SizedBox(height: 18),
                            _label('Password'),
                            TextFormField(
                              controller: _password,
                              enabled: !_busy,
                              obscureText: _hidden,
                              enableSuggestions: false,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.password],
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _login(),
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
                              validator: (value) =>
                                  (value == null || value.isEmpty)
                                  ? 'Enter your password.'
                                  : null,
                            ),
                            const SizedBox(height: 8),
                            Align(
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
                                              builder: (_) =>
                                                  ResetPasswordScreen(
                                                    client: widget.client,
                                                    initialEmail: _email.text
                                                        .trim(),
                                                  ),
                                            ),
                                          );
                                        }
                                      },
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text(
                                  'Forgot password?',
                                  style: TextStyle(
                                    color: BillangColors.teal,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            PrimaryButton(
                              onPressed: _busy ? null : _login,
                              title: _busy ? 'Please wait…' : 'Log in',
                            ),
                            const SizedBox(height: 14),
                            const Row(
                              children: [
                                Expanded(
                                  child: Divider(
                                    color: BillangColors.borderSoft,
                                    thickness: 1.5,
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 16),
                                  child: Text(
                                    'or',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: BillangColors.muted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(
                                    color: BillangColors.borderSoft,
                                    thickness: 1.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: OutlinedButton(
                                onPressed: _busy ? null : _googleSignIn,
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFFDFA),
                                  foregroundColor: BillangColors.ink,
                                  side: const BorderSide(
                                    color: BillangColors.ink,
                                    width: 2,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CustomPaint(
                                        painter: _GoogleLogoPainter(),
                                      ),
                                    ),
                                    SizedBox(width: 10),
                                    Text('Continue with Google'),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text(
                                  "Don't have an account?",
                                  style: TextStyle(fontSize: 12),
                                ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () {
                                          final action = widget.onSignUp;
                                          if (action != null) {
                                            action();
                                          } else {
                                            Navigator.of(context)
                                                .pushReplacement(
                                                  MaterialPageRoute<void>(
                                                    builder: (_) =>
                                                        SignUpScreen(
                                                          client: widget.client,
                                                        ),
                                                  ),
                                                );
                                          }
                                        },
                                  child: const Text(
                                    'Create account',
                                    style: TextStyle(color: BillangColors.teal),
                                  ),
                                ),
                              ],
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

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);

    // Blue (right bar + lower right arc)
    final blue = Paint()..color = const Color(0xFF4285F4);
    final bluePath = Path()
      ..moveTo(23.49, 12.27)
      ..cubicTo(23.49, 11.48, 23.42, 10.73, 23.30, 10.0)
      ..lineTo(12.0, 10.0)
      ..lineTo(12.0, 14.51)
      ..lineTo(18.47, 14.51)
      ..cubicTo(18.18, 15.99, 17.33, 17.24, 16.07, 18.09)
      ..lineTo(16.07, 21.09)
      ..lineTo(19.93, 21.09)
      ..cubicTo(22.19, 19.0, 23.49, 15.92, 23.49, 12.27)
      ..close();
    canvas.drawPath(bluePath, blue);

    // Green (bottom arc)
    final green = Paint()..color = const Color(0xFF34A853);
    final greenPath = Path()
      ..moveTo(12.0, 24.0)
      ..cubicTo(15.24, 24.0, 17.95, 22.92, 19.93, 21.09)
      ..lineTo(16.07, 18.09)
      ..cubicTo(14.99, 18.81, 13.62, 19.25, 12.0, 19.25)
      ..cubicTo(8.87, 19.25, 6.22, 17.14, 5.27, 14.29)
      ..lineTo(1.29, 14.29)
      ..lineTo(1.29, 17.38)
      ..cubicTo(3.26, 21.30, 7.31, 24.0, 12.0, 24.0)
      ..close();
    canvas.drawPath(greenPath, green);

    // Yellow (left arc)
    final yellow = Paint()..color = const Color(0xFFFBBC05);
    final yellowPath = Path()
      ..moveTo(5.27, 14.29)
      ..cubicTo(5.02, 13.57, 4.89, 12.80, 4.89, 12.0)
      ..cubicTo(4.89, 11.20, 5.03, 10.43, 5.27, 9.71)
      ..lineTo(5.27, 6.62)
      ..lineTo(1.29, 6.62)
      ..cubicTo(0.47, 8.24, 0.0, 10.06, 0.0, 12.0)
      ..cubicTo(0.0, 13.94, 0.47, 15.76, 1.29, 17.38)
      ..lineTo(5.27, 14.29)
      ..close();
    canvas.drawPath(yellowPath, yellow);

    // Red (top arc)
    final red = Paint()..color = const Color(0xFFEA4335);
    final redPath = Path()
      ..moveTo(12.0, 4.75)
      ..cubicTo(13.77, 4.75, 15.35, 5.36, 16.60, 6.55)
      ..lineTo(20.02, 3.13)
      ..cubicTo(17.95, 1.19, 15.24, 0.0, 12.0, 0.0)
      ..cubicTo(7.31, 0.0, 3.26, 2.70, 1.29, 6.62)
      ..lineTo(5.27, 9.71)
      ..cubicTo(6.22, 6.86, 8.87, 4.75, 12.0, 4.75)
      ..close();
    canvas.drawPath(redPath, red);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GoogleLogoPainter oldDelegate) => false;
}
