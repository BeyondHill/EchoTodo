import 'dart:io';
import 'package:echotodo_desktop/storage/theme_preference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('echotodo-appearance-');
  });
  tearDown(() async => directory.delete(recursive: true));

  test('重新打开恢复外观，连续选择时以最后一次为准', () async {
    final preference = ThemePreference(directory);
    for (final mode in [ThemeMode.dark, ThemeMode.light, ThemeMode.system]) {
      preference.save(ThemeMode.dark);
      preference.save(mode);
      await preference.pending;
      expect(await ThemePreference(directory).load(), mode);
    }
    expect(await directory.list().length, 1);
  });

  test('偏好缺失、内容异常或无法读写均可跟随系统', () async {
    final preference = ThemePreference(directory);
    expect(await preference.load(), ThemeMode.system);
    final file = File.fromUri(directory.uri.resolve('appearance.txt'));
    await file.writeAsString('unknown');
    expect(await preference.load(), ThemeMode.system);
    await file.writeAsBytes([0xff]);
    expect(await preference.load(), ThemeMode.system);
    final unavailable = ThemePreference(Directory(file.path));
    unavailable.save(ThemeMode.light);
    await unavailable.pending;
    expect(await unavailable.load(), ThemeMode.system);
  });
}
