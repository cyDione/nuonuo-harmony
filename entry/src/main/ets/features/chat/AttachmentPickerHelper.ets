import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { AttachmentItem } from '../../core/api/Models';
import { StoreHub } from '../../core/store/StoreHub';
import { FormatUtil } from '../../shared/utils/FormatUtil';

const MAX_UPLOAD_BYTES: number = 25 * 1024 * 1024;

/**
 * Shared HarmonyOS system document/media picker + /v1/uploads helper
 * used by both ChatComposerBar and the folded HdsTabs chat miniBar.
 */
export class AttachmentPickerHelper {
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
      selectOpts.maxSelectNumber = 1;
      const uris: Array<string> = await docPicker.select(selectOpts);
      if (uris.length === 0) {
        return false;
      }
      const uri: string = uris[0];
      const fileName: string = AttachmentPickerHelper.extractFileName(uri);
      const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const stat: fileIo.Stat = fileIo.statSync(file.fd);
        if (stat.size <= 0 || stat.size > MAX_UPLOAD_BYTES) {
          hub.session.showSnack('文件大小须在 25MB 以内', 'warning');
          return false;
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
        hub.session.showSnack(`已添加附件 ${uploaded.name}`, 'neutral');
        return true;
      } finally {
        fileIo.closeSync(file.fd);
      }
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '附件上传失败';
      hub.session.showSnack(msg, 'warning');
      return false;
    }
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
