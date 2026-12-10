import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { media } from '@kit.MediaKit';

export interface VideoMediaMeta {
  width: number;
  height: number;
  durationMs: number;
  poster: image.PixelMap | null;
}

/**
 * Extracts cached audio duration and video metadata + first-frame poster PixelMap
 * from locally cached Bearer-downloaded files using HarmonyOS MediaKit.
 */
export class MediaProbeHelper {
  private static readonly videoMetaCache: Map<string, VideoMediaMeta> = new Map<string, VideoMediaMeta>();
  private static readonly audioDurationCache: Map<string, number> = new Map<string, number>();

  public static getCachedVideoMeta(attachmentId: string): VideoMediaMeta | null {
    return MediaProbeHelper.videoMetaCache.get(attachmentId) ?? null;
  }

  public static getCachedAudioDurationMs(attachmentId: string): number {
    return MediaProbeHelper.audioDurationCache.get(attachmentId) ?? 0;
  }

  public static async probeAudioDurationMs(attachmentId: string, localPath: string): Promise<number> {
    const hit: number | undefined = MediaProbeHelper.audioDurationCache.get(attachmentId);
    if (hit !== undefined && hit > 0) {
      return hit;
    }
    if (localPath.length === 0 || !canIUse('SystemCapability.Multimedia.Media.AVMetadataExtractor')) {
      return 0;
    }
    let fd: number = -1;
    let extractor: media.AVMetadataExtractor | null = null;
    try {
      const file: fileIo.File = fileIo.openSync(localPath, fileIo.OpenMode.READ_ONLY);
      fd = file.fd;
      const stat: fileIo.Stat = fileIo.statSync(localPath);
      extractor = await media.createAVMetadataExtractor();
      extractor.fdSrc = { fd: fd, offset: 0, length: stat.size };
      const meta: media.AVMetadata = await extractor.fetchMetadata();
      const dur: number = meta.duration ? Number(meta.duration) : 0;
      if (Number.isFinite(dur) && dur > 0) {
        MediaProbeHelper.audioDurationCache.set(attachmentId, dur);
        return dur;
      }
    } catch (err) {
      // Gracefully tolerate unsupported codec/emulator metadata probe
    } finally {
      if (extractor !== null) {
        try {
          await extractor.release();
        } catch (e) {
          // ignore
        }
      }
      if (fd >= 0) {
        try {
          fileIo.closeSync(fd);
        } catch (e) {
          // ignore
        }
      }
    }
    return 0;
  }

  public static async probeVideoMeta(attachmentId: string, localPath: string): Promise<VideoMediaMeta> {
    const hit: VideoMediaMeta | undefined = MediaProbeHelper.videoMetaCache.get(attachmentId);
    if (hit !== undefined) {
      return hit;
    }
    let width: number = 0;
    let height: number = 0;
    let durationMs: number = 0;
    let poster: image.PixelMap | null = null;

    if (localPath.length > 0 && canIUse('SystemCapability.Multimedia.Media.AVMetadataExtractor')) {
      let metaFd: number = -1;
      let extractor: media.AVMetadataExtractor | null = null;
      try {
        const file: fileIo.File = fileIo.openSync(localPath, fileIo.OpenMode.READ_ONLY);
        metaFd = file.fd;
        const stat: fileIo.Stat = fileIo.statSync(localPath);
        extractor = await media.createAVMetadataExtractor();
        extractor.fdSrc = { fd: metaFd, offset: 0, length: stat.size };
        const meta: media.AVMetadata = await extractor.fetchMetadata();
        const rawW: number = meta.videoWidth ? Number(meta.videoWidth) : 0;
        const rawH: number = meta.videoHeight ? Number(meta.videoHeight) : 0;
        const orient: number = meta.videoOrientation ? Number(meta.videoOrientation) : 0;
        const dur: number = meta.duration ? Number(meta.duration) : 0;
        if (Number.isFinite(rawW) && rawW > 0 && Number.isFinite(rawH) && rawH > 0) {
          if (orient === 90 || orient === 270) {
            width = rawH;
            height = rawW;
          } else {
            width = rawW;
            height = rawH;
          }
        }
        if (Number.isFinite(dur) && dur > 0) {
          durationMs = dur;
        }
      } catch (err) {
        // Ignore extractor failures gracefully
      } finally {
        if (extractor !== null) {
          try {
            await extractor.release();
          } catch (e) {
            // ignore
          }
        }
        if (metaFd >= 0) {
          try {
            fileIo.closeSync(metaFd);
          } catch (e) {
            // ignore
          }
        }
      }
    }

    if (localPath.length > 0 && canIUse('SystemCapability.Multimedia.Media.AVImageGenerator')) {
      let thumbFd: number = -1;
      let generator: media.AVImageGenerator | null = null;
      try {
        const file: fileIo.File = fileIo.openSync(localPath, fileIo.OpenMode.READ_ONLY);
        thumbFd = file.fd;
        const stat: fileIo.Stat = fileIo.statSync(localPath);
        generator = await media.createAVImageGenerator();
        generator.fdSrc = { fd: thumbFd, offset: 0, length: stat.size };
        const targetW: number = width > 0 ? Math.min(width, 640) : 480;
        const targetH: number = height > 0 ? Math.min(height, 640) : 360;
        poster = await generator.fetchFrameByTime(
          0,
          media.AVImageQueryOptions.AV_IMAGE_QUERY_NEXT_SYNC,
          { width: targetW, height: targetH }
        );
        if (poster !== null && (width <= 0 || height <= 0)) {
          const info: image.ImageInfo = await poster.getImageInfo();
          if (info.size.width > 0 && info.size.height > 0) {
            width = info.size.width;
            height = info.size.height;
          }
        }
      } catch (err) {
        poster = null;
      } finally {
        if (generator !== null) {
          try {
            await generator.release();
          } catch (e) {
            // ignore
          }
        }
        if (thumbFd >= 0) {
          try {
            fileIo.closeSync(thumbFd);
          } catch (e) {
            // ignore
          }
        }
      }
    }

    const result: VideoMediaMeta = {
      width: width,
      height: height,
      durationMs: durationMs,
      poster: poster
    };
    MediaProbeHelper.videoMetaCache.set(attachmentId, result);
    return result;
  }
}
