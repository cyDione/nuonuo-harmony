import { describe, expect, it } from '@ohos/hypium';
import { util } from '@kit.ArkTS';
import { SseFrame } from '../../../main/ets/core/api/Models';
import { SseParser } from '../../../main/ets/core/api/SseParser';

function utf8Bytes(text: string): Uint8Array {
  const encoder: util.TextEncoder = new util.TextEncoder();
  return encoder.encodeInto(text);
}

function sliceToBuffer(bytes: Uint8Array, start: number, end: number): ArrayBuffer {
  const part: Uint8Array = bytes.slice(start, end);
  const out: Uint8Array = new Uint8Array(part.byteLength);
  out.set(part);
  return out.buffer;
}

export default function sseParserTest(): void {
  describe('SseParserTest', () => {
    it('decodes_multibyte_chinese_split_across_tcp_chunks', 0, () => {
      const parser: SseParser = new SseParser();
      const frames: Array<SseFrame> = [];
      const payload: string = 'event: message\ndata: {"type":"reply.delta","text":"你好糯糯，今天瓷白主题很清爽"}\n\n';
      const bytes: Uint8Array = utf8Bytes(payload);

      // Feed 2 bytes at a time to intentionally split 3-byte UTF-8 Chinese characters across chunks
      for (let offset: number = 0; offset < bytes.byteLength; offset += 2) {
        const chunk: ArrayBuffer = sliceToBuffer(bytes, offset, Math.min(bytes.byteLength, offset + 2));
        parser.feed(chunk, (frame: SseFrame) => {
          frames.push(frame);
        });
      }
      parser.flush((frame: SseFrame) => {
        frames.push(frame);
      });

      expect(frames.length).assertEqual(1);
      expect(frames[0].eventType).assertEqual('message');
      expect(frames[0].data.indexOf('你好糯糯，今天瓷白主题很清爽') >= 0).assertTrue();
    });

    it('handles_crlf_split_boundaries_and_multiline_data', 0, () => {
      const parser: SseParser = new SseParser();
      const frames: Array<SseFrame> = [];
      const raw: string = 'event: approval\r\ndata: {"op":"requested"}\r\n\r\nevent: future_v3_event\r\ndata: {"x":1}\r\n\r\n';
      const bytes: Uint8Array = utf8Bytes(raw);

      // Split right inside \r\n\r\n
      const splitAt: number = raw.indexOf('\r\n\r\n') + 1;
      parser.feed(sliceToBuffer(bytes, 0, splitAt), (frame: SseFrame) => {
        frames.push(frame);
      });
      parser.feed(sliceToBuffer(bytes, splitAt, bytes.byteLength), (frame: SseFrame) => {
        frames.push(frame);
      });

      expect(frames.length).assertEqual(2);
      expect(frames[0].eventType).assertEqual('approval');
      expect(frames[0].data).assertEqual('{"op":"requested"}');
      expect(frames[1].eventType).assertEqual('future_v3_event');
      expect(frames[1].data).assertEqual('{"x":1}');
    });

    it('NNA-STATE-03 parses SSE id cursor across chunks, CRLF boundaries and unknown events', 0, () => {
      const parser: SseParser = new SseParser();
      const frames: Array<SseFrame> = [];
      const raw: string = 'id: b1b2c3d4:10\r\nevent: ready\r\ndata: {"cursor":"b1b2c3d4:10","replayed":false}\r\n\r\n' +
        'id: b1b2c3d4:11\r\nevent: message\r\ndata: {"type":"future.event"}\r\n\r\n' +
        'event: ping\r\ndata: {}\r\n\r\n';
      const bytes: Uint8Array = utf8Bytes(raw);

      // Split inside `id:` value and inside CRLF frame delimiter
      const splitAt: number = raw.indexOf('b1b2c3d4:10') + 5;
      parser.feed(sliceToBuffer(bytes, 0, splitAt), (frame: SseFrame) => {
        frames.push(frame);
      });
      parser.feed(sliceToBuffer(bytes, splitAt, bytes.byteLength), (frame: SseFrame) => {
        frames.push(frame);
      });
      parser.flush((frame: SseFrame) => {
        frames.push(frame);
      });

      expect(frames.length).assertEqual(3);
      expect(frames[0].eventType).assertEqual('ready');
      expect(frames[0].id).assertEqual('b1b2c3d4:10');
      expect(frames[1].eventType).assertEqual('message');
      expect(frames[1].id).assertEqual('b1b2c3d4:11');
      expect(frames[1].data).assertEqual('{"type":"future.event"}');
      expect(frames[2].eventType).assertEqual('ping');
      expect(frames[2].id).assertEqual('');
    });

    it('ignores_comment_heartbeats_without_data', 0, () => {
      const parser: SseParser = new SseParser();
      const frames: Array<SseFrame> = [];
      const raw: string = ': keep-alive\n\nevent: ready\ndata: {"protocol":"2.0"}\n\n';
      const bytes: Uint8Array = utf8Bytes(raw);

      parser.feed(sliceToBuffer(bytes, 0, bytes.byteLength), (frame: SseFrame) => {
        frames.push(frame);
      });

      expect(frames.length).assertEqual(1);
      expect(frames[0].eventType).assertEqual('ready');
    });
  });
}
