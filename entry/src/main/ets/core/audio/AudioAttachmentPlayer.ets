import { fileIo } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { TtsPlayer } from './TtsPlayer';

const DOMAIN: number = 0x0000;
const TAG: string = 'AudioAttachmentPlayer';

/**
 * Singleton ArkUI V2 observable audio player for inline chat audio attachment cards
 * and full-screen audio preview. Guarantees only one audio file plays at a time and
 * yields cleanly to TTS / voice capture.
 */
@ObservedV2
export class AudioAttachmentPlayer {
  private static instance: AudioAttachmentPlayer | null = null;

  @Trace public activeId: string = '';
  @Trace public isPlaying: boolean = false;
  @Trace public isLoading: boolean = false;
  @Trace public currentTimeMs: number = 0;
  @Trace public durationMs: number = 0;
  @Trace public errorText: string = '';

  private player: media.AVPlayer | null = null;
  private activeFd: number = -1;
  private isCompleted: boolean = false;
  private isPrepared: boolean = false;
  private playToken: number = 0;

  public static get(): AudioAttachmentPlayer {
    if (AudioAttachmentPlayer.instance === null) {
      AudioAttachmentPlayer.instance = new AudioAttachmentPlayer();
    }
    return AudioAttachmentPlayer.instance;
  }

  public isActive(attachmentId: string): boolean {
    return this.activeId.length > 0 && this.activeId === attachmentId;
  }

  public progressFraction(attachmentId: string): number {
    if (!this.isActive(attachmentId) || this.durationMs <= 0) {
      return 0;
    }
    const raw: number = this.currentTimeMs / this.durationMs;
    if (raw <= 0) {
      return 0;
    }
    if (raw >= 1) {
      return 1;
    }
    return raw;
  }

  public async stop(): Promise<void> {
    this.playToken += 1;
    this.activeId = '';
    this.isPlaying = false;
    this.isLoading = false;
    this.currentTimeMs = 0;
    this.durationMs = 0;
    this.isCompleted = false;
    this.isPrepared = false;
    this.errorText = '';
    await this.releaseNative();
  }

  public async togglePlay(attachmentId: string, localPath: string): Promise<void> {
    if (attachmentId.length === 0 || localPath.length === 0) {
      return;
    }
    if (this.activeId === attachmentId && this.player !== null && this.isPrepared) {
      try {
        if (this.isPlaying) {
          await this.player.pause();
          this.isPlaying = false;
        } else {
          if (this.isCompleted) {
            this.player.seek(0);
            this.currentTimeMs = 0;
            this.isCompleted = false;
          }
          await this.player.play();
          this.isPlaying = true;
        }
        return;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, 'togglePlay pause/resume failed, restarting');
      }
    }

    const token: number = this.playToken + 1;
    this.playToken = token;
    await TtsPlayer.stop();
    await this.releaseNative();

    this.activeId = attachmentId;
    this.isPlaying = false;
    this.isLoading = true;
    this.currentTimeMs = 0;
    this.durationMs = 0;
    this.isCompleted = false;
    this.isPrepared = false;
    this.errorText = '';

    if (!canIUse('SystemCapability.Multimedia.Media.AVPlayer')) {
      this.isLoading = false;
      this.errorText = '当前设备不支持音频播放';
      return;
    }

    try {
      const file: fileIo.File = fileIo.openSync(localPath, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(localPath);
      if (this.playToken !== token) {
        try {
          fileIo.closeSync(file.fd);
        } catch (closeErr) {
          // ignore
        }
        return;
      }
      this.activeFd = file.fd;

      const avPlayer: media.AVPlayer = await media.createAVPlayer();
      if (this.playToken !== token) {
        try {
          await avPlayer.release();
        } catch (relErr) {
          // ignore
        }
        await this.releaseNative();
        return;
      }
      this.player = avPlayer;

      avPlayer.on('durationUpdate', (dur: number) => {
        if (this.playToken === token && dur > 0) {
          this.durationMs = dur;
        }
      });

      avPlayer.on('timeUpdate', (ms: number) => {
        if (this.playToken === token && ms >= 0) {
          this.currentTimeMs = ms;
        }
      });

      avPlayer.on('stateChange', (state: string) => {
        if (this.playToken !== token) {
          return;
        }
        if (state === 'initialized') {
          avPlayer.prepare().catch(() => {
            if (this.playToken === token) {
              this.errorText = '音频解析失败';
              this.isLoading = false;
              this.isPlaying = false;
            }
          });
        } else if (state === 'prepared') {
          this.isPrepared = true;
          this.isLoading = false;
          if (avPlayer.duration > 0) {
            this.durationMs = avPlayer.duration;
          }
          avPlayer.play().then(() => {
            if (this.playToken === token) {
              this.isPlaying = true;
              this.isCompleted = false;
            }
          }).catch(() => {
            if (this.playToken === token) {
              this.isPlaying = false;
              this.errorText = '无法开始播放';
            }
          });
        } else if (state === 'playing') {
          this.isPlaying = true;
          this.isLoading = false;
          this.isCompleted = false;
        } else if (state === 'paused') {
          this.isPlaying = false;
        } else if (state === 'completed') {
          this.isPlaying = false;
          this.isCompleted = true;
          if (this.durationMs > 0) {
            this.currentTimeMs = this.durationMs;
          }
        } else if (state === 'stopped' || state === 'error') {
          this.isPlaying = false;
          this.isLoading = false;
        }
      });

      avPlayer.on('error', () => {
        if (this.playToken === token) {
          this.isPlaying = false;
          this.isLoading = false;
          this.errorText = '音频播放失败';
        }
      });

      avPlayer.fdSrc = {
        fd: file.fd,
        offset: 0,
        length: stat.size
      };
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Audio playback init failed');
      if (this.playToken === token) {
        this.isLoading = false;
        this.isPlaying = false;
        this.errorText = '音频加载失败';
      }
      await this.releaseNative();
    }
  }

  public seekToFraction(attachmentId: string, fraction: number): void {
    if (!this.isActive(attachmentId) || this.player === null || !this.isPrepared || this.durationMs <= 0) {
      return;
    }
    const clamped: number = Math.max(0, Math.min(1, fraction));
    const targetMs: number = Math.round(this.durationMs * clamped);
    this.currentTimeMs = targetMs;
    this.isCompleted = false;
    try {
      this.player.seek(targetMs);
    } catch (err) {
      // ignore transient seek failure
    }
  }

  private async releaseNative(): Promise<void> {
    if (this.player !== null) {
      const p: media.AVPlayer = this.player;
      this.player = null;
      try {
        await p.release();
      } catch (err) {
        // ignore release error
      }
    }
    if (this.activeFd >= 0) {
      const fd: number = this.activeFd;
      this.activeFd = -1;
      try {
        fileIo.closeSync(fd);
      } catch (err) {
        // ignore close error
      }
    }
  }
}
