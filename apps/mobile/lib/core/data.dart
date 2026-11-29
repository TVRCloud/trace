import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'api/api_error.dart';
import 'api/data_api.dart';
import 'share_origin.dart';
import 'home.dart';
import 'accounts.dart';
import 'providers.dart';

final dataApiProvider = Provider<DataApi>(
  (ref) => DataApi(ref.watch(reviewApiProvider)),
);

/// Why a file could not be taken: too big for the server, empty, or not readable.
enum DataFileProblem { tooBig, empty, unreadable, tooManyRows }

class DataFileException implements Exception {
  const DataFileException(this.problem, {this.rows});
  final DataFileProblem problem;

  /// For [DataFileProblem.tooManyRows]: how many rows the file has.
  final int? rows;

  String get message => switch (problem) {
    DataFileProblem.tooBig => 'This file is over 1 MB. Split it into smaller files and import them one by one.',
    DataFileProblem.empty => 'This file is empty.',
    DataFileProblem.unreadable => "Couldn't read this file. Pick a CSV file.",
    DataFileProblem.tooManyRows =>
      'This file has $rows rows. One import takes up to ${DataApi.maxRows}. Split it into smaller files.',
  };

  @override
  String toString() => 'DataFileException($problem)';
}

/// A CSV the person picked, read as text. Never logged and never written anywhere.
class PickedCsv {
  const PickedCsv({required this.name, required this.text, required this.rows});
  final String name;
  final String text;

  /// Data rows (the header line is not counted).
  final int rows;
}

/// The delimiter the server picks: whichever of , ; tab | is most common on the first line (a comma on a tie).
String _delimiterOf(String text) {
  var end = 0;
  while (end < text.length && text.codeUnitAt(end) != 0x0A && text.codeUnitAt(end) != 0x0D) {
    end++;
  }
  final line = text.substring(0, end);
  var best = ',';
  var bestCount = 0;
  for (final d in const [',', ';', '\t', '|']) {
    final n = d.allMatches(line).length;
    if (n > bestCount) {
      best = d;
      bestCount = n;
    }
  }
  return best;
}

/// Data rows in [csv], counted the way the server's parser reads it: a quote opens a quoted cell only at the very
/// start of a cell (so `12" pizza` is plain text), a doubled quote inside one is a quote, a line break inside quotes
/// belongs to the cell, and a line with nothing in it is not a row. The header line is not counted.
int countCsvRows(String csv) {
  final text = csv.startsWith('\uFEFF') ? csv.substring(1) : csv;
  final delimiter = _delimiterOf(text).codeUnitAt(0);
  var records = 0;
  var quoted = false;
  var cellLength = 0;
  var cellBlank = true;
  var cells = 0;

  void endRow() {
    // The same test as the server: one cell and nothing in it is a blank line.
    if (!(cells == 0 && cellBlank)) records++;
    cells = 0;
    cellLength = 0;
    cellBlank = true;
  }

  void add(int ch) {
    cellLength++;
    if (ch != 0x20 && ch != 0x09 && ch != 0xA0) cellBlank = false;
  }

  for (var i = 0; i < text.length; i++) {
    final ch = text.codeUnitAt(i);
    if (quoted) {
      if (ch == 0x22) {
        if (i + 1 < text.length && text.codeUnitAt(i + 1) == 0x22) {
          add(ch);
          i++;
        } else {
          quoted = false;
        }
      } else {
        add(ch);
      }
    } else if (ch == 0x22 && cellLength == 0) {
      quoted = true;
    } else if (ch == delimiter) {
      cells++;
      cellLength = 0;
      cellBlank = true;
    } else if (ch == 0x0A || ch == 0x0D) {
      if (ch == 0x0D && i + 1 < text.length && text.codeUnitAt(i + 1) == 0x0A) i++;
      endRow();
    } else {
      add(ch);
    }
  }
  if (cellLength > 0 || cells > 0) endRow();
  return records > 0 ? records - 1 : 0;
}

/// File bytes as text: UTF-8 (a leading byte-order mark dropped), or Latin-1 for the older bank exports that are not.
String decodeCsvBytes(Uint8List bytes) {
  var b = bytes;
  if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) {
    b = Uint8List.sublistView(b, 3);
  }
  try {
    return utf8.decode(b);
  } on FormatException {
    return latin1.decode(b);
  }
}

