import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'contact_draft.dart';

ContactDraftStore createContactDraftStore() => _FileContactDraft();

class _FileContactDraft implements ContactDraftStore {
  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    return File(
      '${directory.path}${Platform.pathSeparator}contact-draft-v1.json',
    );
  }

  @override
  Future<ContactDraft> read() async {
    final file = await _file();
    return await file.exists()
        ? ContactDraft.fromJson(
            jsonDecode(await file.readAsString()) as Map<String, dynamic>,
          )
        : ContactDraft();
  }

  @override
  Future<void> write(ContactDraft value) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final staged = File('${file.path}.tmp');
    await staged.writeAsString(jsonEncode(value.toJson()), flush: true);
    await staged.rename(file.path);
  }
}
