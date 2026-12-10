import { ChatMessageInputConfig, MessageInputConfigProtocol, MessageInputCustomAction } from '@tencentcloud/atomicx/src/main/ets/messageinput/Index'
import { ChatMeetingCoordinator } from './ChatMeetingCoordinator'
import { directPeerIDOf, groupIDOf } from './ChatMeetingMessage'
import { ChatMeetingStartSheet } from './ChatMeetingStartSheet'

class ChatRoomMessageInputConfig extends ChatMessageInputConfig {
  private readonly actions: MessageInputCustomAction[]

  constructor(config: MessageInputConfigProtocol, action: MessageInputCustomAction) {
    super(config)
    this.actions = (config.customActions ?? []).concat([action])
  }

  get customActions(): MessageInputCustomAction[] {
    return this.actions
  }
}

export class ChatRoomIntegration {
  static quickMeetingAction(conversationID: string): MessageInputCustomAction | undefined {
    const peer = directPeerIDOf(conversationID)
    if (groupIDOf(conversationID).trim().length === 0 &&
      (peer.length === 0 || peer === ChatMeetingCoordinator.currentUserID())) {
      return undefined
    }
    return {
      id: 'demo.meeting.quick',
      text: $r('app.string.demo_meeting_quick_start'),
      icon: $rawfile('meeting_quick.svg'),
      onClick: () => ChatMeetingStartSheet.show(conversationID, () => {
        ChatMeetingCoordinator.start(conversationID)
      })
    }
  }

  static inputConfig(config: MessageInputConfigProtocol, conversationID: string,
    hasSubscriber: boolean): MessageInputConfigProtocol {
    const action = hasSubscriber ? ChatRoomIntegration.quickMeetingAction(conversationID) : undefined
    if (action === undefined || config.customActions?.some((item: MessageInputCustomAction) => item.id === action.id)) {
      return config
    }
    return new ChatRoomMessageInputConfig(config, action)
  }
}
