import { util } from '@kit.ArkTS';
import { SseFrame } from './Models';

/**
 * Low-allocation, UTF-8 multi-byte & CRLF boundary-safe SSE frame parser.
 * Handles arbitrary TCP chunk splits across UTF-8 Chinese characters and \r\n boundaries.
 */
export class SseParser {
  private decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
  private buffer: string = '';
  private pendingCarryCr: boolean = false;

  public reset(): void {
    this.decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    this.buffer = '';
    this.pendingCarryCr = false;
  }

  public feed(chunk: ArrayBuffer, onFrame: (frame: SseFrame) => void): void {
    if (chunk.byteLength === 0) {
      return;
    }
    const bytes: Uint8Array = new Uint8Array(chunk);
    const decoded: string = this.decoder.decodeToString(bytes, { stream: true });
    if (decoded.length === 0) {
      return;
    }
    this.appendDecoded(decoded);
    this.drainFrames(onFrame);
  }

  public flush(onFrame: (frame: SseFrame) => void): void {
    const tail: string = this.decoder.decodeToString(new Uint8Array(0), { stream: false });
    if (tail.length > 0) {
      this.appendDecoded(tail);
    }
    if (this.pendingCarryCr) {
      this.buffer += '\n';
      this.pendingCarryCr = false;
    }
    this.drainFrames(onFrame);
  }

  private appendDecoded(raw: string): void {
    let input: string = this.pendingCarryCr ? `\r${raw}` : raw;
    this.pendingCarryCr = false;
    if (input.endsWith('\r')) {
      this.pendingCarryCr = true;
      input = input.substring(0, input.length - 1);
    }
    if (input.indexOf('\r') >= 0) {
      input = input.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    }
    this.buffer += input;
  }

  private drainFrames(onFrame: (frame: SseFrame) => void): void {
    let sepIdx: number = this.buffer.indexOf('\n\n');
    while (sepIdx >= 0) {
      const block: string = this.buffer.substring(0, sepIdx);
      this.buffer = this.buffer.substring(sepIdx + 2);
      const parsed: SseFrame | null = this.parseBlock(block);
      if (parsed !== null) {
        onFrame(parsed);
      }
      sepIdx = this.buffer.indexOf('\n\n');
    }
  }

  private parseBlock(block: string): SseFrame | null {
    if (block.length === 0) {
      return null;
    }
    const lines: Array<string> = block.split('\n');
    let eventType: string = 'message';
    let frameId: string = '';
    const dataParts: Array<string> = [];

    for (let i: number = 0; i < lines.length; i++) {
      const line: string = lines[i];
      if (line.length === 0 || line.startsWith(':')) {
        continue;
      }
      if (line.startsWith('event:')) {
        eventType = line.substring(6).trim();
      } else if (line.startsWith('id:')) {
        const rawId: string = line.substring(3);
        frameId = (rawId.startsWith(' ') ? rawId.substring(1) : rawId).trim();
      } else if (line.startsWith('data:')) {
        const payload: string = line.substring(5);
        dataParts.push(payload.startsWith(' ') ? payload.substring(1) : payload);
      }
    }

    if (dataParts.length === 0) {
      return null;
    }
    const frame: SseFrame = {
      eventType: eventType,
      data: dataParts.join('\n'),
      id: frameId
    };
    return frame;
  }
}
