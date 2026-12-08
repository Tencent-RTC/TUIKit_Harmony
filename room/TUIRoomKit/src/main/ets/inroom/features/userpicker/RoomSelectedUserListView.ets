import { RoomUser } from '@tencentcloud/atomicxcore'
import { RoomAvatar } from '../../../base/avatar/RoomAvatar'
import { RoomPopup, RoomPopupDismissReason } from '../../../base/popup/RoomPopup'
import { RoomNavigationBar } from '../../../base/theme/RoomNavigationBar'
import { RoomResources } from '../../../base/util/RoomResources'

@Component
export struct RoomSelectedUserListView {
  @Prop @Watch('sync') visible: boolean = false
  @Prop members: RoomUser[] = []
  @Prop hostID: string = ''
  onDismiss: () => void = () => {}
  @State private query: string = ''

  private sync(): void {
    if (this.visible) { this.query = '' }
  }

  private visibleMembers(): RoomUser[] {
    const keyword = this.query.trim().toLowerCase()
    return this.members.filter((user: RoomUser) => keyword.length === 0 || user.userName.toLowerCase().includes(keyword))
  }

  @Builder
  private memberRow(user: RoomUser) {
    Row({ space: 12 }) {
      RoomAvatar({ text: user.userName, url: user.avatarURL, avatarSize: 36 })
      Text(user.userName).flexShrink(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontSize(15).fontColor($r('app.color.roomkit_fg_primary'))
      if (user.userID === this.hostID) {
        Text(RoomResources.string('roomkit_common_host')).fontSize(10).fontWeight(600).fontColor($r('app.color.roomkit_accent'))
          .height(18).flexShrink(0).padding({ left: 6, right: 6 }).borderRadius(8)
          .backgroundColor($r('app.color.roomkit_accent_soft'))
      }
      Blank()
    }
    .width('100%').constraintSize({ minHeight: 60 }).padding({ left: 16, right: 16 })
  }

  @Builder
  private content() {
    Column() {
      RoomNavigationBar({ title: RoomResources.string('roomkit_selected_user_list_title').replace('%1$s', this.members.length.toString()),
        onBack: () => this.onDismiss() })

      Row({ space: 6 }) {
        Image($r('app.media.roomkit_icon_search_tertiary')).width(14).height(14)
        TextInput({ text: this.query, placeholder: RoomResources.string('roomkit_participants_search_placeholder') })
          .layoutWeight(1).height(36).padding(0).backgroundColor(Color.Transparent)
          .fontSize(13).fontColor($r('app.color.roomkit_fg_primary')).placeholderColor($r('app.color.roomkit_fg_tertiary'))
          .placeholderFont({ size: 13 })
          .onChange((value: string) => this.query = value)
      }
      .height(36).margin({ left: 16, right: 16, top: 12 }).padding({ left: 12, right: 12 })
      .borderRadius(18).backgroundColor($r('app.color.roomkit_bg_surface'))

      if (this.visibleMembers().length === 0) {
        Text(RoomResources.string('roomkit_selected_user_list_empty')).fontSize(13).fontColor($r('app.color.roomkit_fg_tertiary'))
          .width('100%').textAlign(TextAlign.Center).padding({ top: 48, bottom: 48 }).margin({ top: 12 })
      } else {
        Scroll() {
          Column() {
            ForEach(this.visibleMembers(), (user: RoomUser) => {
              this.memberRow(user)
            }, (user: RoomUser) => user.userID)
          }
          .width('100%').padding({ top: 4, bottom: 4 })
          .backgroundColor($r('app.color.roomkit_bg_surface')).borderRadius(12).clip(true)
        }
        .width('100%').layoutWeight(1).padding({ left: 16, right: 16, top: 12, bottom: 28 }).scrollBar(BarState.Off)
      }
    }
    .width('100%').height('100%').backgroundColor($r('app.color.roomkit_bg_canvas'))
  }

  build() {
    RoomPopup({
      isPresented: this.visible,
      heightFraction: 1,
      panelBackgroundColor: $r('app.color.roomkit_bg_canvas'),
      panelBorderWidth: 0,
      showsHandleBar: false,
      closeOnMask: false,
      dragDismiss: false,
      onDismiss: (_reason: RoomPopupDismissReason) => this.onDismiss(),
    }) {
      this.content()
    }
  }
}
