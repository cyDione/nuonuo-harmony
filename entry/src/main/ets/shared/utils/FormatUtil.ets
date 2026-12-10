export class FormatUtil {
  public static relativeTime(ts: number): string {
    if (!ts || ts <= 0) {
      return '';
    }
    const now: number = Date.now();
    const diffSec: number = Math.floor((now - ts) / 1000);
    if (diffSec < 45) {
      return '刚刚';
    }
    if (diffSec < 3600) {
      return `${Math.floor(diffSec / 60)} 分钟前`;
    }
    const d: Date = new Date(ts);
    const today: Date = new Date(now);
    const hh: string = String(d.getHours()).padStart(2, '0');
    const mm: string = String(d.getMinutes()).padStart(2, '0');
    if (d.getFullYear() === today.getFullYear() &&
      d.getMonth() === today.getMonth() &&
      d.getDate() === today.getDate()) {
      return `${hh}:${mm}`;
    }
    const yesterday: Date = new Date(now - 86400000);
    if (d.getFullYear() === yesterday.getFullYear() &&
      d.getMonth() === yesterday.getMonth() &&
      d.getDate() === yesterday.getDate()) {
      return `昨天 ${hh}:${mm}`;
    }
    const mo: string = String(d.getMonth() + 1).padStart(2, '0');
    const dy: string = String(d.getDate()).padStart(2, '0');
    return `${mo}-${dy} ${hh}:${mm}`;
  }

  /**
   * Compact single-line timestamp for narrow conversation sidebars (never wraps vertically).
   */
  public static shortRelativeTime(ts: number): string {
    if (!ts || ts <= 0) {
      return '';
    }
    const now: number = Date.now();
    const diffSec: number = Math.floor((now - ts) / 1000);
    if (diffSec < 45) {
      return '刚刚';
    }
    if (diffSec < 3600) {
      return `${Math.floor(diffSec / 60)}分钟`;
    }
    const d: Date = new Date(ts);
    const today: Date = new Date(now);
    const hh: string = String(d.getHours()).padStart(2, '0');
    const mm: string = String(d.getMinutes()).padStart(2, '0');
    if (d.getFullYear() === today.getFullYear() &&
      d.getMonth() === today.getMonth() &&
      d.getDate() === today.getDate()) {
      return `${hh}:${mm}`;
    }
    const yesterday: Date = new Date(now - 86400000);
    if (d.getFullYear() === yesterday.getFullYear() &&
      d.getMonth() === yesterday.getMonth() &&
      d.getDate() === yesterday.getDate()) {
      return '昨天';
    }
    const mo: string = String(d.getMonth() + 1).padStart(2, '0');
    const dy: string = String(d.getDate()).padStart(2, '0');
    return `${mo}-${dy}`;
  }

  public static fileSize(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`;
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    }
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  }

  public static fileExtension(name: string): string {
    const idx: number = name.lastIndexOf('.');
    if (idx < 0 || idx >= name.length - 1) {
      return 'FILE';
    }
    return name.substring(idx + 1).toUpperCase().slice(0, 5);
  }

  /**
   * Middle-truncates a filename or long identifier by Unicode code points so both the leading stem
   * and the trailing extension/version suffix remain legible without splitting surrogate pairs.
   */
  public static middleTruncate(raw: string, maxChars: number = 24): string {
    if (!raw || raw.length === 0) {
      return '';
    }
    const limit: number = Number.isFinite(maxChars) ? Math.floor(maxChars) : 24;
    const codePoints: Array<string> = Array.from(raw);
    if (codePoints.length <= limit) {
      return raw;
    }
    if (limit < 9) {
      const keep: number = Math.max(1, limit - 1);
      return `${codePoints.slice(0, keep).join('')}\u2026`;
    }

    let lastDotIdx: number = -1;
    for (let i: number = codePoints.length - 1; i >= 0; i--) {
      if (codePoints[i] === '.') {
        lastDotIdx = i;
        break;
      }
    }

    const extLen: number = lastDotIdx > 0 ? codePoints.length - 1 - lastDotIdx : 0;
    const hasValidExt: boolean = lastDotIdx > 0 && extLen >= 1 && extLen <= 8;

    let tailLen: number;
    if (hasValidExt) {
      const extWithDotCodePointLen: number = extLen + 1;
      tailLen = Math.min(Math.max(extWithDotCodePointLen + 3, 7), Math.floor((limit - 1) / 2));
    } else {
      tailLen = Math.max(4, Math.floor((limit - 1) * 0.35));
    }

    const headLen: number = Math.max(3, limit - 1 - tailLen);
    const head: string = codePoints.slice(0, headLen).join('');
    const tail: string = codePoints.slice(codePoints.length - tailLen).join('');
    return `${head}\u2026${tail}`;
  }

  public static artifactCategory(name: string, isText: boolean): string {
    const lower: string = name.toLowerCase();
    if (lower.endsWith('.html') || lower.endsWith('.htm')) {
      return '网页';
    }
    if (lower.endsWith('.csv') || lower.endsWith('.xlsx') || lower.endsWith('.tsv')) {
      return '表格';
    }
    if (lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg') ||
      lower.endsWith('.webp') || lower.endsWith('.gif') || lower.endsWith('.svg')) {
      return '图片';
    }
    if (isText || lower.endsWith('.md') || lower.endsWith('.txt') || lower.endsWith('.pdf')) {
      return '文档';
    }
    return '其他';
  }

  public static guessMime(fileName: string): string {
    const lower: string = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.md') || lower.endsWith('.markdown')) return 'text/markdown';
    if (lower.endsWith('.txt') || lower.endsWith('.log')) return 'text/plain';
    if (lower.endsWith('.json')) return 'application/json';
    if (lower.endsWith('.csv') || lower.endsWith('.tsv')) return 'text/csv';
    if (lower.endsWith('.html') || lower.endsWith('.htm')) return 'text/html';
    if (lower.endsWith('.zip')) return 'application/zip';
    if (lower.endsWith('.xlsx')) return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    if (lower.endsWith('.docx')) return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    if (lower.endsWith('.mp3')) return 'audio/mpeg';
    if (lower.endsWith('.wav')) return 'audio/wav';
    if (lower.endsWith('.m4a')) return 'audio/mp4';
    if (lower.endsWith('.aac')) return 'audio/aac';
    if (lower.endsWith('.ogg')) return 'audio/ogg';
    if (lower.endsWith('.flac')) return 'audio/flac';
    if (lower.endsWith('.opus')) return 'audio/opus';
    if (lower.endsWith('.mp4') || lower.endsWith('.m4v')) return 'video/mp4';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.mkv')) return 'video/x-matroska';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.ts')) return 'video/mp2t';
    return 'application/octet-stream';
  }

  public static isImageAttachment(mime: string, fileName: string): boolean {
    const m: string = (mime || '').toLowerCase();
    if (m === 'image/png' || m === 'image/jpeg' || m === 'image/webp' ||
      m === 'image/gif' || m === 'image/svg+xml' || m.startsWith('image/')) {
      return true;
    }
    const lower: string = (fileName || '').toLowerCase();
    return lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg') ||
      lower.endsWith('.webp') || lower.endsWith('.gif') || lower.endsWith('.svg');
  }

  public static isSvgAttachment(mime: string, fileName: string): boolean {
    const m: string = (mime || '').toLowerCase();
    const lower: string = (fileName || '').toLowerCase();
    return m === 'image/svg+xml' || lower.endsWith('.svg');
  }

  public static isVideoAttachment(mime: string, fileName: string): boolean {
    const m: string = (mime || '').toLowerCase();
    if (m.startsWith('video/')) {
      return true;
    }
    const lower: string = (fileName || '').toLowerCase();
    return lower.endsWith('.mp4') || lower.endsWith('.mov') || lower.endsWith('.mkv') ||
      lower.endsWith('.webm') || lower.endsWith('.m4v');
  }

  public static isAudioAttachment(mime: string, fileName: string): boolean {
    const m: string = (mime || '').toLowerCase();
    if (m.startsWith('audio/')) {
      return true;
    }
    const lower: string = (fileName || '').toLowerCase();
    return lower.endsWith('.mp3') || lower.endsWith('.wav') || lower.endsWith('.m4a') ||
      lower.endsWith('.aac') || lower.endsWith('.ogg') || lower.endsWith('.flac') ||
      lower.endsWith('.opus');
  }

  public static formatDurationMs(durationMs: number): string {
    if (!Number.isFinite(durationMs) || durationMs <= 0) {
      return '0:00';
    }
    const totalSec: number = Math.max(0, Math.round(durationMs / 1000));
    const hrs: number = Math.floor(totalSec / 3600);
    const mins: number = Math.floor((totalSec % 3600) / 60);
    const secs: number = totalSec % 60;
    if (hrs > 0) {
      return `${hrs}:${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
    }
    return `${mins}:${String(secs).padStart(2, '0')}`;
  }

  public static fileIconName(mime: string, fileName: string): string {
    if (FormatUtil.isAudioAttachment(mime, fileName)) {
      return 'music';
    }
    if (FormatUtil.isVideoAttachment(mime, fileName)) {
      return 'film';
    }
    const m: string = (mime || '').toLowerCase();
    const lower: string = (fileName || '').toLowerCase();
    if (m.indexOf('csv') >= 0 || m.indexOf('sheet') >= 0 || m.indexOf('excel') >= 0 ||
      lower.endsWith('.csv') || lower.endsWith('.tsv') || lower.endsWith('.xlsx') || lower.endsWith('.xls')) {
      return 'table';
    }
    if (m.indexOf('html') >= 0 || lower.endsWith('.html') || lower.endsWith('.htm')) {
      return 'globe';
    }
    if (m.indexOf('pdf') >= 0 || m.indexOf('text') >= 0 || m.indexOf('json') >= 0 ||
      m.indexOf('markdown') >= 0 || m.indexOf('word') >= 0 || m.indexOf('document') >= 0 ||
      lower.endsWith('.pdf') || lower.endsWith('.md') || lower.endsWith('.txt') ||
      lower.endsWith('.json') || lower.endsWith('.docx')) {
      return 'file_text';
    }
    return 'paperclip';
  }

  public static usdLabel(costUsd: number | null): string {
    if (costUsd === null || costUsd === undefined) {
      return '--';
    }
    if (costUsd < 0.01) {
      return `$${costUsd.toFixed(4)}`;
    }
    return `$${costUsd.toFixed(2)}`;
  }

  public static formatThousands(value: number): string {
    if (!Number.isFinite(value)) {
      return '0';
    }
    const isNeg: boolean = value < 0;
    const absVal: number = Math.abs(value);
    const parts: Array<string> = String(Math.round(absVal * 100) / 100).split('.');
    const intFormatted: string = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    const joined: string = parts.length > 1 ? `${intFormatted}.${parts[1]}` : intFormatted;
    return isNeg ? `-${joined}` : joined;
  }

  public static formatTokens(tokens: number): string {
    if (tokens >= 1000000) {
      return `${(tokens / 1000000).toFixed(2)}M`;
    }
    if (tokens >= 1000) {
      return `${(tokens / 1000).toFixed(1)}K`;
    }
    return `${tokens}`;
  }

  public static formatElapsedMmSs(startAtMs: number, nowMs: number = Date.now()): string {
    const diffSec: number = Math.max(0, Math.floor((nowMs - startAtMs) / 1000));
    const mins: number = Math.floor(diffSec / 60);
    const secs: number = diffSec % 60;
    return `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
  }

  public static humanizeSchedule(rawSchedule: string, nextRunAt?: number | null): string {
    if (nextRunAt && nextRunAt > 0) {
      const target: Date = new Date(nextRunAt);
      const now: Date = new Date();
      const hh: string = String(target.getHours()).padStart(2, '0');
      const mm: string = String(target.getMinutes()).padStart(2, '0');
      const startToday: number = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
      const startTarget: number = new Date(target.getFullYear(), target.getMonth(), target.getDate()).getTime();
      const dayDiff: number = Math.round((startTarget - startToday) / 86400000);
      if (dayDiff === 0) {
        return `今天 ${hh}:${mm}`;
      }
      if (dayDiff === 1) {
        return `明早 ${hh}:${mm}`;
      }
      if (dayDiff >= 2 && dayDiff <= 6) {
        const weekNames: Array<string> = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
        return `${weekNames[target.getDay()]} ${hh}:${mm}`;
      }
    }
    const trimmed: string = (rawSchedule ?? '').trim();
    if (trimmed.length === 0) {
      return '按计划执行';
    }
    const parts: Array<string> = trimmed.split(/\s+/);
    if (parts.length === 5) {
      const minField: string = parts[0];
      const hourField: string = parts[1];
      const domField: string = parts[2];
      const monField: string = parts[3];
      const dowField: string = parts[4];
      if (minField.startsWith('*/') && hourField === '*') {
        return `每 ${minField.substring(2)} 分钟`;
      }
      if (hourField.startsWith('*/')) {
        return `每 ${hourField.substring(2)} 小时`;
      }
      const hNum: number = Number(hourField);
      const mNum: number = Number(minField);
      if (Number.isFinite(hNum) && Number.isFinite(mNum) && hNum >= 0 && hNum <= 23 && mNum >= 0 && mNum <= 59) {
        const hhmm: string = `${String(hNum).padStart(2, '0')}:${String(mNum).padStart(2, '0')}`;
        if (domField === '*' && monField === '*') {
          if (dowField === '*') {
            return `每天 ${hhmm}`;
          }
          if (dowField === '1-5') {
            return `工作日 ${hhmm}`;
          }
          if (dowField === '0,6' || dowField === '6,0') {
            return `周末 ${hhmm}`;
          }
        }
      }
    }
    return trimmed;
  }
}
