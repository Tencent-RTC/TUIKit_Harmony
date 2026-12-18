import { ContactInfo, ContactStore, RoomUser } from '@tencentcloud/atomicxcore'
import { curves, window } from '@kit.ArkUI'
import { RoomKitContact } from '../../../core/RoomKitManager'
import { RoomKitManagerImpl } from '../../../core/impl/RoomKitManagerImpl'
import { RoomAvatar } from '../../../base/avatar/RoomAvatar'
import { RoomToast } from '../../../base/toast/RoomToast'
import { RoomResources } from '../../../base/util/RoomResources'

class RoomUserPickerListParams {
  users: RoomUser[] = []
  emptyText: string = ''
}

@Component
export struct RoomUserPicker {
  @Prop @Watch('sync') visible: boolean = false
  @Prop initialAttendees: RoomUser[] = []
  onConfirm: (attendees: RoomUser[]) => void = () => {}
  onDismiss: () => void = () => {}
  @State private selected: RoomUser[] = []
  @State private contacts: RoomUser[] = []
  @State private query: string = ''
  @State private selectedPage: boolean = false
  @State private pressedUserID: string = ''
  @State private sheetHeight: number = 600

  aboutToAppear(): void {
    window.getLastWindow(getContext()).then((target: window.Window) => {
      this.sheetHeight = px2vp(target.getWindowProperties().windowRect.height) * 0.84
    }).catch(() => {})
  }

  private sync(): void {
    if (!this.visible) { return }
    this.selected = [...this.initialAttendees]
    this.query = ''
    this.selectedPage = false
    const providedContacts = RoomKitManagerImpl.instance?.contactList
    if (providedContacts !== undefined) {
      this.contacts = providedContacts.map((contact: RoomKitContact) => this.providedContact(contact))
    } else {
      this.observeFriendContacts()
    }
  }

  private observeFriendContacts(): void {
    this.contacts = ContactStore.shared.state.friendList.map((info: ContactInfo) => this.contactUser(info))
    ContactStore.shared.loadFriends({
      onSuccess: () => {
        this.contacts = ContactStore.shared.state.friendList.map((info: ContactInfo) => this.contactUser(info))
      },
      onFailure: (code: number, desc: string) => RoomToast.show(desc.length > 0 ? desc : `Contact error ${code}`),
    })
  }

  private providedContact(contact: RoomKitContact): RoomUser {
    const userName = contact.userName ?? ''
    return new RoomUser(contact.userID, userName.length > 0 ? userName : contact.userID, contact.avatarUrl ?? '')
  }

  private contactUser(info: ContactInfo): RoomUser {
    const remark = info.friendRemark ?? ''
    const nickname = info.nickname ?? ''
    return new RoomUser(info.userID, remark.length > 0 ? remark : nickname.length > 0 ? nickname : info.userID, info.avatarURL ?? '')
  }

  private visibleContacts(): RoomUser[] {
    const source = this.selectedPage ? this.selected : this.contacts
    const keyword = this.query.trim().toLowerCase()
    return source.filter((user: RoomUser) => keyword.length === 0 || user.userName.toLowerCase().includes(keyword))
  }

  private isSelected(user: RoomUser): boolean {
    return this.selected.some((item: RoomUser) => item.userID === user.userID)
  }

  private toggle(user: RoomUser): void {
    const next = [...this.selected]
    const index = next.findIndex((item: RoomUser) => item.userID === user.userID)
    if (index >= 0) { next.splice(index, 1) } else if (!this.selectedPage) { next.push(user) }
    this.selected = next
    if (this.selectedPage && next.length === 0) { this.selectedPage = false }
  }

  private handleBack(): void {
    if (this.selectedPage) { this.selectedPage = false } else { this.onDismiss() }
  }

  private handleConfirm(): void {
    if (this.selectedPage) { this.selectedPage = false; return }
    this.onConfirm([...this.selected])
    this.onDismiss()
  }

