  import { LoginStore, RoomInfo, RoomListener, RoomStatus, RoomStore } from '@tencentcloud/atomicxcore'
import { RoomLoadingDotsView } from '../../base/theme/RoomLoadingDotsView'
import { RoomToast } from '../../base/toast/RoomToast'
import { RoomResources } from '../../base/util/RoomResources'
import { RoomDataObserver } from '../../base/util/RoomDataObserver'
import { RoomScheduleUtil } from './RoomScheduleUtil'

class RoomScheduleSection {
  date: string = ''
  timestamp: number = 0
  rooms: RoomInfo[] = []
}

class RoomScheduleListController {
  rooms: RoomInfo[] = []
  isLoading: boolean = false
  hasLoaded: boolean = false
  onChanged?: () => void
  private generation: number = 0

  refresh(): void {
    if (LoginStore.shared().state.loginUserInfo === undefined) { this.onChanged?.(); return }
    this.isLoading = true
    this.hasLoaded = false
    this.onChanged?.()
    const request = ++this.generation
    const allRooms: RoomInfo[] = []
    const cursors = new Set<string>()
    const loadPage = (cursor: string | undefined): void => {
      RoomStore.shared().getScheduledRoomList(cursor).then((result) => {
        if (request !== this.generation) { return }
        allRooms.push(...result.data)
        if (result.cursor.length > 0 && !cursors.has(result.cursor)) {
          cursors.add(result.cursor)
          loadPage(result.cursor)
          return
        }
        this.isLoading = false
        this.hasLoaded = true
        this.rooms = allRooms
        this.onChanged?.()
      }).catch((error: Error) => {
        if (request !== this.generation) { return }
        this.isLoading = false
        this.hasLoaded = true
        this.onChanged?.()
        RoomToast.show(error.message)
      })
    }
    loadPage(undefined)
  }

  clear(): void {
    this.generation++
    this.isLoading = false
    this.hasLoaded = false
    this.rooms = []
    this.onChanged?.()
  }

  detach(): void {
    this.generation++
    this.onChanged = undefined
  }
}

@Component
export struct RoomScheduleList {
  @Prop @Watch('onActiveChanged') active: boolean = true
  @Prop @Watch('onLoginChanged') loggedIn: boolean = true
  onOpenDetail: (roomID: string) => void = () => {}
  onEnterRoom: (roomID: string) => void = () => {}
  @State private rooms: RoomInfo[] = []
  @State private isLoading: boolean = false
  @State private hasLoaded: boolean = false
  @StorageProp('app.active') @Watch('onAppActiveChanged') private appActive: boolean = true
  private controller: RoomScheduleListController = new RoomScheduleListController()
  private listener: RoomListener = new RoomListener()
  private unsubscribeRooms?: () => void

  aboutToAppear(): void {
    this.listener.onAddedToScheduledRoom = () => this.refreshFromEvent()
    this.listener.onScheduledRoomCancelled = () => this.refreshFromEvent()
    this.listener.onRemovedFromScheduledRoom = () => this.refreshFromEvent()
    RoomStore.shared().addRoomListener(this.listener)
    this.unsubscribeRooms = RoomDataObserver.observe(RoomStore.shared().state.scheduledRoomList,
      () => this.refreshFromEvent())
    this.controller.onChanged = () => {
      this.rooms = this.controller.rooms
      this.isLoading = this.controller.isLoading
      this.hasLoaded = this.controller.hasLoaded
    }
    if (this.active) { this.controller.refresh() }
  }

  aboutToDisappear(): void {
    RoomStore.shared().removeRoomListener(this.listener)
    this.unsubscribeRooms?.()
    this.unsubscribeRooms = undefined
    this.controller.detach()
  }

  private refreshFromEvent(): void { if (this.active) { this.controller.refresh() } }

  private onAppActiveChanged(): void { if (this.appActive) { this.refreshFromEvent() } }

  private onActiveChanged(): void { if (this.active) { this.controller.refresh() } }

  private onLoginChanged(): void {
    if (this.loggedIn) { this.controller.refresh() } else { this.controller.clear() }
  }

  private visibleRooms(): RoomInfo[] {
    const now = Math.floor(Date.now() / 1000)
    return this.rooms.filter((info: RoomInfo) => info.roomStatus === RoomStatus.running || info.scheduledEndTime > now)
      .sort((left: RoomInfo, right: RoomInfo) => left.scheduledStartTime - right.scheduledStartTime)
  }

  private sections(): RoomScheduleSection[] {
    const result: RoomScheduleSection[] = []
    this.visibleRooms().forEach((info: RoomInfo) => {
      const date = new Date(info.scheduledStartTime * 1000).toDateString()
      let index = result.findIndex((item: RoomScheduleSection) => item.date === date)
      if (index < 0) {
        const section = new RoomScheduleSection()
        section.date = date
        section.timestamp = info.scheduledStartTime * 1000
        result.push(section)
        index = result.length - 1
      }
      result[index].rooms.push(info)
    })
    return result
  }

  private isOwner(info: RoomInfo): boolean {
    return info.roomOwner.userID === LoginStore.shared().state.loginUserInfo?.userID
  }

