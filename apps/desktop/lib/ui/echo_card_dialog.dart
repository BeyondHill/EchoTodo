import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'journal_theme.dart';
import 'note_dialog.dart';

class EchoCardMetric {
  final String label;
  final String value;
  const EchoCardMetric(this.label, this.value);
}

class EchoCardDialog extends StatefulWidget {
  final String badge;
  final String title;
  final String subtitle;
  final List<EchoCardMetric> metrics;
  final String footerDate;
  final String fileStem;
  final Directory? outputDir;

  const EchoCardDialog({
    super.key,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.metrics,
    required this.footerDate,
    required this.fileStem,
    this.outputDir,
  });

  @override
  State<EchoCardDialog> createState() => _EchoCardDialogState();
}

class _EchoCardDialogState extends State<EchoCardDialog> {
  final _cardKey = GlobalKey();
  bool _saving = false;
  String? _savedPath;
  String? _error;

  Future<void> _exportPng() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        throw const FormatException('无法截取纪念卡画面，请重试');
      }
      final image = await boundary.toImage(pixelRatio: 2.2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw const FormatException('生成 PNG 数据失败');
      }
      final baseDir =
          widget.outputDir ??
          Directory(
            '${Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? Directory.current.path}${Platform.pathSeparator}Pictures${Platform.pathSeparator}EchoTodo-Cards',
          );
      if (!await baseDir.exists()) {
        await baseDir.create(recursive: true);
      }
      final safeStem = widget.fileStem.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final file = File(
        '${baseDir.path}${Platform.pathSeparator}$safeStem.png',
      );
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
      if (!mounted) return;
      setState(() => _savedPath = file.path);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '保存纪念卡失败：$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    final dark = colors.brightness == Brightness.dark;
    final bgOuter = dark ? const Color(0xff131c28) : const Color(0xfff4f1ea);
    final bgCard = dark ? const Color(0xff1a2535) : const Color(0xfffffdf8);
    final tileBg = dark ? const Color(0xff202e42) : const Color(0xfff7f4ec);
    final accent = dark ? const Color(0xff8cc2eb) : const Color(0xff285e89);

    return NoteDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('手帐回响纪念卡', style: Journal.heading(20))),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              RepaintBoundary(
                key: _cardKey,
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: bgOuter,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: bgCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: .85),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                widget.badge,
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              width: 46,
                              height: 46,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: accent.withValues(alpha: .12),
                                border: Border.all(
                                  color: accent.withValues(alpha: .55),
                                ),
                              ),
                              child: Text(
                                '回响',
                                style: TextStyle(
                                  color: accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(widget.title, style: Journal.heading(22)),
                        const SizedBox(height: 8),
                        Text(
                          widget.subtitle,
                          style: TextStyle(
                            color: context.muted,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                        if (widget.metrics.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              for (var i = 0; i < widget.metrics.length; i++) ...[
                                if (i > 0) const SizedBox(width: 10),
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: tileBg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: colors.outlineVariant.withValues(
                                          alpha: .7,
                                        ),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          widget.metrics[i].label,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: context.muted,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          widget.metrics[i].value,
                                          style: const TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                        const SizedBox(height: 18),
                        Divider(
                          color: colors.outlineVariant.withValues(alpha: .8),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              '念念不忘，必有回响 · EchoTodo',
                              style: TextStyle(
                                fontSize: 12,
                                color: accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              widget.footerDate,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.muted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12.5,
                  ),
                ),
              ],
              if (_savedPath != null) ...[
                const SizedBox(height: 10),
                Text(
                  '已保存到：$_savedPath',
                  style: TextStyle(color: colors.primary, fontSize: 12.5),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _saving ? null : _exportPng,
                    icon: const Icon(Icons.download_rounded, size: 17),
                    label: Text(_saving ? '保存中…' : '保存 PNG 图片'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
