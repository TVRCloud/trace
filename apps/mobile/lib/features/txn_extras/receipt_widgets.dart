import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_error.dart';
import '../../core/api/idempotency.dart';
import '../../core/api/txn_extras_api.dart';
import '../../core/api/budgets_api.dart' show isOldServer;
import '../../core/txn_extras.dart';
import '../../shared/dialogs.dart';
import '../../shared/haptics.dart';
import '../../shared/motion.dart';
import '../../shared/sheets.dart';
import '../../shared/widgets.dart';
import '../../theme/tokens.dart';

/// Edge of a receipt thumbnail.
const double receiptThumb = 76;

/// Where an upload stands.
enum UploadState { waiting, uploading, failed }

/// A photo on its way to a transaction: the bytes, the Idempotency-Key that
/// makes a retry land once, and how it is going.
class PendingReceipt {
  PendingReceipt(this.bytes) : key = newIdempotencyKey();
  final Uint8List bytes;
  final String key;
  UploadState state = UploadState.waiting;
  String? error;
}

/// Asks where the photo comes from, then takes or picks it. Null when the
/// person cancelled or it failed ([onError] says why).
Future<Uint8List?> pickReceiptPhoto(BuildContext context, WidgetRef ref, {required ValueChanged<String> onError}) async {
  final source = await showAppSheet<ReceiptSource>(context, detents: false, builder: (_) => const _SourceSheet());
  if (source == null) return null;
  try {
    return await ref.read(receiptPickerProvider).pick(source);
  } on ReceiptTooLarge {
    onError('That photo is too large to upload. Try a smaller one.');
  } on ReceiptUnreadable {
    onError("Couldn't read that photo. Try another one, or take a new photo.");
  } on PlatformException catch (e) {
    final denied = e.code.contains('denied') || e.code.contains('access');
    onError(
      denied && source == ReceiptSource.camera
          ? 'The camera is off for this app. Allow it in the phone\'s settings, or choose a photo from your library.'
          : denied
          ? 'Photo access is off for this app. Allow it in the phone\'s settings.'
          : "Couldn't get that photo. Try again.",
    );
  } catch (_) {
    onError("Couldn't get that photo. Try again.");
  }
  return null;
}

