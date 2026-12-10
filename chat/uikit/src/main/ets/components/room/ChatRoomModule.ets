import { AtomicCallEventPublisher } from '@tencentcloud/atomicx/src/main/ets/common/AtomicCallEventPublisher'
import { CustomMessageRendererRegistry } from '@tencentcloud/atomicx/src/main/ets/messagelist/Index'
import { ChatMeetingCardView } from './ChatMeetingCardView'
import { ChatMeetingCoordinator, ChatMeetingToastRouter } from './ChatMeetingCoordinator'
import { ChatMeetingEndedRenderer } from './ChatMeetingEndedRenderer'
import { ChatMeetingMessage, ChatMeetingPushInvitation } from './ChatMeetingMessage'
import { ChatMeetingStartSheet } from './ChatMeetingStartSheet'

export class ChatRoomModule {
  private static pendingNotification?: ChatMeetingPushInvitation
  private static notificationExpiresAt: number = 0
  private static registered: boolean = false

  static ensureRegistered(): void {
    if (ChatRoomModule.registered) {
      return
    }
    ChatRoomModule.registered = true
    ChatMeetingCoordinator.register()
    AtomicCallEventPublisher.canStartCall = (): boolean => {
      const allowed = !ChatMeetingCoordinator.hasMeetingActivity()
      if (!allowed) {
        ChatMeetingCoordinator.toast($r('app.string.demo_meeting_busy'))
      }
      return allowed
    }
    CustomMessageRendererRegistry.register(ChatMeetingMessage.INVITATION_ID, wrapBuilder(ChatMeetingCardView),
      (customData: string): string => {
        const message = ChatMeetingMessage.decode(customData)
        return message !== undefined ? `[会议] ${message.title}` : ''
      })
    CustomMessageRendererRegistry.registerSystemTip(ChatMeetingMessage.ENDED_ID, (customData: string): string => {
      const message = ChatMeetingMessage.decode(customData)
      return message !== undefined ? ChatMeetingEndedRenderer.endedText(message.title) : ''
    })
  }

  static attach(context: UIContext): void {
    ChatMeetingToastRouter.setContext(context)
    ChatRoomModule.ensureRegistered()
    ChatMeetingCoordinator.synchronizeAccount()
    AppStorage.setOrCreate('ChatRoomHostAvailable', true)
    const pending = ChatRoomModule.pendingNotification
    ChatRoomModule.pendingNotification = undefined
    if (pending !== undefined && Date.now() < ChatRoomModule.notificationExpiresAt) {
      ChatMeetingCoordinator.openPushInvitation(pending)
    }
  }

  static detach(context: UIContext): void {
    if (ChatMeetingToastRouter.uiContext !== context) {
      return
    }
    AppStorage.setOrCreate('ChatRoomHostAvailable', false)
    ChatMeetingStartSheet.cancel()
    ChatMeetingCoordinator.closeInvitePicker()
    ChatMeetingCoordinator.onHostDestroyed()
    ChatMeetingToastRouter.uiContext = undefined
  }

  static handleNotificationClick(ext: string): boolean {
    const invitation = ChatMeetingPushInvitation.decode(ext)
    if (invitation === undefined) {
      return false
    }
    if (ChatMeetingToastRouter.uiContext === undefined) {
      ChatRoomModule.pendingNotification = invitation
      ChatRoomModule.notificationExpiresAt = Date.now() + 45000
    } else {
      ChatMeetingCoordinator.openPushInvitation(invitation)
    }
    return true
  }

  static prepareForLogout(): Promise<boolean> {
    return ChatMeetingCoordinator.prepareForLogout()
  }

  static resetAccount(): void {
    ChatRoomModule.pendingNotification = undefined
    ChatMeetingCoordinator.synchronizeAccount()
  }

  static onPageShow(): void {
    ChatMeetingCoordinator.onChatActivityResumed()
  }

  static onPageHide(): void {
    ChatMeetingCoordinator.onMeetingHostStopped()
  }

  static onHostClose(roomID: string): void {
    if (ChatMeetingCoordinator.session?.message.roomID === roomID) {
      ChatMeetingCoordinator.onHostClose()
    }
  }

  static onBackPress(): boolean {
    if (ChatMeetingCoordinator.incomingInvitation !== undefined) {
      return true
    }
    if (ChatMeetingCoordinator.isInvitePickerOpen) {
      ChatMeetingCoordinator.closeInvitePicker()
      return true
    }
    if (ChatMeetingStartSheet.pendingConfirm !== undefined) {
      ChatMeetingStartSheet.cancel()
      return true
    }
    const current = ChatMeetingCoordinator.session
    if (current?.joined === true && !current.minimized) {
      ChatMeetingCoordinator.minimize()
      return true
    }
    return false
  }
}
