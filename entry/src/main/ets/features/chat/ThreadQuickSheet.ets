import {
  HdsListItem,
  PrefixCustomBuilder
} from '@kit.UIDesignKit';
import { ConversationItem } from '../../core/api/Models';
import { ChatStore } from '../../core/store/ChatStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';

/**
 * Reusable conversation switcher list powered by native HdsListItem + customBuilder text body.
 * Used both in ThreadQuickSheet (phone bindSheet) and inside HdsSideBar (unfolded >=600vp).
 * Guarantees strict 1-line truncated titles, 1-line clean previews, and non-wrapping compact times.
 */
@ComponentV2
export struct ThreadQuickList {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embeddedSidebar: boolean = false;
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
      return this.normalizePreview(mainConv.lastMessage, '日常对话与提醒都在这里');
    }
    if (this.chat.activeConversationId === this.session.getMainConversationId() &&
      this.chat.activeMessages.length > 0) {
      const latestText: string = this.chat.activeMessages[this.chat.activeMessages.length - 1].content;
      if (latestText.trim().length > 0) {
        return this.normalizePreview(latestText, '日常对话与提醒都在这里');
      }
    }
    return '日常对话与提醒都在这里';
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

  @Builder
  private renderMainIcon() {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.mochi_idle'))
        .width(22)
        .height(22)
        .objectFit(ImageFit.Contain)
    }
    .width(32)
    .height(32)
    .borderRadius(16)
    .backgroundColor(this.theme.brandSoft)
  }

  @Builder
  private renderSideIcon() {
    Stack({ alignContent: Alignment.Center }) {
      LucideIcon({ name: 'message_circle', iconSize: 15, tintColor: this.theme.textSecondary })
    }
    .width(32)
    .height(32)
    .borderRadius(16)
    .backgroundColor(this.theme.subtle)
  }

  @Builder
  private renderThreadTextBody(title: string, preview: string, timeLabel: string, isActive: boolean) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text(title)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(isActive ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if (timeLabel.length > 0) {
          Text(timeLabel)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontColor(this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
            .maxLines(1)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(preview)
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(12.5))
        .fontColor(this.theme.textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: NuonuoSpace.SM }) {
      Row({ space: NuonuoSpace.SM }) {
        Text('会话')
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)

        Blank()

        Button() {
          Row({ space: 4 }) {
            LucideIcon({ name: 'plus', iconSize: 14, tintColor: this.theme.onBrand })
            Text(this.creating ? '创建中' : '新建侧聊')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.onBrand)
          }
        }
        .type(ButtonType.Capsule)
        .height(32)
        .padding({ left: 11, right: 13 })
        .backgroundColor(this.theme.brand)
        .enabled(!this.creating)
        .onClick(() => {
          this.createAndOpenSideChat();
          this.onCreateSide();
        })
      }
      .width('100%')
      .padding({ left: NuonuoSpace.BASE, right: NuonuoSpace.BASE, top: this.embeddedSidebar ? NuonuoSpace.SM : 4 })

      List({ space: 6 }) {
        // Pinned Main Conversation
        ForEach(
          [`main_${this.theme.isDark ? 'd' : 'l'}_${this.theme.accentKey}_${this.chat.activeConversationId === this.session.getMainConversationId() ? '1' : '0'}_${this.chat.activeMessages.length}`],
          (_mainKey: string) => {
            HdsListItem({
              hdsListItemCard: {
                prefixItem: new PrefixCustomBuilder(() => {
                  this.renderMainIcon();
                }),
                textItem: {
                  customBuilder: () => {
                    this.renderThreadTextBody(
                      `${this.session.getAssistantName()} · 主聊`,
                      this.resolveMainPreview(),
                      this.resolveMainTime(),
                      this.chat.activeConversationId === this.session.getMainConversationId()
                    );
                  }
                },
                cardBackgroundColor: this.chat.activeConversationId === this.session.getMainConversationId()
                  ? this.theme.brandSoft
                  : this.theme.card,
                cardBorderRadius: NuonuoRadius.MD,
                cardPrefixMargin: 12,
                cardSuffixMargin: 12,
                onClick: () => {
                  const mainConv: ConversationItem | null = this.chat.getMainConversation();
                  this.onSelectMain(mainConv !== null ? mainConv.id : this.session.getMainConversationId());
                }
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
            hdsListItemCard: {
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderSideIcon();
              }),
              textItem: {
                customBuilder: () => {
                  this.renderThreadTextBody(
                    conv.title && conv.title.trim().length > 0 ? conv.title.trim() : '未命名侧聊',
                    this.normalizePreview(
                      conv.lastMessage || '',
                      conv.source ? `来自 ${conv.source}` : '点击进入侧聊'
                    ),
                    FormatUtil.shortRelativeTime(conv.updatedAt),
                    this.chat.activeConversationId === conv.id
                  );
                }
              },
              cardBackgroundColor: this.chat.activeConversationId === conv.id
                ? this.theme.brandSoft
                : this.theme.card,
              cardBorderRadius: NuonuoRadius.MD,
              cardPrefixMargin: 12,
              cardSuffixMargin: 12,
              onClick: () => {
                this.onSelectSide(conv);
              }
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
      .padding({ bottom: NuonuoSpace.SM })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
