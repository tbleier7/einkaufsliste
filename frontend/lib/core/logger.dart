// <module>
// The app's logging: the shared logger every layer writes to, the day's log
// file under the documents directory that mirrors it, and a one-line summary
// of the auth session that never prints a whole token.
// </module>

import 'dart:io';

import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _output = _AppOutput();

final Logger log = Logger(
  printer: PrettyPrinter(
    methodCount: 0,
    errorMethodCount: 8,
    lineLength: 100,
    colors: false,
    printEmojis: false,
    dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
  ),
  output: _output,
);

// <description>
// The app's logging entry point: the shared logger every layer writes to, the
// day's log file it opens under the documents directory, and a one-line
// summary of the current auth session that never prints a whole token.
// </description>
/// Returns the path of the current log file, or null before [initLogger] runs.
String? get logFilePath => _output._file?.path;

Future<void> initLogger() async {
  final dir = await getApplicationDocumentsDirectory();
  final logsDir = Directory('${dir.path}/logs');
  await logsDir.create(recursive: true);
  final date = DateTime.now().toIso8601String().substring(0, 10);
  final file = File('${logsDir.path}/app_$date.log');
  _output.setFile(file);
}

// <description>
// The logger's sink: mirrors every emitted line to the console and to the
// day's log file on disk, owning that file handle from the moment logging is
// initialised until it is flushed and closed.
// </description>
class _AppOutput extends LogOutput {
  File? _file;
  IOSink? _sink;

  void setFile(File file) {
    _file = file;
    _sink = file.openWrite(mode: FileMode.append);
  }

  @override
  void output(OutputEvent event) {
    for (final line in event.lines) {
      // ignore: avoid_print
      print(line);
      try {
        _sink?.writeln(line);
      } catch (_) {}
    }
  }

  @override
  Future<void> destroy() async {
    await _sink?.flush();
    await _sink?.close();
    await super.destroy();
  }
}

String describeSession(GoTrueClient auth) {
  final s = auth.currentSession;
  final u = auth.currentUser;
  if (s == null) return 'session=null user=${u?.id ?? "null"}';
  return 'session(expired=${s.isExpired}, expiresAt=${s.expiresAt}, '
      'user=${s.user.id})';
}
