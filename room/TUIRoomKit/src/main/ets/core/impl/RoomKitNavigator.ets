import { RoomConnectConfig, RoomBehavior, MeetingView } from '../../inroom/views/MeetingView'
import { RoomScheduleDetailPage } from '../../preroom/schedule/RoomScheduleDetailPage'
import { RoomSchedulePage } from '../../preroom/schedule/RoomSchedulePage'

export const ROOMKIT_PAGE_ROUTE: string = 'tuiroomkit.page'

export enum RoomKitPageKind {
  MEETING,
  SCHEDULE,
  SCHEDULE_DETAIL,
}

export class RoomKitPageRoute {
  kind: RoomKitPageKind
  roomID: string = ''
  behavior: RoomBehavior = RoomBehavior.join
  config: RoomConnectConfig = new RoomConnectConfig(false, false, false)
  defaultRoomName: string = ''
  isEditMode: boolean = false

  constructor(kind: RoomKitPageKind) {
    this.kind = kind
  }
}

const ROOMKIT_NAVIGATION_NOT_BOUND: string = 'RoomKit navigation is not bound, call RoomKitNavigator.bind(pathStack) first'

export class RoomKitNavigator {
  private static pathStack?: NavPathStack = undefined

  static bind(pathStack: NavPathStack): void {
    RoomKitNavigator.pathStack = pathStack
  }

  static unbind(pathStack: NavPathStack): void {
    if (RoomKitNavigator.pathStack === pathStack) {
      RoomKitNavigator.pathStack = undefined
    }
  }

  static pushMeeting(roomID: string, behavior: RoomBehavior, config: RoomConnectConfig): void {
    const route = new RoomKitPageRoute(RoomKitPageKind.MEETING)
    route.roomID = roomID
    route.behavior = behavior
    route.config = config
    RoomKitNavigator.push(route)
  }

  static pushSchedule(roomID: string, defaultRoomName: string, isEditMode: boolean): void {
    const route = new RoomKitPageRoute(RoomKitPageKind.SCHEDULE)
    route.roomID = roomID
    route.defaultRoomName = defaultRoomName
    route.isEditMode = isEditMode
    RoomKitNavigator.push(route)
  }

  static replaceWithScheduleDetail(roomID: string): void {
    const route = new RoomKitPageRoute(RoomKitPageKind.SCHEDULE_DETAIL)
    route.roomID = roomID
    const pathStack = RoomKitNavigator.pathStack
    if (!pathStack) {
      throw new Error(ROOMKIT_NAVIGATION_NOT_BOUND)
    }
    pathStack.replacePath({ name: ROOMKIT_PAGE_ROUTE, param: route })
  }

  static pop(): void {
    RoomKitNavigator.pathStack?.pop()
  }

  private static push(route: RoomKitPageRoute): void {
    const pathStack = RoomKitNavigator.pathStack
    if (!pathStack) {
      throw new Error(ROOMKIT_NAVIGATION_NOT_BOUND)
    }
    pathStack.pushPath({ name: ROOMKIT_PAGE_ROUTE, param: route })
  }
}

@Component
export struct RoomKitPage {
  route: RoomKitPageRoute = new RoomKitPageRoute(RoomKitPageKind.MEETING)

  build() {
    NavDestination() {
      if (this.route.kind === RoomKitPageKind.MEETING) {
        MeetingView({
          roomID: this.route.roomID,
          behavior: this.route.behavior,
          config: this.route.config,
          onClose: () => RoomKitNavigator.pop(),
        })
      } else if (this.route.kind === RoomKitPageKind.SCHEDULE) {
        RoomSchedulePage({
          active: true,
          roomID: this.route.roomID,
          isEditMode: this.route.isEditMode,
          defaultRoomName: this.route.defaultRoomName,
          onBack: () => RoomKitNavigator.pop(),
          onCreated: (roomID: string) => RoomKitNavigator.replaceWithScheduleDetail(roomID),
          onUpdated: () => RoomKitNavigator.pop(),
          onRemoved: () => RoomKitNavigator.pop(),
        })
      } else {
        RoomScheduleDetailPage({
          active: true,
          roomID: this.route.roomID,
          onBack: () => RoomKitNavigator.pop(),
          onEdit: (roomID: string) => RoomKitNavigator.pushSchedule(roomID, '', true),
          onEnter: (roomID: string) => RoomKitNavigator.pushMeeting(roomID, RoomBehavior.join,
            new RoomConnectConfig(true, false, true)),
          onCancelled: () => RoomKitNavigator.pop(),
        })
      }
    }
    .hideTitleBar(true)
    .backgroundColor(this.route.kind === RoomKitPageKind.MEETING ? Color.Black : undefined)
    .onBackPressed(() => {
      if (this.route.kind !== RoomKitPageKind.MEETING) {
        RoomKitNavigator.pop()
      }
      return true
    })
  }
}
