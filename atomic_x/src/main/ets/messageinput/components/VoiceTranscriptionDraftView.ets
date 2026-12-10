import { ThemeState } from '../../basecomponent/Index';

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
  private controller: TextAreaController = new TextAreaController();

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
    this.draftText = '';
    this.userEdited = false;
  }

  build() {
    Column({ space: 14 }) {
      Blank()
        .layoutWeight(1)
      this.BubbleBuilder()
      Blank()
        .height(96)
      // 02-19: 72pt round actions — cancel / send original voice / send text (#285:90/96/104).
      Row() {
        this.DraftActionBuilder($rawfile('messageinput/voice/voice_draft_cancel.svg'),
          $r('app.string.cancel'), true, () => {
            this.onCancel?.();
          })

        if (this.allowSendOriginalVoice) {
          this.DraftActionBuilder($rawfile('messageinput/voice/voice_draft_send_audio.svg'),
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

      Column()
        .width('100%')
        .height(this.themeState.metrics.inputFieldMinH)
    }
    .width('100%')
    .height(this.extendToBottom ? `calc(100% + ${this.bottomInset}vp)` : '100%')
    .padding({ top: 16, bottom: this.extendToBottom ? 16 + this.bottomInset : 16 })
    .justifyContent(FlexAlign.End)
    .backgroundColor('#B3000000')
  }

  private canSendText(): boolean {
    return !this.isLoading && ((this.userEdited ? this.draftText : this.text) || '').trim().length > 0;
  }

  @Builder
  private DraftActionBuilder(icon: Resource, label: Resource, enabled: boolean, action: () => void,
    sendTextStyle: boolean = false) {
    Column({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (sendTextStyle) {
          Circle()
            .width(72)
            .height(72)
            .fill(this.themeState.colors.bgColorOperate)
        }

        if (sendTextStyle) {
          Image(icon)
            .width(72)
            .height(72)
            .objectFit(ImageFit.Contain)
            .fillColor(this.themeState.colors.buttonColorPrimaryDefault)
            .onClick(() => {
              action();
            })
        } else {
          Image(icon)
            .width(72)
            .height(72)
            .objectFit(ImageFit.Contain)
            .onClick(() => {
              action();
            })
        }
      }
      .width(72)
      .height(72)
      .opacity(sendTextStyle || enabled ? 1 : 0.5)

      Text(label)
        .fontSize(this.themeState.fonts.fontSummary.size)
        .fontColor(this.themeState.colors.textColorButton)
        .textAlign(TextAlign.Center)
        .maxLines(1)
    }
    .alignItems(HorizontalAlign.Center)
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
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .height(50)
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
              .textAlign(TextAlign.Center)
          } else {
            TextArea({
              text: this.userEdited ? this.draftText : this.text,
              placeholder: $r('app.string.voice_transcription_empty'),
              controller: this.controller
            })
              .fontSize(this.themeState.fonts.fontBody.size)
              .fontColor(this.themeState.colors.textColorPrimary)
              .placeholderColor(this.themeState.colors.textColorButton)
              .caretColor(this.themeState.colors.textColorPrimary)
              // Opaque color is rendered at 20% opacity: visible on the green/red bubble (default accent is not).
              .selectedBackgroundColor(this.themeState.colors.textColorPrimary)
              .backgroundColor(Color.Transparent)
              .width('100%')
              .maxLines(4)
              .onChange((value: string) => {
                this.draftText = value;
                this.userEdited = true;
              })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
        .constraintSize({ minHeight: this.isTextEmpty() ? 70 : 120, maxHeight: this.isTextEmpty() ? 70 : 180 })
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
    return this.themeState.isDarkTheme ? '#FF050505' : '#FF474747';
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