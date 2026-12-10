import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kp_sk_app/features/book/archive_pdf_download.dart';
import 'package:kp_sk_app/features/book/archive_pdf_screen.dart';
import 'package:kp_sk_app/features/book/book_catalog.dart';
import 'package:kp_sk_app/features/book/book_catalog_screen.dart';
import 'package:kp_sk_app/features/book/book_catalog_cache_contract.dart';
import 'package:kp_sk_app/features/book/pdf_archive_store_contract.dart';
import 'package:kp_sk_app/features/book/book_download_policy.dart';
import 'package:kp_sk_app/features/book/offline_downloads_screen.dart';
import 'package:kp_sk_app/l10n/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

const _source = 'https://publisher.example/book';
const _url = 'https://publisher.example/edition.pdf';
final _book = BookCatalogEntry(
  id: 'edition',
  title: 'Book',
  year: 2026,
  availability: BookCatalogAvailability.source,
  source: Uri.parse(_source),
  pdf: Uri.parse(_url),
);
final _fixture = Uint8List.fromList(ascii.encode('%PDF-1.7\nfixture\n%%EOF\n'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a mobile PDF download asks once and cancelling sends no request',
    (tester) async {
      var requests = 0;
      final downloads = ArchivePdfDownloads(
        store: _Memory(),
        client: MockClient((_) async {
          requests++;
          return http.Response.bytes(_fixture, 200);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('en')],
          home: BookCatalogScreen(
            repository: _library(),
            allowMobileDownloads: false,
            checkDownloadConnection: () async => BookDownloadConnection.mobile,
            downloads: downloads,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, 0);
      await tester.tap(find.byKey(const ValueKey('catalog-book-edition')));
      await tester.pumpAndSettle();
      expect(requests, 0);
      await tester.tap(find.widgetWithText(FilledButton, 'Download PDF'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Download without Wi-Fi?'), findsOneWidget);
      expect(requests, 0);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(requests, 0);
      expect(await downloads.downloads(), isEmpty);
    },
  );

  testWidgets(
    'library downloads only on tap, retries, and has no offline shortcut',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final firstAttempt = Completer<http.Response>();
      var requests = 0;
      final downloads = ArchivePdfDownloads(
        store: _Memory(),
        client: MockClient((req) async {
          expect(req.url, Uri.parse(_url));
          if (++requests == 1) return firstAttempt.future;
          return http.Response.bytes(_fixture, 200);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData.dark(),
          home: BookCatalogScreen(
            repository: _library(),
            checkDownloadConnection: () async => BookDownloadConnection.wifi,
            downloads: downloads,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(requests, 0);
      final entry = find.byKey(const ValueKey('catalog-book-edition'));
      final download = find.byKey(const ValueKey('book-pdf-action-edition'));
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(requests, 0);
      await tester.ensureVisible(download);
      await tester.tap(download);
      await tester.pump();
      expect(find.text('Downloading PDF'), findsOneWidget);
      firstAttempt.complete(http.Response('Not available', 503));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Try again'), findsOneWidget);
      expect(await downloads.downloads(), isEmpty);
      await tester.ensureVisible(download);
      await tester.pumpAndSettle();
      await tester.tap(download);
      await tester.pumpAndSettle();
      expect(requests, 2);
      expect(find.widgetWithText(FilledButton, 'Open book'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Saved offline'), findsNothing);
      expect(
        find.byKey(const ValueKey('book-downloaded-edition')),
        findsOneWidget,
      );

      expect(find.textContaining('Offline downloads'), findsNothing);
      expect(await downloads.downloads(), hasLength(1));
      expect(requests, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('book menu exports either a fresh PDF or the cached copy', (
    tester,
  ) async {
    var requests = 0;
    var exported = 0;
    var acceptExport = false;
    var connection = BookDownloadConnection.mobile;
    final downloads = ArchivePdfDownloads(
      store: _Memory(),
      client: MockClient((req) async {
        expect(req.url, Uri.parse(_url));
        requests++;
        return http.Response.bytes(_fixture, 200);
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en')],
        home: BookCatalogScreen(
          repository: _library(),
          downloads: downloads,
          checkDownloadConnection: () async => connection,
          savePdfToDevice: (filename, pdf) async {
            expect(filename, '2026 - Book.pdf');
            expect(pdf, _fixture);
            exported++;
            return acceptExport;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final book = find.byKey(const ValueKey('catalog-book-edition'));
    final exportFresh = find.text('Download to phone');
    final save = find.text('Save to phone');
    await tester.tap(book);
    await tester.pumpAndSettle();
    expect(find.text('Download PDF'), findsOneWidget);
    expect(save, findsNothing);
    expect(requests, 0);
    await tester.tap(exportFresh);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(requests, 0);
    expect(exported, 0);

    connection = BookDownloadConnection.wifi;
    await tester.tap(exportFresh);
    await tester.pumpAndSettle();
    expect(exported, 1);
    expect(find.text('PDF saved to your files.'), findsNothing);
    expect(await downloads.downloads(), isEmpty);
    acceptExport = true;
    await tester.tap(exportFresh);
    await tester.pumpAndSettle();
    expect(requests, 2);
    expect(exported, 2);
    expect(find.text('PDF saved to your files.'), findsOneWidget);
    expect(await downloads.downloads(), isEmpty);

    await tester.tap(find.text('Download PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(book);
    await tester.pumpAndSettle();
    expect(find.text('Open book'), findsOneWidget);
    expect(exportFresh, findsNothing);
    expect(find.byType(ArchivePdfReader), findsNothing);
    connection = BookDownloadConnection.offline;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(exported, 3);
    expect(requests, 3);
    expect(await downloads.downloads(), hasLength(1));
    expect(find.text('PDF saved to your files.'), findsOneWidget);
  });

  testWidgets('Offline Downloads lists the saved PDF size and can remove it', (
    tester,
  ) async {
    final downloads = ArchivePdfDownloads(
      store: _Memory(),
      client: MockClient((_) async => http.Response.bytes(_fixture, 200)),
    );
    await downloads.download(_book);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en')],
        home: OfflineDownloadsScreen(archiveDownloads: downloads),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Book'), 120);
    expect(find.text('PDF · ${_fixture.length} B'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove download'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Remove Book from this device?'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Remove download'));
    await tester.pumpAndSettle();
    expect(find.text('Book'), findsNothing);
    expect(await downloads.downloads(), isEmpty);
  });

  test('PDF viewer engine opens a real one-page PDF from bytes', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => Directory.systemTemp.path,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await pdfrxFlutterInitialize();
    final data = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[];
    void object(int id, String body) {
      offsets.add(data.length);
      data.write('$id 0 obj\n$body\nendobj\n');
    }

    object(1, '<< /Type /Catalog /Pages 2 0 R >>');
    object(2, '<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
    object(3, '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] >>');
    final xref = data.length;
    data.write('xref\n0 4\n0000000000 65535 f \n');
    for (final offset in offsets) {
      data.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    data.write('trailer\n<< /Size 4 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
    final doc = await PdfDocument.openData(
      Uint8List.fromList(ascii.encode(data.toString())),
      sourceName: 'archive-test.pdf',
    );
    try {
      expect(doc.pages, hasLength(1));
      expect(doc.pages.single.width, 300);
    } finally {
      await doc.dispose();
    }
  });

  testWidgets(
    'offline PDF search and embedded chapter navigation work on both pages',
    (tester) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => Directory.systemTemp.path,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.runAsync(pdfrxFlutterInitialize);

      final pdf = StringBuffer('%PDF-1.4\n');
      final offsets = <int>[];
      void object(int id, String body) {
        offsets.add(pdf.length);
        pdf.write('$id 0 obj\n$body\nendobj\n');
      }

      object(1, '<< /Type /Catalog /Pages 2 0 R /Outlines 8 0 R >>');
      object(2, '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>');
      for (final page in [3, 4]) {
        object(
          page,
          '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 800] '
          '/Resources << /Font << /F1 5 0 R >> >> '
          '/Contents ${page + 3} 0 R >>',
        );
      }
      object(5, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
      for (final page in [6, 7]) {
        final stream = 'BT /F1 16 Tf 30 740 Td (Find this vessel.) Tj ET\n';
        object(
          page,
          '<< /Length ${stream.length} >>\nstream\n${stream}endstream',
        );
      }
      object(8, '<< /Type /Outlines /First 9 0 R /Last 9 0 R /Count 1 >>');
      object(
        9,
        '<< /Title (Second Chapter) /Parent 8 0 R /Dest [4 0 R /Fit] >>',
      );
      final xref = pdf.length;
      pdf.write('xref\n0 10\n0000000000 65535 f \n');
      for (final offset in offsets) {
        pdf.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
      }
      pdf.write(
        'trailer\n<< /Size 10 /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: const [Locale('en')],
          home: ArchivePdfReader(
            book: _book,
            pdf: Uint8List.fromList(ascii.encode(pdf.toString())),
          ),
        ),
      );

      Future<void> waitFor(Finder finder) async {
        for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(finder, findsOneWidget);
      }

      await waitFor(find.text('Page 1 of 2'));
      await tester.tap(find.byTooltip('Search in book'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'VESSEL');
      await waitFor(find.text('1 of 2'));
      await tester.tap(find.byTooltip('Next match'));
      await waitFor(find.text('2 of 2'));
      await waitFor(find.text('Page 2 of 2'));
      await tester.tap(find.byTooltip('Previous match'));
      await waitFor(find.text('1 of 2'));
      await tester.enterText(find.byType(TextField), 'zzzzzzz');
      await waitFor(find.textContaining('No matches.'));
      await tester.tap(find.byTooltip('Close search'));
      await tester.pump();
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('No matches.'), findsNothing);
      await waitFor(find.text('Page 1 of 2'));
      await tester.tap(find.byTooltip('Contents'));
      await tester.pump();
      await waitFor(find.text('Second Chapter'));
      await tester.tap(find.text('Second Chapter'));
      await waitFor(find.text('Page 2 of 2'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  test('keeps pages and direct PDF URLs distinct and rejects unsafe PDFs', () {
    String record(String pdf) => jsonEncode({
      'schema': 1,
      'revision': 4,
      'books': [
        {
          'id': 'edition',
          'title': 'Book',
          'year': 2026,
          'availability': 'source',
          'source': _source,
          'pdf': pdf,
        },
      ],
    });
    final parsed = BookCatalog.parse(record(_url)).entries.single;
    expect(parsed.source, Uri.parse(_source));
    expect(parsed.pdf, Uri.parse(_url));
    for (final url in [
      'https://publisher.example/landing',
      'https://login@publisher.example/edition.pdf',
      'http://publisher.example/edition.pdf',
      'https://publisher.example:444/edition.pdf',
    ]) {
      expect(() => BookCatalog.parse(record(url)), throwsFormatException);
    }
  });

  test(
    'loads Remote Config once without fetching PDF and preserves cache',
    () async {
      final cache = _CatalogMemory();
      final requests = <Uri>[];
      String catalogue(int revision) => jsonEncode({
        'schema': 1,
        'revision': revision,
        'books': [
          {
            'id': 'edition',
            'title': 'Book',
            'year': 2026,
            'availability': 'source',
            'source': _source,
            'pdf': _url,
          },
        ],
      });
      var remote = catalogue(4);
      final repo = BookCatalogRepository(
        loadBundled: () async => catalogue(3),
        loadRemoteConfig: () async => remote,
        endpoint: Uri.parse('https://catalog.example/catalog.json'),
        client: MockClient((req) async {
          requests.add(req.url);
          return http.Response(catalogue(3), 200);
        }),
        cache: cache,
      );
      final latest = await repo.refresh(await repo.initial());
      expect(latest.revision, 4);
      expect(requests, isEmpty);
      remote = '<html>not JSON</html>';
      expect(await repo.refresh(latest), same(latest));
      expect(await repo.initial().then((c) => c.revision), 4);
      expect(requests, [Uri.parse('https://catalog.example/catalog.json')]);
    },
  );

  test(
    'downloads only on command, validates PDF, supports offline and deletion',
    () async {
      final store = _Memory();
      final received = <Uri>[];
      var response = http.Response.bytes(_fixture, 200);
      final downloads = ArchivePdfDownloads(
        store: store,
        client: MockClient((req) async {
          expect(req.followRedirects, isFalse);
          received.add(req.url);
          return response;
        }),
      );
      expect(await downloads.read(_book.id), isNull);
      expect(received, isEmpty);
      expect(await downloads.download(_book), _fixture);
      expect(await downloads.contains(_book.id), isTrue);
      expect(await downloads.read(_book.id), _fixture);
      response = http.Response('<html>Download</html>', 200);
      await expectLater(downloads.download(_book), throwsFormatException);
      response = http.Response('%PDF-1.7\ntruncated', 200);
      await expectLater(downloads.download(_book), throwsFormatException);
      response = http.Response(
        '',
        302,
        headers: {'location': 'https://elsewhere.example/book.pdf'},
      );
      await expectLater(downloads.download(_book), throwsFormatException);
      expect(await downloads.read(_book.id), _fixture);
      expect(received, List.filled(4, Uri.parse(_url)));
      await downloads.remove(_book.id);
      expect(await downloads.read(_book.id), isNull);
    },
  );
}

BookCatalogRepository _library() => BookCatalogRepository(
  loadBundled: () async => jsonEncode({
    'schema': 1,
    'revision': 1,
    'books': [
      {
        'id': _book.id,
        'year': _book.year,
        'title': _book.title,
        'availability': 'source',
        'source': _source,
        'pdf': _url,
      },
    ],
  }),
);

class _CatalogMemory implements BookCatalogCache {
  String? saved;
  @override
  Future<String?> read() async => saved;
  @override
  Future<void> write(String value) async => saved = value;
}

class _Memory implements PdfArchiveStore {
  final files = <String, Uint8List>{};
  final metadata = <String, SavedArchivePdf>{};
  @override
  Future<bool> contains(String key) async => files.containsKey(key);
  @override
  Future<Uint8List?> read(String key) async => files[key];
  @override
  Future<void> write(String key, SavedArchivePdf info, Uint8List bytes) async {
    files[key] = bytes;
    metadata[key] = info;
  }

  @override
  Future<void> remove(String key) async {
    files.remove(key);
    metadata.remove(key);
  }

  @override
  Future<List<SavedArchivePdf>> downloads() async => metadata.values.toList();
}
