import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/book/book_download_policy.dart';

void main() {
  test('native Wi-Fi takes priority, and Ethernet is known wired', () {
    expect(
      classifyBookDownloadConnection([
        ConnectivityResult.wifi,
        ConnectivityResult.mobile,
      ], web: false),
      BookDownloadConnection.wifi,
    );
    expect(
      classifyBookDownloadConnection([ConnectivityResult.ethernet], web: false),
      BookDownloadConnection.wired,
    );
  });

  test('simulated Wi-Fi from a browser or other transports is unknown', () {
    expect(
      classifyBookDownloadConnection([ConnectivityResult.wifi], web: true),
      BookDownloadConnection.unknown,
    );
    expect(
      classifyBookDownloadConnection([ConnectivityResult.vpn], web: false),
      BookDownloadConnection.unknown,
    );
    expect(
      classifyBookDownloadConnection([ConnectivityResult.none], web: true),
      BookDownloadConnection.offline,
    );
    expect(
      classifyBookDownloadConnection([
        ConnectivityResult.satellite,
      ], web: false),
      BookDownloadConnection.mobile,
    );
  });

  test('default manual policy confirms if Wi-Fi could not be established', () {
    for (final connection in [
      BookDownloadConnection.mobile,
      BookDownloadConnection.unknown,
    ]) {
      expect(
        bookDownloadDecision(
          connection,
          allowMobileDownloads: false,
          manual: true,
        ),
        BookDownloadDecision.confirm,
      );
      expect(
        bookDownloadDecision(
          connection,
          allowMobileDownloads: true,
          manual: true,
        ),
        BookDownloadDecision.allow,
      );
    }
    expect(
      bookDownloadDecision(
        BookDownloadConnection.offline,
        allowMobileDownloads: true,
        manual: true,
      ),
      BookDownloadDecision.offline,
    );
  });

  test('future unattended callers need known connectivity and consent', () {
    expect(
      bookDownloadDecision(
        BookDownloadConnection.wifi,
        allowMobileDownloads: false,
        manual: false,
      ),
      BookDownloadDecision.allow,
    );
    expect(
      bookDownloadDecision(
        BookDownloadConnection.mobile,
        allowMobileDownloads: false,
        manual: false,
      ),
      BookDownloadDecision.defer,
    );
    expect(
      bookDownloadDecision(
        BookDownloadConnection.mobile,
        allowMobileDownloads: true,
        manual: false,
      ),
      BookDownloadDecision.allow,
    );
    expect(
      bookDownloadDecision(
        BookDownloadConnection.unknown,
        allowMobileDownloads: true,
        manual: false,
      ),
      BookDownloadDecision.defer,
    );
  });
}
