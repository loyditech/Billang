import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_helpers.dart';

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

  static const _inputColor = Color(0xFFFFFDFA);

  static const _bodyStyle = TextStyle(
    fontFamily: 'Inter',
    color: BillangColors.ink,
  );

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _sendResetLink() async {
    if (_busy) return;

    if (!_formKey.currentState!.validate()) return;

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
      if (!mounted) return;

      showBillangNotice(context, error.message);
    } catch (_) {
      if (!mounted) return;

      showBillangNotice(
        context,
        'Could not send the reset link. '
        'Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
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
          child: SizedBox(
            width: 36,
            height: 36,
            child: CustomPaint(painter: _ResetKeyPainter()),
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
          'Reset your password',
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
          'Ilagay ang email mo at magpapadala '
          'kami ng reset link.',
          style: _bodyStyle.copyWith(
            fontSize: 14,
            height: 1.45,
            color: BillangColors.muted,
          ),
        ),
      ],
    );
  }

  InputDecoration _inputDecoration() {
    return InputDecoration(
      hintText: 'name@email.com',
      hintStyle: _bodyStyle.copyWith(fontSize: 14, color: BillangColors.muted),
      filled: true,
      fillColor: _inputColor,
      isDense: true,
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

  Widget _emailField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Text(
            'Email address',
            style: _bodyStyle.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        TextFormField(
          controller: _email,
          enabled: !_busy,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          autocorrect: false,
          style: _bodyStyle.copyWith(fontSize: 15),
          decoration: _inputDecoration(),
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
          onChanged: (_) {
            if (_sent) {
              setState(() => _sent = false);
            }
          },
          onFieldSubmitted: (_) => _sendResetLink(),
        ),
      ],
    );
  }

  Widget _sendButton() {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: FilledButton(
        onPressed: _busy ? null : _sendResetLink,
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
                _sent ? 'Resend reset link' : 'Send reset link',
                style: _bodyStyle.copyWith(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }

  Widget _tipCard() {
    return Container(
      width: double.infinity,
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
                  'Check your spam or promotions '
                  'folder if the link doesn\'t arrive '
                  'within 2 minutes.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _confirmationCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: BillangColors.mint,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: BillangColors.teal, width: 1.4),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.mark_email_read_outlined,
            color: BillangColors.teal,
            size: 23,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Check your email',
                  style: _bodyStyle.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'If an account exists for this email, '
                  'you will receive instructions '
                  'to reset your password.',
                  style: _bodyStyle.copyWith(fontSize: 12, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Remembered it? ',
          style: _bodyStyle.copyWith(color: BillangColors.muted, fontSize: 13),
        ),
        GestureDetector(
          onTap: _busy ? null : () => Navigator.of(context).maybePop(),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Back to Log in',
              style: _bodyStyle.copyWith(
                color: BillangColors.teal,
                fontSize: 13,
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
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _backButton(),
                        const SizedBox(height: 18),
                        _keyIllustration(),
                        const SizedBox(height: 20),
                        _heading(),
                        const SizedBox(height: 26),
                        _emailField(),
                        const SizedBox(height: 18),
                        _sendButton(),
                        const SizedBox(height: 16),
                        if (_sent) ...[
                          _confirmationCard(),
                          const SizedBox(height: 12),
                        ],
                        _tipCard(),
                        const SizedBox(height: 30),
                        const Spacer(),
                        _footer(),
                      ],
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

class _ResetKeyPainter extends CustomPainter {
  const _ResetKeyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();

    canvas.scale(size.width / 40, size.height / 40);

    final fill = Paint()
      ..color = BillangColors.gold
      ..style = PaintingStyle.fill;

    final outline = Paint()
      ..color = BillangColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round;

    final key = Path()
      ..moveTo(18, 18)
      ..cubicTo(15, 12, 19, 5, 26, 5)
      ..cubicTo(32, 5, 36, 10, 36, 16)
      ..cubicTo(36, 23, 29, 27, 23, 24)
      ..lineTo(10, 37)
      ..lineTo(4, 37)
      ..lineTo(4, 31)
      ..lineTo(9, 26)
      ..lineTo(13, 26)
      ..lineTo(13, 22)
      ..close();

    canvas.drawPath(key, fill);
    canvas.drawPath(key, outline);

    final hole = Paint()..color = BillangColors.mint;

    canvas.drawCircle(const Offset(28, 13), 3.5, hole);

    canvas.drawCircle(const Offset(28, 13), 3.5, outline);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ResetKeyPainter oldDelegate) => false;
}
