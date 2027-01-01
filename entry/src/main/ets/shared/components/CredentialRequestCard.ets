import { CredentialProtocol } from '../../core/api/CredentialProtocol';
import { CredentialRequestView, CredentialTarget } from '../../core/api/Models';
import { NuonuoApiError } from '../../core/api/NuonuoClient';
import { CredentialStore } from '../../core/store/CredentialStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { NuonuoMotion } from '../theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../theme/NuonuoTheme';
import { LucideIcon } from './LucideIcon';

/**
 * Hardcoded secure credential input card, physically separate from `SurfaceCard` and chat Markdown.
 * - Renders only redacted non-secret metadata; secrets are typed into transient local state and cleared after submit.
 * - Submits only through `CredentialStore` -> `/v1/credential-requests/:id/{submit,cancel}`.
 * - Non-admin / non-`credentials.v1` servers degrade to a read-only notice with zero secret input controls.
 */
@ComponentV2
export struct CredentialRequestCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param request: CredentialRequestView;
  @Param reduceMotion: boolean = false;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private credentials: CredentialStore = StoreHub.get().credentials;
  @Local private secret: string = '';
  @Local private account: string = '';
  @Local private showSecret: boolean = false;
  @Local private grant: string = 'once';
  @Local private errorText: string = '';
  @Local private resolvedRequest: CredentialRequestView | null = null;
  @Local private conflict: boolean = false;

  aboutToAppear(): void {
    this.resetDraft();
  }

  aboutToDisappear(): void {
    this.clearSecret();
  }

  @Monitor('request')
  onRequestChanged(): void {
    this.resetDraft();
    const view: CredentialRequestView = this.resolveEffectiveView();
    if (!CredentialProtocol.isCredentialRequestPending(view)) {
      this.clearSecret();
      this.account = '';
      this.conflict = false;
    }
  }

  private resetDraft(): void {
    this.secret = '';
    this.showSecret = false;
    this.errorText = '';
    this.resolvedRequest = null;
    this.conflict = false;
    this.grant = 'once';
    const preset: string | null | undefined = this.request.accountPreset;
    this.account = typeof preset === 'string' ? preset : '';
  }

  private clearSecret(): void {
    this.secret = '';
    this.showSecret = false;
  }

  private resolveEffectiveView(): CredentialRequestView {
    if (this.resolvedRequest !== null) {
      return this.resolvedRequest;
    }
    if (!CredentialProtocol.isCredentialRequestPending(this.request)) {
      return this.request;
    }
    const live: CredentialRequestView | null = this.credentials.findRequest(this.request.id);
    if (live !== null && CredentialProtocol.isCredentialRequestPending(live)) {
      return live;
    }
    return this.request;
  }

  private isPendingView(): boolean {
    return CredentialProtocol.isCredentialRequestPending(this.resolveEffectiveView());
  }

  private isVaultView(): boolean {
    const target: CredentialTarget | undefined = this.resolveEffectiveView().target;
    return target !== undefined && target !== null && target.type === 'vault';
  }

  private isSubmitting(): boolean {
    return this.credentials.submittingId === this.resolveEffectiveView().id;
  }

  private isCancelling(): boolean {
    return this.credentials.cancellingId === this.resolveEffectiveView().id;
  }

  private canSubmitNow(): boolean {
    return CredentialProtocol.isCredentialRequestSubmittable(
      this.resolveEffectiveView(),
      this.session.hasCredentialsV1(),
      this.session.isAdmin()
    );
  }

  private resolveTitle(): string {
    const title: string | undefined = this.resolveEffectiveView().title;
    const trimmed: string = typeof title === 'string' ? title.trim() : '';
    return trimmed.length > 0 ? trimmed : '需要填写凭据';
  }

  private resolveReason(): string {
    const reason: string | undefined = this.resolveEffectiveView().reason;
    return typeof reason === 'string' ? reason.trim() : '';
  }

  private resolveKindLabel(): string {
    return CredentialProtocol.credentialTargetKindLabel(this.resolveEffectiveView().target);
  }

  private resolveServiceLabel(): string {
    return CredentialProtocol.credentialTargetServiceLabel(this.resolveEffectiveView().target);
  }

  private resolveHostsLabel(): string {
    const hosts: Array<string> = CredentialProtocol.credentialTargetHosts(this.resolveEffectiveView().target);
    return hosts.length > 0 ? hosts.join('、') : '—';
  }

  private resolveFieldLabel(): string {
    return CredentialProtocol.credentialTargetFieldLabel(this.resolveEffectiveView().target);
  }

  private resolveConnectionHint(): string {
    return CredentialProtocol.credentialTargetConnectionHint(this.resolveEffectiveView().target);
  }

  private resolveStatusLabel(): string {
    return CredentialProtocol.credentialStatusLabel(this.resolveEffectiveView().status);
  }

  private resolveSummaryText(): string {
    return CredentialProtocol.resolveCredentialSummary(this.resolveEffectiveView());
  }

  private resolveGrantScopeLabel(): string {
    return CredentialProtocol.credentialGrantScopeLabel(this.resolveEffectiveView().grantScope);
  }

  private resolveGrantOptions(): Array<string> {
    return CredentialProtocol.credentialRequestGrantOptions(this.resolveEffectiveView().target);
  }

  private resolveReadOnlyNotice(): string {
    if (!this.session.hasCredentialsV1()) {
      return '当前服务端不支持安全凭据卡片';
    }
    if (!this.session.isAdmin()) {
      return '请在管理员设备填写此凭据';
    }
    if (this.resolveEffectiveView().canSubmit === false) {
      return '请在管理员设备填写此凭据';
    }
    return '当前无法提交此凭据';
  }

  private resolveAccountPlaceholder(): string {
    const target: CredentialTarget | undefined = this.resolveEffectiveView().target;
    if (target !== undefined && target !== null && target.kind === 'login') {
      return 'name@example.com';
    }
    return '可留空';
  }

  private resolveAccountLabel(): string {
    const target: CredentialTarget | undefined = this.resolveEffectiveView().target;
    if (target !== undefined && target !== null && target.kind === 'login') {
      return '账号';
    }
    return '账号（可选）';
  }

  private handleSubmit(): void {
    if (!this.canSubmitNow() || this.isSubmitting() || this.isCancelling()) {
      return;
    }
    const view: CredentialRequestView = this.resolveEffectiveView();
    const submittedSecret: string = this.secret;
    if (submittedSecret.length === 0) {
      this.errorText = '请填写密钥';
      return;
    }
    this.errorText = '';
    NuonuoMotion.haptic('soft', this.reduceMotion);
    this.credentials.submitRequest(view, submittedSecret, this.grant, this.account).then((updated: CredentialRequestView) => {
      this.resolvedRequest = updated;
      this.clearSecret();
      this.account = '';
      this.errorText = '';
      this.conflict = false;
      const status: string = updated.status ?? '';
      const message: string = status === 'submitted' ? '凭据已安全保存' : CredentialProtocol.credentialStatusLabel(status);
      this.session.showSnack(message, 'success');
    }).catch((err: Object) => {
      if (err instanceof NuonuoApiError && err.status === 409) {
        this.clearSecret();
        this.account = '';
        this.conflict = true;
        this.errorText = '';
        this.credentials.refreshPending().catch(() => {});
        return;
      }
      const raw: string = err instanceof Error ? err.message : '提交失败，请重试';
      this.errorText = CredentialProtocol.scrubSecretFromText(raw, submittedSecret);
    });
  }

  private handleCancel(): void {
    if (!this.canSubmitNow() || this.isSubmitting() || this.isCancelling()) {
      return;
    }
    const view: CredentialRequestView = this.resolveEffectiveView();
    const submittedSecret: string = this.secret;
    this.errorText = '';
    this.credentials.cancelRequest(view).then((updated: CredentialRequestView) => {
      this.resolvedRequest = updated;
      this.clearSecret();
      this.account = '';
      this.errorText = '';
      this.conflict = false;
      this.session.showSnack('已取消凭据请求', 'neutral');
    }).catch((err: Object) => {
      const raw: string = err instanceof Error ? err.message : '取消失败，请重试';
      this.errorText = CredentialProtocol.scrubSecretFromText(raw, submittedSecret);
    });
  }

  @Builder
  private renderHeader() {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        LucideIcon({
          name: this.isPendingView() ? 'shield' : 'circle_check',
          iconSize: 16,
          tintColor: this.isPendingView() ? this.theme.brand : this.theme.textSecondary
        })
      }
      .width(32)
      .height(32)
      .borderRadius(10)
      .backgroundColor(this.isPendingView() ? this.theme.brandSoft : this.theme.subtle)

      Column({ space: 2 }) {
        Text(this.resolveTitle())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL + 0.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.resolveKindLabel())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11.5))
          .fontColor(this.theme.textTertiary)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.resolveStatusLabel())
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(11))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isPendingView() ? this.theme.brand : this.theme.textSecondary)
        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        .backgroundColor(this.isPendingView() ? this.theme.brandSoft : this.theme.subtle)
        .borderRadius(NuonuoRadius.PILL)
        .border({
          width: 0.75,
          color: this.isPendingView() ? this.theme.brandBorder : this.theme.hairline
        })
        .flexShrink(0)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private renderFacts() {
    Column({ space: 6 }) {
      Row({ space: NuonuoSpace.MD }) {
        Text('用途')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.textTertiary)
          .width(60)
        Text(this.resolveReason().length > 0 ? this.resolveReason() : '—')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row({ space: NuonuoSpace.MD }) {
        Text('服务')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.textTertiary)
          .width(60)
        Text(this.resolveServiceLabel())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row({ space: NuonuoSpace.MD }) {
        Text('绑定域名')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.textTertiary)
          .width(60)
        Text(this.resolveHostsLabel())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row({ space: NuonuoSpace.MD }) {
        Text('目标类型')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.textTertiary)
          .width(60)
        Text(this.resolveKindLabel())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 9, bottom: 9 })
    .backgroundColor(this.theme.canvas)
    .borderRadius(12)
  }

  @Builder
  private renderConnectionHint() {
    if (this.resolveConnectionHint().length > 0) {
      Text(this.resolveConnectionHint())
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(12))
        .fontColor(this.theme.textSecondary)
        .lineHeight(this.theme.fs(18))
        .width('100%')
    }
  }

  @Builder
  private renderForm() {
    Column({ space: 10 }) {
      if (this.isVaultView()) {
        Column({ space: 5 }) {
          Text(this.resolveAccountLabel())
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textSecondary)
          TextInput({ text: this.account, placeholder: this.resolveAccountPlaceholder() })
            .constraintSize({ minHeight: 44 })
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textPrimary)
            .placeholderColor(this.theme.textTertiary)
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.SM)
            .border({ width: 0.85, color: this.theme.hairline })
            .enableAutoFill(false)
            .keyboardAppearance(this.session.resolveKeyboardAppearance())
            .onChange((val: string) => {
              if (val !== this.account) {
                this.account = val;
                this.errorText = '';
              }
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      Column({ space: 5 }) {
        Text(this.resolveFieldLabel())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.textSecondary)
        Row({ space: 8 }) {
          TextInput({ text: this.secret, placeholder: this.resolveFieldLabel() })
            .type(this.showSecret ? InputType.Normal : InputType.Password)
            .showPasswordIcon(false)
            .enableAutoFill(false)
            .constraintSize({ minHeight: 44 })
            .layoutWeight(1)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textPrimary)
            .placeholderColor(this.theme.textTertiary)
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.SM)
            .border({ width: 0.85, color: this.theme.hairline })
            .keyboardAppearance(this.session.resolveKeyboardAppearance())
            .onChange((val: string) => {
              if (val !== this.secret) {
                this.secret = val;
                this.errorText = '';
              }
            })

          Button() {
            Row({ space: 4 }) {
              LucideIcon({ name: 'eye', iconSize: 14, tintColor: this.theme.textSecondary })
              Text(this.showSecret ? '隐藏' : '显示')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textSecondary)
            }
          }
          .type(ButtonType.Capsule)
          .height(44)
          .padding({ left: 10, right: 10 })
          .backgroundColor(this.theme.subtle)
          .border({ width: 0.75, color: this.theme.hairline })
          .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
          .onClick(() => {
            this.showSecret = !this.showSecret;
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      if (this.isVaultView()) {
        Column({ space: 6 }) {
          Text('授权范围')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textSecondary)
          Row({ space: 8 }) {
            ForEach(this.resolveGrantOptions(), (option: string) => {
              Button(option === 'always' ? '永久允许' : '仅本次')
                .type(ButtonType.Capsule)
                .height(36)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.grant === option ? this.theme.onBrand : this.theme.textPrimary)
                .backgroundColor(this.grant === option ? this.theme.brand : this.theme.subtle)
                .border({ width: this.grant === option ? 0 : 0.75, color: this.theme.hairline })
                .enabled(!this.isSubmitting() && !this.isCancelling())
                .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
                .onClick(() => {
                  this.grant = option;
                })
            }, (option: string) => option)
          }
          .width('100%')

          Text('永久允许仅限绑定域名，外部写操作与付款仍需确认。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.theme.textTertiary)
            .lineHeight(this.theme.fs(17))
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.danger)
          .width('100%')
      }

      Row({ space: 8 }) {
        Button(this.isSubmitting() ? '保存中…' : '保存')
          .type(ButtonType.Capsule)
          .height(40)
          .layoutWeight(1.2)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(13))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.onBrand)
          .backgroundColor(this.theme.brand)
          .enabled(!this.isSubmitting() && !this.isCancelling())
          .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
          .onClick(() => {
            this.handleSubmit();
          })

        Button(this.isCancelling() ? '取消中…' : '取消')
          .type(ButtonType.Capsule)
          .height(40)
          .layoutWeight(0.8)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(13))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .backgroundColor(this.theme.subtle)
          .border({ width: 0.85, color: this.theme.hairline })
          .enabled(!this.isSubmitting() && !this.isCancelling())
          .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
          .onClick(() => {
            this.handleCancel();
          })
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 10 }) {
      this.renderHeader()

      if (!this.isPendingView()) {
        Text(this.resolveSummaryText())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(13))
          .fontColor(this.theme.textSecondary)
          .lineHeight(this.theme.fs(20))
          .width('100%')
        if (this.resolveGrantScopeLabel().length > 0) {
          Text(`授权范围：${this.resolveGrantScopeLabel()}`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.theme.textTertiary)
            .width('100%')
        }
        this.renderFacts()
      } else if (this.conflict) {
        this.renderFacts()
        Text('正在同步最新状态…')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.textSecondary)
          .width('100%')
      } else if (!this.canSubmitNow()) {
        this.renderFacts()
        Text(this.resolveReadOnlyNotice())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.textSecondary)
          .lineHeight(this.theme.fs(18))
          .width('100%')
      } else {
        this.renderFacts()
        this.renderConnectionHint()
        this.renderForm()
      }
    }
    .width('100%')
    .padding(NuonuoSpace.BASE)
    .backgroundColor(this.theme.card)
    .borderRadius(NuonuoRadius.LG)
    .border({ width: 0.85, color: this.theme.hairline })
    .shadow(this.theme.cardShadow())
  }
}
