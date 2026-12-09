import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'push_notifications.dart';

PushInboxStore createPushInboxStore() => _FilePushInbox();

Future<Directory> _folder() async {
  final base = await getApplicationSupportDirectory();
  return Directory('`${base.path}`${Platform.pathSeparator}public-updates-v1');
}

File _file(Directory directory, String name) =>
    File(directory.path + Platform.pathSeparator + name);

Map<String, Object?> _json(PushUpdate value, {bool unread = true}) => {
  'id': value.id,
  'title': value.title,
  'body': value.body,
  'unread': unread,
};

PushInboxEntry? _parse(Object? value) {
  if (value is! Map || value['title'] is! String || value['body'] is! String) {
    return null;
  }
  final update = PushUpdate(
    id: value['id'] is String ? value['id'] as String : null,
    title: value['title'] as String,
    body: value['body'] as String,
  ).normalized;
  return update == null
      ? null
      : PushInboxEntry(update, unread: value['unread'] == true);
}

Future<void> _atomicWrite(File target, Object data) async {
  final staged = File('${target.path}.tmp');
  await staged.writeAsString(jsonEncode(data), flush: true);
  await staged.rename(target.path);
}

/// The background isolate only appends files; it never replaces the UI snapshot.
Future<void> saveBackgroundPush(PushUpdate update) async {
  final normalized = update.normalized;
  if (normalized == null) return;
  final directory = await _folder();
  await directory.create(recursive: true);
  final random = Random.secure().nextInt(1 << 31);
  final stamp = DateTime.now().microsecondsSinceEpoch;
  await _atomicWrite(
    _file(directory, 'pending-$stamp-$random.json'),
    _json(normalized),
  );
}

class _FilePushInbox implements PushInboxStore {
  @override
  Future<List<PushInboxEntry>> load() async {
    final file = _file(await _folder(), 'inbox.json');
    if (!await file.exists()) return [];
    final data = jsonDecode(await file.readAsString());
    if (data is! List) return [];
    return data.take(20).map(_parse).whereType<PushInboxEntry>().toList();
  }

  @override
  Future<void> save(List<PushInboxEntry> entries) async {
    final directory = await _folder();
    await directory.create(recursive: true);
    await _atomicWrite(_file(directory, 'inbox.json'), [
      for (final entry in entries) _json(entry.update, unread: entry.unread),
    ]);
  }

  @override
  Future<Map<String, PushUpdate?>> pending() async {
    final directory = await _folder();
    if (!await directory.exists()) return {};
    final names = await directory
        .list()
        .where(
          (entry) =>
              entry is File &&
              RegExp(r'^pending-\d+-\d+\.json$')
                  .hasMatch(entry.uri.pathSegments.last),
        )
        .map((entry) => entry.uri.pathSegments.last)
        .toList();
    names.sort();
    final pending = <String, PushUpdate?>{};
    for (final name in names) {
      // Only the latest 20 can fit in the inbox. Acknowledge older files too.
      pending[name] = null;
    }
    for (final name in names.reversed.take(20).toList().reversed) {
      try {
        pending[name] = _parse(
          jsonDecode(await _file(directory, name).readAsString()),
        )?.update;
      } on FormatException {
        // A malformed event should not block other updates.
      } on FileSystemException {
        pending.remove(name);
      }
    }
    return pending;
  }

  @override
  Future<void> acknowledge(Iterable<String> names) async {
    final directory = await _folder();
    for (final name in names) {
      if (!RegExp(r'^pending-\d+-\d+\.json$').hasMatch(name)) continue;
      try {
        await _file(directory, name).delete();
      } on PathNotFoundException {
        // Already consumed.
      }
    }
  }
}
