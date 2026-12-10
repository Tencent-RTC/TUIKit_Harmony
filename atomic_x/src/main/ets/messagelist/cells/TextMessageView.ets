import { MessageInfo, TextMessagePayload } from '@tencentcloud/atomicxcore';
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
    .constraintSize({ minWidth: 0, maxWidth: this.isInMergedDetailView ? 280 : 240 })
    .padding({
      left: this.isInMergedDetailView ? 0 : 12,
      right: this.isInMergedDetailView ? 0 : 12,
      top: 9,
      bottom: 9
    })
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
