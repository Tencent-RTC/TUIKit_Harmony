import { MessageInfo, TextMessagePayload } from '@tencentcloud/atomicxcore';
import { display } from '@kit.ArkUI';
import { ThemeState, LanguageState } from '../../basecomponent/Index';
import { EmojiDataManager, EmojiTextSegment } from '../../emojipicker/Index';
import { MessageListStyleProtocol } from '../config/MessageListConfig';
import { MessageRenderContext } from '../context/MessageRenderContext';

@Component
export struct TextMessageViewContent {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State message?: MessageInfo = undefined;
  @ObjectLink messagePayload: TextMessagePayload;
  @Prop config?: MessageListStyleProtocol = undefined;
  @Prop isInMergedDetailView: boolean = false;
  @State private parsedSegments: EmojiTextSegment[] = [];

  aboutToAppear() {
    this.updateParsedSegments();
  }

  aboutToUpdate() {
    this.updateParsedSegments();
  }

  build() {
    Column() {
      Text() {
        ForEach(this.parsedSegments, (segment: EmojiTextSegment, index: number) => {
          if (segment.type === 'text') {
            Span(segment.content)
          } else if (segment.type === 'emoji' && segment.imageFile) {
            ImageSpan(EmojiDataManager.getEmojiImageResource(segment.imageFile))
              .width(20)
              .height(20)
              .objectFit(ImageFit.Contain)
              .verticalAlign(ImageSpanAlignment.CENTER)
          }
        }, (segment: EmojiTextSegment, index: number) => `${segment.type}_${index}_${segment.content}`)
      }
      .fontSize(this.isInMergedDetailView ? 16 : 17)
      .lineHeight(this.isInMergedDetailView ? 22 : 24)
      .fontColor(this.isInMergedDetailView || !this.message?.isSentBySelf ?
        this.themeState.colors.textColorPrimary :
        this.themeState.colors.textColorAntiPrimary)
      .textOverflow({ overflow: TextOverflow.None })
      .maxLines(999)
      .wordBreak(WordBreak.BREAK_ALL)
      .direction(this.languageState.getLayoutDirection() === LayoutDirection.RTL ? Direction.Rtl : Direction.Ltr)
    }
    .constraintSize({ minWidth: 0, maxWidth: this.resolveMaxWidth() })
    .padding({
      left: this.themeState.metrics.chatBubblePaddingH,
      right: this.themeState.metrics.chatBubblePaddingH,
      top: 9,
      bottom: 9
    })
  }

  private resolveMaxWidth(): number {
    if (this.isInMergedDetailView) {
      return 280;
    }
    const defaultMaxWidth = this.themeState.metrics.chatBubbleMaxW;
    const config = this.config;
    if (config?.expandTextBubbleWithoutAvatar !== true ||
      config.isShowLeftAvatar !== false || config.isShowRightAvatar !== false) {
      return defaultMaxWidth;
    }
    let screenWidth = 360;
    try {
      screenWidth = px2vp(display.getDefaultDisplaySync().width);
    } catch (_) {
    }
    const horizontalPadding = config.horizontalPadding ?? 12;
    const avatarWidth = this.themeState.metrics.chatAvatar + (config.avatarSpacing ?? 10);
    // Android adds the hidden avatar slot after applying the screen-ratio and design caps.
    const preferredWidth = Math.min(screenWidth * 0.72, defaultMaxWidth) + avatarWidth;
    return Math.max(0, Math.min(screenWidth - horizontalPadding * 2, preferredWidth));
  }

  private updateParsedSegments() {
    const text = this.messagePayload?.text ?? '';
    this.parsedSegments = EmojiDataManager.parseEmojiText(text);
  }
}

@Builder
export function TextMessageView(context: MessageRenderContext) {
  if (context.message && context.message.messagePayload) {
    TextMessageViewContent({
      message: context.message,
      messagePayload: context.message.messagePayload as TextMessagePayload,
      config: context.config,
      isInMergedDetailView: context.isInMergedDetailView ?? false
    })
  }
}
