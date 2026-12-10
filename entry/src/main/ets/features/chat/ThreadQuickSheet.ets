import { HdsListItem } from '@kit.UIDesignKit';
import { ConversationItem } from '../../core/api/Models';
import { ChatStore } from '../../core/store/ChatStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { buildHdsCapsuleMaterial, isNativeImmersiveMaterialSupported } from '../../shared/theme/HdsThemeHelper';
import {
  ChatSidebarColorStyle,
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale,
  resolveChatSidebarColors
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';

/**
 * Reusable conversation switcher list powered by native HdsListItem.
 * Matches Figma v27 08_Unfolded left rail aesthetic:
 * - Zero bulky prefix icon circles on embedded sidebar (spacious 256vp rail).
 * - Only the active thread is elevated into a crisp porcelain card (#FFFFFF + 1px hairline);
 *   inactive threads remain transparent & borderless for effortless visual hierarchy.
 * - Strict 1-line truncated title, compact top-right timestamp, and 1-line normalized preview.
 */
@ComponentV2
export struct ThreadQuickList {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embeddedSidebar: boolean = false;
  @Param showHeader: boolean = true;
  @Event onSelectMain: (conversationId: string) => void = () => {};
  @Event onSelectSide: (conversation: ConversationItem) => void = () => {};
  @Event onCreateSide: () => void = () => {};

  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private creating: boolean = false;

  private async createAndOpenSideChat(): Promise<void> {
    if (this.creating) {
      return;
    }
    this.creating = true;
    try {
      const created: ConversationItem = await this.chat.createSideChat();
      this.onSelectSide(created);
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '新建侧聊失败';
      this.session.showSnack(msg, 'danger');
    } finally {
      this.creating = false;
    }
  }

  private deleteThread(conv: ConversationItem): void {
    this.chat.deleteConversation(conv.id).then(() => {
      this.session.showSnack('已删除侧聊', 'neutral');
    }).catch(() => {
      this.session.showSnack('删除失败', 'danger');
    });
  }

  private normalizePreview(raw: string, fallback: string): string {
    const clean: string = (raw ?? '').replace(/\s+/g, ' ').trim();
    return clean.length > 0 ? clean : fallback;
  }

  private resolveMainPreview(): string {
    const mainConv: ConversationItem | null = this.chat.getMainConversation();
    if (mainConv !== null && mainConv.lastMessage && mainConv.lastMessage.trim().length > 0) {
      return this.normalizePreview(mainConv.lastMessage, '');
    }
    if (this.chat.activeConversationId === this.session.getMainConversationId() &&
      this.chat.activeMessages.length > 0) {
      const latestText: string = this.chat.activeMessages[this.chat.activeMessages.length - 1].content;
      if (latestText.trim().length > 0) {
        return this.normalizePreview(latestText, '');
      }
    }
    return '';
  }

  private resolveMainTime(): string {
    const mainConv: ConversationItem | null = this.chat.getMainConversation();
    if (mainConv !== null && mainConv.updatedAt > 0) {
      return FormatUtil.shortRelativeTime(mainConv.updatedAt);
    }
    if (this.chat.activeConversationId === this.session.getMainConversationId() &&
      this.chat.activeMessages.length > 0) {
      const latestAt: number = this.chat.activeMessages[this.chat.activeMessages.length - 1].createdAt;
      if (latestAt > 0) {
        return FormatUtil.shortRelativeTime(latestAt);
      }
    }
    return '';
  }

  private resolveSidebarColors(): ChatSidebarColorStyle {
    return resolveChatSidebarColors(this.theme);
  }

  private resolveRowTitleColor(isActive: boolean): string {
    if (this.embeddedSidebar) {
      const style: ChatSidebarColorStyle = this.resolveSidebarColors();
      return isActive ? style.activeTitleColor : style.inactiveTitleColor;
    }
    return isActive ? this.theme.textPrimary : this.theme.textSecondary;
  }

  private resolveRowMetaColor(): string {
    if (this.embeddedSidebar) {
      return this.resolveSidebarColors().metaColor;
    }
    return this.theme.textTertiary;
  }

  private resolveRowBackgroundColor(isActive: boolean): ResourceColor {
    if (!isActive) {
      return Color.Transparent;
    }
    if (this.embeddedSidebar) {
      return this.resolveSidebarColors().activeRowBg;
    }
    return this.theme.isDark ? '#2EFFFFFF' : '#B8FFFFFF';
  }

  private resolveRowBorderColor(isActive: boolean): ResourceColor {
    if (!isActive) {
      return Color.Transparent;
    }
    if (this.embeddedSidebar) {
      return this.resolveSidebarColors().activeRowBorder;
    }
    return this.theme.isDark ? this.theme.borderStrong : this.theme.hairline;
  }

  private resolveHeaderButtonBorderColor(): string {
    if (this.embeddedSidebar) {
      return this.resolveSidebarColors().activeRowBorder;
    }
    return this.theme.hairline;
  }

  @Builder
  private renderThreadRow(
    title: string,
    preview: string,
    timeLabel: string,
    isActive: boolean,
    isMain: boolean,
    onTap: () => void
  ) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        if ((isMain && !this.embeddedSidebar) || (isActive && this.embeddedSidebar)) {
          Circle()
            .width(6)
            .height(6)
            .fill(this.theme.brand)
        }
        Text(title)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(isActive ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.resolveRowTitleColor(isActive))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (timeLabel.length > 0) {
          Text(timeLabel)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontColor(this.resolveRowMetaColor())
            .fontFeature(NuonuoFont.TABULAR_NUMS)
            .maxLines(1)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (preview.length > 0) {
        Text(preview)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.resolveRowMetaColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 13, right: 13, top: 10, bottom: 10 })
    .backgroundColor(this.resolveRowBackgroundColor(isActive))
    .borderRadius(14)
    .border({
      width: isActive ? 1 : 0,
      color: this.resolveRowBorderColor(isActive)
    })
    .shadow(isActive && this.embeddedSidebar
      ? this.theme.cardShadow()
      : { radius: 0, color: '#00000000', offsetX: 0, offsetY: 0 })
    .onClick(() => {
      onTap();
    })
  }

  build() {
    Column({ space: NuonuoSpace.SM }) {
      if (this.showHeader) {
        Row({ space: NuonuoSpace.SM }) {
          Text('会话')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(20))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)

          Blank()

          // Clean circular "+" button — native HDS capsule inside translucent sheet
          if (!this.embeddedSidebar && isNativeImmersiveMaterialSupported()) {
            Stack({ alignContent: Alignment.Center }) {
              LucideIcon({ name: 'plus', iconSize: 16, tintColor: this.theme.textPrimary })
            }
            .width(34)
            .height(34)
            .borderRadius(17)
            .systemMaterial(buildHdsCapsuleMaterial(this.session.hdsMaterialTier, this.theme.isDark))
            .enabled(!this.creating)
            .accessibilityText('新建侧聊')
            .onClick(() => {
              this.createAndOpenSideChat();
              this.onCreateSide();
            })
          } else {
            Stack({ alignContent: Alignment.Center }) {
              LucideIcon({ name: 'plus', iconSize: 16, tintColor: this.theme.textPrimary })
            }
            .width(32)
            .height(32)
            .borderRadius(16)
            .backgroundColor(this.embeddedSidebar
              ? this.resolveSidebarColors().activeRowBg
              : (this.theme.isDark ? '#26FFFFFF' : '#B8FFFFFF'))
            .border({ width: 0.85, color: this.resolveHeaderButtonBorderColor() })
            .enabled(!this.creating)
            .accessibilityText('新建侧聊')
            .onClick(() => {
              this.createAndOpenSideChat();
              this.onCreateSide();
            })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: this.embeddedSidebar ? 8 : 10, bottom: 2 })
      }

      List({ space: 4 }) {
        // Pinned Main Conversation
        ForEach(
          [`main_${this.session.getAssistantName()}_${this.theme.isDark ? 'd' : 'l'}_${this.theme.accentKey}_${this.chat.activeConversationId === this.session.getMainConversationId() ? '1' : '0'}_${this.chat.activeMessages.length}`],
          (_mainKey: string) => {
            HdsListItem({
              customItemBuilder: () => {
                this.renderThreadRow(
                  `${this.session.getAssistantName()} · 主聊`,
                  this.resolveMainPreview(),
                  this.resolveMainTime(),
                  this.chat.activeConversationId === this.session.getMainConversationId(),
                  true,
                  () => {
                    const mainConv: ConversationItem | null = this.chat.getMainConversation();
                    this.onSelectMain(mainConv !== null ? mainConv.id : this.session.getMainConversationId());
                  }
                );
              },
              isSelected: this.chat.activeConversationId === this.session.getMainConversationId(),
              listItemStateStyles: {
                selectedBackgroundColor: Color.Transparent,
                normalBackgroundColor: Color.Transparent
              }
            })
          },
          (mainKey: string) => mainKey
        )

        // Side Conversations & External Channels
        ForEach(this.chat.getSideConversations(), (conv: ConversationItem) => {
          HdsListItem({
            customItemBuilder: () => {
              this.renderThreadRow(
                conv.title && conv.title.trim().length > 0 ? conv.title.trim() : '未命名侧聊',
                this.normalizePreview(
                  conv.lastMessage || '',
                  conv.source ? `来自 ${conv.source}` : ''
                ),
                FormatUtil.shortRelativeTime(conv.updatedAt),
                this.chat.activeConversationId === conv.id,
                false,
                () => {
                  this.onSelectSide(conv);
                }
              );
            },
            isSelected: this.chat.activeConversationId === conv.id,
            swipeActionOptions: {
              deleteIconOptions: {
                backgroundColor: this.theme.danger,
                iconColor: '#FFFFFF',
                onAction: () => {
                  this.deleteThread(conv);
                }
              }
            },
            listItemStateStyles: {
              selectedBackgroundColor: Color.Transparent,
              normalBackgroundColor: Color.Transparent
            }
          })
        }, (conv: ConversationItem) => `${conv.id}_${conv.updatedAt}_${this.chat.activeConversationId === conv.id ? '1' : '0'}_${this.theme.isDark ? 'd' : 'l'}_${this.theme.accentKey}`)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 12, right: 12, top: 4, bottom: NuonuoSpace.SM })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
