@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/book/book_cache_factory.dart';

void main() {
  test(
    'browser downloads report payload bytes and delete only a match',
    () async {
      final cache = createBookPreviewCache('download-storage-test');
      addTearDown(() async {
        for (final download in await cache.downloads()) {
          await cache.remove(download);
        }
      });
      final firstBytes = Uint8List.fromList([1, 2, 3, 4]);
      await cache.write(2, 'first', firstBytes);
      final first = (await cache.downloads()).single;
      expect(first.revision, 2);
      expect(first.bytes, firstBytes.lengthInBytes);

      final secondBytes = Uint8List.fromList([1, 2, 3]);
      await cache.write(3, 'second', secondBytes);
      await cache.remove(first);
      final second = (await cache.downloads()).single;
      expect(second.revision, 3);
      expect(second.bytes, secondBytes.lengthInBytes);
      expect((await cache.read())?.$3, secondBytes);

      await cache.remove(second);
      expect(await cache.downloads(), isEmpty);
      expect(await cache.read(), isNull);
    },
  );
}
