import { ChatMeetingToastRouter } from './ChatMeetingCoordinator'

export class ChatMeetingEndedRenderer {
  static endedText(title: string): string {
    try {
      return ChatMeetingToastRouter.uiContext?.getHostContext()?.resourceManager.getStringSync(
        $r('app.string.demo_meeting_ended_format').id, title) ?? title
    } catch (error) {
      return title
    }
  }
}
