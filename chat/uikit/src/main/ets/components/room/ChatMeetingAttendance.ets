import { util } from '@kit.ArkTS'
import { V2TIMManager, V2TIMMessage, V2TIMMessageGetType, V2TIMMessageListGetOption,
  V2TIMMessageStatus } from '@tencentcloud/imsdk'
import { ChatMeetingMessage, groupIDOf } from './ChatMeetingMessage'

export function decodeMeetingMessage(raw: V2TIMMessage): ChatMeetingMessage | undefined {
  const data = raw.customElem?.data
  if (data === undefined || data.byteLength > 12 * 1024) {
    return undefined
  }
  try {
    return ChatMeetingMessage.decode(new util.TextDecoder('utf-8').decodeWithStream(new Uint8Array(data)))
  } catch (error) {
    return undefined
  }
}

export function applyAttendanceNotice(notice: ChatMeetingMessage, raw: V2TIMMessage, message: ChatMeetingMessage,
  ownerID: string): boolean {
  return raw.status === V2TIMMessageStatus.V2TIM_MSG_STATUS_SEND_SUCC && message.hasGroupContext() &&
    notice.businessID === ChatMeetingMessage.ENDED_ID && notice.attendeeIDs.length > 0 &&
    raw.groupID === groupIDOf(message.conversationID) && notice.conversationID === message.conversationID &&
    notice.meetingID === message.meetingID && notice.roomID === message.roomID && notice.creatorID === message.creatorID &&
    raw.sender.length > 0 && (raw.sender === message.creatorID || raw.sender === ownerID)
}

export async function refreshAttendance(message: ChatMeetingMessage, ownerID: string,
  isCurrent: () => boolean): Promise<string[]> {
  let cursor: V2TIMMessage | undefined
  for (let remaining = 10; remaining > 0 && isCurrent(); remaining--) {
    const option: V2TIMMessageListGetOption = {
      groupID: groupIDOf(message.conversationID),
      getType: V2TIMMessageGetType.V2TIM_GET_CLOUD_OLDER_MSG,
      count: 20,
      lastMsg: cursor
    }
    const page = await V2TIMManager.getMessageManager().getHistoryMessageList(option)
    if (!isCurrent() || page.length === 0) {
      break
    }
    for (let i = 0; i < page.length; i++) {
      const notice = decodeMeetingMessage(page[i])
      if (notice !== undefined && applyAttendanceNotice(notice, page[i], message, ownerID)) {
        return notice.attendeeIDs
      }
    }
    const next = page[page.length - 1]
    if (next.msgID === cursor?.msgID || next.timestamp + 300 < message.createdAt) {
      break
    }
    cursor = next
  }
  return []
}
