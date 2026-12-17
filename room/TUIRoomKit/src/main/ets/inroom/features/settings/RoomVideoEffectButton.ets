import { RoomResources } from '../../../base/util/RoomResources'

@Component
export struct RoomVideoEffectButton {
  @Prop showsTitle: boolean = false
  onRequestDismiss?: () => void
  onShowPage?: () => void
  @State private isPressed: boolean = false

  private handleTap(): void {
    this.onRequestDismiss?.()
    this.onShowPage?.()
  }

  build() {
    Column({ space: this.showsTitle ? 7 : 0 }) {
      Stack() {
        Image(RoomResources.image('roomkit_icon_virtual_bg'))
          .width(this.showsTitle ? 21 : 20)
          .height(this.showsTitle ? 21 : 20)
      }
      .width(this.showsTitle ? 46 : 44)
      .height(this.showsTitle ? 46 : 44)
      .borderRadius(this.showsTitle ? 23 : 22)
      .backgroundColor($r('app.color.roomkit_bg_hover'))
      if (this.showsTitle) {
        Text(RoomResources.string('roomkit_settings_video_effect_title'))
          .fontSize(11)
          .fontColor($r('app.color.roomkit_fg_secondary'))
          .textAlign(TextAlign.Center)
          .width('100%')
      }
    }
    .scale({ x: this.isPressed ? 0.92 : 1, y: this.isPressed ? 0.92 : 1 })
    .onTouch((event: TouchEvent) => {
      this.isPressed = event.type === TouchType.Down
    })
    .onClick(() => this.handleTap())
  }
}
