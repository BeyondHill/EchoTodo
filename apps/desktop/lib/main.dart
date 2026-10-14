import 'dart:async';
import 'dart:ui' show AppExitResponse;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'state/workspace_controller.dart';
import 'storage/workspace_repository.dart';
import 'ui/workspace_page.dart';
import 'ui/journal_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TaskloomApp());
}

class TaskloomApp extends StatefulWidget {
  const TaskloomApp({super.key});
  @override
  State<TaskloomApp> createState() => _TaskloomAppState();
}

class _TaskloomAppState extends State<TaskloomApp> {
  WorkspaceController? _controller;
  String? _startupError;
  late final AppLifecycleListener _lifecycle;
  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        final controller = _controller;
        return controller == null || await controller.requestClose()
            ? AppExitResponse.exit
            : AppExitResponse.cancel;
      },
    );
  }

  Future<void> _initialize() async {
    try {
      final controller = WorkspaceController(
        await WorkspaceRepository.desktop(),
      );
      await controller.reload();
      if (!mounted) {
        controller.dispose();
        await controller.close();
        return;
      }
      setState(() => _controller = controller);
    } catch (_) {
      if (mounted) setState(() => _startupError = '无法打开本地数据目录，请检查系统权限后重新启动 Taskloom。');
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
    title: 'Taskloom',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: Journal.theme,
    home: _controller != null
        ? WorkspacePage(controller: _controller!)
        : Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: _startupError == null
                    ? const CircularProgressIndicator()
                    : Text(_startupError!, textAlign: TextAlign.center),
              ),
            ),
          ),
  );
}
