import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../i18n/app_locale.dart';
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
        throw FormatException(
          dtr(
            '无法截取纪念卡画面，请重试',
            'Could not capture keepsake card, please try again',
            '記念カードをキャプチャできませんでした。もう一度お試しください',
            '기념 카드를 캡처할 수 없습니다. 다시 시도해 주세요',
          ),
        );
      }
      final image = await boundary.toImage(pixelRatio: 2.2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw FormatException(
          dtr(
            '生成 PNG 数据失败',
            'Failed to generate PNG data',
            'PNG データの生成に失敗しました',
            'PNG 데이터 생성에 실패했습니다',
          ),
        );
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
      setState(
        () => _error = dtr(
          '保存纪念卡失败：$e',
          'Failed to save keepsake card: $e',
          '記念カードの保存に失敗しました：$e',
          '기념 카드 저장 실패: $e',
        ),
      );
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
                  Expanded(
                    child: Text(
                      dtr(
                        '手帐回响纪念卡',
                        'Echo Keepsake Card',
                        '手帳エコー記念カード',
                        '다이어리 메아리 기념 카드',
                      ),
                      style: Journal.heading(20),
                    ),
                  ),
                  IconButton(
                    tooltip: dtr('关闭', 'Close', '閉じる', '닫기'),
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
                                dtr('回响', 'Echo', '回響', '메아리'),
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
                              dtr(
                                '念念不忘，必有回响 · EchoTodo',
                                'Every small step leaves an echo · EchoTodo',
                                '想いを重ねれば、きっと響く · EchoTodo',
                                '꾸준한 마음은 반드시 메아리로 돌아옵니다 · EchoTodo',
                              ),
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
                  dtr(
                    '已保存到：$_savedPath',
                    'Saved to: $_savedPath',
                    '保存先：$_savedPath',
                    '저장 위치: $_savedPath',
                  ),
                  style: TextStyle(color: colors.primary, fontSize: 12.5),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(dtr('关闭', 'Close', '閉じる', '닫기')),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _saving ? null : _exportPng,
                    icon: const Icon(Icons.download_rounded, size: 17),
                    label: Text(
                      _saving
                          ? dtr('保存中…', 'Saving…', '保存中…', '저장 중…')
                          : dtr(
                              '保存 PNG 图片',
                              'Save PNG Image',
                              'PNG 画像を保存',
                              'PNG 이미지 저장',
                            ),
                    ),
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
