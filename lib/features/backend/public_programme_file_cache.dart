import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'api_models.dart';
import 'conference_api.dart';

/// Caches only the public programme, never account data or credentials.
class PublicProgrammeFileCache {
  PublicProgrammeFileCache({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;

  Future<File> _file() async {
    final directory = await _directory();
    return File(
      '${directory.path}${Platform.pathSeparator}public-programme-v1.json',
    );
  }

  Future<PublicProgrammeSnapshot?> read(String origin) async {
    final file = await _file();
    if (!await file.exists()) return null;
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (data['origin'] != origin) return null;
    return PublicProgrammeSnapshot(
      parseProgramme(data['programme']),
      DateTime.parse(data['fetchedAt'] as String).toUtc(),
      schedulePublished: data['schedulePublished'] as bool?,
    );
  }

  Future<void> write(String origin, PublicProgrammeSnapshot snapshot) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.tmp');
    await staged.writeAsString(
      jsonEncode({
        'origin': origin,
        'fetchedAt': snapshot.fetchedAt.toUtc().toIso8601String(),
        'schedulePublished': snapshot.schedulePublished,
        'programme': snapshot.items.map((item) => item.toPublicJson()).toList(),
      }),
      flush: true,
    );
    await staged.rename(file.path);
  }
}