/// The phone side of export and import: the share sheet and the file picker. A seam so tests do not need a platform.
abstract class DataFiles {
  /// Writes [csv] to a private cache file and offers it to the share sheet.
  Future<void> shareCsv({required String csv, required String fileName});

  /// Opens the file picker for a CSV; null when the person backs out. Throws [DataFileException] for a file that
  /// cannot be used (checked before the whole file is read).
  Future<PickedCsv?> pickCsv();

  /// Removes export files left in the cache.
  Future<void> sweep();
}

class PlatformDataFiles implements DataFiles {
  const PlatformDataFiles();

  /// The folder (inside the cache folder) CSV exports are written to; `wipePrivateFiles` clears it too.
  static const folderName = 'exports';

  Future<Directory> _dir() async {
    final base = await getTemporaryDirectory();
    final d = Directory('${base.path}/$folderName');
    if (!d.existsSync()) await d.create(recursive: true);
    return d;
  }

  @override
  Future<void> sweep() async {
    try {
      final d = await _dir();
      await for (final e in d.list()) {
        try {
          await e.delete(recursive: true);
        } on Object {
          // Best effort: another sweep or the system clears it later.
        }
      }
    } on Object {
      // No cache directory: nothing to clear.
    }
  }

  @override
  Future<void> shareCsv({required String csv, required String fileName}) async {
    await sweep();
    final dir = await _dir();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(csv, flush: true);
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv', name: fileName)],
        subject: fileName,
        sharePositionOrigin: shareOrigin(),
      ),
    );
    // Gone as soon as the chooser says it is finished. When the platform cannot tell (`unavailable`) the receiving
    // app may still be reading it, so it stays until the next sweep.
    if (result.status != ShareResultStatus.unavailable) {
      try {
        await file.delete();
      } on Object {
        // Swept next time.
      }
    }
  }

  @override
  Future<PickedCsv?> pickCsv() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'txt', 'tsv'],
    );
    if (picked == null) return null;
    try {
      final size = picked.lengthSync() ?? await picked.length();
      if (size == null) {
        throw const DataFileException(DataFileProblem.unreadable);
      }
      if (size == 0) throw const DataFileException(DataFileProblem.empty);
      if (size > DataApi.maxReadBytes) {
        throw const DataFileException(DataFileProblem.tooBig);
      }
      final Uint8List bytes;
      try {
        bytes = await picked.readAsBytes();
      } on Object {
        throw const DataFileException(DataFileProblem.unreadable);
      }
      return csvFromBytes(picked.name, bytes);
    } finally {
      try {
        await FilePicker.clearTemporaryFiles();
      } on Object {
        // The picker's cache copy is cleared by the system eventually.
      }
    }
  }
}

/// Text and row count for picked bytes, or a [DataFileException]. The size limit is the server's: characters of the
/// text (1,000,000), and the whole request once the text is escaped into JSON.
PickedCsv csvFromBytes(String name, Uint8List bytes) {
  if (bytes.isEmpty) throw const DataFileException(DataFileProblem.empty);
  if (bytes.length > DataApi.maxReadBytes) {
    throw const DataFileException(DataFileProblem.tooBig);
  }
  final text = decodeCsvBytes(bytes);
  if (text.trim().isEmpty) throw const DataFileException(DataFileProblem.empty);
  if (text.length > DataApi.maxFileBytes) {
    throw const DataFileException(DataFileProblem.tooBig);
  }
  if (utf8.encode(jsonEncode(text)).length > DataApi.maxBodyBytes) {
    throw const DataFileException(DataFileProblem.tooBig);
  }
  final rows = countCsvRows(text);
  if (rows > DataApi.maxRows) {
    throw DataFileException(DataFileProblem.tooManyRows, rows: rows);
  }
  return PickedCsv(name: name, text: text, rows: rows);
}

final dataFilesProvider = Provider<DataFiles>(
  (ref) => const PlatformDataFiles(),
);

// ---------------------------------------------------------------------------------------------------------------
// Export

enum ExportPeriod {
  thisMonth('This month'),
  threeMonths('Last 3 months'),
  thisYear('This year'),
  everything('Everything'),
  custom('Choose dates');

  const ExportPeriod(this.label);
  final String label;
}

