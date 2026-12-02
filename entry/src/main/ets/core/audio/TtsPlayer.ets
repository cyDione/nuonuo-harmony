import { media } from '@kit.MediaKit';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'TtsPlayer';

/**
 * Plays TTS audio buffers returned by POST /v1/speech via @kit.MediaKit AVPlayer.
 * Does NOT require microphone permission.
 */
export class TtsPlayer {
  private static player: media.AVPlayer | null = null;
  private static activeFd: number = -1;
  private static activeMessageId: string = '';

  public static getPlayingMessageId(): string {
    return TtsPlayer.activeMessageId;
  }

  public static async stop(): Promise<void> {
    TtsPlayer.activeMessageId = '';
    if (TtsPlayer.player !== null) {
      try {
        await TtsPlayer.player.release();
      } catch (error) {
        // ignore release error
      }
      TtsPlayer.player = null;
    }
    if (TtsPlayer.activeFd >= 0) {
      try {
        fileIo.closeSync(TtsPlayer.activeFd);
      } catch (error) {
        // ignore close error
      }
      TtsPlayer.activeFd = -1;
    }
  }

  public static async playAudioBuffer(
    context: common.Context,
    messageId: string,
    audioBuffer: ArrayBuffer,
    onStateChange: () => void
  ): Promise<void> {
    await TtsPlayer.stop();
    const cacheFilePath: string = `${context.cacheDir}/nuonuo_tts_${Date.now()}.mp3`;
    let writeFile: fileIo.File | null = null;
    try {
      writeFile = fileIo.openSync(cacheFilePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(writeFile.fd, audioBuffer);
      fileIo.closeSync(writeFile.fd);
      writeFile = null;

      const readFile: fileIo.File = fileIo.openSync(cacheFilePath, fileIo.OpenMode.READ_ONLY);
      TtsPlayer.activeFd = readFile.fd;
      TtsPlayer.activeMessageId = messageId;
      onStateChange();

      if (!canIUse('SystemCapability.Multimedia.Media.AVPlayer')) {
        await TtsPlayer.stop();
        onStateChange();
        return;
      }
      const avPlayer: media.AVPlayer = await media.createAVPlayer();
      TtsPlayer.player = avPlayer;

      avPlayer.on('stateChange', (state: string) => {
        if (state === 'initialized') {
          avPlayer.prepare().catch(() => {
            TtsPlayer.stop().then(() => onStateChange());
          });
        } else if (state === 'prepared') {
          avPlayer.play().catch(() => {
            TtsPlayer.stop().then(() => onStateChange());
          });
        } else if (state === 'completed' || state === 'stopped' || state === 'error') {
          TtsPlayer.stop().then(() => onStateChange());
        }
      });

      avPlayer.on('error', () => {
        TtsPlayer.stop().then(() => onStateChange());
      });

      const stat: fileIo.Stat = fileIo.statSync(cacheFilePath);
      avPlayer.fdSrc = {
        fd: readFile.fd,
        offset: 0,
        length: stat.size
      };
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'TTS playback failed');
      if (writeFile !== null) {
        try {
          fileIo.closeSync(writeFile.fd);
        } catch (e) {
          // ignore
        }
      }
      await TtsPlayer.stop();
      onStateChange();
    }
  }
}
