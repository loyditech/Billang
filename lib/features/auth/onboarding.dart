import 'dart:ui' as ui;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

const cream = Color(0xFFFBF5E9);
const teal = Color(0xFF117C76);
const ink = Color(0xFF321C17);

void notice(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

/// Billie artwork from the user-supplied character sheet. Cropping is performed
/// at render time so the original artwork remains unchanged in the repository.
class BillieArtwork extends StatefulWidget {
  const BillieArtwork({this.small = false, super.key});
  final bool small;
  @override
  State<BillieArtwork> createState() => _BillieArtworkState();
}

class _BillieArtworkState extends State<BillieArtwork> {
  ui.Image? image;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final bytes = await rootBundle.load(
      'assets/images/billie_character_sheet.png',
    );
    final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    setState(() => image = frame.image);
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Billie waving hello',
    child: Padding(
      padding: EdgeInsets.all(widget.small ? 0 : 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.small ? 22 : 32),
        child: CustomPaint(
          painter: _Artwork(image),
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
}

class _Artwork extends CustomPainter {
  _Artwork(this.image);
  final ui.Image? image;
  @override
  void paint(Canvas canvas, Size size) {
    if (image == null) return;
    final source = image!;
    final crop = Rect.fromLTWH(0, 0, source.width / 2, source.height * 0.475);
    final fitted = applyBoxFit(BoxFit.contain, crop.size, size);
    canvas.drawColor(Colors.white, BlendMode.srcOver);
    canvas.drawImageRect(
      source,
      crop,
      Alignment.center.inscribe(fitted.destination, Offset.zero & size),
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(_Artwork oldDelegate) => image != oldDelegate.image;
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    required this.onPressed,
    this.title = 'Create account',
    super.key,
  });
  final VoidCallback? onPressed;
  final String title;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 56,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: teal,
        foregroundColor: Colors.white,
        side: const BorderSide(color: ink, width: 2),
        elevation: 2,
        shadowColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      child: Text(title),
    ),
  );
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({this.client, super.key});
  final SupabaseClient? client;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: bounds.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: const BoxDecoration(
                          color: teal,
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(40),
                          ),
                        ),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                26,
                                24,
                                12,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFBE24),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: ink),
                                    ),
                                    child: const Icon(
                                      Icons.receipt_long_outlined,
                                      color: ink,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  const Text(
                                    'Billang',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 25,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const AspectRatio(
                              aspectRatio: 225 / 220,
                              child: BillieArtwork(),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Bilang ang bawat\npiso.',
                              style: TextStyle(
                                fontSize: 31,
                                height: 1.08,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.8,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Split dorm bills fairly, see who has paid, and know when the landlord has been paid.',
                              style: TextStyle(fontSize: 14, height: 1.5),
                            ),
                            const SizedBox(height: 18),
                            PrimaryButton(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => SignUpScreen(client: client),
                                ),
                              ),
                            ),
                            Center(
                              child: TextButton(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SignUpScreen(
                                      client: client,
                                      login: true,
                                    ),
                                  ),
                                ),
                                child: const Text(
                                  'I already have an account',
                                  style: TextStyle(
                                    color: teal,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(28, 12, 28, 24),
                        child: Text(
                          "Your landlord doesn't need an account. Keep using your group chat.",
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, height: 1.5),
                        ),
                      ),
                    ],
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

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({
    this.client,
    this.login = false,
    this.confirmationEmail,
    super.key,
  });
  final String? confirmationEmail;
  final SupabaseClient? client;
  final bool login;
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  late final email = TextEditingController(text: widget.confirmationEmail);
  final password = TextEditingController();
  bool hidden = true;
  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  bool busy = false;
  SupabaseClient? get client => widget.client;
  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    final backend = client;
    if (backend == null) {
      notice(context, 'Connect Billang to Supabase to continue.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      final address = email.text.trim();
      final result = widget.login
          ? await backend.auth.signInWithPassword(
              email: address,
              password: password.text,
            )
          : await backend.auth.signUp(
              email: address,
              password: password.text,
              data: {'display_name': name.text.trim()},
            );
      if (!mounted) return;
      password.clear();
      if (result.session != null) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => SignUpScreen(
              client: backend,
              login: true,
              confirmationEmail: address,
            ),
          ),
        );
      }
    } on AuthException catch (error) {
      if (mounted) notice(context, error.message);
    } catch (_) {
      if (mounted) notice(context, 'Could not connect. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: LayoutBuilder(
            builder: (context, bounds) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: bounds.maxHeight),
                child: IntrinsicHeight(
                  child: Form(
                    key: form,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: IconButton(
                              tooltip: 'Back',
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.arrow_back, size: 22),
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (!widget.login) ...[
                            const LinearProgressIndicator(
                              value: 0.5,
                              color: teal,
                            ),
                            const SizedBox(height: 8),
                            const Text('First Step · Account'),
                            const SizedBox(height: 16),
                          ],
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.login
                                          ? 'Welcome back.'
                                          : 'Gawa tayo ng\naccount.',
                                      style: TextStyle(
                                        fontSize: 29,
                                        height: 1.12,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -0.7,
                                      ),
                                    ),
                                    SizedBox(height: 12),
                                    Text(
                                      'One sign-in for all your dorm bills.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        height: 1.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(width: 12),
                              SizedBox(
                                width: 94,
                                height: 96,
                                child: BillieArtwork(small: true),
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          if (!widget.login) label('Display name'),
                          if (!widget.login)
                            TextFormField(
                              controller: name,
                              autofillHints: const [AutofillHints.nickname],
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                hintText: 'Dan Reyes',
                                helperText:
                                    'Your roommates will see this name.',
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? 'Enter your display name.'
                                  : null,
                            ),
                          const SizedBox(height: 18),
                          if (widget.confirmationEmail != null) ...[
                            Text(
                              'Check ${widget.confirmationEmail} for the verification link. '
                              'After confirming, return here and log in.',
                            ),
                            const SizedBox(height: 16),
                          ],
                          label('Email'),
                          TextFormField(
                            controller: email,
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
                          label('Password'),
                          TextFormField(
                            controller: password,
                            obscureText: hidden,
                            enableSuggestions: false,
                            autocorrect: false,
                            autofillHints: widget.login
                                ? const [AutofillHints.password]
                                : const [AutofillHints.newPassword],
                            textInputAction: TextInputAction.done,
                            onChanged: (_) => setState(() {}),
                            onFieldSubmitted: (_) => submit(),
                            decoration: InputDecoration(
                              suffixIcon: IconButton(
                                tooltip: hidden
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () =>
                                    setState(() => hidden = !hidden),
                                icon: Icon(
                                  hidden
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 20,
                                ),
                              ),
                            ),
                            validator: (value) =>
                                (value?.length ?? 0) >= (widget.login ? 1 : 8)
                                ? null
                                : 'Use at least 8 characters.',
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                password.text.length >= 8
                                    ? Icons.check
                                    : Icons.info_outline,
                                size: 14,
                                color: teal,
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'At least 8 characters',
                                style: TextStyle(fontSize: 11, color: teal),
                              ),
                            ],
                          ),
                          const SizedBox(height: 36),
                          const Spacer(),
                          PrimaryButton(
                            onPressed: busy ? null : submit,
                            title: busy
                                ? 'Please wait…'
                                : widget.login
                                ? 'Log in'
                                : 'Create account',
                          ),
                          if (!widget.login)
                            Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text(
                                  'Already have an account?',
                                  style: TextStyle(fontSize: 12),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => SignUpScreen(
                                        client: client,
                                        login: true,
                                      ),
                                    ),
                                  ),
                                  child: const Text(
                                    'Log in',
                                    style: TextStyle(
                                      color: teal,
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
    ),
  );
}