/// The dates an [ExportPeriod] stands for on [today] (the phone's own day); null ends mean no limit.
({DateTime? from, DateTime? to}) periodRange(
  ExportPeriod p,
  DateTime today, {
  DateTime? from,
  DateTime? to,
}) {
  final d = DateTime(today.year, today.month, today.day);
  switch (p) {
    case ExportPeriod.thisMonth:
      return (from: DateTime(d.year, d.month, 1), to: d);
    case ExportPeriod.threeMonths:
      // Three calendar months back, on the same day or the last day of that month (31 May is 28 Feb, not 3 March).
      final first = DateTime(d.year, d.month - 3, 1);
      final lastDay = DateTime(first.year, first.month + 1, 0).day;
      return (from: DateTime(first.year, first.month, d.day < lastDay ? d.day : lastDay), to: d);
    case ExportPeriod.thisYear:
      return (from: DateTime(d.year, 1, 1), to: d);
    case ExportPeriod.everything:
      return (from: null, to: null);
    case ExportPeriod.custom:
      return (from: from, to: to);
  }
}

enum ExportPhase { idle, busy, done }

class ExportState {
  const ExportState({
    this.accountId,
    this.period = ExportPeriod.thisMonth,
    this.from,
    this.to,
    this.phase = ExportPhase.idle,
    this.rows,
    this.truncated = false,
    this.error,
  });

  /// Null for every account.
  final String? accountId;
  final ExportPeriod period;
  final DateTime? from;
  final DateTime? to;
  final ExportPhase phase;

  /// Rows in the last file made.
  final int? rows;
  final bool truncated;
  final Object? error;

  /// Choose-dates needs both ends, in order.
  bool get rangeValid =>
      period != ExportPeriod.custom ||
      (from != null && to != null && !to!.isBefore(from!));

  ExportState copyWith({
    Object? accountId = _keep,
    ExportPeriod? period,
    Object? from = _keep,
    Object? to = _keep,
    ExportPhase? phase,
    Object? rows = _keep,
    bool? truncated,
    Object? error = _keep,
  }) => ExportState(
    accountId: identical(accountId, _keep)
        ? this.accountId
        : accountId as String?,
    period: period ?? this.period,
    from: identical(from, _keep) ? this.from : from as DateTime?,
    to: identical(to, _keep) ? this.to : to as DateTime?,
    phase: phase ?? this.phase,
    rows: identical(rows, _keep) ? this.rows : rows as int?,
    truncated: truncated ?? this.truncated,
    error: identical(error, _keep) ? this.error : error,
  );

  static const _keep = Object();
}

class ExportNotifier extends Notifier<ExportState> {
  @override
  ExportState build() => const ExportState();

  /// Any change to what is asked for clears the last result.
  void _set(ExportState s) => state = s.copyWith(
    phase: ExportPhase.idle,
    rows: null,
    truncated: false,
    error: null,
  );

  void setAccount(String? id) => _set(state.copyWith(accountId: id));
  void setPeriod(ExportPeriod p) => _set(state.copyWith(period: p));
  void setFrom(DateTime d) => _set(state.copyWith(from: d));
  void setTo(DateTime d) => _set(state.copyWith(to: d));

  /// Downloads the file and hands it to the share sheet. [today] is for tests.
  Future<void> run({DateTime? today}) async {
    final s = state;
    if (s.phase == ExportPhase.busy || !s.rangeValid) return;
    state = s.copyWith(
      phase: ExportPhase.busy,
      error: null,
      rows: null,
      truncated: false,
    );
    final range = periodRange(
      s.period,
      today ?? DateTime.now(),
      from: s.from,
      to: s.to,
    );
    try {
      final file = await ref
          .read(dataApiProvider)
          .exportTransactions(
            accountId: s.accountId,
            from: range.from,
            to: range.to,
          );
      if (!ref.mounted) return;
      if (file.rows == 0) {
        state = state.copyWith(
          phase: ExportPhase.idle,
          rows: 0,
          truncated: false,
        );
        return;
      }
      final stamp = DateTime.now();
      final name =
          'expenses-${stamp.year.toString().padLeft(4, '0')}-${stamp.month.toString().padLeft(2, '0')}-${stamp.day.toString().padLeft(2, '0')}.csv';
      await ref.read(dataFilesProvider).shareCsv(csv: file.csv, fileName: name);
      if (!ref.mounted) return;
      state = state.copyWith(
        phase: ExportPhase.done,
        rows: file.rows,
        truncated: file.truncated,
      );
    } on Object catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(phase: ExportPhase.idle, error: e);
    }
  }
}

