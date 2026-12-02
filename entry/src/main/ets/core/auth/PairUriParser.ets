export interface ParsedPairUri {
  serverUrl: string;
  code: string;
}

export class PairUriParser {
  public static normalizeBaseUrl(rawUrl: string): string {
    let trimmed: string = rawUrl.trim();
    if (trimmed.length === 0) {
      return '';
    }
    const lower: string = trimmed.toLowerCase();
    if (lower.startsWith('nuonuo://')) {
      return trimmed;
    }
    if (lower.startsWith('https://')) {
      trimmed = `https://${trimmed.substring(8)}`;
    } else if (lower.startsWith('http://')) {
      trimmed = `http://${trimmed.substring(7)}`;
    } else if (trimmed.indexOf('://') < 0) {
      // Allow users to type bare LAN addresses like `192.168.1.18:7420` or `macmini.local:7420`
      trimmed = `http://${trimmed}`;
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.toLowerCase().endsWith('/v1')) {
      trimmed = trimmed.substring(0, trimmed.length - 3);
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  public static isValidServerUrl(rawUrl: string): boolean {
    const normalized: string = PairUriParser.normalizeBaseUrl(rawUrl);
    if (!normalized.startsWith('https://') && !normalized.startsWith('http://')) {
      return false;
    }
    const hostPart: string = normalized.startsWith('https://')
      ? normalized.substring(8)
      : normalized.substring(7);
    return hostPart.length > 0 && hostPart.indexOf(' ') < 0;
  }

  public static formatPairingCode(raw: string): string {
    const cleaned: string = raw.toUpperCase().replace(/[^A-Z0-9]/g, '');
    if (cleaned.length <= 4) {
      return cleaned;
    }
    return `${cleaned.substring(0, 4)}-${cleaned.substring(4, 8)}`;
  }

  public static parse(rawUri: string): ParsedPairUri | null {
    const trimmed: string = rawUri.trim();
    if (!trimmed.toLowerCase().startsWith('nuonuo://pair')) {
      return null;
    }
    const qIdx: number = trimmed.indexOf('?');
    if (qIdx < 0 || qIdx >= trimmed.length - 1) {
      return null;
    }
    const queryStr: string = trimmed.substring(qIdx + 1);
    const pairs: Array<string> = queryStr.split('&');
    let serverVal: string = '';
    let codeVal: string = '';
    for (let i: number = 0; i < pairs.length; i++) {
      const part: string = pairs[i];
      const eqIdx: number = part.indexOf('=');
      if (eqIdx <= 0) {
        continue;
      }
      const key: string = part.substring(0, eqIdx).trim().toLowerCase();
      let val: string = part.substring(eqIdx + 1);
      try {
        val = decodeURIComponent(val);
      } catch {
        // keep raw segment if percent-encoding is malformed
      }
      if (key === 'server') {
        serverVal = PairUriParser.normalizeBaseUrl(val);
      } else if (key === 'code') {
        codeVal = PairUriParser.formatPairingCode(val);
      }
    }
    if (serverVal.length === 0 || codeVal.length === 0) {
      return null;
    }
    if (!PairUriParser.isValidServerUrl(serverVal)) {
      return null;
    }
    const result: ParsedPairUri = {
      serverUrl: serverVal,
      code: codeVal
    };
    return result;
  }
}
