export interface EchoCardOptions {
  badge: string;
  title: string;
  subtitle: string;
  metrics: { label: string; value: string }[];
  footerDate: string;
  fileName: string;
  dark?: boolean;
  stamp?: string;
  signature?: string;
}

function drawRoundedRect(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  w: number,
  h: number,
  r: number,
) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

function wrapText(
  ctx: CanvasRenderingContext2D,
  text: string,
  x: number,
  y: number,
  maxWidth: number,
  lineHeight: number,
  maxLines: number,
): number {
  const chars = [...text];
  let line = '';
  let lines = 0;
  let cursorY = y;
  for (let i = 0; i < chars.length; i++) {
    const test = line + chars[i];
    if (ctx.measureText(test).width > maxWidth && line) {
      lines++;
      if (lines >= maxLines) {
        ctx.fillText(line.slice(0, -1) + '…', x, cursorY);
        return cursorY + lineHeight;
      }
      ctx.fillText(line, x, cursorY);
      line = chars[i] ?? '';
      cursorY += lineHeight;
    } else {
      line = test;
    }
  }
  if (line) {
    ctx.fillText(line, x, cursorY);
    cursorY += lineHeight;
  }
  return cursorY;
}

export function exportEchoCardPng(options: EchoCardOptions): boolean {
  if (typeof document === 'undefined') return false;
  const width = 1080;
  const height = 720;
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext('2d');
  if (!ctx) return false;

  const dark = Boolean(options.dark);
  const bgOuter = dark ? '#131c28' : '#f4f1ea';
  const bgCard = dark ? '#1a2535' : '#fffdf8';
  const ink = dark ? '#ebf2f8' : '#263442';
  const muted = dark ? '#9bb0c4' : '#6c7c8c';
  const accent = dark ? '#8cc2eb' : '#285e89';
  const accentSoft = dark ? 'rgba(140, 194, 235, 0.16)' : 'rgba(40, 94, 137, 0.11)';
  const line = dark ? 'rgba(218, 232, 245, 0.14)' : 'rgba(38, 52, 66, 0.12)';
  const tileBg = dark ? '#202e42' : '#f7f4ec';

  // Outer warm paper background
  ctx.fillStyle = bgOuter;
  ctx.fillRect(0, 0, width, height);

  // Subtle dot-grid texture
  ctx.fillStyle = dark ? 'rgba(255,255,255,0.04)' : 'rgba(40,94,137,0.06)';
  for (let gx = 24; gx < width; gx += 28) {
    for (let gy = 24; gy < height; gy += 28) {
      ctx.beginPath();
      ctx.arc(gx, gy, 1.3, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  // Main postcard surface
  ctx.save();
  ctx.shadowColor = dark ? 'rgba(0,0,0,0.45)' : 'rgba(38,52,66,0.10)';
  ctx.shadowBlur = 32;
  ctx.shadowOffsetY = 12;
  drawRoundedRect(ctx, 56, 52, width - 112, height - 104, 28);
  ctx.fillStyle = bgCard;
  ctx.fill();
  ctx.restore();

  drawRoundedRect(ctx, 56, 52, width - 112, height - 104, 28);
  ctx.strokeStyle = line;
  ctx.lineWidth = 2;
  ctx.stroke();

  // Top decorative stamp circle
  ctx.save();
  ctx.beginPath();
  ctx.arc(width - 140, 136, 42, 0, Math.PI * 2);
  ctx.fillStyle = accentSoft;
  ctx.fill();
  ctx.strokeStyle = accent;
  ctx.setLineDash([4, 4]);
  ctx.lineWidth = 2;
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.fillStyle = accent;
  ctx.font = '600 22px "PingFang SC", "Microsoft YaHei", serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(options.stamp || '回响', width - 140, 136);
  ctx.restore();

  // Badge pill
  ctx.font = '600 20px "PingFang SC", "Microsoft YaHei", sans-serif';
  const badgeText = options.badge || '回响纪念';
  const badgeW = Math.max(120, ctx.measureText(badgeText).width + 36);
  drawRoundedRect(ctx, 108, 102, badgeW, 42, 21);
  ctx.fillStyle = accentSoft;
  ctx.fill();
  ctx.fillStyle = accent;
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  ctx.fillText(badgeText, 126, 123);

  // Title
  ctx.fillStyle = ink;
  ctx.font = '700 44px "Songti SC", "STSong", "Noto Serif SC", "Microsoft YaHei", serif';
  ctx.textBaseline = 'top';
  const afterTitleY = wrapText(ctx, options.title, 108, 174, width - 310, 58, 2);

  // Subtitle
  ctx.fillStyle = muted;
  ctx.font = '400 24px "PingFang SC", "Microsoft YaHei", sans-serif';
  wrapText(ctx, options.subtitle, 108, afterTitleY + 12, width - 230, 36, 2);

  // Metrics grid
  const metrics = options.metrics.slice(0, 4);
  if (metrics.length > 0) {
    const gap = 20;
    const totalW = width - 216;
    const cardW = (totalW - gap * (metrics.length - 1)) / metrics.length;
    const cardY = 398;
    const cardH = 140;
    metrics.forEach((m, idx) => {
      const cx = 108 + idx * (cardW + gap);
      drawRoundedRect(ctx, cx, cardY, cardW, cardH, 18);
      ctx.fillStyle = tileBg;
      ctx.fill();
      ctx.strokeStyle = line;
      ctx.lineWidth = 1.5;
      ctx.stroke();

      ctx.fillStyle = muted;
      ctx.font = '400 19px "PingFang SC", "Microsoft YaHei", sans-serif';
      ctx.fillText(m.label, cx + 22, cardY + 28);

      ctx.fillStyle = ink;
      ctx.font = '700 34px "PingFang SC", "Microsoft YaHei", sans-serif';
      ctx.fillText(m.value, cx + 22, cardY + 68);
    });
  }

  // Footer divider & signature
  ctx.beginPath();
  ctx.moveTo(108, 584);
  ctx.lineTo(width - 108, 584);
  ctx.strokeStyle = line;
  ctx.lineWidth = 1.5;
  ctx.stroke();

  ctx.fillStyle = accent;
  ctx.font = '600 21px "Songti SC", "Microsoft YaHei", serif';
  ctx.textAlign = 'left';
  ctx.fillText(options.signature || '念念不忘，必有回响 · EchoTodo 回响', 108, 606);

  ctx.fillStyle = muted;
  ctx.font = '400 19px "PingFang SC", "Microsoft YaHei", sans-serif';
  ctx.textAlign = 'right';
  ctx.fillText(options.footerDate, width - 108, 608);

  const url = canvas.toDataURL('image/png');
  const link = document.createElement('a');
  link.href = url;
  link.download = options.fileName.endsWith('.png') ? options.fileName : `${options.fileName}.png`;
  link.click();
  return true;
}
