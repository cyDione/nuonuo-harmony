import { AttachmentItem } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';
import { AttachmentPickerHelper } from './AttachmentPickerHelper';

@ComponentV2
struct ChatImageAttachmentCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param item: AttachmentItem;
  @Param compactTile: boolean = false;

  @Local private cachedUri: string = '';
  @Local private loadFailed: boolean = false;
  @Local private saving: boolean = false;
  private readonly session: SessionStore = StoreHub.get().session;

  aboutToAppear(): void {
    this.syncImageCache();
  }

  @Monitor('item')
  onItemChanged(): void {
    this.syncImageCache();
  }

  private syncImageCache(): void {
    const instant: string = AttachmentPickerHelper.getInstantCachedUri(this.item.id);
    if (instant.length > 0) {
      this.cachedUri = instant;
      this.loadFailed = false;
      return;
    }
    this.cachedUri = '';
    this.loadFailed = false;
    const hostCtx = this.getUIContext().getHostContext();
    AttachmentPickerHelper.ensureCachedFileUri(hostCtx, this.item.id, this.item.name)
      .then((uri: string) => {
        if (uri.length > 0) {
          this.cachedUri = uri;
        } else {
          this.loadFailed = true;
        }
      })
      .catch(() => {
        this.loadFailed = true;
      });
  }

  private openPreview(): void {
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    AppRouter.get().openArtifactPreview(this.item.id, this.item.name);
  }

  private saveFile(): void {
    if (this.saving) {
      return;
    }
    this.saving = true;
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    const hostCtx = this.getUIContext().getHostContext();
    AttachmentPickerHelper.saveAttachmentToDevice(hostCtx, this.item.id, this.item.name)
      .finally(() => {
        this.saving = false;
      });
  }

  @Builder
  private renderMenu() {
    Menu() {
      MenuItem({ content: '预览大图' })
        .onClick(() => {
          this.openPreview();
        })
      MenuItem({ content: '保存到本地' })
        .onClick(() => {
          this.saveFile();
        })
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.cachedUri.length > 0 && !this.loadFailed) {
        if (this.compactTile) {
          Image(this.cachedUri)
            .width(136)
            .height(116)
            .objectFit(ImageFit.Contain)
            .margin({ top: 6, bottom: 32 })
            .draggable(false)
            .onError(() => {
              this.loadFailed = true;
            })
        } else {
          Image(this.cachedUri)
            .constraintSize({ minWidth: 132, maxWidth: 220, minHeight: 96, maxHeight: 212 })
            .objectFit(ImageFit.Contain)
            .margin({ top: 6, left: 6, right: 6, bottom: 34 })
            .draggable(false)
            .onError(() => {
              this.loadFailed = true;
            })
        }
      } else if (this.loadFailed) {
        Row({ space: 8 }) {
          LucideIcon({ name: 'file_text', iconSize: 16, tintColor: this.theme.textSecondary })
          Column({ space: 2 }) {
            Text(this.item.name)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 140 })
            Text(`${FormatUtil.fileExtension(this.item.name)} · ${FormatUtil.fileSize(this.item.size)}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11))
              .fontColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
          .alignItems(HorizontalAlign.Start)
        }
        .padding({ left: 12, right: 12, top: 12, bottom: 40 })
      } else {
        Column({ space: 6 }) {
          LoadingProgress()
            .width(22)
            .height(22)
            .color(this.theme.brand)
        }
        .width(this.compactTile ? 148 : 168)
        .height(this.compactTile ? 154 : 136)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }

      Row({ space: 6 }) {
        Text(this.item.name)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11))
          .fontColor(this.theme.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Button({ type: ButtonType.Circle, stateEffect: true }) {
          LucideIcon({ name: 'arrow_down', iconSize: 12, tintColor: this.theme.textPrimary })
        }
        .width(24)
        .height(24)
        .backgroundColor(this.theme.subtle)
        .enabled(!this.saving)
        .accessibilityText(`保存 ${this.item.name}`)
        .onClick(() => {
          this.saveFile();
        })
      }
      .width('100%')
      .height(30)
      .padding({ left: 9, right: 5 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.theme.isDark ? '#E6141518' : '#ECF7F8FA')
    }
    .width(this.compactTile ? 152 : undefined)
    .backgroundColor(this.theme.card)
    .borderRadius(NuonuoRadius.MD)
    .border({ width: 0.85, color: this.theme.hairline })
    .shadow(this.theme.cardShadow())
    .clip(true)
    .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
    .onClick(() => {
      this.openPreview();
    })
    .bindContextMenu(this.renderMenu(), ResponseType.LongPress)
  }
}

@ComponentV2
struct ChatFileAttachmentCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param item: AttachmentItem;

  @Local private saving: boolean = false;
  private readonly session: SessionStore = StoreHub.get().session;

  private openPreview(): void {
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    AppRouter.get().openArtifactPreview(this.item.id, this.item.name);
  }

  private saveFile(): void {
    if (this.saving) {
      return;
    }
    this.saving = true;
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    const hostCtx = this.getUIContext().getHostContext();
    AttachmentPickerHelper.saveAttachmentToDevice(hostCtx, this.item.id, this.item.name)
      .finally(() => {
        this.saving = false;
      });
  }

  @Builder
  private renderMenu() {
    Menu() {
      MenuItem({ content: '打开预览' })
        .onClick(() => {
          this.openPreview();
        })
      MenuItem({ content: '保存到本地' })
        .onClick(() => {
          this.saveFile();
        })
    }
  }

  build() {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        LucideIcon({
          name: FormatUtil.fileIconName(this.item.mime, this.item.name),
          iconSize: 17,
          tintColor: this.theme.brand
        })
      }
      .width(36)
      .height(36)
      .borderRadius(10)
      .backgroundColor(this.theme.brandSoft)

      Column({ space: 2 }) {
        Text(this.item.name)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${FormatUtil.fileExtension(this.item.name)} · ${FormatUtil.fileSize(this.item.size)}`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11))
          .fontColor(this.theme.textTertiary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Button({ type: ButtonType.Circle, stateEffect: true }) {
        LucideIcon({ name: 'arrow_down', iconSize: 14, tintColor: this.theme.textSecondary })
      }
      .width(30)
      .height(30)
      .backgroundColor(this.theme.subtle)
      .enabled(!this.saving)
      .accessibilityText(`保存 ${this.item.name}`)
      .onClick(() => {
        this.saveFile();
      })
    }
    .width(248)
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(this.theme.card)
    .borderRadius(NuonuoRadius.MD)
    .border({ width: 0.85, color: this.theme.hairline })
    .shadow(this.theme.cardShadow())
    .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
    .onClick(() => {
      this.openPreview();
    })
    .bindContextMenu(this.renderMenu(), ResponseType.LongPress)
  }
}

