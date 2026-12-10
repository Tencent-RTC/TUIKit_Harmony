import { MessageInfo, StreamMessagePayload } from '@tencentcloud/atomicxcore';
import { display } from '@kit.ArkUI';
import { common, Want } from '@kit.AbilityKit';
import { MdPreview, PreviewOption } from '@rv/markdown-preview';
import { LanguageState, ThemeState } from '../../basecomponent/Index';
import { MessageListStyleProtocol } from '../config/MessageListConfig';
import { MessageRenderContext } from '../context/MessageRenderContext';

@Component
export struct StreamMessageViewContent {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State message?: MessageInfo = undefined;
  @ObjectLink messagePayload: StreamMessagePayload;
  @Prop config?: MessageListStyleProtocol = undefined;
  @State private markdownText: string = '';
  @State private bubbleMaxWidth: number = 240;
  private previewOption: PreviewOption = new PreviewOption();

  aboutToAppear(): void {
    this.updateMarkdownText();
    this.configurePreviewOption();
    this.updateBubbleMaxWidth();
  }

  aboutToUpdate(): void {
    this.updateMarkdownText();
    this.configurePreviewOption();
    this.updateBubbleMaxWidth();
  }

  build() {
    Column() {
      MdPreview({
        md: this.markdownText,
        previewOption: this.previewOption
      })
        .width('100%')
        .constraintSize({ minWidth: 0, maxWidth: Math.max(0, this.bubbleMaxWidth - 24) })
        .direction(this.languageState.getLayoutDirection() === LayoutDirection.RTL ? Direction.Rtl : Direction.Ltr)
    }
    .constraintSize({ minWidth: 0, maxWidth: this.bubbleMaxWidth })
    .padding({
      left: 12,
      right: 12,
      top: 10,
      bottom: 10
    })
  }

  private resolveBubbleMaxWidth(): number {
    let screenWidth = 360;
    try {
      screenWidth = px2vp(display.getDefaultDisplaySync().width);
    } catch (error) {
    }
    const horizontalPadding = this.config?.horizontalPadding ?? 12;
    const avatarSpacing = this.config?.avatarSpacing ?? 10;
    const hasAvatar = (this.config?.isShowLeftAvatar ?? true) || (this.config?.isShowRightAvatar ?? true);
    const avatarArea = hasAvatar ? 40 + avatarSpacing : 0;
    const maxRowWidth = Math.max(0, screenWidth - horizontalPadding * 2 - avatarArea);
    const preferredBubbleMaxWidth = screenWidth * 0.72 + (hasAvatar ? 0 : 40 + avatarSpacing);
    return Math.min(maxRowWidth, preferredBubbleMaxWidth);
  }

  private updateBubbleMaxWidth(): void {
    const nextWidth = this.resolveBubbleMaxWidth();
    if (nextWidth !== this.bubbleMaxWidth) {
      this.bubbleMaxWidth = nextWidth;
    }
  }

  private configurePreviewOption(): void {
    const colors = this.themeState.colors;
    const textColor = this.message?.isSentBySelf ? colors.textColorAntiPrimary : colors.textColorPrimary;
    const linkColor = this.message?.isSentBySelf ? textColor : colors.textColorLink;
    const headingSizes: number[] = [20, 18, 17, 16, 16, 16];
    const option = new PreviewOption();
    option.fontAttr = { size: 16, color: textColor };
    headingSizes.forEach((size: number, index: number) => {
      option.heading[index + 1] = { size: size, weight: FontWeight.Bold, color: textColor };
    });
    option.linkAttr.color = linkColor;
    option.linkAttr.decorationColor = linkColor;
    option.linkAttr.showDecoration = true;
    option.linkAttr.showSymbol = false;
    option.linkAttr.onClick = (event: ClickEvent, link: string) => this.openLink(link);
    option.listAttr.numberColor = textColor;
    option.emphasizeAttr.delLineColor = textColor;
    option.codeSpanAttr.fontStyle = { color: textColor };
    option.codeSpanAttr.previewStrategy = (code: string) => code;
    option.codeSpanAttr.textBackgroundStyle = { color: colors.strokeColorPrimary, radius: 4 };
    option.tableAttr.headerBackground = colors.strokeColorModule;
    option.tableAttr.oddBackground = Color.Transparent;
    option.tableAttr.evenBackground = colors.bgColorTagMask;
    option.tableAttr.headerFont = { size: 14, weight: FontWeight.Medium, color: textColor };
    option.tableAttr.border = { width: 1, color: colors.strokeColorPrimary };
    option.blockquoteAttr.backgroundColor = colors.bgColorTagMask;
    option.blockquoteAttr.borderColor = colors.strokeColorModule;
    option.dividerAttr.color = colors.strokeColorPrimary;
    this.previewOption = option;
  }

  private openLink(link: string): void {
    if (link.length === 0) {
      return;
    }
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: link
    };
    const context = getContext(this) as common.UIAbilityContext;
    context.startAbility(want).catch(() => {
    });
  }

  private updateMarkdownText(): void {
    this.markdownText = this.messagePayload?.markdown ?? '';
  }
}

@Builder
export function StreamMessageView(context: MessageRenderContext) {
  if (context.message && context.message.messagePayload) {
    StreamMessageViewContent({
      message: context.message,
      messagePayload: context.message.messagePayload as StreamMessagePayload,
      config: context.config
    })
  }
}
