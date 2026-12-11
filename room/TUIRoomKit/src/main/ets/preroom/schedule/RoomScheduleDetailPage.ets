import { pasteboard } from '@kit.BasicServicesKit'
import { LoginStore, RoomInfo, RoomListener, RoomStatus, RoomStore, RoomUser } from '@tencentcloud/atomicxcore'
import { RoomAvatar } from '../../base/avatar/RoomAvatar'
import { RoomSelectedUserListView } from '../../inroom/features/userpicker/RoomSelectedUserListView'
import { RoomToast } from '../../base/toast/RoomToast'
import { RoomNavigationBar } from '../../base/theme/RoomNavigationBar'
import { RoomResources } from '../../base/util/RoomResources'
import { RoomScheduleUtil } from './RoomScheduleUtil'

@Component
export struct RoomScheduleDetailPage {
  @Prop @Watch('onActiveChanged') active: boolean = true
  @Prop roomID: string = ''
  onBack: () => void = () => {}
  onEdit: (roomID: string) => void = () => {}
  onEnter: (roomID: string) => void = () => {}
  onCancelled: () => void = () => {}
  @State private roomInfo: RoomInfo = new RoomInfo()
  @State private hasRoomInfo: boolean = false
  @State private attendees: RoomUser[] = []
  @State private menuVisible: boolean = false
  @State private memberListVisible: boolean = false
  @State private isCancelling: boolean = false
  @State private copyFeedback: string = ''
  @State private pressedMenuAction: string = ''
  @StorageProp('tuilivekit.safeArea.top') private safeTop: number = 0
  @StorageProp('tuilivekit.safeArea.bottom') private safeBottom: number = 0
  private generation: number = 0
  private loading: boolean = false
  private listener: RoomListener = new RoomListener()
  private feedbackTimer: number = -1
  private cancelTimer: number = -1

  aboutToAppear(): void {
    this.listener.onScheduledRoomCancelled = (info: RoomInfo) => this.handleRemoved(info)
    this.listener.onRemovedFromScheduledRoom = (info: RoomInfo) => this.handleRemoved(info)
    RoomStore.shared().addRoomListener(this.listener)
    if (this.active) { this.load() }
  }

  aboutToDisappear(): void {
    this.generation++
    RoomStore.shared().removeRoomListener(this.listener)
    if (this.feedbackTimer >= 0) { clearTimeout(this.feedbackTimer) }
    if (this.cancelTimer >= 0) { clearTimeout(this.cancelTimer) }
  }

  private onActiveChanged(): void { if (this.active && !this.isCancelling) { this.load() } }

  private handleRemoved(info: RoomInfo): void {
    if (info.roomID !== this.roomID || this.isCancelling) { return }
    RoomToast.show(RoomResources.string('roomkit_schedule_meeting_cancelled'))
    this.onCancelled()
  }

  private load(): void {
    if (this.roomID.length === 0 || this.loading) { return }
    this.loading = true
    const request = ++this.generation
    RoomStore.shared().getRoomInfo(this.roomID).then((info: RoomInfo) => {
      if (request !== this.generation) { return }
      this.loading = false
      if (!this.active) { return }
      this.roomInfo = info
      this.hasRoomInfo = true
      this.attendees = info.scheduleAttendees
      this.loadAttendees(request)
    }).catch((error: Error) => {
      if (request !== this.generation) { return }
      this.loading = false
      RoomToast.show(error.message)
    })
  }

  private loadAttendees(request: number): void {
    const allAttendees: RoomUser[] = []
    const cursors = new Set<string>()
    const loadPage = (cursor: string | undefined): void => {
      RoomStore.shared().getScheduledAttendees(this.roomID, cursor).then((result) => {
        if (request !== this.generation || !this.active || this.isCancelling) { return }
        allAttendees.push(...result.data)
        if (result.cursor.length > 0 && !cursors.has(result.cursor)) {
          cursors.add(result.cursor)
          loadPage(result.cursor)
          return
        }
        const seen = new Set<string>()
        this.attendees = allAttendees.filter((user: RoomUser) => {
          if (seen.has(user.userID)) { return false }
          seen.add(user.userID)
          return true
        })
      }).catch((error: Error) => {
        if (request === this.generation) { RoomToast.show(error.message) }
      })
    }
    loadPage(undefined)
  }