final exportProvider =
    NotifierProvider.autoDispose<ExportNotifier, ExportState>(
      ExportNotifier.new,
    );

// ---------------------------------------------------------------------------------------------------------------
// Import

enum PreviewPhase { idle, loading, ready, failed }

enum CommitPhase { idle, busy, done }

class ImportState {
  const ImportState({
    this.file,
    this.accountId,
    this.mapping,
    this.dateOrder,
    this.amountSign,
    this.includeDuplicates = false,
    this.adjustBalance = false,
    this.previewPhase = PreviewPhase.idle,
    this.preview,
    this.previewError,
    this.commitPhase = CommitPhase.idle,
    this.result,
    this.commitError,
    this.fileError,
    this.lostAccountId,
    this.lostAccountName,
    this.lostFile,
    this.duplicatesLocked = false,
  });

  final PickedCsv? file;
  final String? accountId;

  /// Columns the person set by hand; null lets the server guess.
  final ImportMapping? mapping;
  final DateOrder? dateOrder;
  final AmountSign? amountSign;
  final bool includeDuplicates;
  final bool adjustBalance;

  final PreviewPhase previewPhase;
  final ImportPreview? preview;
  final Object? previewError;

  final CommitPhase commitPhase;
  final ImportResult? result;
  final Object? commitError;

  /// The last file that could not be taken (too big, empty, unreadable).
  final DataFileException? fileError;

  /// Set for good (until the person leaves the Import screen) by the first Add that ends without an answer (timeout,
  /// dropped connection, a server fault, a success status with a reply the app cannot read): some rows may have been
  /// written, and adding "the ones already there" could write them twice. From then on that switch is off and cannot be
  /// turned on, whatever file, account or setting changes; the server's own duplicate skipping covers later Adds.
  final bool duplicatesLocked;

  /// Only for the note on screen: which file and account that Add was for. Carries no logic.
  final String? lostAccountId;
  final String? lostAccountName;
  final PickedCsv? lostFile;

  /// The lost-answer note applies to what is on screen: the same file and the same account.
  bool get lostHere =>
      lostAccountId != null &&
      lostAccountId == accountId &&
      identical(lostFile, file);

  bool get canPreview =>
      file != null && accountId != null && previewPhase != PreviewPhase.loading;

  /// A date order is required before commit when the server says dates read two ways.
  bool get needsDateOrder =>
      (preview?.ambiguousDates ?? false) && dateOrder == null;

  /// Whether an Add sends the switch on: never once an answer was lost.
  bool get addDuplicates => includeDuplicates && !duplicatesLocked;

  bool get canCommit =>
      previewPhase == PreviewPhase.ready &&
      preview != null &&
      !needsDateOrder &&
      commitPhase == CommitPhase.idle &&
      (preview!.importCount > 0 ||
          (addDuplicates && preview!.duplicateCount > 0));

  /// How many rows a commit would write with the current switches.
  int get willImport => preview == null
      ? 0
      : preview!.importCount +
            (addDuplicates ? preview!.duplicateCount : 0);

