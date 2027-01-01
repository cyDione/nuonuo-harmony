import { pasteboard } from '@kit.BasicServicesKit';
import {
  ActionNotice,
  FollowupActionPermissions,
  FollowupAttentionHelper,
  PauseImpactSummary,
  PauseScopeOption
} from '../../core/api/FollowupAttentionHelper';
import {
  AttentionOverview,
  DigestMatter,
  FollowupDueInput,
  FollowupSettingsPatch,
  FollowupSettingsResponse,
  PauseScope,
  PauseWithImpact,
  TicketFollowupSummary,
  TicketItem
} from '../../core/api/Models';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';

/**
 * Gmail follow-up card for Activity Detail (`ticket.followup` capability).
 * Server flags (`canReschedule` / `canCancel` / `canRedraft` / `canRestartFromFollowupSent`) gate actions;
 * every action sends the current `version` and recovers from `409 conflict` by refreshing the snapshot.
 */
@ComponentV2
export struct FollowupCardView {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param ticketId: string;

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private editingKind: string = ''; // '' | 'reschedule' | 'restart'
  @Local private dueDraft: string = '';
  @Local private localNotice: string = '';
  @Local private localNoticeTone: string = 'neutral';

  @Computed
  get ticket(): TicketItem | null {
    const detail = this.companion.activeTicketDetail;
    if (detail !== null && detail.ticket.id === this.ticketId) {
      return detail.ticket;
    }
    return this.companion.findTicket(this.ticketId);
  }

  @Computed
  get followup(): TicketFollowupSummary | null {
    const t: TicketItem | null = this.ticket;
    if (t !== null && t.followup !== undefined && t.followup !== null) {
      return t.followup;
    }
    return null;
  }

  @Computed
  get featureSupported(): boolean {
    return this.session.hasFeature(FollowupAttentionHelper.FEATURE_FOLLOWUP);
  }

  @Computed
  get permissions(): FollowupActionPermissions {
    const canWrite: boolean = this.session.hasScope('tasks:write') || this.session.isAdmin();
    const canChat: boolean = this.session.hasScope('chat') || this.session.isAdmin();
    return FollowupAttentionHelper.resolveFollowupPermissions(
      this.followup,
      this.featureSupported,
      canWrite,
      canChat
    );
  }

  @Computed
  get busy(): boolean {
    return this.companion.followupBusyTicketId === this.ticketId;
  }

  @Computed
  get noticeText(): string {
    if (this.companion.followupNoticeTicketId === this.ticketId && this.companion.followupNotice.length > 0) {
      return this.companion.followupNotice;
    }
    return this.localNotice;
  }

  @Computed
  get noticeTone(): string {
    if (this.companion.followupNoticeTicketId === this.ticketId && this.companion.followupNotice.length > 0) {
      return this.companion.followupNoticeTone;
    }
    return this.localNoticeTone;
  }

  @Computed
  get statusLabel(): string {
    return this.followup !== null ? FollowupAttentionHelper.followupStatusLabel(this.followup.status) : '';
  }

  @Computed
  get statusTone(): string {
    return this.followup !== null ? FollowupAttentionHelper.followupStatusTone(this.followup.status) : 'unknown';
  }

  @Computed
  get targetLabel(): string {
    return this.followup !== null ? FollowupAttentionHelper.followupTargetLabel(this.followup) : '';
  }

  @Computed
  get dueLabel(): string {
    return this.followup !== null ? FollowupAttentionHelper.followupDueLabel(this.followup) : '';
  }

  @Computed
  get description(): string {
    return this.followup !== null ? FollowupAttentionHelper.followupDescription(this.followup) : '';
  }

  @Computed
  get recommendedLabel(): string {
    return this.followup !== null ? FollowupAttentionHelper.followupRecommendedLabel(this.followup) : '';
  }

  private toneFg(tone: string): string {
    if (tone === 'done') {
      return this.theme.success;
    }
    if (tone === 'attention') {
      return this.theme.warning;
    }
    if (tone === 'waiting') {
      return this.theme.brand;
    }
    return this.theme.textSecondary;
  }

