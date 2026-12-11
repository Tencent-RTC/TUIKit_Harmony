import { AITranscriberStore, SourceLanguage, TranscriberState, TranscriptionConfig } from '@tencentcloud/atomicxcore'
import { RoomResources } from '../../../base/util/RoomResources'
import { RoomToast } from '../../../base/toast/RoomToast'

@Component
export struct TranscriptSettingsView {
  @Prop roomID: string = ''
  @State private transcriberState?: TranscriberState = undefined

  aboutToAppear(): void {
    this.transcriberState = AITranscriberStore.create(this.roomID).transcriberState as TranscriberState
  }

  build() {
    if (this.transcriberState !== undefined) {
      TranscriptSettingsContent({
        roomID: this.roomID,
        transcriberState: this.transcriberState as TranscriberState,
      })
    }
  }
}

@Component
struct TranscriptSettingsContent {
  @Prop roomID: string = ''
  @ObjectLink transcriberState: TranscriberState
  @State private isLanguagePage: boolean = false
  private readonly languages: SourceLanguage[] = [
    SourceLanguage.CHINESE,
    SourceLanguage.ENGLISH,
    SourceLanguage.JAPANESE,
    SourceLanguage.KOREAN,
  ]

  private languageLabel(language: SourceLanguage): string {
    switch (language) {
      case SourceLanguage.CHINESE: return RoomResources.string('roomkit_caption_language_zh')
      case SourceLanguage.JAPANESE: return RoomResources.string('roomkit_caption_language_ja')
      case SourceLanguage.KOREAN: return RoomResources.string('roomkit_caption_language_ko')
      default: return RoomResources.string('roomkit_caption_language_en')
    }
  }

  private updateSourceLanguage(language: SourceLanguage): void {
    AITranscriberStore.create(this.roomID).updateTranscription(
      language,
      this.transcriberState.transcriptionConfig,
    ).then(() => {
      this.isLanguagePage = false
    }).catch((error: Error) => RoomToast.show(error.message))
  }

  private updateTranslationEnabled(enabled: boolean): void {
    const config = new TranscriptionConfig(enabled)
    AITranscriberStore.create(this.roomID).updateTranscription(
      this.transcriberState.selfLanguage,
      config,
    ).catch((error: Error) => RoomToast.show(error.message))
  }

  @Builder
  private settingsRow(title: string, isSourceRow: boolean) {
    Row() {
      Text(title)
        .fontSize(13)
        .fontColor($r('app.color.roomkit_fg_primary'))
        .layoutWeight(1)
      if (isSourceRow) {
        Text(this.languageLabel(this.transcriberState.selfLanguage))
          .fontSize(13)
          .fontColor($r('app.color.roomkit_fg_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Image(RoomResources.image('roomkit_icon_chevron_right_tertiary'))
          .width(16)
          .height(16)
          .margin({ left: 2 })
      } else {
        Toggle({ type: ToggleType.Switch, isOn: this.transcriberState.transcriptionConfig.enableTranslation })
          .selectedColor($r('app.color.roomkit_accent'))
          .onChange((enabled: boolean) => this.updateTranslationEnabled(enabled))
      }
    }
    .width('100%')
    .height(48)
    .padding({ left: 2, right: 2 })
    .onClick(() => {
      if (isSourceRow) {
        this.isLanguagePage = true
      }
    })
  }

  build() {
    Column() {
      Text(RoomResources.string('roomkit_caption_settings_native'))
        .width('100%')
        .height(36)
        .padding({ left: 16, right: 16, top: 4, bottom: 10 })
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.roomkit_fg_primary'))
      if (!this.isLanguagePage) {
        Column() {
          this.settingsRow(RoomResources.string('roomkit_caption_source_language'), true)
          Divider().height(1).color($r('app.color.roomkit_border'))
          this.settingsRow(RoomResources.string('roomkit_caption_bilingual'), false)
        }
        .width('100%')
        .padding({ left: 14, right: 14, bottom: 10 })
      } else {
        Column() {
          Row({ space: 6 }) {
            Image(RoomResources.image('roomkit_icon_back_primary'))
              .width(13)
              .height(13)
            Text(RoomResources.string('roomkit_caption_source_language'))
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.roomkit_fg_primary'))
          }
          .width('100%')
          .height(36)
          .padding({ left: 2, right: 2 })
          .onClick(() => this.isLanguagePage = false)
          Divider()
            .height(1)
            .color($r('app.color.roomkit_border'))
            .margin({ top: 2 })
          ForEach(this.languages, (language: SourceLanguage) => {
            Row() {
              Text(this.languageLabel(language))
                .fontSize(13)
                .fontWeight(language === this.transcriberState.selfLanguage ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(language === this.transcriberState.selfLanguage ?
                  $r('app.color.roomkit_accent') : $r('app.color.roomkit_fg_primary'))
                .layoutWeight(1)
              if (language === this.transcriberState.selfLanguage) {
                Image(RoomResources.image('roomkit_icon_check_accent'))
                  .width(16)
                  .height(16)
              }
            }
            .width('100%')
            .height(40)
            .padding({ left: 2, right: 2 })
            .onClick(() => this.updateSourceLanguage(language))
          }, (language: SourceLanguage) => language)
        }
        .width('100%')
        .padding({ left: 14, right: 14, bottom: 10 })
      }
    }
    .width('100%')
    .backgroundColor($r('app.color.roomkit_bg_surface'))
  }
}
