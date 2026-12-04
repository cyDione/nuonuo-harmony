import { ContainerReader, Size } from '@kit.ArkUI';
import {
  NuonuoSurface,
  SurfaceActionItem,
  SurfaceChoiceOption,
  SurfaceComponentNode,
  SurfaceTimelineItem
} from '../../core/api/Models';
import {
  cloneSurfaceDataModel,
  evaluateSurfaceText,
  formatSurfaceCardTitle,
  formatSurfaceTimelineSlot,
  FormattedCardTitle,
  getSurfaceValue,
  setSurfaceValue,
  SurfaceDataMap
} from '../surface/SurfaceEvaluator';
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
 * Nuonuo Surface v1 (A2UI v1.0 wire-compatible) generative UI card renderer.
 * Supports all 14 standard components with deterministic zero-eval expression binding
 * and API 26 ContainerReader responsive layout.
 */
@ComponentV2
export struct SurfaceCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param surface: NuonuoSurface;
  @Param submitting: boolean = false;
  @Param reduceMotion: boolean = false;
  @Event onSubmitAction: (surfaceId: string, actionId: string, values: SurfaceDataMap) => void = () => {};

  @Local private dataModel: SurfaceDataMap = {};
  @Local private containerSize: Size = { width: 340, height: 0 };
  @Local private widthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  private boundSurfaceId: string = '';

  aboutToAppear(): void {
    this.syncDataModel();
  }

  @Monitor('surface')
  onSurfaceChanged(): void {
    this.syncDataModel();
  }

  private syncDataModel(): void {
    if (this.surface.status === 'submitted' && this.surface.resolution !== undefined &&
      this.surface.resolution.values !== undefined) {
      this.dataModel = cloneSurfaceDataModel(this.surface.resolution.values);
      this.boundSurfaceId = this.surface.surfaceId;
      return;
    }
    if (this.boundSurfaceId !== this.surface.surfaceId) {
      this.dataModel = cloneSurfaceDataModel(this.surface.dataModel);
      this.boundSurfaceId = this.surface.surfaceId;
    }
  }

  private isSubmitted(): boolean {
    return this.surface.status === 'submitted';
  }

  private isWideContainer(): boolean {
    return this.widthBp >= WidthBreakpoint.WIDTH_MD || this.containerSize.width >= 480;
  }

  private findNode(nodeId: string): SurfaceComponentNode | null {
    for (let i: number = 0; i < this.surface.components.length; i++) {
      if (this.surface.components[i].id === nodeId) {
        return this.surface.components[i];
      }
    }
    return null;
  }

  private evalText(raw?: string): string {
    if (!raw || raw.length === 0) {
      return '';
    }
    return evaluateSurfaceText(raw, this.dataModel);
  }

  private resolveToneColor(tone?: string): string {
    const t: string = (tone ?? '').toLowerCase();
    if (t === 'success' || t === 'positive') return this.theme.success;
    if (t === 'warning' || t === 'warn') return this.theme.warning;
    if (t === 'danger' || t === 'error') return this.theme.danger;
    if (t === 'accent' || t === 'brand') return this.theme.brand;
    return this.theme.textSecondary;
  }

  private resolveToneSoftBg(tone?: string): string {
    const t: string = (tone ?? '').toLowerCase();
    if (t === 'success' || t === 'positive') return this.theme.successSoft;
    if (t === 'warning' || t === 'warn') return this.theme.warningSoft;
    if (t === 'danger' || t === 'error') return this.theme.dangerSoft;
    if (t === 'accent' || t === 'brand') return this.theme.brandSoft;
    return this.theme.subtle;
  }

  private isChoiceSelected(bindPath: string, optionValue: string, multiple: boolean): boolean {
    const cur: Object | null | undefined = getSurfaceValue(this.dataModel, bindPath);
    if (multiple) {
      if (Array.isArray(cur)) {
        const arr: Array<Object | null> = cur as Array<Object | null>;
        for (let i: number = 0; i < arr.length; i++) {
          if (String(arr[i] ?? '') === optionValue) {
            return true;
          }
        }
      }
      return false;
    }
    return String(cur ?? '') === optionValue;
  }

  private toggleChoice(bindPath: string, optionValue: string, multiple: boolean): void {
    if (this.isSubmitted() || !this.surface.interactive) {
      return;
    }
    if (!multiple) {
      this.dataModel = setSurfaceValue(this.dataModel, bindPath, optionValue);
      return;
    }
    const cur: Object | null | undefined = getSurfaceValue(this.dataModel, bindPath);
    const next: Array<string> = [];
    let existed: boolean = false;
    if (Array.isArray(cur)) {
      const arr: Array<Object | null> = cur as Array<Object | null>;
      for (let i: number = 0; i < arr.length; i++) {
        const val: string = String(arr[i] ?? '');
        if (val === optionValue) {
          existed = true;
        } else if (val.length > 0) {
          next.push(val);
        }
      }
    }
    if (!existed) {
      next.push(optionValue);
    }
    this.dataModel = setSurfaceValue(this.dataModel, bindPath, next);
  }

  private getBoolBound(bindPath: string): boolean {
    const cur: Object | null | undefined = getSurfaceValue(this.dataModel, bindPath);
    return cur === true || cur === 'true';
  }

  private getNumberBound(bindPath: string, fallback: number): number {
    const cur: Object | null | undefined = getSurfaceValue(this.dataModel, bindPath);
    if (typeof cur === 'number' && Number.isFinite(cur)) {
      return cur;
    }
    const parsed: number = Number(cur);
    return Number.isFinite(parsed) ? parsed : fallback;
  }

  private getStringBound(bindPath: string): string {
    const cur: Object | null | undefined = getSurfaceValue(this.dataModel, bindPath);
    return cur !== undefined && cur !== null ? String(cur) : '';
  }

  @Builder
  private renderChildren(childIds?: Array<string>) {
    if (childIds !== undefined && childIds.length > 0) {
      ForEach(childIds, (childId: string) => {
        this.renderNodeById(childId);
      }, (childId: string) => childId)
    }
  }

  @Builder
  private renderNodeById(nodeId: string) {
    if (this.findNode(nodeId) !== null) {
      this.renderNode(this.findNode(nodeId) as SurfaceComponentNode);
    }
  }

  @Builder
  private renderNode(node: SurfaceComponentNode) {
    if (node.component === 'Card') {
      Column({ space: NuonuoSpace.MD }) {
        if ((node.title && node.title.length > 0) || (node.badge && node.badge.length > 0)) {
          Row({ space: NuonuoSpace.SM }) {
            Column({ space: 2 }) {
              if (node.title && node.title.length > 0) {
                this.renderCardTitle(node.title);
              }
              if (node.subtitle && node.subtitle.length > 0) {
                Text(this.evalText(node.subtitle))
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textSecondary)
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            if (node.badge && node.badge.length > 0) {
              Text(this.evalText(node.badge))
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.resolveToneColor(node.tone || 'accent'))
                .fontFeature(NuonuoFont.TABULAR_NUMS)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor(this.resolveToneSoftBg(node.tone || 'accent'))
                .borderRadius(NuonuoRadius.PILL)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }

        this.renderChildren(node.children);

        if (this.isSubmitted() && this.surface.resolution !== undefined) {
          Row({ space: 6 }) {
            LucideIcon({ name: 'check', iconSize: 14, tintColor: this.theme.success })
            Text(this.surface.resolution.summary || this.surface.resolution.label || '已确认提交')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.success)
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor(this.theme.successSoft)
          .borderRadius(NuonuoRadius.SM)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else if (node.component === 'Stack') {
      Column({ space: node.gap === 'lg' ? NuonuoSpace.BASE : (node.gap === 'sm' ? 6 : NuonuoSpace.MD) }) {
        this.renderChildren(node.children);
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    } else if (node.component === 'Row') {
      Flex({
        direction: FlexDirection.Row,
        wrap: node.wrap === true || !this.isWideContainer() ? FlexWrap.Wrap : FlexWrap.NoWrap,
        justifyContent: FlexAlign.SpaceBetween,
        alignItems: ItemAlign.Center
      }) {
        this.renderChildren(node.children);
      }
      .width('100%')
    } else if (node.component === 'Text') {
      Text(this.evalText(node.text))
        .fontFamily(node.variant === 'title' ? NuonuoFont.SERIF : NuonuoFont.SANS)
        .fontSize(this.theme.fs(node.variant === 'caption' ? NuonuoTypeScale.CAPTION : NuonuoTypeScale.BODY))
        .fontWeight(node.variant === 'title' ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(node.variant === 'muted' || node.variant === 'caption' ? this.theme.textSecondary : this.theme.textPrimary)
        .lineHeight(this.theme.fs(22))
        .width('100%')
    } else if (node.component === 'Badge') {
      Text(this.evalText(node.text || node.label))
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.resolveToneColor(node.tone || 'accent'))
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .backgroundColor(this.resolveToneSoftBg(node.tone || 'accent'))
        .borderRadius(NuonuoRadius.PILL)
    } else if (node.component === 'Divider') {
      Row()
        .width('100%')
        .height(0.65)
        .backgroundColor(this.theme.hairline)
    } else if (node.component === 'Metric') {
      Column({ space: 2 }) {
        Text(this.evalText(node.label))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)
        Text(this.evalText(node.value))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(20))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
        if (node.sublabel && node.sublabel.length > 0) {
          Text(this.evalText(node.sublabel))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontColor(this.resolveToneColor(node.tone))
        }
      }
      .padding(NuonuoSpace.MD)
      .backgroundColor(this.theme.subtle)
      .borderRadius(NuonuoRadius.SM)
      .alignItems(HorizontalAlign.Start)
      .margin({ bottom: 6 })
    } else if (node.component === 'KeyValue') {
      Row({ space: NuonuoSpace.SM }) {
        Text(this.evalText(node.label))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textSecondary)
        Blank()
        Text(this.evalText(node.value))
          .fontFamily(node.mono === true ? 'monospace' : NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
    } else if (node.component === 'Timeline') {
      this.renderTimeline(node);
    } else if (node.component === 'Place') {
      this.renderPlace(node);
    } else if (node.component === 'Choice') {
      this.renderChoice(node);
    } else if (node.component === 'Toggle') {
      this.renderToggle(node);
    } else if (node.component === 'Slider') {
      this.renderSlider(node);
    } else if (node.component === 'TextInput') {
      this.renderTextInput(node);
    } else if (node.component === 'Actions') {
      this.renderActions(node);
    }
  }

  @Builder
  private renderCardTitle(rawTitle: string) {
    Text(this.resolveFormattedCardTitle(rawTitle))
      .fontFamily(NuonuoFont.SERIF)
      .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.theme.textPrimary)
      .lineHeight(this.theme.fs(NuonuoTypeScale.CARD_LINE_HEIGHT))
  }

  private resolveFormattedCardTitle(rawTitle: string): string {
    const evaluated: string = this.evalText(rawTitle);
    const formatted: FormattedCardTitle = formatSurfaceCardTitle(evaluated);
    return formatted.text;
  }

  @Builder
  private renderTimeline(node: SurfaceComponentNode) {
    Column({ space: 10 }) {
      if (!node.items || node.items.length === 0) {
        Text(node.emptyText || '暂无日程')
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textTertiary)
      } else {
        ForEach(node.items, (item: SurfaceTimelineItem, idx: number) => {
          Row({ space: NuonuoSpace.MD }) {
            Text(formatSurfaceTimelineSlot(item.time, item.end))
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(item.highlight === true ? this.theme.brand : this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .width(78)

            Column({ space: 2 }) {
              Text(this.evalText(item.title))
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(item.highlight === true ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.theme.textPrimary)
              if (item.subtitle && item.subtitle.length > 0) {
                Text(this.evalText(item.subtitle))
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textSecondary)
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor(item.highlight === true ? this.theme.brandSoft : this.theme.subtle)
          .borderRadius(NuonuoRadius.SM)
        }, (item: SurfaceTimelineItem, idx: number) => `${idx}_${item.time}_${item.title}`)
      }
    }
    .width('100%')
  }

  @Builder
  private renderPlace(node: SurfaceComponentNode) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        LucideIcon({ name: 'globe', iconSize: 15, tintColor: this.theme.brand })
        Text(this.evalText(node.name || node.title))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .layoutWeight(1)
      }
      .width('100%')

      if (node.address && node.address.length > 0) {
        Text(this.evalText(node.address))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textSecondary)
      }
      if (node.note && node.note.length > 0) {
        Text(this.evalText(node.note))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(NuonuoSpace.MD)
    .backgroundColor(this.theme.subtle)
    .borderRadius(NuonuoRadius.SM)
  }

  @Builder
  private renderChoice(node: SurfaceComponentNode) {
    Column({ space: 8 }) {
      if (node.label && node.label.length > 0) {
        Text(this.evalText(node.label))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textSecondary)
      }
      if (node.options !== undefined && node.bind !== undefined) {
        ForEach(node.options, (opt: SurfaceChoiceOption) => {
          Row({ space: NuonuoSpace.MD }) {
            Stack({ alignContent: Alignment.Center }) {
              if (this.isChoiceSelected(node.bind as string, opt.value, node.multiple === true)) {
                LucideIcon({ name: 'check', iconSize: 13, tintColor: this.theme.onBrand })
              }
            }
            .width(20)
            .height(20)
            .borderRadius(node.multiple === true ? 6 : 10)
            .backgroundColor(this.isChoiceSelected(node.bind as string, opt.value, node.multiple === true)
              ? this.theme.brand
              : Color.Transparent)
            .border({
              width: 1.25,
              color: this.isChoiceSelected(node.bind as string, opt.value, node.multiple === true)
                ? this.theme.brand
                : this.theme.borderStrong
            })

            Column({ space: 2 }) {
              Text(this.evalText(opt.label))
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              if (opt.description && opt.description.length > 0) {
                Text(this.evalText(opt.description))
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textSecondary)
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            if (opt.meta && opt.meta.length > 0) {
              Text(this.evalText(opt.meta))
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
            }
          }
          .width('100%')
          .padding({ left: NuonuoSpace.MD, right: NuonuoSpace.MD, top: 10, bottom: 10 })
          .backgroundColor(this.isChoiceSelected(node.bind as string, opt.value, node.multiple === true)
            ? this.theme.brandSoft
            : this.theme.subtle)
          .borderRadius(NuonuoRadius.SM)
          .animation(NuonuoMotion.colorAnimation(this.reduceMotion))
          .clickEffect(NuonuoMotion.clickCard(this.reduceMotion))
          .onClick(() => {
            this.toggleChoice(node.bind as string, opt.value, node.multiple === true);
          })
        }, (opt: SurfaceChoiceOption) => opt.value)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private renderToggle(node: SurfaceComponentNode) {
    Row({ space: NuonuoSpace.MD }) {
      Column({ space: 2 }) {
        Text(this.evalText(node.label))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
        if (node.description && node.description.length > 0) {
          Text(this.evalText(node.description))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textSecondary)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({
        type: ToggleType.Switch,
        isOn: node.bind ? this.getBoolBound(node.bind) : false
      })
        .selectedColor(this.theme.brand)
        .enabled(!this.isSubmitted() && this.surface.interactive)
        .onChange((isOn: boolean) => {
          if (node.bind) {
            this.dataModel = setSurfaceValue(this.dataModel, node.bind, isOn);
          }
        })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  private renderSlider(node: SurfaceComponentNode) {
    Column({ space: 6 }) {
      Row() {
        Text(this.evalText(node.label))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textSecondary)
        Blank()
        Text(`${node.prefix ?? ''}${this.getNumberBound(node.bind ?? '', node.min ?? 0)}${node.unit ?? ''}`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
      }
      .width('100%')

      Slider({
        value: this.getNumberBound(node.bind ?? '', node.min ?? 0),
        min: node.min ?? 0,
        max: node.max ?? 100,
        step: node.step ?? 1
      })
        .selectedColor(this.theme.brand)
        .trackColor(this.theme.subtle)
        .enabled(!this.isSubmitted() && this.surface.interactive)
        .onChange((val: number) => {
          if (node.bind) {
            this.dataModel = setSurfaceValue(this.dataModel, node.bind, val);
          }
        })
    }
    .width('100%')
  }

  @Builder
  private renderTextInput(node: SurfaceComponentNode) {
    Column({ space: 6 }) {
      if (node.label && node.label.length > 0) {
        Text(this.evalText(node.label))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textSecondary)
      }
      TextInput({
        text: node.bind ? this.getStringBound(node.bind) : '',
        placeholder: node.placeholder || '请输入…'
      })
        .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
        .fontColor(this.theme.textPrimary)
        .placeholderColor(this.theme.textTertiary)
        .backgroundColor(this.theme.subtle)
        .borderRadius(NuonuoRadius.SM)
        .height(44)
        .enabled(!this.isSubmitted() && this.surface.interactive)
        .onChange((val: string) => {
          if (node.bind) {
            this.dataModel = setSurfaceValue(this.dataModel, node.bind, val);
          }
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private renderActions(node: SurfaceComponentNode) {
    if (!this.isSubmitted() && node.actions !== undefined && node.actions.length > 0) {
      Row({ space: 10 }) {
        ForEach(node.actions, (act: SurfaceActionItem) => {
          Button(this.evalText(act.label))
            .type(ButtonType.Capsule)
            .height(44)
            .layoutWeight(act.style === 'primary' ? 1.3 : 1)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(act.style === 'primary' ? this.theme.onBrand : this.theme.textPrimary)
            .backgroundColor(act.style === 'primary' ? this.theme.brand : this.theme.subtle)
            .enabled(!this.submitting)
            .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
            .onClick(() => {
              NuonuoMotion.haptic('soft', this.reduceMotion);
              this.onSubmitAction(this.surface.surfaceId, act.id, cloneSurfaceDataModel(this.dataModel));
            })
        }, (act: SurfaceActionItem) => act.id)
      }
      .width('100%')
    }
  }

  build() {
    Column() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.widthBp!!
      }) {
        Column() {
          this.renderNodeById(this.surface.root);
        }
        .width('100%')
      }
      .width('100%')
    }
    .width('100%')
    .padding(NuonuoSpace.BASE)
    .backgroundColor(this.theme.card)
    .borderRadius(NuonuoRadius.LG)
    .border({ width: 0.65, color: this.theme.hairline })
  }
}
