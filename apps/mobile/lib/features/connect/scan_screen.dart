import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/qr.dart';
import '../../shared/haptics.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// Scans the API-key QR from web Settings > API keys. Camera permission is
/// requested by the scanner only now, when the user asked to scan. The
/// camera runs full-bleed under a translucent bar, with a cut-out frame
/// showing where to aim.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;
  String? _hint;

  /// The last wrong code, so the hint and haptic fire once per code, not
  /// on every camera frame.
  String? _lastWrong;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue;
      if (parseConnectQr(raw) != null) {
        _done = true;
        Haptics.success();
        context.pop(raw);
        return;
      }
    }
    final raw = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
    if (raw == null || raw == _lastWrong) return;
    _lastWrong = raw;
    Haptics.warn();
    setState(() => _hint = "That code isn't an Expense Tracker key. Use the QR shown when you create a key.");
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('Scan key QR', style: TextStyle(color: Colors.white)),
        leadingWidth: 68,
        leading: Center(child: RoundIconButton(tooltip: 'Cancel', icon: Icons.close_rounded, onPressed: () => context.pop())),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _controller,
            builder: (_, state, _) {
              final torch = state.torchState;
              if (torch == TorchState.unavailable) return const SizedBox.shrink();
              final on = torch == TorchState.on;
              return RoundIconButton(
                tooltip: on ? 'Turn torch off' : 'Turn torch on',
                icon: on ? Icons.flashlight_off_rounded : Icons.flashlight_on_rounded,
                onPressed: () {
                  Haptics.select();
                  _controller.toggleTorch();
                },
              );
            },
          ),
          const SizedBox(width: AppSpace.gutter),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            label: 'Camera viewfinder. Point at the QR code on the web API keys page.',
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => ColoredBox(
                color: context.colors.bg,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.gutter),
                    child: InlineMessage(
                      warn: true,
                      icon: Icons.no_photography_outlined,
                      message: "The camera isn't available. Allow camera access in system Settings, or paste the key instead.",
                      action: TextButton(onPressed: () => context.pop(), child: const Text('Paste instead')),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const IgnorePointer(child: CustomPaint(painter: _Viewfinder())),
          Positioned(
            left: AppSpace.gutter,
            right: AppSpace.gutter,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.only(bottom: AppSpace.l),
              child: _hint == null
                  ? Text(
                      'Scan the QR from Settings › API keys in the web app.',
                      textAlign: TextAlign.center,
                      style: t.bodyLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w500),
                    )
                  : InlineMessage(message: _hint!, warn: true),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dims the camera outside a centred rounded square and draws its corners.
class _Viewfinder extends CustomPainter {
  const _Viewfinder();

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide * 0.68;
    final hole = RRect.fromRectAndRadius(
      Rect.fromCenter(center: size.center(Offset.zero), width: side, height: side),
      const Radius.circular(AppRadii.xl),
    );
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRRect(hole)),
      Paint()..color = Colors.black.withValues(alpha: 0.5),
    );
    canvas.drawRRect(
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_Viewfinder old) => false;
}
