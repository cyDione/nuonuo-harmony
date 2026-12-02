import { abilityAccessCtrl, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'VoiceRecorder';
const SAMPLE_RATE: number = 16000;
const CHANNEL_COUNT: number = 1;
const BITS_PER_SAMPLE: number = 16;
const MAX_PCM_BYTES: number = 24 * 1024 * 1024; // Safety cap below server's 25MB limit

export interface VoiceRecordingResult {
  wavBytes: Uint8Array;
  durationMs: number;
  noiseReductionApplied: boolean;
}

/**
 * HarmonyOS NEXT API 26 Noise-Reduced Voice Recorder.
 * Uses AudioCapturer with SOURCE_TYPE_VOICE_MESSAGE + PURE_VOCALS noise reduction
 * and wraps raw 16kHz/16-bit/mono PCM into a standard 44-byte RIFF WAV payload
 * for POST /v1/transcribe.
 */
export class VoiceRecorder {
  private capturer: audio.AudioCapturer | null = null;
  private chunks: Array<Uint8Array> = [];
  private totalBytes: number = 0;
  private recording: boolean = false;
  private startedAtMs: number = 0;
  private noiseReduced: boolean = false;
  private readHandler: ((buf: ArrayBuffer) => void) | null = null;

  public isRecording(): boolean {
    return this.recording;
  }

  public getElapsedMs(): number {
    if (!this.recording || this.startedAtMs <= 0) {
      return 0;
    }
    return Math.max(0, Date.now() - this.startedAtMs);
  }

  public async ensureMicrophonePermission(context: common.UIAbilityContext): Promise<boolean> {
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const permissions: Array<Permissions> = ['ohos.permission.MICROPHONE'];
      const result: PermissionRequestResult =
        await atManager.requestPermissionsFromUser(context, permissions);
      if (result.authResults.length > 0 && result.authResults[0] === 0) {
        return true;
      }
      return false;
    } catch (err) {
      const be: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'Microphone permission check failed: %{public}d', be.code ?? -1);
      return false;
    }
  }

  public async start(
    context: common.UIAbilityContext,
    onLevel?: (level: number, elapsedMs: number) => void
  ): Promise<void> {
    if (this.recording) {
      return;
    }
    const granted: boolean = await this.ensureMicrophonePermission(context);
    if (!granted) {
      throw new Error('未获得麦克风权限，请在系统设置中允许糯糯使用麦克风');
    }
    if (!canIUse('SystemCapability.Multimedia.Audio.Capturer')) {
      throw new Error('当前设备不支持音频录制能力');
    }

    this.chunks = [];
    this.totalBytes = 0;
    this.noiseReduced = false;

    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
      channels: audio.AudioChannel.CHANNEL_1,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    };
    const capturerInfo: audio.AudioCapturerInfo = {
      source: audio.SourceType.SOURCE_TYPE_VOICE_MESSAGE,
      capturerFlags: 0
    };
    const options: audio.AudioCapturerOptions = {
      streamInfo: streamInfo,
      capturerInfo: capturerInfo
    };

    const cap: audio.AudioCapturer = await audio.createAudioCapturer(options);
    this.capturer = cap;

    // API 26 official sequence: query supported modes BEFORE start()
    try {
      const supported: Array<audio.NoiseReductionMode> = cap.getSupportedNoiseReductionModes();
      if (supported.indexOf(audio.NoiseReductionMode.PURE_VOCALS) >= 0) {
        cap.setNoiseReductionMode(audio.NoiseReductionMode.PURE_VOCALS);
        this.noiseReduced = true;
      } else if (supported.indexOf(audio.NoiseReductionMode.FIDELITY) >= 0) {
        cap.setNoiseReductionMode(audio.NoiseReductionMode.FIDELITY);
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Noise reduction mode unavailable, falling back to default');
    }

    this.readHandler = (buf: ArrayBuffer) => {
      if (!this.recording || buf.byteLength === 0) {
        return;
      }
      if (this.totalBytes + buf.byteLength > MAX_PCM_BYTES) {
        return;
      }
      const copy: Uint8Array = new Uint8Array(buf.byteLength);
      copy.set(new Uint8Array(buf));
      this.chunks.push(copy);
      this.totalBytes += copy.byteLength;

      if (onLevel !== undefined) {
        const level: number = VoiceRecorder.computePcmLevel(copy);
        onLevel(level, this.getElapsedMs());
      }
    };

    try {
      cap.on('readData', this.readHandler);
    } catch (err) {
      await this.teardownCapturer();
      throw new Error('音频采集监听注册失败');
    }
    this.startedAtMs = Date.now();
    this.recording = true;
    await cap.start();
  }

  public async stopAndBuildWav(): Promise<VoiceRecordingResult> {
    const durationMs: number = this.getElapsedMs();
    const noiseFlag: boolean = this.noiseReduced;
    await this.teardownCapturer();

    const pcm: Uint8Array = this.mergeChunks();
    this.chunks = [];
    this.totalBytes = 0;

    return {
      wavBytes: VoiceRecorder.encodeWav(pcm),
      durationMs: durationMs,
      noiseReductionApplied: noiseFlag
    };
  }

  public async cancel(): Promise<void> {
    await this.teardownCapturer();
    this.chunks = [];
    this.totalBytes = 0;
  }

  private async teardownCapturer(): Promise<void> {
    this.recording = false;
    this.startedAtMs = 0;
    const cap: audio.AudioCapturer | null = this.capturer;
    this.capturer = null;
    if (cap === null) {
      return;
    }
    try {
      if (this.readHandler !== null) {
        cap.off('readData', this.readHandler);
      }
    } catch (err) {
      // ignore listener detach failure
    }
    this.readHandler = null;
    try {
      await cap.stop();
    } catch (err) {
      // ignore stop if not running
    }
    try {
      await cap.release();
    } catch (err) {
      // ignore release failure
    }
  }

  private mergeChunks(): Uint8Array {
    const merged: Uint8Array = new Uint8Array(this.totalBytes);
    let offset: number = 0;
    for (let i: number = 0; i < this.chunks.length; i++) {
      const part: Uint8Array = this.chunks[i];
      merged.set(part, offset);
      offset += part.byteLength;
    }
    return merged;
  }

  public static computePcmLevel(pcm16Le: Uint8Array): number {
    const sampleCount: number = Math.floor(pcm16Le.byteLength / 2);
    if (sampleCount <= 0) {
      return 0;
    }
    let sumSq: number = 0;
    const stride: number = Math.max(1, Math.floor(sampleCount / 128));
    let counted: number = 0;
    for (let i: number = 0; i < sampleCount; i += stride) {
      const lo: number = pcm16Le[i * 2];
      const hi: number = pcm16Le[i * 2 + 1];
      let sample: number = (hi << 8) | lo;
      if (sample >= 32768) {
        sample -= 65536;
      }
      const norm: number = sample / 32768.0;
      sumSq += norm * norm;
      counted += 1;
    }
    if (counted <= 0) {
      return 0;
    }
    const rms: number = Math.sqrt(sumSq / counted);
    return Math.min(1, Math.max(0, rms * 3.2));
  }

  public static encodeWav(pcmData: Uint8Array): Uint8Array {
    const headerSize: number = 44;
    const dataSize: number = pcmData.byteLength;
    const wav: Uint8Array = new Uint8Array(headerSize + dataSize);
    const view: DataView = new DataView(wav.buffer);
    const byteRate: number = SAMPLE_RATE * CHANNEL_COUNT * (BITS_PER_SAMPLE / 8);
    const blockAlign: number = CHANNEL_COUNT * (BITS_PER_SAMPLE / 8);

    VoiceRecorder.writeAscii(wav, 0, 'RIFF');
    view.setUint32(4, 36 + dataSize, true);
    VoiceRecorder.writeAscii(wav, 8, 'WAVE');
    VoiceRecorder.writeAscii(wav, 12, 'fmt ');
    view.setUint32(16, 16, true); // PCM fmt chunk size
    view.setUint16(20, 1, true); // PCM format
    view.setUint16(22, CHANNEL_COUNT, true);
    view.setUint32(24, SAMPLE_RATE, true);
    view.setUint32(28, byteRate, true);
    view.setUint16(32, blockAlign, true);
    view.setUint16(34, BITS_PER_SAMPLE, true);
    VoiceRecorder.writeAscii(wav, 36, 'data');
    view.setUint32(40, dataSize, true);
    wav.set(pcmData, headerSize);
    return wav;
  }

  private static writeAscii(target: Uint8Array, offset: number, text: string): void {
    for (let i: number = 0; i < text.length; i++) {
      target[offset + i] = text.charCodeAt(i) & 0xff;
    }
  }
}
