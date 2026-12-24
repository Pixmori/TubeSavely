import 'dart:io';

import 'package:path/path.dart' as p;

Future<String> publishMediaOutput(File temporaryFile, String targetPath) async {
  final extension = p.extension(targetPath);
  final stem = p.withoutExtension(targetPath);
  for (var suffix = 0; ; suffix++) {
    final output = File(suffix == 0 ? targetPath : '$stem ($suffix)$extension');
    try {
      await output.create(exclusive: true);
    } on PathExistsException {
      continue;
    }
    try {
      return (await temporaryFile.rename(output.path)).path;
    } catch (_) {
      await output.delete();
      rethrow;
    }
  }
}
