import { RoomResources } from '../util/RoomResources'

@Builder
function roomPageHeaderEmptySlot() {}

@Component
export struct RoomNavigationBar {
  @Prop title: string = ''
  onBack?: () => void
  @BuilderParam rightSlot: () => void = roomPageHeaderEmptySlot
  @StorageProp('tuilivekit.safeArea.top') private safeTop: number = 0

  build() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Text(this.title)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(17)
          .fontWeight(600)
          .fontColor($r('app.color.roomkit_fg_primary'))
          .padding({ left: 72, right: 72 })
        Row() {
          Button() {
            Image($r('app.media.roomkit_icon_back_primary')).width(22).height(22)
          }
          .width(40)
          .height(40)
          .padding(9)
          .borderRadius(20)
          .backgroundColor(Color.Transparent)
          .accessibilityText(RoomResources.string('roomkit_common_back'))
          .onClick(() => this.onBack?.())
        }
        .width('100%')
        .padding({ left: 8 })
        Row() {
          this.rightSlot()
        }
        .width('100%')
        .padding({ right: 16 })
        .justifyContent(FlexAlign.End)
        .hitTestBehavior(HitTestMode.Transparent)
      }
      .width('100%')
      .height(52)
    }
    .width('100%')
    .padding({ top: this.safeTop })
    .backgroundColor($r('app.color.roomkit_bg_surface'))
  }
}
