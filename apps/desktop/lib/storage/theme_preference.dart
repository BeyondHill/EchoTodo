import 'dart:io';
import 'package:flutter/material.dart' show ThemeMode;

/// Kept outside the versioned task and focus data.
class ThemePreference {
  final File _file;
  Future<void> _pending = Future.value();
  Future<void> get pending => _pending;

  ThemePreference(Directory directory)
    : _file = File.fromUri(directory.uri.resolve('appearance.txt'));

  Future<ThemeMode> load() async {
    try {
      if (await _file.length() > 16) return ThemeMode.system;
      return switch ((await _file.readAsString()).trim()) {
        'dark' => ThemeMode.dark,
        'light' => ThemeMode.light,
        _ => ThemeMode.system,
      };
    } on IOException {
      return ThemeMode.system;
    } on FormatException {
      return ThemeMode.system;
    }
  }

  void save(ThemeMode mode) {
    _pending = _pending.then((_) async {
      try {
        await _file.writeAsString(mode.name, flush: true);
      } on IOException {
        // Keep the selected mode for this session even on a read-only volume.
      }
    });
  }
}
