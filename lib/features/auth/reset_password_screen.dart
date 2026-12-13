import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';
import 'onboarding.dart' show PrimaryButton;

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    super.key,
    this.client,
    this.initialEmail,
    this.redirectTo,
  });

  final SupabaseClient? client;
  final String? initialEmail;
  final String? redirectTo;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);

  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _sendResetLink() async {
    if (_busy || !_formKey.currentState!.validate()) return;

    final client = widget.client;
    if (client == null) {
      showBillangNotice(context, 'Connect Billang to Supabase to continue.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _sent = false;
    });

    try {
      await client.auth.resetPasswordForEmail(
        _email.text.trim(),
        redirectTo:
            widget.redirectTo ??
            (kIsWeb
                ? Uri.base.resolve('/').toString()
                : 'billang://auth-callback'),
      );

      if (!mounted) return;
      setState(() => _sent = true);
      showBillangNotice(
        context,
        'If an account exists for this email, '
        'you will receive a password reset link.',
      );
    } on AuthException catch (error) {
      if (mounted) showBillangNotice(context, error.message);
    } catch (_) {
      if (mounted) {
        showBillangNotice(
          context,
          'Could not send the reset link. Please try again.',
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
                            'Reset your password.',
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
                            'Ilagay ang email mo at magpapadala kami ng reset link.',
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
                            textInputAction: TextInputAction.done,
                            decoration: const InputDecoration(
                              hintText: 'dan.reyes@email.com',
                            ),
                            validator: (value) =>
                                RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                    .hasMatch(value?.trim() ?? '')
                                ? null
                                : 'Enter a valid email address.',
                            onChanged: (_) {
                              if (_sent) setState(() => _sent = false);
                            },
                            onFieldSubmitted: (_) => _sendResetLink(),
                          ),
                          const SizedBox(height: 18),
                          if (_sent) ...[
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
                              child: const Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.mark_email_read_outlined,
                                    color: BillangColors.teal,
                                    size: 22,
                                  ),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Check your email',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        SizedBox(height: 4),
                                        Text(
                                          'If an account exists for this email, you will receive instructions to reset your password.',
                                          style: TextStyle(
                                            fontSize: 12,
                                            height: 1.45,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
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
                                style: TextStyle(fontSize: 12, height: 1.45),
                                children: [
                                  TextSpan(
                                    text: 'Tip: ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  TextSpan(
                                    text: "Check your spam or promotions folder if the link doesn't arrive within 2 minutes.",
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          PrimaryButton(
                            onPressed: _busy ? null : _sendResetLink,
                            title: _busy
                                ? 'Please wait…'
                                : _sent
                                ? 'Resend reset link'
                                : 'Send reset link',
                          ),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                'Remembered it?',
                                style: TextStyle(fontSize: 12),
                              ),
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => Navigator.of(context).maybePop(),
                                child: const Text(
                                  'Log in',
                                  style: TextStyle(
                                    color: BillangColors.teal,
                                    decoration: TextDecoration.underline,
                                    fontWeight: FontWeight.w700,
                                  ),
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
    );
  }
}
