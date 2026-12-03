import { TextModifier } from '@kit.ArkUI';
import {
  HdsListItem,
  PrefixCustomBuilder,
  SuffixArrow,
  SuffixTextAndArrow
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
 * Reusable conversation switcher list powered by native HdsListItem + HdsListItemCard.
 * Used both in ThreadQuickSheet (phone bindSheet) and inside HdsSideBar (unfolded >=600vp).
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

  @Builder
  private renderMainIcon() {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.mochi_idle'))
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain)
    }
    .width(34)
    .height(34)
    .borderRadius(17)
    .backgroundColor(this.theme.brandSoft)
  }

  @Builder
  private renderSideIcon() {
    Stack({ alignContent: Alignment.Center }) {
      LucideIcon({ name: 'message_circle', iconSize: 16, tintColor: this.theme.textSecondary })
    }
    .width(34)
    .height(34)
    .borderRadius(17)
    .backgroundColor(this.theme.subtle)
  }

  build() {
    Column({ space: NuonuoSpace.MD }) {
      Row({ space: NuonuoSpace.SM }) {
        Text('会话')
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)

        Blank()

        Button() {
          Row({ space: 5 }) {
            LucideIcon({ name: 'plus', iconSize: 15, tintColor: this.theme.onBrand })
            Text(this.creating ? '创建中' : '新建侧聊')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.onBrand)
          }
        }
        .type(ButtonType.Capsule)
        .height(34)
        .padding({ left: 12, right: 14 })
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
        // Pinned Main Conversation (keyed by theme so HdsListItem refreshes card & text colors on dark/accent switch)
        ForEach(
          [`main_${this.theme.isDark ? 'd' : 'l'}_${this.theme.accentKey}_${this.chat.activeConversationId === this.session.getMainConversationId() ? '1' : '0'}`],
          (_mainKey: string) => {
            HdsListItem({
              hdsListItemCard: {
                prefixItem: new PrefixCustomBuilder(() => {
                  this.renderMainIcon();
                }),
                textItem: {
                  primaryText: {
                    text: `${this.session.getAssistantName()} · 主聊`,
                    modifier: new TextModifier().fontColor(this.theme.textPrimary)
                  },
                  secondaryText: {
                    text: this.chat.getMainConversation()?.lastMessage || '所有日常对话与提醒都在这里',
                    modifier: new TextModifier().fontColor(this.theme.textSecondary)
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: this.chat.activeConversationId === this.session.getMainConversationId()
                  ? this.theme.brandSoft
                  : this.theme.card,
                cardBorderRadius: NuonuoRadius.MD,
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
                primaryText: {
                  text: conv.title && conv.title.trim().length > 0 ? conv.title : '未命名侧聊',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary)
                },
                secondaryText: {
                  text: conv.lastMessage || (conv.source ? `来自 ${conv.source}` : '点击进入侧聊'),
                  modifier: new TextModifier().fontColor(this.theme.textSecondary)
                }
              },
              suffixItem: new SuffixTextAndArrow(
                {
                  text: FormatUtil.relativeTime(conv.updatedAt),
                  modifier: new TextModifier().fontColor(this.theme.textTertiary)
                },
                { color: this.theme.textTertiary }
              ),
              cardBackgroundColor: this.chat.activeConversationId === conv.id
                ? this.theme.brandSoft
                : this.theme.card,
              cardBorderRadius: NuonuoRadius.MD,
              onClick: () => {
                this.onSelectSide(conv);
              }
            },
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
        }, (conv: ConversationItem) => `${conv.id}_${conv.updatedAt}_${this.theme.isDark ? 'd' : 'l'}_${this.theme.accentKey}`)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: NuonuoSpace.MD, right: NuonuoSpace.MD, bottom: NuonuoSpace.BASE })
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
