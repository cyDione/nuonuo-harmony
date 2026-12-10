import { common } from '@kit.AbilityKit';
import { fileIo, fileUri, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { AttachmentItem } from '../../core/api/Models';
import { StoreHub } from '../../core/store/StoreHub';
import { FormatUtil } from '../../shared/utils/FormatUtil';

const MAX_UPLOAD_BYTES: number = 25 * 1024 * 1024;
const CACHE_SUBDIR: string = 'nuonuo_att_cache';

/**
 * Shared HarmonyOS system document/media picker, authenticated sandbox attachment cache,
 * and local save helper (`/v1/uploads/*` & `/v1/artifacts/*`).
 * Security redline: downloads strictly via Bearer header (`fetchAttachmentBytes`),
 * never appending long-lived tokens to URLs.
 */
export class AttachmentPickerHelper {
  private static readonly uriCache: Map<string, string> = new Map<string, string>();
  private static readonly pathCache: Map<string, string> = new Map<string, string>();
  private static readonly sizeCache: Map<string, number> = new Map<string, number>();
  private static readonly inflightMap: Map<string, Promise<string>> = new Map<string, Promise<string>>();

  public static getInstantCachedUri(attachmentId: string): string {
    return AttachmentPickerHelper.uriCache.get(attachmentId) ?? '';
  }

  public static getInstantCachedPath(attachmentId: string): string {
    return AttachmentPickerHelper.pathCache.get(attachmentId) ?? '';
  }

  public static getCachedFileSize(attachmentId: string): number {
    return AttachmentPickerHelper.sizeCache.get(attachmentId) ?? 0;
  }

  public static async ensureCachedFilePath(
    hostCtx: common.Context | undefined,
    attachmentId: string,
    fileName: string
  ): Promise<string> {
    const uri: string = await AttachmentPickerHelper.ensureCachedFileUri(hostCtx, attachmentId, fileName);
    if (uri.length === 0) {
      return '';
    }
    return AttachmentPickerHelper.pathCache.get(attachmentId) ?? '';
  }

  public static async ensureCachedFileUri(
    hostCtx: common.Context | undefined,
    attachmentId: string,
    fileName: string
  ): Promise<string> {
    if (hostCtx === undefined || attachmentId.length === 0) {
      return '';
    }
    const memHit: string | undefined = AttachmentPickerHelper.uriCache.get(attachmentId);
    if (memHit !== undefined && memHit.length > 0) {
      return memHit;
    }
    const inflight: Promise<string> | undefined = AttachmentPickerHelper.inflightMap.get(attachmentId);
    if (inflight !== undefined) {
      return await inflight;
    }
    const job: Promise<string> = AttachmentPickerHelper.downloadIntoCacheInternal(hostCtx, attachmentId, fileName);
    AttachmentPickerHelper.inflightMap.set(attachmentId, job);
    try {
      return await job;
    } finally {
      AttachmentPickerHelper.inflightMap.delete(attachmentId);
    }
  }

  private static async downloadIntoCacheInternal(
    hostCtx: common.Context,
    attachmentId: string,
    fileName: string
  ): Promise<string> {
    const dirPath: string = `${hostCtx.cacheDir}/${CACHE_SUBDIR}`;
    try {
      if (!fileIo.accessSync(dirPath)) {
        fileIo.mkdirSync(dirPath);
      }
    } catch (err) {
      try {
        fileIo.mkdirSync(dirPath);
      } catch (mkdirErr) {
        // ignore if created concurrently
      }
    }
    const safeId: string = attachmentId.replace(/[^a-zA-Z0-9_-]/g, '_');
    const safeFile: string = AttachmentPickerHelper.sanitizeFileName(fileName);
    const localPath: string = `${dirPath}/${safeId}_${safeFile}`;

    try {
      if (fileIo.accessSync(localPath)) {
        const st: fileIo.Stat = fileIo.statSync(localPath);
        if (st.size > 0) {
          const existingUri: string = fileUri.getUriFromPath(localPath);
          AttachmentPickerHelper.uriCache.set(attachmentId, existingUri);
          AttachmentPickerHelper.pathCache.set(attachmentId, localPath);
          AttachmentPickerHelper.sizeCache.set(attachmentId, st.size);
          return existingUri;
        }
      }
    } catch (err) {
      // proceed to download
    }

    const bytesBuf: ArrayBuffer = await StoreHub.get().companion.fetchAttachmentBytes(attachmentId);
    let outFd: number = -1;
    try {
      const out: fileIo.File = fileIo.openSync(
        localPath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
      );
      outFd = out.fd;
      fileIo.writeSync(outFd, bytesBuf);
    } finally {
      if (outFd >= 0) {
        try {
          fileIo.closeSync(outFd);
        } catch (closeErr) {
          // ignore close error
        }
      }
    }
    const resolvedUri: string = fileUri.getUriFromPath(localPath);
    AttachmentPickerHelper.uriCache.set(attachmentId, resolvedUri);
    AttachmentPickerHelper.pathCache.set(attachmentId, localPath);
    AttachmentPickerHelper.sizeCache.set(attachmentId, bytesBuf.byteLength);
    return resolvedUri;
  }

  public static async saveAttachmentToDevice(
    hostCtx: common.Context | undefined,
    attachmentId: string,
    fileName: string
  ): Promise<boolean> {
    if (hostCtx === undefined || attachmentId.length === 0) {
      return false;
    }
    const hub: StoreHub = StoreHub.get();
    try {
      const safeFile: string = AttachmentPickerHelper.sanitizeFileName(fileName);
      const bytesBuf: ArrayBuffer = await hub.companion.fetchAttachmentBytes(attachmentId);
      const saveOpts: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      saveOpts.newFileNames = [safeFile];
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(hostCtx as common.UIAbilityContext);
      const uris: Array<string> = await docPicker.save(saveOpts);
      if (uris.length === 0) {
        return false;
      }
      const targetFile: fileIo.File = fileIo.openSync(
        uris[0],
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
      );
      try {
        fileIo.writeSync(targetFile.fd, bytesBuf);
      } finally {
        fileIo.closeSync(targetFile.fd);
      }
      hub.session.showSnack(`已保存 ${safeFile}`, 'success');
      return true;
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '保存文件失败';
      hub.session.showSnack(msg, 'warning');
      return false;
    }
  }

  public static async pickAndUploadMedia(
    hostCtx: common.Context | undefined,
    conversationId: string
  ): Promise<boolean> {
    if (hostCtx === undefined) {
      return false;
    }
    const hub: StoreHub = StoreHub.get();
    try {
      const opts: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_VIDEO_TYPE;
      opts.maxSelectNumber = 9;
      const photoPicker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const result: photoAccessHelper.PhotoSelectResult = await photoPicker.select(opts);
      const uris: Array<string> = result && result.photoUris ? result.photoUris : [];
      if (uris.length === 0) {
        return false;
      }
      return await AttachmentPickerHelper.uploadUris(uris, conversationId, true);
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '选择图片或视频失败';
      hub.session.showSnack(msg, 'warning');
      return false;
    }
  }

  public static async pickAndUpload(
    hostCtx: common.Context | undefined,
    conversationId: string
  ): Promise<boolean> {
    if (hostCtx === undefined) {
      return false;
    }
    const hub: StoreHub = StoreHub.get();
    try {
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(hostCtx);
      const selectOpts: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      selectOpts.maxSelectNumber = 5;
      const uris: Array<string> = await docPicker.select(selectOpts);
      if (uris.length === 0) {
        return false;
      }
      return await AttachmentPickerHelper.uploadUris(uris, conversationId, false);
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '附件上传失败';
      hub.session.showSnack(msg, 'warning');
      return false;
    }
  }

  private static async uploadUris(
    uris: Array<string>,
    conversationId: string,
    isMediaBatch: boolean
  ): Promise<boolean> {
    const hub: StoreHub = StoreHub.get();
    let uploadedCount: number = 0;
    let lastUploadedName: string = '';
    let oversizeSkipped: number = 0;
    for (let i: number = 0; i < uris.length; i++) {
      const uri: string = uris[i];
      if (!uri || uri.length === 0) {
        continue;
      }
      const fileName: string = AttachmentPickerHelper.extractFileName(uri);
      const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const stat: fileIo.Stat = fileIo.statSync(file.fd);
        if (stat.size <= 0 || stat.size > MAX_UPLOAD_BYTES) {
          oversizeSkipped += 1;
          continue;
        }
        const buf: ArrayBuffer = new ArrayBuffer(stat.size);
        fileIo.readSync(file.fd, buf);
        const mime: string = FormatUtil.guessMime(fileName);
        const uploaded: AttachmentItem = await hub.client.uploadFile(
          fileName,
          mime,
          new Uint8Array(buf),
          conversationId
        );
        hub.chat.addPendingAttachment(uploaded);
        uploadedCount += 1;
        lastUploadedName = uploaded.name;
      } finally {
        fileIo.closeSync(file.fd);
      }
    }
    if (oversizeSkipped > 0 && uploadedCount === 0) {
      hub.session.showSnack('文件大小须在 25MB 以内', 'warning');
      return false;
    }
    if (uploadedCount === 1) {
      hub.session.showSnack(`已添加附件 ${lastUploadedName}`, 'neutral');
      return true;
    }
    if (uploadedCount > 1) {
      hub.session.showSnack(
        isMediaBatch ? `已添加 ${uploadedCount} 个图片/视频附件` : `已添加 ${uploadedCount} 个附件`,
        'neutral'
      );
      return true;
    }
    return false;
  }

  private static sanitizeFileName(raw: string): string {
    const clean: string = (raw || 'file').replace(/[\\/:*?"<>|\u0000-\u001f]/g, '_').trim();
    return clean.length > 0 ? clean : 'file';
  }

  private static extractFileName(uri: string): string {
    const clean: string = uri.split('?')[0];
    const idx: number = clean.lastIndexOf('/');
    const raw: string = idx >= 0 && idx < clean.length - 1 ? clean.substring(idx + 1) : 'attachment.bin';
    try {
      return decodeURIComponent(raw);
    } catch (err) {
      return raw;
    }
  }
}