class _SourceSheet extends StatelessWidget {
  const _SourceSheet();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: 'Add a receipt', leading: SheetAction('Cancel', onPressed: () => Navigator.of(context).pop())),
        Padding(
          padding: EdgeInsets.fromLTRB(0, AppSpace.s, 0, AppSpace.l + MediaQuery.paddingOf(context).bottom),
          child: GroupedSection(
            dividerIndent: AppSpace.gutter,
            children: [
              ListRow(
                title: 'Take a photo',
                leading: const RowIcon(LucideIcons.camera),
                chevron: true,
                onTap: () => Navigator.of(context).pop(ReceiptSource.camera),
              ),
              ListRow(
                title: 'Choose from gallery',
                leading: const RowIcon(LucideIcons.image),
                chevron: true,
                onTap: () => Navigator.of(context).pop(ReceiptSource.gallery),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The "+" tile that adds a photo.
class ReceiptAddTile extends StatelessWidget {
  const ReceiptAddTile({super.key, required this.onTap, this.label = 'Add receipt'});
  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        enabled: onTap != null,
        child: GestureDetector(
          onTap: onTap == null
              ? null
              : () {
                  Haptics.select();
                  onTap!();
                },
          child: SizedBox(
            width: receiptThumb,
            height: receiptThumb,
            child: DecoratedBox(
              decoration: BoxDecoration(color: c.card2, borderRadius: BorderRadius.circular(AppRadii.md)),
              child: Icon(LucideIcons.camera, size: 24, color: onTap == null ? c.ink3 : c.ink2),
            ),
          ),
        ),
      ),
    );
  }
}

/// A receipt photo as a small square: the image (never full size), a state
/// overlay while it uploads or after it failed, and an optional remove.
class ReceiptThumb extends StatelessWidget {
  const ReceiptThumb({
    super.key,
    required this.child,
    required this.semanticLabel,
    this.onTap,
    this.onRemove,
    this.state,
  });

  /// The image (usually `Image.memory` with a `cacheWidth`).
  final Widget child;
  final String semanticLabel;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final UploadState? state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: receiptThumb,
      height: receiptThumb,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Semantics(
              button: onTap != null,
              label: semanticLabel,
              excludeSemantics: true,
              onTap: onTap,
              child: GestureDetector(
                onTap: onTap,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      child,
                      if (state == UploadState.uploading || state == UploadState.waiting)
                        ColoredBox(
                          color: c.bg.withValues(alpha: 0.55),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.4, color: c.ink),
                            ),
                          ),
                        ),
                      if (state == UploadState.failed)
                        ColoredBox(
                          color: c.bg.withValues(alpha: 0.7),
                          child: Center(child: Icon(LucideIcons.rotateCw, size: 22, color: c.expense)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: -10,
              right: -10,
              child: Semantics(
                button: true,
                label: 'Remove photo',
                excludeSemantics: true,
                onTap: onRemove,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    Haptics.select();
                    onRemove!();
                  },
                  child: SizedBox(
                    width: AppSizes.tapTarget,
                    height: AppSizes.tapTarget,
                    child: Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: c.ink, shape: BoxShape.circle),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(LucideIcons.x, size: 14, color: c.bg),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A thumbnail of bytes held in memory.
class MemoryThumb extends StatelessWidget {
  const MemoryThumb({super.key, required this.bytes});
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      // Decoded at thumbnail size, never the full photo.
      cacheWidth: (receiptThumb * MediaQuery.devicePixelRatioOf(context)).round(),
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => ColoredBox(color: c.card2, child: Icon(LucideIcons.imageOff, color: c.ink3)),
    );
  }
}

/// A server receipt's thumbnail (loads the bytes on demand).
class ServerReceiptThumb extends ConsumerWidget {
  const ServerReceiptThumb({super.key, required this.id, required this.index, required this.count, required this.onTap, this.onRemove});
  final String id;
  final int index;
  final int count;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final bytes = ref.watch(receiptImageProvider(id));
    return ReceiptThumb(
      semanticLabel: 'Receipt ${index + 1} of $count. Open',
      onTap: bytes.hasValue ? onTap : (bytes.hasError ? () => ref.invalidate(receiptImageProvider(id)) : null),
      onRemove: onRemove,
      child: switch (bytes) {
        AsyncData(:final value) => MemoryThumb(bytes: value),
        AsyncError() => ColoredBox(color: c.card2, child: Icon(LucideIcons.rotateCw, color: c.ink3)),
        _ => ColoredBox(color: c.card2, child: const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))),
      },
    );
  }
}

/// What a viewer page shows: bytes already in memory, or a server receipt.
class ViewerPhoto {
  const ViewerPhoto.memory(Uint8List this.bytes) : id = null;
  const ViewerPhoto.server(String this.id) : bytes = null;
  final Uint8List? bytes;
  final String? id;
}

/// Full-screen viewer: swipe between photos, pinch to zoom. [onDelete] adds a
/// delete button (it runs the request and returns an error text, or null).
Future<void> showReceiptViewer(
  BuildContext context, {
  required List<ViewerPhoto> photos,
  int initial = 0,
  Future<String?> Function(int index)? onDelete,
}) => Navigator.of(context, rootNavigator: true).push<void>(
  PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: Motion.of(context, Motion.base),
    reverseTransitionDuration: Motion.of(context, Motion.fast),
    pageBuilder: (_, _, _) => _ReceiptViewer(photos: [...photos], initial: initial, onDelete: onDelete),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ),
);

class _ReceiptViewer extends ConsumerStatefulWidget {
  const _ReceiptViewer({required this.photos, required this.initial, this.onDelete});
  final List<ViewerPhoto> photos;
  final int initial;
  final Future<String?> Function(int index)? onDelete;

  @override
  ConsumerState<_ReceiptViewer> createState() => _ReceiptViewerState();
}

