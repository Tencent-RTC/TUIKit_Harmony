import { ThemeState, Toast, ActionSheet, ActionItem } from '../../basecomponent/Index';
import { AppBuilderConfig } from '../../basecomponent/utils/AppBuilderHelper';
import { TtsPlaybackHelper } from '../../messagelist/listen/TtsPlaybackHelper';
import { V2TIMManager } from '@tencentcloud/imsdk';

const DRAFT_LINE_HEIGHT: number = 24;
const DRAFT_TEXT_INSET: number = 4;
const DRAFT_MAX_VISIBLE_LINES: number = 6;

const TRANSLATE_LANGUAGES: string[][] = [
  ['zh', '简体中文'], ['zh-TW', '繁體中文'], ['en', 'English'], ['ja', '日本語'],
  ['ko', '한국어'], ['fr', 'Français'], ['es', 'Español'], ['it', 'Italiano'],
  ['de', 'Deutsch'], ['tr', 'Türkçe'], ['ru', 'Русский'], ['pt', 'Português'],
  ['vi', 'Tiếng Việt'], ['id', 'Bahasa Indonesia'], ['th', 'ภาษาไทย'],
  ['ms', 'Bahasa Melayu'], ['hi', 'हिन्दी']
];

@Component
export struct VoiceTranscriptionDraftView {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();

  @Prop audioDuration: number = 0;
  @Prop allowSendOriginalVoice: boolean = true;
  @Link text: string;
  @Link isLoading: boolean;
  @Prop extendToBottom: boolean = false;
  @Prop bottomInset: number = 0;
  private systemBarOverlayId: number = -1;

  onCancel?: () => void;
  onSendAudio?: () => void;
  onSendText?: (text: string) => void;

  @State private draftText: string = '';
  @State private userEdited: boolean = false;
  @State private translatedText: string | undefined = undefined;
  @State private isTranslated: boolean = false;
  @State private isSpeaking: boolean = false;
  @State private isTranslating: boolean = false;
  private originalText: string = '';
  private controller: TextAreaController = new TextAreaController();
  private ttsHelper: TtsPlaybackHelper = new TtsPlaybackHelper();
  private languageDialog?: CustomDialogController;

  aboutToAppear(): void {
    this.systemBarOverlayId = this.themeState.pushStatusBarOverlay(
      () => this.panelSystemBarColor(), () => this.panelSystemBarColor());
    this.draftText = this.text;
    this.userEdited = false;
  }

