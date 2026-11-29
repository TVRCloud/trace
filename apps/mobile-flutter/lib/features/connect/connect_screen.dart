import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api_error.dart';
import '../../core/api/review_api.dart';
import '../../core/home.dart';
import '../../core/private_files.dart';
import '../../core/providers.dart';
import '../../core/qr.dart';
import '../../core/realtime/realtime_service.dart';
import '../../shared/account_reset.dart';
import '../../shared/brand_mark.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/unsent_prompt.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// Test seam: how the Connect screen verifies a key before saving it.
typedef KeyVerifier = Future<String> Function(String baseUrl, String apiKey);

final keyVerifierProvider = Provider<KeyVerifier>(
  (ref) => (baseUrl, key) async {
    final s = await ReviewApi(auth: FixedAuth(baseUrl, key)).summary();
    return s.userName ?? '';
  },
);

/// First-run (and "Replace key") screen. The key is typed/scanned here,
/// verified with GET /api/integrations/summary, then handed to the native
/// side and dropped from Dart memory.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key, this.replacing = false});
  final bool replacing;

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

enum _Phase { editing, verifying, connected }

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _url = TextEditingController();
  final _key = TextEditingController();
  final _form = GlobalKey<FormState>();
  _Phase _phase = _Phase.editing;
  String? _error;
  String? _connectedAs;
  bool _obscure = true;
  int _shake = 0;

  @override
  void initState() {
    super.initState();
    if (widget.replacing) {
      ref.read(captureNativeProvider).credentialStatus().then((s) {
        if (mounted && s.serverUrl != null && _url.text.isEmpty) _url.text = s.serverUrl!;
      }).ignore();
    }
  }

  @override
  void dispose() {
    _url.dispose();
    _key.clear();
    _key.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final raw = await context.push<String>('/connect/scan');
    if (!mounted || raw == null) return;
    final p = parseConnectQr(raw);
    if (p == null) {
      setState(() => _error = "That QR code isn't an Expense Tracker API key.");
      return;
    }
    setState(() {
      _key.text = p.key;
      if (p.url != null) _url.text = p.url!;
      _error = null;
    });
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final p = parseConnectQr(data?.text);
    setState(() {
      if (p != null) {
        _key.text = p.key;
        if (p.url != null) _url.text = p.url!;
        _error = null;
      } else {
        _error = "The clipboard doesn't contain an API key.";
      }
    });
  }

  Future<void> _connect() async {
    if (!(_form.currentState?.validate() ?? false)) {
      Haptics.warn();
      setState(() => _shake++);
      return;
    }
    final url = normalizeServerUrl(_url.text);
    final key = _key.text.trim();
    // Taken now: the clean-up after the key is stored must not depend on this screen still being there.
    final container = ProviderScope.containerOf(context);
    setState(() {
      _phase = _Phase.verifying;
      _error = null;
    });
    try {
      final name = await ref.read(keyVerifierProvider)(url, key);
      final native = ref.read(captureNativeProvider);
      if (widget.replacing) {
        // A different server never receives captures meant for the old one,
        // so they would be dropped: let the person send or discard first.
        final current = (await native.credentialStatus()).serverUrl;
        if (current != null && !sameServer(current, url)) {
          if (!mounted) return;
          final go = await resolveUnsent(
            context,
            ref,
            title: 'Switch to a different server?',
            body: 'Captures not yet sent were meant for ${Uri.tryParse(current)?.host ?? 'the old server'} and are deleted from the phone.',
            action: 'Switch',
            onlyIfWaiting: true,
          );
          if (!go) {
            if (mounted) setState(() => _phase = _Phase.editing);
            return;
          }
        }
      }
      final homeCache = container.read(homeCacheProvider);
      await native.setCredentials(url, key);
      // Right away, before anything else is awaited: the old key header is cached in `authSourceProvider` and the
      // client is built on it, so every call from here on must be made with the new key.
      container.invalidate(authSourceProvider);
      container.invalidate(reviewApiProvider);
      // Still before any await: start the live connection again with the new key (the old stream must not keep
      // delivering the old account's events).
      container.read(realtimeServiceProvider).restart();
      _key.clear();
      // New server or account: drop the old home copy and everything else held about the old account before
      // anything loads, then remove the files made for sharing.
      await homeCache.clear();
      resetAccountData(container);
      if (mounted) {
        Haptics.success();
        setState(() {
          _phase = _Phase.connected;
          _connectedAs = name.isEmpty ? Uri.parse(url).host : name;
        });
      }
      // The file clean-up never holds the screen up (it can take a moment on a full cache folder).
      await container.read(privateFilesWiperProvider)();
    } on ApiException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _shake++;
        _phase = _Phase.editing;
        _error = e.userMessage;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _shake++;
        _phase = _Phase.editing;
        _error = e.message ?? "Couldn't save the key on this device.";
      });
    } on Object {
      // Anything else (a clean-up step that failed after the key was stored): never leave the screen on its
      // spinner. The live connection was already restarted with the new key before the first await.
      if (!mounted) return;
      Haptics.warn();
      setState(() {
        _shake++;
        _phase = _Phase.editing;
        _error = 'Something went wrong. Try again.';
      });
    }
  }

  void _continue() {
    ref.read(sessionProvider.notifier).set(true);
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final busy = _phase == _Phase.verifying;
    final connected = _phase == _Phase.connected;

    final primary = connected
        ? FilledButton(onPressed: _continue, child: const Text('Continue'))
        : FilledButton(
            onPressed: busy ? null : _connect,
            child: busy
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: AppSpace.m),
                      Flexible(child: Text('Checking key…', semanticsLabel: 'Checking key')),
                    ],
                  )
                : const Text('Connect'),
          );

    return Scaffold(
      appBar: AppBar(
        // First run: the heading below is the title; no duplicate in the bar.
        title: widget.replacing ? const Text('Replace key') : null,
        automaticallyImplyLeading: widget.replacing,
        leadingWidth: 68,
        leading: widget.replacing
            ? Center(
                child: RoundIconButton(
                  tooltip: 'Cancel',
                  icon: Icons.close_rounded,
                  onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
                ),
              )
            : null,
      ),
      body: Form(
        key: _form,
        child: PinnedActions(
          actions: [primary],
          body: ListView(
            padding: const EdgeInsets.fromLTRB(AppSpace.gutter, 0, AppSpace.gutter, AppSpace.l),
            children: [
              const SizedBox(height: AppSpace.m),
              const Center(child: BrandMark(size: 84)),
              const SizedBox(height: AppSpace.l),
              Semantics(
                header: true,
                child: Text('Link this phone to Expense Tracker', style: t.headlineMedium, textAlign: TextAlign.center),
              ),
              const SizedBox(height: AppSpace.s),
              Text(
                'The key stays encrypted on this phone.',
                style: t.bodyLarge?.copyWith(color: c.ink2),
                textAlign: TextAlign.center,
              ),
              if (connected) ...[
                const SizedBox(height: AppSpace.l),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.gutter),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_rounded, color: c.income, size: 28),
                        const SizedBox(width: AppSpace.m),
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Text('Connected as $_connectedAs', style: t.titleMedium),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: AppSpace.l),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : _scan,
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        label: const Text('Scan QR'),
                      ),
                    ),
                    const SizedBox(width: AppSpace.m),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : _paste,
                        icon: const Icon(Icons.content_paste_rounded),
                        label: const Text('Paste key'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.gutter),
                Shake(
                  trigger: _shake,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _url,
                        enabled: !busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Server address',
                          hintText: 'https://money.example.com',
                          prefixIcon: Icon(Icons.dns_outlined),
                        ),
                        validator: (v) => validateServerUrl(v ?? '', allowEmulatorCleartext: kDebugMode),
                      ),
                      const SizedBox(height: AppSpace.m),
                      TextFormField(
                        controller: _key,
                        enabled: !busy,
                        obscureText: _obscure,
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardType: TextInputType.visiblePassword,
                        onFieldSubmitted: (_) => _connect(),
                        decoration: InputDecoration(
                          labelText: 'API key',
                          hintText: 'etk_…',
                          prefixIcon: const Icon(Icons.key_outlined),
                          suffixIcon: IconButton(
                            tooltip: _obscure ? 'Show key' : 'Hide key',
                            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) => apiKeyPattern.hasMatch((v ?? '').trim())
                            ? null
                            : 'Keys start with etk_ followed by 64 letters and digits',
                      ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpace.gutter),
                  InlineMessage(message: _error!, icon: Icons.error_outline, warn: true),
                ],
                const GroupedSection(
                  header: 'How it works',
                  dividerIndent: AppSpace.gutter + 26 + 14,
                  children: [
                    _Step(n: 1, text: 'In the web app, open Settings › API keys.'),
                    _Step(n: 2, text: 'Scan its QR code, or paste the key.'),
                    _Step(n: 3, text: 'Tap Connect. The key is checked first.'),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.text});
  final int n;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter, vertical: AppSpace.m),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.primary.withValues(alpha: 0.14), shape: BoxShape.circle),
              child: Text(
                '$n',
                style: t.labelMedium?.copyWith(color: c.link, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(text, style: t.bodyMedium?.copyWith(color: c.ink)),
            ),
          ],
        ),
      ),
    );
  }
}