  private allMembers(): RoomUser[] {
    return ([this.roomInfo.roomOwner] as RoomUser[]).concat(this.attendees.filter((user: RoomUser) => user.userID !== this.roomInfo.roomOwner.userID))
  }

  private canManage(): boolean {
    return this.hasRoomInfo && this.roomInfo.roomOwner.userID === LoginStore.shared().state.loginUserInfo?.userID &&
      this.roomInfo.roomStatus === RoomStatus.scheduled
  }

  @Builder
  private titleLabel(title: string) {
    Text(title).width(88).fontSize(15).fontColor($r('app.color.roomkit_fg_primary'))
  }

  @Builder
  private valueRow(title: string, valueProvider: () => string) {
    Row({ space: 16 }) {
      this.titleLabel(title)
      Text(valueProvider()).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.End)
        .fontSize(15).fontColor($r('app.color.roomkit_fg_secondary'))
    }
    .width('100%').height(56)
  }

  @Builder
  private hostRow() {
    Row({ space: 16 }) {
      this.titleLabel(RoomResources.string('roomkit_common_host'))
      Row({ space: 4 }) {
        RoomAvatar({ text: this.roomInfo.roomOwner.userName, url: this.roomInfo.roomOwner.avatarURL, avatarSize: 24 })
        Text(this.roomInfo.roomOwner.userName).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(15).fontColor($r('app.color.roomkit_fg_secondary'))
      }
      .layoutWeight(1).justifyContent(FlexAlign.End)
    }
    .width('100%').height(56)
  }

  @Builder
  private membersRow() {
    Row() {
      this.titleLabel(RoomResources.string('roomkit_common_participants'))
      Row({ space: 4 }) {
        Row() {
          ForEach(this.allMembers().slice(0, 3), (user: RoomUser, index: number) => {
            RoomAvatar({ text: user.userName, url: user.avatarURL, avatarSize: 24 }).margin({ left: index === 0 ? 0 : -6 })
          }, (user: RoomUser) => user.userID)
        }
        Text(RoomResources.string(this.allMembers().length > 3 ? 'roomkit_schedule_members_more' : 'roomkit_schedule_members_count')
          .replace('%1$s', this.allMembers().length.toString()))
          .fontSize(15).fontColor($r('app.color.roomkit_fg_secondary'))
      }
      .layoutWeight(1).justifyContent(FlexAlign.End).margin({ left: 16 })
      Image($r('app.media.roomkit_icon_chevron_right_tertiary')).width(16).height(16).margin({ left: 4 })
    }
    .width('100%').height(56).onClick(() => this.memberListVisible = true)
  }

  @Builder
  private copyRow(title: string, valueProvider: () => string, feedbackKey: string) {
    Row({ space: 16 }) {
      this.titleLabel(title)
      Row({ space: 4 }) {
        Text(valueProvider()).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.End)
          .fontSize(15).fontColor($r('app.color.roomkit_fg_secondary'))
        Stack({ alignContent: Alignment.Center }) {
          if (this.copyFeedback === feedbackKey) {
            Image($r('app.media.roomkit_icon_check_success')).width(16).height(16)
              .fillColor($r('app.color.roomkit_copy_success_fg'))
          } else {
            Image($r('app.media.roomkit_icon_copy')).width(16).height(16).fillColor($r('app.color.roomkit_fg_tertiary'))
          }
        }
        .width(24).height(24).borderRadius(6)
        .backgroundColor(this.copyFeedback === feedbackKey ? $r('app.color.roomkit_success_soft') : Color.Transparent)
        .onClick(() => this.copyField(valueProvider(), feedbackKey))
      }
      .layoutWeight(1)
    }
    .width('100%').height(56)
  }

  private copyField(value: string, feedbackKey: string): void {
    if (value.length === 0) { return }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value)
      pasteboard.getSystemPasteboard().setDataSync(data)
      this.copyFeedback = feedbackKey
      if (this.feedbackTimer >= 0) { clearTimeout(this.feedbackTimer) }
      this.feedbackTimer = setTimeout(() => this.copyFeedback = '', 1800)
    } catch (error) {
      RoomToast.show(RoomResources.string('roomkit_schedule_copy_failed'))
    }
  }

  private copyInvitation(): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, RoomScheduleUtil.invitationText(this.roomInfo, this.roomID))
      pasteboard.getSystemPasteboard().setDataSync(data)
      RoomToast.show(RoomResources.string('roomkit_pre_room_invite_copied'))
    } catch (error) {
      RoomToast.show(RoomResources.string('roomkit_schedule_copy_failed'))
    }
  }

  private cancelRoom(): void {
    if (this.isCancelling) { return }
    this.menuVisible = false
    this.isCancelling = true
    const request = ++this.generation
    RoomStore.shared().cancelScheduledRoom(this.roomID).then(() => {
      if (request !== this.generation) { return }
      RoomToast.show(RoomResources.string('roomkit_schedule_meeting_cancelled'))
      this.cancelTimer = setTimeout(() => {
        if (request === this.generation) { this.onCancelled() }
      }, 500)
    }).catch((error: Error) => {
      if (request !== this.generation) { return }
      this.isCancelling = false
      RoomToast.show(error.message)
    })
  }

  private handleBack(): void {
    if (!this.isCancelling) { this.onBack() }
  }

  @Builder
  private moreSlot() {
    Button() {
      Image($r('app.media.roomkit_icon_more_secondary')).width(20).height(20)
    }
    .width(32).height(32).borderRadius(8).backgroundColor(Color.Transparent)
    .accessibilityText(RoomResources.string('roomkit_calendar_more'))
    .onClick(() => this.menuVisible = true)
  }

  @Builder
  private header() {
    if (this.canManage()) {
      RoomNavigationBar({ title: RoomResources.string('roomkit_schedule_share_title_detail'), onBack: () => this.handleBack(),
        rightSlot: () => { this.moreSlot() } })
    } else {
      RoomNavigationBar({ title: RoomResources.string('roomkit_schedule_share_title_detail'), onBack: () => this.handleBack() })
    }
  }

  @Builder
  private menuButton(actionKey: string, title: string, icon: Resource, danger: boolean, action: () => void) {
    Row({ space: 10 }) {
      Image(icon).width(20).height(20)
      Text(title).maxLines(1).fontSize(15).fontColor(danger ? $r('app.color.roomkit_danger') : $r('app.color.roomkit_fg_primary'))
    }
    .width('100%').height(44).padding({ left: 12, right: 16 }).borderRadius(12)
    .backgroundColor(this.pressedMenuAction === actionKey ? $r('app.color.roomkit_bg_hover') : Color.Transparent)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedMenuAction = actionKey
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedMenuAction = ''
      }
    })
    .onClick(action)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.header()

        Scroll() {
          if (this.hasRoomInfo) {
            Column({ space: 12 }) {
              Column() {
                this.valueRow(RoomResources.string('roomkit_pre_room_meeting_name'), () => this.roomInfo.roomName)
                this.hostRow()
                this.valueRow(RoomResources.string('roomkit_schedule_start_time'), () => RoomScheduleUtil.formatDateTime(this.roomInfo.scheduledStartTime * 1000))
                this.valueRow(RoomResources.string('roomkit_schedule_duration'), () => RoomScheduleUtil.formatDuration(this.roomInfo.scheduledEndTime - this.roomInfo.scheduledStartTime >= 0
                  ? (this.roomInfo.scheduledEndTime - this.roomInfo.scheduledStartTime) / 60 : 0))
                this.valueRow(RoomResources.string('roomkit_schedule_timezone'), () => RoomScheduleUtil.formatTimeZone(
                  RoomScheduleUtil.currentTimeZoneValue(this.roomInfo.scheduledStartTime * 1000)))
                if (this.allMembers().length > 1) { this.membersRow() }
              }
              .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 4 }).borderRadius(12).backgroundColor($r('app.color.roomkit_bg_surface'))
              Column() {
                this.copyRow(RoomResources.string('roomkit_invitation_room_id'), () => RoomScheduleUtil.formatRoomID(this.roomInfo.roomID), 'roomID')
                if ((this.roomInfo.password ?? '').length > 0) {
                  this.copyRow(RoomResources.string('roomkit_schedule_password'), () => this.roomInfo.password ?? '', 'password')
                }
              }
              .width('100%').padding({ left: 16, right: 16, top: 4, bottom: 4 }).borderRadius(12).backgroundColor($r('app.color.roomkit_bg_surface'))
            }
            .width('100%').padding({ left: 16, right: 16, top: 12, bottom: 16 })
          }
        }
        .layoutWeight(1).scrollBar(BarState.Off).align(Alignment.Top)

        Row({ space: 12 }) {
          Button(RoomResources.string('roomkit_pre_room_copy_invite')).layoutWeight(1).height(48).fontSize(15).fontWeight(FontWeight.Normal)
            .fontColor($r('app.color.roomkit_fg_primary')).backgroundColor($r('app.color.roomkit_bg_surface')).borderRadius(12)
            .enabled(this.hasRoomInfo && !this.isCancelling).onClick(() => this.copyInvitation())
          Button(RoomResources.string('roomkit_calendar_enter')).layoutWeight(1).height(48).fontSize(15).fontWeight(FontWeight.Normal)
            .fontColor($r('app.color.roomkit_fg_on_accent')).backgroundColor($r('app.color.roomkit_accent')).borderRadius(12)
            .enabled(this.hasRoomInfo && !this.isCancelling).onClick(() => this.onEnter(this.roomID))
        }
        .width('100%').padding({ left: 16, right: 16, top: 8, bottom: this.safeBottom + 20 })
      }
      .width('100%').height('100%').backgroundColor($r('app.color.roomkit_bg_canvas'))

      RoomSelectedUserListView({ visible: this.memberListVisible, members: this.allMembers(), hostID: this.roomInfo.roomOwner.userID,
        onDismiss: () => this.memberListVisible = false })

      if (this.menuVisible) {
        Column().width('100%').height('100%').backgroundColor(Color.Transparent).onClick(() => this.menuVisible = false)
        Row() {
          Column({ space: 2 }) {
            this.menuButton('edit', RoomResources.string('roomkit_pre_room_edit_meeting'), $r('app.media.roomkit_icon_edit_meeting'), false, () => {
              this.menuVisible = false
              this.onEdit(this.roomID)
            })
            this.menuButton('cancel', RoomResources.string('roomkit_pre_room_cancel_meeting'), $r('app.media.roomkit_icon_calendar_cancel'), true,
              () => this.cancelRoom())
          }
          .width(136).padding(6).borderRadius(14)
          .backgroundColor($r('app.color.roomkit_bg_popover_solid'))
          .border({ width: 1, color: $r('app.color.roomkit_border_strong') })
          .shadow({ radius: 12, color: $r('app.color.roomkit_shadow_lg'), offsetY: 8 })
        }
        .width('100%').justifyContent(FlexAlign.End).padding({ right: 16 }).margin({ top: this.safeTop + 46 })
      }
    }
    .width('100%').height('100%')
  }
}
