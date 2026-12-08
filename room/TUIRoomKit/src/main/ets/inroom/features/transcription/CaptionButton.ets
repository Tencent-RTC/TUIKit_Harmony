import { AITranscriberStore, SourceLanguage, TranscriberState } from '@tencentcloud/atomicxcore'
import { RoomResources } from '../../../base/util/RoomResources'
import { RoomToast } from '../../../base/toast/RoomToast'

@Component
export struct CaptionButton {
  @Prop roomID: string = ''
  @Prop showsTitle: boolean = false
  @State private transcriberState?: TranscriberState = undefined
  onRequestDismiss?: () => void
  onShowActions?: () => void

  aboutToAppear(): void {
    this.transcriberState = AITranscriberStore.create(this.roomID).transcriberState as TranscriberState
  }

  private isRunning(): boolean {
    return this.transcriberState?.isTranscriptionRunning ?? false
  }

  private handleClick(): void {
    this.onRequestDismiss?.()
    if (this.isRunning()) {
      this.onShowActions?.()
      return
    }
    const store = AITranscriberStore.create(this.roomID)
    store.startTranscription(
      this.transcriberState?.selfLanguage ?? SourceLanguage.ENGLISH,
      this.transcriberState?.transcriptionConfig,
    ).catch((error: Error) => RoomToast.show(error.message))
  }

  build() {
    Column({ space: this.showsTitle ? 7 : 0 }) {
      Stack() {
        Image(RoomResources.image('roomkit_icon_caption'))
          .width(this.showsTitle ? 21 : 20)
          .height(this.showsTitle ? 21 : 20)
          .fillColor(this.isRunning() ? $r('app.color.roomkit_accent') : $r('app.color.roomkit_fg_secondary'))
      }
      .width(this.showsTitle ? 46 : 44)
      .height(this.showsTitle ? 46 : 44)
      .borderRadius(this.showsTitle ? 23 : 22)
      .backgroundColor($r('app.color.roomkit_bg_hover'))
      if (this.showsTitle) {
        Text(RoomResources.string('roomkit_caption_entry'))
          .fontSize(11)
          .fontColor($r('app.color.roomkit_fg_secondary'))
          .textAlign(TextAlign.Center)
          .width('100%')
      }
    }
    .justifyContent(FlexAlign.Center)
    .onClick(() => this.handleClick())
  }
}