class _ReceiptViewerState extends ConsumerState<_ReceiptViewer> {
  late final PageController _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final del = widget.onDelete;
    if (del == null || _busy) return;
    final ok = await confirmDestructive(
      context,
      title: 'Delete this receipt?',
      body: 'The photo is removed from this transaction for good.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await del(_index);
    if (!mounted) return;
    if (err != null) {
      Haptics.warn();
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    Haptics.success();
    widget.photos.removeAt(_index);
    if (widget.photos.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _index = _index.clamp(0, widget.photos.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    const ink = AppFixed.white;
    return Scaffold(
      backgroundColor: AppFixed.nearBlack,
      body: Stack(
        children: [
          PageView.builder(
            controller: _page,
            itemCount: widget.photos.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => _ViewerPage(photo: widget.photos[i], label: 'Receipt ${i + 1} of ${widget.photos.length}'),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.s),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    constraints: const BoxConstraints(minWidth: AppSizes.tapTarget, minHeight: AppSizes.tapTarget),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: ink),
                  ),
                  Expanded(
                    child: Text(
                      '${_index + 1} of ${widget.photos.length}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: ink),
                    ),
                  ),
                  if (widget.onDelete != null)
                    IconButton(
                      tooltip: 'Delete receipt',
                      constraints: const BoxConstraints(minWidth: AppSizes.tapTarget, minHeight: AppSizes.tapTarget),
                      onPressed: _busy ? null : _delete,
                      icon: _busy
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: ink))
                          : const Icon(LucideIcons.trash2, color: ink),
                    )
                  else
                    const SizedBox(width: AppSizes.tapTarget),
                ],
              ),
            ),
          ),
          if (_error != null)
            Align(
              alignment: Alignment.bottomCenter,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.gutter),
                  // A column, so the message is as tall as its text and does not cover the viewer.
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [InlineMessage(message: _error!, icon: Icons.error_outline, warn: true)],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ViewerPage extends ConsumerWidget {
  const _ViewerPage({required this.photo, required this.label});
  final ViewerPhoto photo;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const ink = AppFixed.white;
    Widget image(Uint8List bytes) => InteractiveViewer(
      minScale: 1,
      maxScale: 5,
      child: Center(
        child: Image.memory(
          bytes,
          fit: BoxFit.contain,
          semanticLabel: label,
          errorBuilder: (_, _, _) => const Icon(LucideIcons.imageOff, color: ink, size: 40),
        ),
      ),
    );
    final bytes = photo.bytes;
    if (bytes != null) return image(bytes);
    return switch (ref.watch(receiptImageProvider(photo.id!))) {
      AsyncData(:final value) => image(value),
      AsyncError() => Center(
        child: TextButton.icon(
          onPressed: () => ref.invalidate(receiptImageProvider(photo.id!)),
          icon: const Icon(LucideIcons.rotateCw, color: ink),
          label: const Text("Couldn't load. Try again", style: TextStyle(color: ink)),
        ),
      ),
      _ => const Center(child: CircularProgressIndicator(color: ink)),
    };
  }
}

/// Receipts on a saved transaction (detail sheet): the photos, an add tile
/// (up to 5), upload progress per photo with a retry on a failure, and a
/// full-screen viewer with delete. An older server answers 404: it says to
/// update the server instead of failing.
class ReceiptsSection extends ConsumerStatefulWidget {
  const ReceiptsSection({super.key, required this.transactionId, this.onChanged});
  final String transactionId;

  /// Called after a photo was added or removed (so lists can refresh).
  final VoidCallback? onChanged;

  @override
  ConsumerState<ReceiptsSection> createState() => _ReceiptsSectionState();
}

class _ReceiptsSectionState extends ConsumerState<ReceiptsSection> {
  final List<PendingReceipt> _uploads = [];
  String? _error;

  // One key per receipt, so a retried delete is applied once.
  final Map<String, String> _deleteKeys = {};

  Future<void> _add() async {
    final bytes = await pickReceiptPhoto(context, ref, onError: (m) => setState(() => _error = m));
    if (bytes == null || !mounted) return;
    final item = PendingReceipt(bytes);
    setState(() {
      _error = null;
      _uploads.add(item);
    });
    await _run(item);
  }