  @Builder
  private sectionHeader(section: RoomScheduleSection, index: number) {
    Column() {
      if (index > 0) {
        Column().height(1).width('100%').backgroundColor($r('app.color.roomkit_border'))
        Column().height(8)
      }
      Text(RoomScheduleUtil.formatDateGroup(section.timestamp))
        .width('100%').fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.roomkit_fg_tertiary'))
        .padding({ top: 10, bottom: 2 })
    }
    .width('100%').padding({ left: 16, right: 16 })
  }

  @Builder
  private metaDot() {
    Column().width(2).height(2).borderRadius(1).backgroundColor($r('app.color.roomkit_fg_tertiary')).opacity(0.55)
  }

  @Builder
  private roomRow(info: RoomInfo) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(RoomScheduleUtil.formatTime(info.scheduledStartTime))
          .fontSize(15).fontWeight(600).letterSpacing(-0.3)
          .fontColor(info.roomStatus === RoomStatus.running ? $r('app.color.roomkit_accent') : $r('app.color.roomkit_fg_primary'))
        Text(RoomResources.string(info.roomStatus === RoomStatus.running ? 'roomkit_calendar_status_live' : 'roomkit_calendar_status_soon'))
          .fontSize(11).fontWeight(info.roomStatus === RoomStatus.running ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(info.roomStatus === RoomStatus.running ? $r('app.color.roomkit_accent') : $r('app.color.roomkit_fg_tertiary'))
      }
      .width(48).alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        Text(info.roomName)
          .width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(15).fontWeight(600).letterSpacing(-0.15).fontColor($r('app.color.roomkit_fg_primary'))
        Row({ space: 6 }) {
          if (this.isOwner(info)) {
            Text(RoomResources.string('roomkit_common_host'))
              .fontSize(10).fontWeight(600).fontColor($r('app.color.roomkit_accent')).backgroundColor($r('app.color.roomkit_accent_soft'))
              .height(16).borderRadius(8).padding({ left: 5, right: 5 })
            this.metaDot()
          }
          Text(`${RoomScheduleUtil.formatTime(info.scheduledStartTime)}–${RoomScheduleUtil.formatTime(info.scheduledEndTime)}`)
            .layoutWeight(1).fontSize(11).fontColor($r('app.color.roomkit_fg_tertiary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          this.metaDot()
          Text(info.roomID).fontSize(11).fontColor($r('app.color.roomkit_fg_tertiary')).maxLines(1)
        }
        .width('100%')
      }
      .layoutWeight(1).alignItems(HorizontalAlign.Start)

      Text(RoomResources.string('roomkit_calendar_enter'))
        .fontSize(13).fontWeight(info.roomStatus === RoomStatus.running ? FontWeight.Bold : FontWeight.Medium).textAlign(TextAlign.Center)
        .fontColor(info.roomStatus === RoomStatus.running ? $r('app.color.roomkit_accent') : $r('app.color.roomkit_fg_secondary'))
        .backgroundColor(info.roomStatus === RoomStatus.running ? $r('app.color.roomkit_accent_soft') : $r('app.color.roomkit_bg_surface_2'))
        .borderRadius(15).constraintSize({ minWidth: 56 }).height(30).padding({ left: 14, right: 14 })
        .onClick(() => this.onEnterRoom(info.roomID))
    }
    .width('100%').constraintSize({ minHeight: 64 }).padding({ top: 12, bottom: 12, left: 16, right: 16 })
    .onClick(() => this.onOpenDetail(info.roomID))
  }

  @Builder
  private emptyState() {
    Column({ space: 12 }) {
      Image($r('app.media.roomkit_illustration_agenda_empty'))
        .width('78%').constraintSize({ maxWidth: 232 }).aspectRatio(2).objectFit(ImageFit.Contain)
      Text(RoomResources.string(this.loggedIn ? 'roomkit_calendar_empty_recent' : 'roomkit_calendar_login_to_view'))
        .fontSize(15).fontWeight(FontWeight.Normal).lineHeight(19.5).fontColor($r('app.color.roomkit_fg_secondary')).textAlign(TextAlign.Center)
    }
    .width('100%').height('100%').justifyContent(FlexAlign.Center).padding({ bottom: 64 })
  }

  build() {
    Stack() {
      if (this.loggedIn && (this.isLoading || !this.hasLoaded) && this.rooms.length === 0) {
        Row() { RoomLoadingDotsView() }.width('100%').height('100%').justifyContent(FlexAlign.Center)
      } else if (!this.loggedIn || this.visibleRooms().length === 0) {
        this.emptyState()
      } else {
        List() {
          ForEach(this.sections(), (section: RoomScheduleSection, index: number) => {
            ListItemGroup({ header: this.sectionHeader(section, index) }) {
              ForEach(section.rooms, (info: RoomInfo) => {
                ListItem() { this.roomRow(info) }
              }, (info: RoomInfo) => info.roomID)
            }
          }, (section: RoomScheduleSection) => section.date)
        }
        .width('100%').height('100%').padding({ bottom: 8 }).scrollBar(BarState.Off).divider({ strokeWidth: 0 })
      }
    }
    .width('100%').height('100%').backgroundColor($r('app.color.roomkit_bg_surface'))
  }
}
