import 'dart:async';
import 'dart:ui' show AppExitResponse, PlatformDispatcher;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'i18n/app_locale.dart';
import 'state/app_updater.dart';
import 'state/workspace_controller.dart';
import 'storage/theme_preference.dart';
import 'storage/workspace_repository.dart';
import 'ui/workspace_page.dart';
import 'ui/journal_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const EchoTodoApp());
}

class EchoTodoApp extends StatefulWidget {
  const EchoTodoApp({super.key});
  @override
  State<EchoTodoApp> createState() => _EchoTodoAppState();
}

class _EchoTodoAppState extends State<EchoTodoApp> {
  WorkspaceController? _controller;
  AppUpdateController? _updater;
  String? _startupError;
  late final ThemePreference _appearance;
  LocalePreference? _localePref;
  ThemeMode _themeMode = ThemeMode.system;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        final controller = _controller;
        if (controller == null) return AppExitResponse.exit;
        await _appearance.pending;
        await (_localePref?.pending ?? Future.value());
        return await controller.requestClose()
            ? AppExitResponse.exit
            : AppExitResponse.cancel;
      },
    );
  }

  Future<void> _initialize() async {
    try {
      final repository = await WorkspaceRepository.desktop();
      final controller = WorkspaceController(repository);
      final updater = AppUpdateController(
        downloadDirectory: repository.directory,
      );
      _appearance = ThemePreference(repository.directory);
      final localePref = LocalePreference(repository.directory);
      _localePref = localePref;
      final modeFuture = _appearance.load();
      final langFuture = localePref.load();
      await controller.reload();
      _themeMode = await modeFuture;
      final loadedLocale = await langFuture;
      appLangIsAutoNotifier.value = loadedLocale.isAuto;
      appLangNotifier.value = loadedLocale.lang;
      if (!mounted) {
        updater.dispose();
        controller.dispose();
        await controller.close();
        return;
      }
      setState(() {
        _controller = controller;
        _updater = updater;
      });
      unawaited(updater.checkForUpdates(silent: true));
    } catch (_) {
      if (mounted) {
        setState(
          () => _startupError = dtr(
            '无法打开本地数据目录，请检查系统权限后重新启动回响。',
            'Unable to open local data folder. Please check OS permissions and restart EchoTodo.',
            'ローカルデータフォルダを開けませんでした。権限を確認して再起動してください。',
            '로컬 데이터 폴더를 열 수 없습니다. 시스템 권한을 확인한 뒤 다시 시작해 주세요.',
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _updater?.dispose();
    final controller = _controller;
    controller?.dispose();
    if (controller != null) unawaited(controller.close());
    super.dispose();
  }

  void _handleLanguageChanged(AppLang? next) {
    if (next == null) {
      appLangIsAutoNotifier.value = true;
      appLangNotifier.value = resolveSystemAppLang(
        PlatformDispatcher.instance.locale,
      );
      _localePref?.save(null);
    } else {
      appLangIsAutoNotifier.value = false;
      appLangNotifier.value = next;
      _localePref?.save(next);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppLang>(
    valueListenable: appLangNotifier,
    builder: (context, lang, _) => MaterialApp(
      title: lang == AppLang.zh ? '回响' : 'EchoTodo',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        scrollbars: false,
      ),
      locale: lang.flutterLocale,
      supportedLocales: kSupportedAppLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: Journal.theme,
      darkTheme: Journal.darkTheme,
      themeMode: _themeMode,
      home: _controller != null
          ? WorkspacePage(
              controller: _controller!,
              updater: _updater,
              themeMode: _themeMode,
              onThemeChanged: (mode) {
                setState(() => _themeMode = mode);
                _appearance.save(mode);
              },
              onLanguageChanged: _handleLanguageChanged,
            )
          : Scaffold(
              body: Center(
                child: _startupError != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _startupError!,
                          textAlign: TextAlign.center,
                        ),
                      )
                    : const ExcludeSemantics(
                        child: CircularProgressIndicator(),
                      ),
              ),
            ),
    ),
  );
}