  Future<void> _run(PendingReceipt item) async {
    setState(() {
      item.state = UploadState.uploading;
      item.error = null;
    });
    try {
      await ref.read(txnExtrasApiProvider).uploadReceipt(widget.transactionId, item.bytes, idempotencyKey: item.key);
      Haptics.success();
      if (!mounted) return;
      _uploads.remove(item);
      ref.invalidate(transactionReceiptsProvider(widget.transactionId));
      widget.onChanged?.call();
      setState(() {});
    } on ApiException catch (e) {
      Haptics.warn();
      if (!mounted) return;
      setState(() {
        item.state = UploadState.failed;
        item.error = extrasErrorMessage(e, what: 'receipts');
      });
    }
  }

  Future<String?> _delete(String id) async {
    try {
      await ref.read(txnExtrasApiProvider).deleteReceipt(id, idempotencyKey: _deleteKeys.putIfAbsent(id, newIdempotencyKey));
    } on ApiException catch (e) {
      // Already gone (deleted elsewhere, or by an earlier try whose answer was lost): that is what was asked.
      final gone = e.code == 'NOT_FOUND' || e.status == 404 && !isOldServer(e);
      if (!gone) return extrasErrorMessage(e, what: 'receipts');
    }
    ref.invalidate(transactionReceiptsProvider(widget.transactionId));
    widget.onChanged?.call();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final list = ref.watch(transactionReceiptsProvider(widget.transactionId));
    return switch (list) {
      AsyncError(:final error) when isOldServer(error) => Text('Update the server to attach receipts.', style: t.bodyMedium?.copyWith(color: c.ink2)),
      AsyncError() => InlineMessage(
        icon: Icons.cloud_off_outlined,
        message: "Couldn't load receipts.",
        action: TextButton(onPressed: () => ref.invalidate(transactionReceiptsProvider(widget.transactionId)), child: const Text('Try again')),
      ),
      AsyncData(:final value) => _body(context, value),
      _ => const Skeleton(height: receiptThumb),
    };
  }

  Widget _body(BuildContext context, List<ReceiptMeta> receipts) {
    final t = Theme.of(context).textTheme;
    final c = context.colors;
    final full = receipts.length + _uploads.length >= maxReceiptsPerTransaction;
    final photos = [for (final r in receipts) ViewerPhoto.server(r.id)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: AppSpace.m,
          runSpacing: AppSpace.m,
          children: [
            for (final (i, r) in receipts.indexed)
              ServerReceiptThumb(
                key: ValueKey('receipt-${r.id}'),
                id: r.id,
                index: i,
                count: receipts.length,
                onTap: () => showReceiptViewer(
                  context,
                  photos: photos,
                  initial: i,
                  onDelete: (index) => _delete(receipts[index].id),
                ),
              ),
            for (final u in _uploads)
              ReceiptThumb(
                key: ObjectKey(u),
                semanticLabel: u.state == UploadState.failed ? 'Photo did not upload. Try again' : 'Uploading photo',
                state: u.state,
                onTap: u.state == UploadState.failed ? () => _run(u) : null,
                onRemove: u.state == UploadState.uploading ? null : () => setState(() => _uploads.remove(u)),
                child: MemoryThumb(bytes: u.bytes),
              ),
            if (!full) ReceiptAddTile(onTap: _add),
          ],
        ),
        for (final u in _uploads)
          if (u.error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s),
              child: Text('${u.error} Tap the photo to try again.', style: t.bodySmall?.copyWith(color: c.expense)),
            ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s),
            child: Text(_error!, style: t.bodySmall?.copyWith(color: c.expense)),
          ),
        if (receipts.isEmpty && _uploads.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s),
            child: Text('Keep the paper trail: add a photo of the bill.', style: t.bodySmall?.copyWith(color: c.ink3)),
          )
        else if (full)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s),
            child: Text('$maxReceiptsPerTransaction receipts is the most for one transaction.', style: t.bodySmall?.copyWith(color: c.ink3)),
          ),
      ],
    );
  }
}