  aboutToDisappear(): void {
    if (this.systemBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.systemBarOverlayId);
      this.systemBarOverlayId = -1;
    }
    this.ttsHelper.stop();
    this.draftText = '';
    this.userEdited = false;
  }

  build() {
    Column({ space: 8 }) {
      Blank()
        .layoutWeight(1)
      this.BubbleBuilder()
      this.ChipRowBuilder()
      // 对齐 Android：取消 / 发送原语音 48，发送 80。
      Row() {
        this.DraftActionBuilder($rawfile('messageinput/voice/voice_draft_close_glyph.svg'),
          $r('app.string.cancel'), true, () => {
            this.onCancel?.();
          })

        if (this.allowSendOriginalVoice) {
          this.DraftActionBuilder($rawfile('messageinput/voice_transcription_audio.svg'),
            $r('app.string.voice_transcription_send_original_voice'), true, () => {
              this.onSendAudio?.();
            })
        }

        this.DraftActionBuilder($rawfile('messageinput/voice/voice_draft_send_check.svg'),
          $r('app.string.send_button'), this.canSendText(), () => {
            const effective = (this.userEdited ? this.draftText : this.text) || '';
            if (this.canSendText()) {
              this.onSendText?.(effective.trim());
            }
          }, true)
      }
      .width('100%')
      .padding({ left: 24, right: 24 })
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Top)
      .margin({ top: 22 })

      this.WaveformBarBuilder()

      Column()
        .width('100%')
        .height(this.themeState.metrics.inputFieldMinH)
        .margin({ top: 6 })
    }
    .width('100%')
    .height(this.extendToBottom ? `calc(100% + ${this.bottomInset}vp)` : '100%')
    .padding({ top: 16, bottom: this.extendToBottom ? 16 + this.bottomInset : 16 })
    .justifyContent(FlexAlign.End)
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: this.overlayGradientColors()
    })
  }

  @Builder
  private ChipRowBuilder() {
    if (!this.isLoading && this.currentText().trim().length > 0) {
      Row({ space: 8 }) {
        // Labels are read directly from @State: @Builder params are passed by value and never refresh.
        Text(this.isTranslated ?
          $r('app.string.voice_message_undo_translate') : $r('app.string.action_translate'))
          .fontSize(12)
          .fontColor(this.themeState.colors.textColorPrimary)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(this.themeState.colors.buttonColorSecondaryDefault)
          .borderRadius(12)
          .onClick(() => {
            this.toggleTranslate();
          })

        Text($r('app.string.voice_message_switch_language'))
          .fontSize(12)
          .fontColor(this.themeState.colors.textColorPrimary)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(this.themeState.colors.buttonColorSecondaryDefault)
          .borderRadius(12)
          .onClick(() => {
            this.showLanguageSelector();
          })

        if (this.isTranslated) {
          Text(this.isSpeaking ?
            $r('app.string.voice_message_stop') : $r('app.string.voice_message_read_aloud'))
            .fontSize(12)
          .fontColor(this.themeState.colors.textColorPrimary)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(this.themeState.colors.buttonColorSecondaryDefault)
          .borderRadius(12)
            .onClick(() => {
              this.toggleSpeak();
            })
        }
      }
      .width('100%')
      .padding({ left: 24, right: 24 })
      .justifyContent(FlexAlign.Start)
    }
  }

  private currentText(): string {
    return (this.userEdited ? this.draftText : this.text) || '';
  }

  private toggleTranslate(targetLanguage?: string, force: boolean = false): void {
    if (this.isTranslating) {
      return;
    }
    if (this.translatedText !== undefined && !force) {
      this.ttsHelper.stop();
      this.isSpeaking = false;
      this.draftText = this.originalText;
      this.userEdited = true;
      this.translatedText = undefined;
      this.isTranslated = false;
      return;
    }
    const source = force && this.originalText.length > 0 ? this.originalText : this.currentText();
    if (source.trim().length === 0) {
      return;
    }
    this.isTranslating = true;
    const language = targetLanguage ?? AppBuilderConfig.getInstance().getTranslateTargetLanguage();
    V2TIMManager.getMessageManager().translateText([source], '', language)
      .then((resultMap: Map<string, string>) => {
        this.isTranslating = false;
        let translated = resultMap?.get(source) ?? '';
        if (translated.length === 0 && resultMap) {
          // Some SDK versions key the map by split sentences; fall back to the first value.
          resultMap.forEach((value: string) => {
            if (translated.length === 0 && value) {
              translated = value;
            }
          });
        }
        if (translated.length === 0) {
          Toast.info($r('app.string.messagelist_translate_failed'), this.getUIContext());
          return;
        }
        this.originalText = source;
        this.translatedText = translated;
        this.isTranslated = true;
        this.draftText = translated;
        this.userEdited = true;
      })
      .catch(() => {
        this.isTranslating = false;
        Toast.info($r('app.string.messagelist_translate_failed'), this.getUIContext());
      });
  }

  private showLanguageSelector(): void {
    const current = AppBuilderConfig.getInstance().getTranslateTargetLanguage();
    this.languageDialog = new CustomDialogController({
      builder: ActionSheet({
        controller: this.languageDialog,
        options: TRANSLATE_LANGUAGES.map((lang: string[]): ActionItem => {
          return { text: lang[1], value: lang[0], isSelected: lang[0] === current };
        }),
        cancelText: $r('app.string.cancel'),
        onActionSelected: (item: ActionItem) => {
          const picked = item.value as string;
          AppBuilderConfig.getInstance().setTranslateTargetLanguage(picked);
          // Aligned with Android translateWith: keep current text on screen until the new translation
          // arrives (restoring the original text first causes a flash of simplified Chinese).
          this.ttsHelper.stop();
          this.isSpeaking = false;
          this.toggleTranslate(picked, true);
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)'
    });
    this.languageDialog.open();
  }

  private toggleSpeak(): void {
    if (this.isSpeaking) {
      this.ttsHelper.stop();
      this.isSpeaking = false;
      return;
    }
    const text = this.currentText();
    if (text.trim().length === 0) {
      return;
    }
    this.isSpeaking = true;
    const finish = (): void => {
      this.isSpeaking = false;
    };
    this.ttsHelper.speak(text, '', AppBuilderConfig.getInstance().getTranslateTargetLanguage(),
      undefined, finish, finish);
  }

  private canSendText(): boolean {
    return !this.isLoading && ((this.userEdited ? this.draftText : this.text) || '').trim().length > 0;
  }

  @Builder
  private DraftActionBuilder(icon: Resource, label: Resource, enabled: boolean, action: () => void,
    sendTextStyle: boolean = false) {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (sendTextStyle) {
          Circle()
            .width(80)
            .height(80)
            .fill(this.canSendText() ? this.themeState.colors.buttonColorPrimaryDefault :
              this.themeState.colors.buttonColorPrimaryDisabled)
          Text(label)
            .fontSize(16)
            .fontColor(this.themeState.colors.textColorButton)
        } else {
          Circle()
            .width(48)
            .height(48)
            .fill(this.themeState.colors.buttonColorSecondaryDefault)
          Image(icon)
            .width(20)
            .height(20)
            .fillColor(this.themeState.colors.textColorPrimary)
            .objectFit(ImageFit.Contain)
        }
      }
      .width(sendTextStyle ? 80 : 48)
      .height(sendTextStyle ? 80 : 48)
      .opacity(sendTextStyle || enabled ? 1 : 0.5)
      .onClick(() => {
        action();
      })

      if (!sendTextStyle) {
        Text(label)
          .fontSize(12)
          .fontColor(this.themeState.colors.textColorTertiary)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .constraintSize({ maxWidth: 96 })
      }
    }
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private WaveformBarBuilder() {
    Row() {
      Blank().layoutWeight(1)
      Row({ space: 6 }) {
        ForEach(Array.from({ length: 24 }, (_unused: number, index: number): number => index),
          (index: number) => {
            Circle()
              .width(3)
              .height(3)
              .fill(this.themeState.colors.textColorPrimary)
          }, (index: number) => `${index}`)
      }
      Blank().layoutWeight(1)
      Text(this.formatDuration(this.audioDuration))
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.themeState.colors.textColorPrimary)
        .width(48)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .height(40)
    .padding({ left: 16, right: 16 })
    .margin({ left: 16, right: 16, top: 6 })
    .borderRadius(12)
    .backgroundColor(this.themeState.colors.bgColorInput)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  private formatDuration(seconds: number): string {
    const total: number = Math.max(0, Math.floor(seconds));
    const minutes: number = Math.floor(total / 60);
    const remaining: number = total % 60;
    return `${minutes.toString().padStart(2, '0')}:${remaining.toString().padStart(2, '0')}`;
  }

  @Builder
  private BubbleBuilder() {
    if (this.isLoading) {
      Column() {
        Stack() {
          Row({ space: 8 }) {
            Circle().width(6).height(6).fill(this.themeState.colors.textColorPrimary).opacity(0.45)
            Circle().width(6).height(6).fill(this.themeState.colors.textColorPrimary).opacity(0.7)
            Circle().width(6).height(6).fill(this.themeState.colors.textColorPrimary).opacity(1)
          }
          .justifyContent(FlexAlign.Start)
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .height(54)
        .backgroundColor(this.bubbleBackgroundColor())
        .borderRadius(12)

        Row() {
          Blank()
          Polygon()
            .points([[0, 0], [12, 0], [6, 6]])
            .fill(this.bubbleBackgroundColor())
            .width(12)
            .height(6)
        }
        .width('100%')
        .padding({ right: 40 })
      }
      .width('84%')
    } else {
      Column() {
        Stack() {
          if (this.isShowingEmptyHint()) {
            Text($r('app.string.voice_transcription_empty'))
              .fontSize(this.themeState.fonts.fontBody.size)
              .fontColor(this.themeState.colors.textColorButton)
              .width('100%')
              .height(36)
              .textAlign(TextAlign.Center)
          } else {
            TextArea({
              text: this.userEdited ? this.draftText : this.text,
              placeholder: $r('app.string.voice_transcription_empty'),
              controller: this.controller
            })
              .fontSize(this.themeState.fonts.fontBody.size)
              .lineHeight(DRAFT_LINE_HEIGHT)
              .fontColor(this.themeState.colors.textColorPrimary)
              .placeholderColor(this.themeState.colors.textColorButton)
              .caretColor(this.themeState.colors.textColorPrimary)
              // Opaque color is rendered at 20% opacity: visible on the green/red bubble (default accent is not).
              .selectedBackgroundColor(this.themeState.colors.textColorPrimary)
              .backgroundColor(Color.Transparent)
              .padding({ top: DRAFT_TEXT_INSET, bottom: DRAFT_TEXT_INSET, left: DRAFT_TEXT_INSET, right: DRAFT_TEXT_INSET })
              .width('100%')
              .constraintSize({
                minHeight: 36,
                maxHeight: DRAFT_MAX_VISIBLE_LINES * DRAFT_LINE_HEIGHT + DRAFT_TEXT_INSET * 2
              })
              .onChange((value: string) => {
                this.draftText = value;
                this.userEdited = true;
              })
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 12, bottom: 12 })
        .backgroundColor(this.bubbleBackgroundColor())
        .borderRadius(12)

        Row() {
          Blank()
          Polygon()
            .points([[0, 0], [12, 0], [6, 6]])
            .fill(this.bubbleBackgroundColor())
            .width(12)
            .height(6)
        }
        .width('100%')
        .padding({ right: 40 })
      }
      .width('84%')
    }
  }

  private panelSystemBarColor(): string {
    return this.themeState.colors.bgColorOperate;
  }

  // Android：顶部透明，0.42 处 70% bgColorOperate，0.67 起不透明。
  private overlayGradientColors(): Array<[ResourceColor, number]> {
    const base = this.themeState.colors.bgColorOperate;
    return [
      [this.colorWithAlpha(base, '00'), 0],
      [this.colorWithAlpha(base, 'B3'), 0.42],
      [base, 0.67],
      [base, 1]
    ];
  }

  private colorWithAlpha(color: string, alpha: string): string {
    const rgb = color.length >= 9 ? color.substring(3) : color.substring(1);
    return `#${alpha}${rgb}`;
  }

  private isTextEmpty(): boolean {
    return ((this.userEdited ? this.draftText : this.text) || '').trim().length === 0;
  }

  private isShowingEmptyHint(): boolean {
    return !this.isLoading && !this.userEdited && this.isTextEmpty();
  }

  private bubbleBackgroundColor(): ResourceColor {
    if (!this.isLoading && this.isTextEmpty()) {
      return this.themeState.colors.buttonColorHangupDefault;
    }
    return this.themeState.colors.bgColorBubbleOwn;
  }

}