/**
 * Interactive attachment & deliverable gallery for both user uploads (`upl_*`)
 * and assistant-sent files (`art_*`):
 * - Images (`.png`, `.jpg`, `.webp`, `.gif`, `.svg`) render inline thumbnails via Bearer sandbox cache.
 * - Documents/files render tactile porcelain cards with format, size, in-app preview, and 1-tap system save.
 */
@ComponentV2
export struct ChatAttachmentList {
  @Require @Param items: Array<AttachmentItem>;
  @Param alignEnd: boolean = false;

  private countImages(): number {
    let n: number = 0;
    for (let i: number = 0; i < this.items.length; i++) {
      if (FormatUtil.isImageAttachment(this.items[i].mime, this.items[i].name)) {
        n += 1;
      }
    }
    return n;
  }

  build() {
    if (this.items.length > 0) {
      Flex({
        wrap: FlexWrap.Wrap,
        justifyContent: this.alignEnd ? FlexAlign.End : FlexAlign.Start
      }) {
        ForEach(this.items, (att: AttachmentItem) => {
          Column() {
            if (FormatUtil.isImageAttachment(att.mime, att.name)) {
              ChatImageAttachmentCard({
                item: att,
                compactTile: this.countImages() >= 2
              })
            } else {
              ChatFileAttachmentCard({ item: att })
            }
          }
          .margin({
            right: this.alignEnd ? 0 : 8,
            left: this.alignEnd ? 8 : 0,
            bottom: 6
          })
        }, (att: AttachmentItem) => att.id)
      }
      .width('100%')
    }
  }
}