  ImportState copyWith({
    Object? file = _keep,
    Object? accountId = _keep,
    Object? mapping = _keep,
    Object? dateOrder = _keep,
    Object? amountSign = _keep,
    bool? includeDuplicates,
    bool? adjustBalance,
    PreviewPhase? previewPhase,
    Object? preview = _keep,
    Object? previewError = _keep,
    CommitPhase? commitPhase,
    Object? result = _keep,
    Object? commitError = _keep,
    Object? fileError = _keep,
    Object? lostAccountId = _keep,
    Object? lostAccountName = _keep,
    Object? lostFile = _keep,
    bool? duplicatesLocked,
  }) => ImportState(
    file: identical(file, _keep) ? this.file : file as PickedCsv?,
    accountId: identical(accountId, _keep)
        ? this.accountId
        : accountId as String?,
    mapping: identical(mapping, _keep)
        ? this.mapping
        : mapping as ImportMapping?,
    dateOrder: identical(dateOrder, _keep)
        ? this.dateOrder
        : dateOrder as DateOrder?,
    amountSign: identical(amountSign, _keep)
        ? this.amountSign
        : amountSign as AmountSign?,
    includeDuplicates: includeDuplicates ?? this.includeDuplicates,
    adjustBalance: adjustBalance ?? this.adjustBalance,
    previewPhase: previewPhase ?? this.previewPhase,
    preview: identical(preview, _keep)
        ? this.preview
        : preview as ImportPreview?,
    previewError: identical(previewError, _keep)
        ? this.previewError
        : previewError,
    commitPhase: commitPhase ?? this.commitPhase,
    result: identical(result, _keep) ? this.result : result as ImportResult?,
    commitError: identical(commitError, _keep) ? this.commitError : commitError,
    fileError: identical(fileError, _keep)
        ? this.fileError
        : fileError as DataFileException?,
    lostAccountId: identical(lostAccountId, _keep)
        ? this.lostAccountId
        : lostAccountId as String?,
    lostAccountName: identical(lostAccountName, _keep)
        ? this.lostAccountName
        : lostAccountName as String?,
    lostFile: identical(lostFile, _keep) ? this.lostFile : lostFile as PickedCsv?,
    duplicatesLocked: duplicatesLocked ?? this.duplicatesLocked,
  );

  static const _keep = Object();
}

/// One import: pick the file and the account, read what the server makes of it, settle what it asks (columns, day or
/// month first), then write. Lives while the import screen is open; the file text is held only here and is dropped
/// when the screen goes.
class ImportNotifier extends Notifier<ImportState> {
  int _round = 0;

  // The idempotency key of the last Add, and what it was for: this very file (by identity, the text is about 1 MB)
  // and these other settings.
  String? _key;
  PickedCsv? _keyFile;
  String? _keyFields;

  @override
  ImportState build() => const ImportState();

  /// An Add is on its way: nothing that changes what it is about is touched until it answers.
  bool get _busy => state.commitPhase == CommitPhase.busy;

  ImportRequest _request(ImportState s) => ImportRequest(
    accountId: s.accountId!,
    csv: s.file!.text,
    mapping: s.mapping,
    dateOrder: s.dateOrder,
    amountSign: s.amountSign,
  );

  /// Anything that changes what would be written drops the old preview.
  ImportState _stale(ImportState s) => s.copyWith(
    previewPhase: PreviewPhase.idle,
    preview: null,
    previewError: null,
    commitError: null,
  );