  private toneBg(tone: string): string {
    if (tone === 'done') {
      return this.theme.successSoft;
    }
    if (tone === 'attention') {
      return this.theme.warningSoft;
    }
    if (tone === 'waiting') {
      return this.theme.brandSoft;
    }
    return this.theme.subtle;
  }

  private noticeColor(tone: string): string {
    if (tone === 'success') {
      return this.theme.success;
    }
    if (tone === 'warning') {
      return this.theme.warning;
    }
    if (tone === 'danger') {
      return this.theme.danger;
    }
    return this.theme.textSecondary;
  }

  private copyLink(url: string): void {
    const body: string = (url ?? '').trim();
    if (body.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, body);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.session.showSnack('已复制原邮件链接', 'neutral');
      }).catch(() => {});
    } catch (err) {
      // ignore clipboard errors
    }
  }

  private startEditing(kind: string): void {
    const f: TicketFollowupSummary | null = this.followup;
    if (f === null) {
      return;
    }
    this.localNotice = '';
    this.localNoticeTone = 'neutral';
    this.editingKind = kind;
    this.dueDraft = kind === 'restart'
      ? FollowupAttentionHelper.defaultRestartInput(f.timezone)
      : FollowupAttentionHelper.toFollowupInput(f.dueAt, f.timezone);
  }

  private submitDue(kind: string): void {
    const f: TicketFollowupSummary | null = this.followup;
    if (f === null || this.busy) {
      return;
    }
    const validation: string = FollowupAttentionHelper.validateDueLocal(this.dueDraft);
    if (validation.length > 0) {
      this.localNotice = validation;
      this.localNoticeTone = 'danger';
      return;
    }
    const resolution = FollowupAttentionHelper.resolveDueLocal(this.dueDraft, f.timezone);
    if (!resolution.ok) {
      this.localNotice = FollowupAttentionHelper.dueResolutionMessage(resolution);
      this.localNoticeTone = 'danger';
      return;
    }
    this.localNotice = '';
    this.localNoticeTone = 'neutral';
    const input: FollowupDueInput = {
      dueLocal: FollowupAttentionHelper.normalizeDueLocal(this.dueDraft),
      timezone: f.timezone
    };
    const task: Promise<ActionNotice> = kind === 'restart'
      ? this.companion.restartFollowup(this.ticketId, f.version, input)
      : this.companion.rescheduleFollowup(this.ticketId, f.version, input);
    task.then((notice: ActionNotice) => {
      if (notice.ok) {
        this.editingKind = '';
      }
    }).catch(() => {});
  }

  private adoptRecommendation(): void {
    const f: TicketFollowupSummary | null = this.followup;
    if (f === null || this.busy || f.recommendedDueAt === undefined || f.recommendedDueAt === null) {
      return;
    }
    const input: FollowupDueInput = { dueAt: f.recommendedDueAt, timezone: f.timezone };
    this.companion.rescheduleFollowup(this.ticketId, f.version, input).catch(() => {});
  }

  private runCancel(): void {
    const f: TicketFollowupSummary | null = this.followup;
    if (f === null || this.busy) {
      return;
    }
    this.companion.cancelFollowup(this.ticketId, f.version).catch(() => {});
  }

  private runHandled(): void {
    const f: TicketFollowupSummary | null = this.followup;
    if (f === null || this.busy) {
      return;
    }
    this.companion.handleFollowup(this.ticketId, f.version).catch(() => {});
  }

  private runRedraft(): void {
    const f: TicketFollowupSummary | null = this.followup;
    if (f === null || this.busy) {
      return;
    }
    this.companion.redraftFollowup(this.ticketId, f.version).catch(() => {});
  }

  private handleAction(actionKey: string): void {
    if (actionKey === 'copy') {
      const f: TicketFollowupSummary | null = this.followup;
      if (f !== null && f.threadUrl !== undefined) {
        this.copyLink(f.threadUrl);
      }
    } else if (actionKey === 'adopt') {
      this.adoptRecommendation();
    } else if (actionKey === 'reschedule') {
      this.startEditing('reschedule');
    } else if (actionKey === 'restart') {
      this.startEditing('restart');
    } else if (actionKey === 'redraft') {
      this.runRedraft();
    } else if (actionKey === 'handled') {
      this.runHandled();
    } else if (actionKey === 'cancel') {
      this.runCancel();
    } else if (actionKey === 'save') {
      this.submitDue(this.editingKind);
    } else if (actionKey === 'collapse') {
      this.editingKind = '';
      this.localNotice = '';
      this.localNoticeTone = 'neutral';
    }
  }

  @Builder
  private renderActionButton(label: string, enabled: boolean, primary: boolean, actionKey: string) {
    Button(label)
      .type(ButtonType.Capsule)
      .height(32)
      .padding({ left: 13, right: 13 })
      .fontFamily(NuonuoFont.SANS)
      .fontSize(this.theme.fs(12))
      .fontWeight(FontWeight.Medium)
      .fontColor(primary ? this.theme.onBrand : this.theme.textPrimary)
      .backgroundColor(primary ? this.theme.brand : this.theme.subtle)
      .border({ width: primary ? 0 : 0.75, color: this.theme.hairline })
      .enabled(enabled && !this.busy)
      .opacity(enabled && !this.busy ? 1 : 0.5)
      .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
      .onClick(() => {
        this.handleAction(actionKey);
      })
  }

  build() {
    if (this.featureSupported && this.followup !== null) {
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({ name: 'refresh_cw', iconSize: 16, tintColor: this.toneFg(this.statusTone) })
          }
          .width(32)
          .height(32)
          .borderRadius(10)
          .backgroundColor(this.toneBg(this.statusTone))

          Column({ space: 2 }) {
            Text(`等 ${this.targetLabel} 回复`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL + 0.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.dueLabel.length > 0) {
              Text(`${this.dueLabel} 检查`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Text(this.statusLabel)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.toneFg(this.statusTone))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(this.toneBg(this.statusTone))
            .borderRadius(NuonuoRadius.PILL)
            .flexShrink(0)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.description)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textSecondary)
          .lineHeight(this.theme.fs(21))
          .width('100%')

        if (this.followup.paused === true) {
          Text('已暂停后台检查，到期不会自动核实。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.theme.warning)
            .width('100%')
        }

        if (this.followup.recommendedDueAt !== undefined && this.followup.recommendedDueAt !== null &&
          this.followup.recommendedReason !== undefined && this.followup.recommendedReason.trim().length > 0) {
          Column({ space: 3 }) {
            Text(`建议：${this.followup.recommendedReason.trim()}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textSecondary)
              .lineHeight(this.theme.fs(19))
              .width('100%')
            if (this.recommendedLabel.length > 0) {
              Text(`推荐时间：${this.recommendedLabel}（${this.followup.timezone}）`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
                .width('100%')
            }
          }
          .width('100%')
          .padding(10)
          .backgroundColor(this.theme.brandSoft)
          .borderRadius(12)
          .border({ width: 0.75, color: this.theme.brandBorder })
        }

        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.followup.threadUrl !== undefined && this.followup.threadUrl.length > 0) {
            Row() {
              this.renderActionButton('复制原邮件链接', true, false, 'copy');
            }
            .margin({ right: 8, bottom: 8 })
          }
          if (this.permissions.canAdoptRecommendation && this.recommendedLabel.length > 0) {
            Row() {
              this.renderActionButton(`采纳建议：${this.recommendedLabel}`, true, true, 'adopt');
            }
            .margin({ right: 8, bottom: 8 })
          }
          if (this.permissions.canReschedule) {
            Row() {
              this.renderActionButton('改期', true, false, 'reschedule');
            }
            .margin({ right: 8, bottom: 8 })
          }
          if (this.permissions.canRestart) {
            Row() {
              this.renderActionButton('按补发重新计时', true, false, 'restart');
            }
            .margin({ right: 8, bottom: 8 })
          }
          if (this.permissions.canRedraft) {
            Row() {
              this.renderActionButton('重新起草', true, false, 'redraft');
            }
            .margin({ right: 8, bottom: 8 })
          }
          if (this.permissions.canHandled) {
            Row() {
              this.renderActionButton('标为已处理', true, false, 'handled');
            }
            .margin({ right: 8, bottom: 8 })
          }
          if (this.permissions.canCancel) {
            Row() {
              this.renderActionButton('取消跟进', true, false, 'cancel');
            }
            .margin({ right: 8, bottom: 8 })
          }
        }
        .width('100%')

        if (this.editingKind.length > 0) {
          Column({ space: 8 }) {
            Text(this.editingKind === 'restart' ? '按补发邮件重新计时' : '新的检查时间')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textSecondary)
              .width('100%')

            TextInput({ text: this.dueDraft, placeholder: 'YYYY-MM-DD HH:mm' })
              .width('100%')
              .constraintSize({ minHeight: 42 })
              .padding({ left: 12, right: 12, top: 9, bottom: 9 })
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textPrimary)
              .placeholderColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .backgroundColor(this.theme.canvas)
              .keyboardAppearance(this.theme.isDark
                ? KeyboardAppearance.DARK_IMMERSIVE
                : KeyboardAppearance.LIGHT_IMMERSIVE)
              .borderRadius(12)
              .border({ width: 0.85, color: this.theme.hairline })
              .onChange((v: string) => {
                this.dueDraft = v;
              })

            Row({ space: 8 }) {
              Text(`时区：${this.followup.timezone}`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .layoutWeight(1)
              this.renderActionButton(this.editingKind === 'restart' ? '确认重新计时' : '保存改期', true, true, 'save');
              this.renderActionButton('收起', true, false, 'collapse');
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding(10)
          .backgroundColor(this.theme.subtle)
          .borderRadius(12)
        }

        if (this.noticeText.length > 0) {
          Text(this.noticeText)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.noticeColor(this.noticeTone))
            .lineHeight(this.theme.fs(19))
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(NuonuoSpace.BASE)
      .backgroundColor(this.theme.card)
      .borderRadius(NuonuoRadius.LG)
      .border({ width: 0.65, color: this.theme.hairline })
    }
  }
}

/**
 * Attention / background pause controls (`attention` capability):
 * previews affected scopes AND unaffected items (`otherSources`, manual work, approvals) before pausing,
 * and offers per-scope resume with server-confirmed result messaging.
 */
@ComponentV2
export struct AttentionControlsCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private selectedKind: string = 'source';
  @Local private selectedTarget: string = '';

  @Computed
  get supported(): boolean {
    return this.session.hasFeature(FollowupAttentionHelper.FEATURE_ATTENTION) && this.session.hasScope('tasks:read');
  }

  @Computed
  get canWrite(): boolean {
    return this.session.hasScope('tasks:write') || this.session.isAdmin();
  }

  @Computed
  get overview(): AttentionOverview | null {
    return this.companion.attentionOverview;
  }

  @Computed
  get headline(): string {
    const muted: boolean = this.overview !== null && this.overview.muted;
    return FollowupAttentionHelper.resolvePauseMuteHeadline(muted);
  }

  @Computed
  get pauses(): Array<PauseWithImpact> {
    const o: AttentionOverview | null = this.overview;
    return o !== null ? o.pauses : [];
  }

  @Computed
  get options(): Array<PauseScopeOption> {
    return FollowupAttentionHelper.resolvePauseScopeOptions(this.overview, this.selectedKind);
  }

  @Computed
  get activeTarget(): string {
    const opts: Array<PauseScopeOption> = this.options;
    for (let i: number = 0; i < opts.length; i++) {
      if (opts[i].id === this.selectedTarget) {
        return this.selectedTarget;
      }
    }
    return opts.length > 0 ? opts[0].id : '';
  }

  @Computed
  get previewSummary(): PauseImpactSummary {
    return FollowupAttentionHelper.summarizePauseImpact(this.companion.attentionPreview);
  }

  @Computed
  get noticeText(): string {
    return this.companion.attentionNotice;
  }

  aboutToAppear(): void {
    if (this.supported) {
      this.companion.refreshAttention().catch(() => {});
    }
  }

  private selectKind(kind: string): void {
    if (this.selectedKind === kind) {
      return;
    }
    this.selectedKind = kind;
    this.selectedTarget = '';
    this.companion.clearAttentionPreview();
  }

  private selectTarget(id: string): void {
    if (this.selectedTarget === id) {
      return;
    }
    this.selectedTarget = id;
    this.companion.clearAttentionPreview();
  }

  private previewSelected(): void {
    const targetId: string = this.activeTarget;
    if (targetId.length === 0 || this.companion.attentionBusy) {
      return;
    }
    const scope: PauseScope = { kind: this.selectedKind, targetId: targetId };
    const scopes: Array<PauseScope> = [scope];
    this.companion.previewPause(scopes).catch(() => {});
  }

  private pauseSelected(): void {
    const targetId: string = this.activeTarget;
    if (targetId.length === 0 || this.companion.attentionBusy) {
      return;
    }
    const scope: PauseScope = { kind: this.selectedKind, targetId: targetId };
    const scopes: Array<PauseScope> = [scope];
    this.companion.pauseScopes(scopes).catch(() => {});
  }

  private resumePause(pause: PauseWithImpact): void {
    if (this.companion.attentionBusy) {
      return;
    }
    const scope: PauseScope = { kind: pause.kind, targetId: pause.targetId };
    const scopes: Array<PauseScope> = [scope];
    this.companion.resumeScopes(scopes).catch(() => {});
  }

  private noticeColor(): string {
    if (this.companion.attentionNoticeTone === 'success') {
      return this.theme.success;
    }
    if (this.companion.attentionNoticeTone === 'warning') {
      return this.theme.warning;
    }
    if (this.companion.attentionNoticeTone === 'danger') {
      return this.theme.danger;
    }
    return this.theme.textSecondary;
  }

  @Builder
  private renderKindChip(kind: string) {
    Button(FollowupAttentionHelper.pauseKindLabel(kind))
      .type(ButtonType.Capsule)
      .height(30)
      .padding({ left: 12, right: 12 })
      .fontFamily(NuonuoFont.SANS)
      .fontSize(this.theme.fs(11.5))
      .fontWeight(this.selectedKind === kind ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.selectedKind === kind ? this.theme.onBrand : this.theme.textSecondary)
      .backgroundColor(this.selectedKind === kind ? this.theme.brand : this.theme.subtle)
      .border({ width: this.selectedKind === kind ? 0 : 0.75, color: this.theme.hairline })
      .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
      .onClick(() => {
        this.selectKind(kind);
      })
  }

  @Builder
  private renderTargetChip(opt: PauseScopeOption) {
    Button(opt.label)
      .type(ButtonType.Capsule)
      .height(30)
      .padding({ left: 12, right: 12 })
      .fontFamily(NuonuoFont.SANS)
      .fontSize(this.theme.fs(11.5))
      .fontWeight(this.activeTarget === opt.id ? FontWeight.Medium : FontWeight.Regular)
      .fontColor(this.activeTarget === opt.id ? this.theme.onBrand : this.theme.textSecondary)
      .backgroundColor(this.activeTarget === opt.id ? this.theme.brand : this.theme.subtle)
      .border({ width: this.activeTarget === opt.id ? 0 : 0.75, color: this.theme.hairline })
      .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
      .onClick(() => {
        this.selectTarget(opt.id);
      })
  }

  build() {
    if (this.supported) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          LucideIcon({ name: 'bell', iconSize: 15, tintColor: this.theme.textSecondary })
          Text(this.headline)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.overview !== null && this.overview.pauses.length > 0) {
            Text(FollowupAttentionHelper.resolvePauseCountLabel(this.overview))
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11))
              .fontColor(this.theme.warning)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.pauses.length > 0) {
          ForEach(this.pauses, (pause: PauseWithImpact) => {
            Row({ space: 8 }) {
              Text(`已暂停 · ${FollowupAttentionHelper.resolvePauseScopeText(pause)}`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textPrimary)
                .layoutWeight(1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.canWrite) {
                Button('恢复')
                  .type(ButtonType.Capsule)
                  .height(28)
                  .padding({ left: 12, right: 12 })
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textPrimary)
                  .backgroundColor(this.theme.subtle)
                  .border({ width: 0.75, color: this.theme.hairline })
                  .enabled(!this.companion.attentionBusy)
                  .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                  .onClick(() => {
                    this.resumePause(pause);
                  })
              }
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor(this.theme.subtle)
            .borderRadius(12)
            .alignItems(VerticalAlign.Center)
          }, (pause: PauseWithImpact) => `${pause.id}_${pause.version}`)
          Text('恢复后只按当前时间核实现状一次，不批量补报暂停期间的变化。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontColor(this.theme.textTertiary)
            .width('100%')
        }

        if (this.canWrite) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(FollowupAttentionHelper.pauseKinds(), (kind: string) => {
              Row() {
                this.renderKindChip(kind);
              }
              .margin({ right: 8, bottom: 8 })
            }, (kind: string) => kind)
          }
          .width('100%')

          if (this.options.length === 0) {
            Text('没有可暂停的对象')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textTertiary)
              .width('100%')
          } else {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.options, (opt: PauseScopeOption) => {
                Row() {
                  this.renderTargetChip(opt);
                }
                .margin({ right: 8, bottom: 8 })
              }, (opt: PauseScopeOption) => `${this.selectedKind}_${opt.id}`)
            }
            .width('100%')

            Row({ space: 8 }) {
              Button('查看影响')
                .type(ButtonType.Capsule)
                .height(30)
                .padding({ left: 13, right: 13 })
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textPrimary)
                .backgroundColor(this.theme.subtle)
                .border({ width: 0.75, color: this.theme.hairline })
                .enabled(this.activeTarget.length > 0 && !this.companion.attentionBusy)
                .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                .onClick(() => {
                  this.previewSelected();
                })
            }
            .width('100%')
          }
        }

        if (this.companion.attentionPreview !== null) {
          Column({ space: 6 }) {
            Text('将停止：选中范围的定时读取、事件复核、重试与模型调用，迟到结果不推送。')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textSecondary)
              .lineHeight(this.theme.fs(19))
              .width('100%')
            if (this.previewSummary.hasAffected) {
              ForEach(this.previewSummary.affectedLines, (line: string) => {
                Text(line)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textPrimary)
                  .width('100%')
              }, (line: string) => line)
            } else {
              Text('没有受影响的约定')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .width('100%')
            }
            ForEach(this.previewSummary.unaffectedLines, (line: string) => {
              Text(line)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textSecondary)
                .lineHeight(this.theme.fs(19))
                .width('100%')
            }, (line: string) => line)
            Row({ space: 8 }) {
              if (this.canWrite) {
                Button('暂停后台检查')
                  .type(ButtonType.Capsule)
                  .height(30)
                  .padding({ left: 14, right: 14 })
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(11.5))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.onBrand)
                  .backgroundColor(this.theme.brand)
                  .enabled(!this.companion.attentionBusy)
                  .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                  .onClick(() => {
                    this.pauseSelected();
                  })
              }
              Button('取消')
                .type(ButtonType.Capsule)
                .height(30)
                .padding({ left: 13, right: 13 })
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textPrimary)
                .backgroundColor(this.theme.subtle)
                .border({ width: 0.75, color: this.theme.hairline })
                .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                .onClick(() => {
                  this.companion.clearAttentionPreview();
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .padding(10)
          .backgroundColor(this.theme.subtle)
          .borderRadius(12)
        }

        if (this.noticeText.length > 0) {
          Text(this.noticeText)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.noticeColor())
            .lineHeight(this.theme.fs(19))
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(NuonuoSpace.BASE)
      .backgroundColor(this.theme.card)
      .borderRadius(NuonuoRadius.LG)
      .border({ width: 0.65, color: this.theme.hairline })
    }
  }
}

/**
 * In-site digest summary entry (`attention` capability): pending ordinary matters waiting for a pause or next digest.
 */
@ComponentV2
export struct DigestPanelCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;

  @Computed
  get supported(): boolean {
    return this.session.hasFeature(FollowupAttentionHelper.FEATURE_ATTENTION) && this.session.hasScope('tasks:read');
  }

  @Computed
  get canWrite(): boolean {
    return this.session.hasScope('tasks:write') || this.session.isAdmin();
  }

  @Computed
  get matters(): Array<DigestMatter> {
    return this.companion.digestMatters;
  }

  @Computed
  get visible(): boolean {
    return this.matters.length > 0 || this.companion.digestNotice.length > 0;
  }

  aboutToAppear(): void {
    if (this.supported) {
      this.companion.refreshDigest().catch(() => {});
    }
  }

  private noticeColor(): string {
    if (this.companion.digestNoticeTone === 'success') {
      return this.theme.success;
    }
    if (this.companion.digestNoticeTone === 'warning') {
      return this.theme.warning;
    }
    if (this.companion.digestNoticeTone === 'danger') {
      return this.theme.danger;
    }
    return this.theme.textSecondary;
  }

  build() {
    if (this.supported && this.visible) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          LucideIcon({ name: 'book_open', iconSize: 15, tintColor: this.theme.textSecondary })
          Text('待汇总变化')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
          Text(FollowupAttentionHelper.resolveDigestCountLabel(this.matters.length))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontColor(this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
            .layoutWeight(1)
          if (this.canWrite) {
            Button('现在汇总')
              .type(ButtonType.Capsule)
              .height(30)
              .padding({ left: 13, right: 13 })
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .backgroundColor(this.theme.subtle)
              .border({ width: 0.75, color: this.theme.hairline })
              .enabled(!this.companion.digestBusy)
              .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
              .onClick(() => {
                this.companion.consumeDigestNow().catch(() => {});
              })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        ForEach(this.matters, (matter: DigestMatter) => {
          Column({ space: 2 }) {
            Text(matter.title.length > 0 ? matter.title : '变化')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
            Text(FollowupAttentionHelper.resolveDigestFact(matter))
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontColor(this.theme.textSecondary)
              .lineHeight(this.theme.fs(19))
              .width('100%')
            Text(`核实于 ${FollowupAttentionHelper.digestCheckedLabel(matter.checkedAt)}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11))
              .fontColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }, (matter: DigestMatter) => `${matter.id}_${matter.version}`)

        if (this.companion.digestNotice.length > 0) {
          Text(this.companion.digestNotice)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.noticeColor())
            .lineHeight(this.theme.fs(19))
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(NuonuoSpace.BASE)
      .backgroundColor(this.theme.card)
      .borderRadius(NuonuoRadius.LG)
      .border({ width: 0.65, color: this.theme.hairline })
    }
  }
}