  private handlePress(userID: string, type: TouchType): void {
    if (type === TouchType.Down) {
      this.pressedUserID = userID
    } else if (type === TouchType.Up || type === TouchType.Cancel) {
      this.pressedUserID = ''
    }
  }

  private mainEmptyText(): string {
    return RoomResources.string(this.query.trim().length > 0 ? 'roomkit_user_picker_search_empty' : 'roomkit_user_picker_no_contacts')
  }

  private selectedCountText(): string {
    return RoomResources.string('roomkit_user_picker_selected_count').replace('%1$s', this.selected.length.toString())
  }

  private confirmText(): string {
    return this.selected.length === 0 ? RoomResources.string('roomkit_common_confirm')
      : RoomResources.string('roomkit_user_picker_confirm_with_count').replace('%1$s', this.selected.length.toString())
  }

  @Builder
  private check(user: RoomUser) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.isSelected(user)) {
        Image($r('app.media.roomkit_icon_check_on_accent')).width(12).height(12)
      }
    }
    .width(20).height(20).borderRadius(10)
    .backgroundColor(this.isSelected(user) ? $r('app.color.roomkit_accent') : Color.Transparent)
    .border({ width: this.isSelected(user) ? 0 : 1.5, color: $r('app.color.roomkit_separator') })
  }

  @Builder
  private contactRow(user: RoomUser, index: number) {
    Row({ space: 10 }) {
      RoomAvatar({ text: user.userName, url: user.avatarURL, avatarSize: 32 })
      Text(user.userName).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.roomkit_fg_primary'))
      if (this.selectedPage) {
        Text(RoomResources.string('roomkit_user_picker_remove')).fontSize(11).fontColor($r('app.color.roomkit_fg_primary'))
          .height(28).padding({ left: 12, right: 12 }).borderRadius(14).backgroundColor($r('app.color.roomkit_bg_hover'))
      } else {
        this.check(user)
      }
    }
    .width('100%').padding({ top: 8, bottom: 8, left: 16, right: 16 }).margin({ top: index === 0 ? 0 : 2 })
    .backgroundColor(this.pressedUserID === user.userID ? $r('app.color.roomkit_bg_hover') : Color.Transparent)
    .onTouch((event: TouchEvent) => this.handlePress(user.userID, event.type))
    .onClick(() => this.toggle(user))
  }

  @Builder
  private mainHead() {
    Stack({ alignContent: Alignment.Center }) {
      Text(RoomResources.string('roomkit_user_picker_pick_contacts')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontSize(15).fontWeight(600).fontColor($r('app.color.roomkit_fg_primary')).textAlign(TextAlign.Center)
        .padding({ left: 96, right: 96 })
      Row() {
        Text(RoomResources.string('roomkit_common_cancel'))
          .fontSize(13).fontColor($r('app.color.roomkit_fg_secondary')).height(30).padding({ left: 8, right: 8 })
          .onClick(() => this.handleBack())
        Blank()
        Text(this.confirmText())
          .fontSize(13).fontWeight(600).fontColor($r('app.color.roomkit_accent')).height(30).padding({ left: 8, right: 8 })
          .onClick(() => this.handleConfirm())
      }
      .width('100%').padding({ left: 8, right: 8 })
    }
    .width('100%').height(44)
  }

  @Builder
  private reviewHead() {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.selectedCountText()).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontSize(15).fontWeight(600).fontColor($r('app.color.roomkit_fg_primary')).textAlign(TextAlign.Center)
        .padding({ left: 96, right: 96 })
      Row() {
        Row({ space: 2 }) {
          Image($r('app.media.roomkit_icon_back_small')).width(16).height(16).fillColor($r('app.color.roomkit_fg_secondary'))
          Text(RoomResources.string('roomkit_common_back')).fontSize(13).fontColor($r('app.color.roomkit_fg_secondary'))
        }
        .height(44).padding({ left: 12 }).onClick(() => this.handleBack())
      }
      .width('100%').padding({ left: 4 })
    }
    .width('100%').height(44)
  }

  @Builder
  private contactList($$: RoomUserPickerListParams) {
    Stack({ alignContent: Alignment.Top }) {
      List() {
        ForEach($$.users, (user: RoomUser, index: number) => {
          ListItem() { this.contactRow(user, index) }
        }, (user: RoomUser) => user.userID)
      }
      .width('100%').height('100%').padding({ top: 4, bottom: 8 }).scrollBar(BarState.Off).divider({ strokeWidth: 0 })
      if ($$.users.length === 0) {
        Column() {
          Text($$.emptyText).fontSize(13).fontColor($r('app.color.roomkit_fg_tertiary'))
        }
        .width('100%').height(160).justifyContent(FlexAlign.Center)
      }
    }
    .width('100%').layoutWeight(1)
  }

  @Builder
  private mainPane() {
    Column() {
      this.mainHead()

      Row({ space: 6 }) {
        Image($r('app.media.roomkit_icon_search_tertiary')).width(14).height(14)
        TextInput({ text: this.query, placeholder: RoomResources.string('roomkit_participants_search_placeholder') })
          .layoutWeight(1).height(36).padding(0).backgroundColor(Color.Transparent)
          .fontSize(13).fontColor($r('app.color.roomkit_fg_primary')).placeholderColor($r('app.color.roomkit_fg_tertiary'))
          .placeholderFont({ size: 13 })
          .onChange((value: string) => this.query = value)
      }
      .height(36).margin({ left: 16, right: 16, bottom: 4 }).padding({ left: 12, right: 12 })
      .borderRadius(18).backgroundColor($r('app.color.roomkit_bg_surface')).border({ width: 1, color: $r('app.color.roomkit_border') })

      if (this.selected.length > 0) {
        Row({ space: 10 }) {
          Text(this.selectedCountText()).fontSize(13).fontColor($r('app.color.roomkit_fg_secondary'))
          Scroll() {
            Row({ space: 6 }) {
              ForEach(this.selected, (user: RoomUser) => {
                RoomAvatar({ text: user.userName, url: user.avatarURL, avatarSize: 28 })
              }, (user: RoomUser) => user.userID)
            }
          }
          .layoutWeight(1).height(28).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start)
          Image($r('app.media.roomkit_icon_chevron_right_tertiary')).width(16).height(16)
        }
        .height(52).margin({ left: 16, right: 16 }).onClick(() => this.selectedPage = true)
        Column().height(1).width('calc(100% - 32vp)').backgroundColor($r('app.color.roomkit_border')).margin({ left: 16, right: 16 })
      }

      this.contactList({ users: this.visibleContacts(), emptyText: this.mainEmptyText() })
    }
    .width('100%').height('100%')
  }

  @Builder
  private content() {
    Column() {
      Row() {
        Column().width(36).height(4).borderRadius(2).backgroundColor($r('app.color.roomkit_border_strong'))
      }
      .width('100%').height(12).justifyContent(FlexAlign.Center).padding({ top: 8 })

      Stack() {
        this.mainPane()
        if (this.selectedPage) {
          Column() {
            this.reviewHead()
            this.contactList({ users: this.selected, emptyText: '' })
          }
          .width('100%').height('100%').backgroundColor($r('app.color.roomkit_bg_surface'))
          .transition(TransitionEffect.translate({ x: '100%' }).combine(TransitionEffect.OPACITY)
            .animation({ duration: 280, curve: curves.cubicBezierCurve(0.16, 1, 0.3, 1) }))
        }
      }
      .width('100%').layoutWeight(1)
    }
    .width('100%').height(this.sheetHeight).backgroundColor($r('app.color.roomkit_bg_surface')).borderRadius({ topLeft: 16, topRight: 16 })
  }

  build() {
    Column()
      .bindSheet(this.visible, this.content(), {
        height: SheetSize.FIT_CONTENT,
        dragBar: false,
        showClose: false,
        onDisappear: () => this.onDismiss(),
      })
  }
}
