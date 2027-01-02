import 'dart:convert';
import 'dart:io';
import 'package:echotodo_desktop/i18n/app_locale.dart';
import 'package:echotodo_desktop/state/app_updater.dart';
import 'package:echotodo_desktop/state/workspace_controller.dart';
import 'package:echotodo_desktop/storage/workspace_repository.dart';
import 'package:echotodo_desktop/ui/journal_theme.dart';
import 'package:echotodo_desktop/ui/workspace_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    appLangNotifier.value = AppLang.zh;
  });

  test('compareAppVersions compares semantic versions accurately', () {
    expect(compareAppVersions('0.3.0', 'v0.3.1'), greaterThan(0));
    expect(compareAppVersions('v0.3.1', '0.3.1+5'), equals(0));
    expect(compareAppVersions('0.3.1', 'v0.3.0'), lessThan(0));
    expect(compareAppVersions('0.3.9', 'v0.10.0'), greaterThan(0));
    expect(compareAppVersions('0.3.1', 'v1.0.0'), greaterThan(0));
  });

  test('silent startup check stays quiet offline and detects newer release', () async {
    final offlineUpdater = AppUpdateController(
      currentVersion: '0.3.1',
      fetchManifest: (_) async => throw const SocketException('offline'),
    );
    await offlineUpdater.checkForUpdates(silent: true);
    expect(offlineUpdater.status, UpdateStatus.idle);
    expect(offlineUpdater.errorMessage, isNull);
    expect(offlineUpdater.shouldShowBanner, isFalse);

    final onlineUpdater = AppUpdateController(
      currentVersion: '0.3.0',
      fetchManifest: (_) async => jsonEncode({
        'version': 'v0.3.1',
        'sha': 'abc1234',
        'releasedAt': '2027-01-03',
        'setupUrl': '/downloads/EchoTodo-Setup-latest.exe',
        'setupSize': '16.4 MB',
        'setupReady': true,
        'portableUrl': '/downloads/EchoTodo-Windows-x64-latest.zip',
        'portableSize': '16.3 MB',
      }),
    );
    await onlineUpdater.checkForUpdates(silent: true);
    expect(onlineUpdater.status, UpdateStatus.available);
    expect(onlineUpdater.hasUpdate, isTrue);
    expect(onlineUpdater.shouldShowBanner, isTrue);
    expect(
      onlineUpdater.latest!.resolveDownloadUrl(preferSetup: true),
      'https://echotodo.pdurl.cn/downloads/EchoTodo-Setup-latest.exe',
    );

    onlineUpdater.dismissBanner();
    expect(onlineUpdater.shouldShowBanner, isFalse);
  });

  testWidgets('sidebar update pill and AccountDialog check/download flow work', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    late Directory dir;
    late WorkspaceController controller;
    File? launchedFile;

    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('echotodo-updater-ui-');
      final repo = WorkspaceRepository(dir);
      controller = WorkspaceController(repo);
      await controller.reload();
    });

    var remoteVersion = 'v0.3.1';
    final updater = AppUpdateController(
      currentVersion: '0.3.1',
      downloadDirectory: dir,
      fetchManifest: (_) async => jsonEncode({
        'version': remoteVersion,
        'setupUrl': '/downloads/EchoTodo-Setup-latest.exe',
        'setupSize': '16.4 MB',
        'setupReady': true,
      }),
      downloadFile: (uri, dest, onProgress) async {
        onProgress(50, 100);
        await dest.writeAsBytes([1, 2, 3, 4], flush: true);
        onProgress(100, 100);
        return dest;
      },
      launchInstaller: (file) async {
        launchedFile = file;
        return true;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: kSupportedAppLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: Journal.theme,
        home: WorkspacePage(controller: controller, updater: updater),
      ),
    );
    await tester.pumpAndSettle();

    // No sidebar update card when already on v0.3.1.
    expect(find.byKey(const Key('sidebar-update-card')), findsNothing);

    // Open Account & Settings dialog and click Check for Updates -> up to date.
    await tester.tap(find.byKey(const Key('account-entry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-update-section')), findsOneWidget);

    await tester.runAsync(() async {
      await updater.checkForUpdates(silent: false);
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('当前已是最新版本'), findsOneWidget);

    // Simulate new v0.3.2 published online and re-check.
    remoteVersion = 'v0.3.2';
    await tester.runAsync(() async {
      await updater.checkForUpdates(silent: false);
    });
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('update-available-card')), findsOneWidget);
    expect(find.byKey(const Key('sidebar-update-card')), findsOneWidget);

    // Trigger download & launch inside AccountDialog.
    await tester.runAsync(() async {
      final saved = await updater.downloadUpdate();
      expect(saved, isNotNull);
      final ok = await updater.launchDownloadedUpdate();
      expect(ok, isTrue);
    });
    await tester.pumpAndSettle();
    expect(launchedFile, isNotNull);
    expect(launchedFile!.path, endsWith('EchoTodo-Update-0.3.2.exe'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(() async {
      updater.dispose();
      controller.dispose();
      await controller.close();
      await dir.delete(recursive: true);
    });
  });
}