/**
 * Owner-admin Gmail follow-up trial switch / kill switch (`GET/PUT /v1/followups/settings`).
 * Hidden unless the server advertises `ticket.followup` and the device is admin.
 */
@ComponentV2
export struct FollowupSettingsCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private localNotice: string = '';

  @Computed
  get supported(): boolean {
    return this.session.isAdmin() && this.session.hasFeature(FollowupAttentionHelper.FEATURE_FOLLOWUP);
  }

  @Computed
  get response(): FollowupSettingsResponse | null {
    return this.companion.followupSettingsResponse;
  }

  aboutToAppear(): void {
    if (this.supported) {
      this.companion.refreshFollowupSettings().catch(() => {});
    }
  }

  private patch(patch: FollowupSettingsPatch): void {
    this.localNotice = '';
    this.companion.updateFollowupSettings(patch).then((notice: ActionNotice) => {
      this.localNotice = notice.message;
    }).catch(() => {});
  }

  private resolveHeadline(): string {
    const res: FollowupSettingsResponse | null = this.response;
    if (res === null) {
      return '';
    }
    if (res.settings.halted) {
      return 'Gmail 跟进试用已紧急停用';
    }
    return res.settings.enabled ? 'Gmail 跟进试用已开启' : 'Gmail 跟进试用已关闭（默认关闭）';
  }

  private resolveStatsLine(): string {
    const res: FollowupSettingsResponse | null = this.response;
    if (res === null || res.stats === undefined || res.stats === null) {
      return '草稿只在原对话展示，不会自动发送或写入 Gmail 草稿箱。';
    }
    const events: Record<string, number> = res.stats.events ?? {};
    const registered: number = events['registered'] ?? 0;
    const delivered: number = events['delivered'] ?? 0;
    return `已登记 ${registered} · 已交付 ${delivered}。草稿只在原对话展示，不会自动发送或写入 Gmail 草稿箱。`;
  }

  private handleSettingsAction(actionKey: string): void {
    if (actionKey === 'restore') {
      const patch: FollowupSettingsPatch = { halted: false };
      this.patch(patch);
    } else if (actionKey === 'disable') {
      const patch: FollowupSettingsPatch = { enabled: false };
      this.patch(patch);
    } else if (actionKey === 'halt') {
      const patch: FollowupSettingsPatch = { halted: true };
      this.patch(patch);
    } else if (actionKey === 'enable') {
      const patch: FollowupSettingsPatch = { enabled: true };
      this.patch(patch);
    }
  }

  @Builder
  private renderSettingsButton(label: string, primary: boolean, actionKey: string) {
    Button(label)
      .type(ButtonType.Capsule)
      .height(32)
      .padding({ left: 13, right: 13 })
      .fontFamily(NuonuoFont.SANS)
      .fontSize(this.theme.fs(12))
      .fontWeight(FontWeight.Medium)
      .fontColor(primary ? this.theme.onBrand : this.theme.textPrimary)
      .backgroundColor(primary ? this.theme.brand : this.theme.subtle)
      .border({ width: primary ? 0 : 0.75, color: this.theme.hairline })
      .enabled(!this.companion.followupSettingsBusy)
      .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
      .onClick(() => {
        this.handleSettingsAction(actionKey);
      })
  }

  build() {
    if (this.supported && this.response !== null) {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          LucideIcon({ name: 'refresh_cw', iconSize: 15, tintColor: this.theme.textSecondary })
          Text(this.resolveHeadline())
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .layoutWeight(1)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.response.settings.halted) {
            Row() {
              this.renderSettingsButton('恢复试用', true, 'restore');
            }
            .margin({ right: 8, bottom: 8 })
          } else if (this.response.settings.enabled) {
            Row() {
              this.renderSettingsButton('停用', false, 'disable');
            }
            .margin({ right: 8, bottom: 8 })
            Row() {
              this.renderSettingsButton('紧急停用', false, 'halt');
            }
            .margin({ right: 8, bottom: 8 })
          } else {
            Row() {
              this.renderSettingsButton('开启试用', true, 'enable');
            }
            .margin({ right: 8, bottom: 8 })
          }
        }
        .width('100%')

        Text(this.resolveStatsLine())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11.5))
          .fontColor(this.theme.textTertiary)
          .lineHeight(this.theme.fs(19))
          .width('100%')

        if (this.localNotice.length > 0) {
          Text(this.localNotice)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.theme.textSecondary)
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(NuonuoSpace.BASE)
      .backgroundColor(this.theme.card)
      .borderRadius(NuonuoRadius.LG)
      .border({ width: 0.65, color: this.theme.hairline })
    }
  }
}