  Future<void> pickFile() async {
    if (_busy) return;
    try {
      final f = await ref.read(dataFilesProvider).pickCsv();
      if (!ref.mounted || f == null || _busy) return;
      // The lost record is kept: a different file does not make an earlier Add any less lost.
      state = _stale(
        state.copyWith(
          file: f,
          mapping: null,
          dateOrder: null,
          amountSign: null,
          fileError: null,
        ),
      );
      _round++;
      if (state.accountId != null) await runPreview();
    } on DataFileException catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(fileError: e);
    } on Object {
      if (!ref.mounted) return;
      state = state.copyWith(
        fileError: const DataFileException(DataFileProblem.unreadable),
      );
    }
  }

  Future<void> setAccount(String id) async {
    if (_busy || state.accountId == id) return;
    state = _stale(state.copyWith(accountId: id));
    _round++;
    if (state.file != null) await runPreview();
  }

  Future<void> setDateOrder(DateOrder o) async {
    if (_busy) return;
    state = _stale(state.copyWith(dateOrder: o));
    await runPreview();
  }

  /// Columns, and optionally how amounts read, set from the columns sheet; one preview for both.
  Future<void> setColumns(ImportMapping m, {AmountSign? sign}) async {
    if (_busy) return;
    state = _stale(state.copyWith(mapping: m, amountSign: sign));
    await runPreview();
  }

  /// A different switch is a different request (it gets a new key), so the preview is read again before Add can be
  /// pressed. Once an Add has been lost the switch is locked off for the rest of this screen (see
  /// [ImportState.duplicatesLocked]), so asking to turn it on does nothing.
  Future<void> setIncludeDuplicates(bool v) async {
    if (_busy || (v && state.duplicatesLocked)) return;
    state = state.copyWith(includeDuplicates: v, commitError: null);
    await runPreview();
  }

  Future<void> setAdjustBalance(bool v) async {
    if (_busy) return;
    state = state.copyWith(adjustBalance: v, commitError: null);
    await runPreview();
  }

  /// The person has read the lost-answer note: the note goes. The duplicates switch stays locked.
  void dismissLostAnswer() => state = state.copyWith(
    lostAccountId: null,
    lostAccountName: null,
    lostFile: null,
  );

  Future<void> runPreview() async {
    final s = state;
    if (!s.canPreview) return;
    final round = ++_round;
    state = s.copyWith(
      previewPhase: PreviewPhase.loading,
      previewError: null,
      commitError: null,
    );
    try {
      final p = await ref.read(dataApiProvider).preview(_request(s));
      if (!ref.mounted || round != _round) return;
      state = state.copyWith(
        previewPhase: PreviewPhase.ready,
        preview: p,
        // The server's guess becomes the working mapping, so the columns sheet starts from what it chose.
        mapping: state.mapping ?? p.mapping,
      );
    } on Object catch (e) {
      if (!ref.mounted || round != _round) return;
      state = state.copyWith(
        previewPhase: PreviewPhase.failed,
        previewError: e,
        preview: null,
      );
    }
  }

  /// The settings of an Add other than the file text.
  String _fields(ImportState s) => jsonEncode([
    s.accountId,
    s.mapping?.toJson(),
    s.dateOrder?.wire,
    s.amountSign?.wire,
    s.addDuplicates,
    s.adjustBalance,
  ]);

  /// Writes the rows. A retry of the same request reuses its key, so a lost answer never imports twice.
  Future<void> commit() async {
    final s = state;
    if (!s.canCommit) return;
    final req = _request(s);
    final fields = _fields(s);
    if (_key == null || !identical(_keyFile, s.file) || _keyFields != fields) {
      _key = DataApi.newKey();
      _keyFile = s.file;
      _keyFields = fields;
    }
    state = s.copyWith(commitPhase: CommitPhase.busy, commitError: null);
    try {
      final r = await ref
          .read(dataApiProvider)
          .commit(
            req,
            idempotencyKey: _key!,
            includeDuplicates: s.addDuplicates,
            adjustBalance: s.adjustBalance,
          );
      if (!ref.mounted) return;
      final settled = s.lostAccountId == s.accountId && identical(s.lostFile, s.file);
      state = state.copyWith(
        commitPhase: CommitPhase.done,
        result: r,
        // An Add for the account the lost one was for settles it; one for another account does not.
        lostAccountId: settled ? null : state.lostAccountId,
        lostAccountName: settled ? null : state.lostAccountName,
        lostFile: settled ? null : state.lostFile,
      );
      _forgetKey();
      _refreshAfterImport();
    } on Object catch (e) {
      if (!ref.mounted) return;
      // No answer at all, a server fault, or a success status with a reply the app cannot read: the rows may or may not
      // have been written. Keep the key for a retry of this very request, remember which file and account it was for,
      // and read the file again so Add comes back only on what the account holds now.
      final status = e is ApiException ? e.status : null;
      final unknown =
          e is! ApiException ||
          status == null ||
          status >= 500 ||
          (status >= 200 && status < 300);
      if (unknown) {
        state = state.copyWith(
          commitPhase: CommitPhase.idle,
          commitError: e,
          lostAccountId: s.accountId,
          lostAccountName: s.preview?.accountName,
          lostFile: s.file,
          duplicatesLocked: true,
          includeDuplicates: false,
          preview: null,
          previewPhase: PreviewPhase.idle,
        );
        await runPreview();
        return;
      }
      state = state.copyWith(commitPhase: CommitPhase.idle, commitError: e);
      // A refusal the server says is final means the same request will not work: the next try needs a new key. A 409
      // (another import is running) is not final.
      if (e.status != 409) _forgetKey();
    }
  }

  void _forgetKey() {
    _key = null;
    _keyFile = null;
    _keyFields = null;
  }

  void _refreshAfterImport() {
    ref.invalidate(accountsProvider);
    ref.invalidate(managedAccountsProvider);
    if (ref.exists(homeProvider)) ref.read(homeProvider.notifier).refresh();
    if (ref.exists(activityFeedProvider)) {
      ref.read(activityFeedProvider.notifier).refresh(quiet: true);
    }
  }
}

final importProvider =
    NotifierProvider.autoDispose<ImportNotifier, ImportState>(
      ImportNotifier.new,
    );
