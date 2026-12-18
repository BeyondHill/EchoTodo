import 'dart:async';
import 'dart:ui' show AppExitResponse;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
  String? _startupError;
  late final ThemePreference _appearance;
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
      _appearance = ThemePreference(repository.directory);
      final mode = _appearance.load();
      await controller.reload();
      _themeMode = await mode;
      if (!mounted) {
        controller.dispose();
        await controller.close();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      if (mounted) setState(() => _startupError = '无法打开本地数据目录，请检查系统权限后重新启动回响。');
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    final controller = _controller;
    controller?.dispose();
    if (controller != null) unawaited(controller.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '回响',
    debugShowCheckedModeBanner: false,
    scrollBehavior: const MaterialScrollBehavior().copyWith(scrollbars: false),
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: Journal.theme,
    darkTheme: Journal.darkTheme,
    themeMode: _themeMode,
    home: _controller != null
        ? WorkspacePage(
            controller: _controller!,
            themeMode: _themeMode,
            onThemeChanged: (mode) {
              setState(() => _themeMode = mode);
              _appearance.save(mode);
            },
          )
        : Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: _startupError == null
                    ? const ExcludeSemantics(
                        child: CircularProgressIndicator(),
                      )
                    : Text(_startupError!, textAlign: TextAlign.center),
              ),
            ),
          ),
  );
}
