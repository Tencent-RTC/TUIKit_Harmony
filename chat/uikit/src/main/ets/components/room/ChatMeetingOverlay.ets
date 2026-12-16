import { ChatMeetingFloatingView } from './ChatMeetingFloatingView'
import { ChatRoomViewRequest, ChatMeetingCoordinator } from './ChatMeetingCoordinator'
import { ChatMeetingAnnouncementFailureDialog } from './ChatMeetingAlertDialog'
import { ChatMeetingIncomingDialog } from './ChatMeetingIncomingDialog'
import { ChatMeetingInviteActivity } from './ChatMeetingInviteActivity'
import { ChatMeetingStartSheetView } from './ChatMeetingStartSheet'
import { ChatRoomModule } from './ChatRoomModule'

@Component
export struct ChatMeetingOverlay {
  @StorageLink('ChatMeetingViewRoomID') private roomID: string = ''
  @StorageLink('ChatMeetingMinimized') private minimized: boolean = false
  @StorageLink('ChatMeetingJoined') private joined: boolean = false
  @StorageLink('ChatMeetingInviteMeetingID') private inviteMeetingID: string = ''
  @BuilderParam meetingContent: (request: ChatRoomViewRequest) => void = this.emptyMeeting
  @State private overlayWidth: number = 0
  @State private overlayHeight: number = 0
  private context?: UIContext

  @Builder
  private emptyMeeting(_request: ChatRoomViewRequest) {}

  private hidesMeetingPage(): boolean {
    if (this.minimized) {
      return true
    }
    const request = ChatMeetingCoordinator.openRequest
    return request !== undefined && request.createsRoom && !this.joined
  }

  aboutToAppear(): void {
    const context = this.getUIContext()
    this.context = context
    ChatRoomModule.attach(context)
    const current = ChatMeetingCoordinator.session
    if (current !== undefined && ChatMeetingCoordinator.openRequest !== undefined) {
      ChatMeetingCoordinator.launchHost(current)
    }
  }

  aboutToDisappear(): void {
    if (this.context !== undefined) {
      ChatRoomModule.detach(this.context)
    }
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      if (this.roomID.length > 0 && ChatMeetingCoordinator.openRequest !== undefined) {
        Column() {
          this.meetingContent(ChatMeetingCoordinator.openRequest as ChatRoomViewRequest)
        }
        .width('100%')
        .height('100%')
        .visibility(this.hidesMeetingPage() ? Visibility.Hidden : Visibility.Visible)
      }
      if (this.roomID.length > 0 && this.minimized) {
        Stack({ alignContent: Alignment.TopStart }) {
          ChatMeetingFloatingView({ availableWidth: this.overlayWidth, availableHeight: this.overlayHeight })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
      }
      ChatMeetingStartSheetView()
      ChatMeetingAnnouncementFailureDialog()
      if (this.inviteMeetingID.length > 0) {
        ChatMeetingInviteActivity()
      }
      ChatMeetingIncomingDialog()
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area): void => {
      this.overlayWidth = Number(area.width)
      this.overlayHeight = Number(area.height)
    })
    .hitTestBehavior(HitTestMode.Transparent)
  }
}
