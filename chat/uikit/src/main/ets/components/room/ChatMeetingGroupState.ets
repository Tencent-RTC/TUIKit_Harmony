import {
  ChatMeetingGroupState,
  ChatMeetingMessage,
  ChatMeetingSnapshot,
} from './ChatMeetingMessage'

export class ChatMeetingGroupStateSync {
  private receivedGroupStates: Map<string, ChatMeetingGroupState> = new Map<string, ChatMeetingGroupState>()
  pendingGroupStates: Map<string, ChatMeetingGroupState> = new Map<string, ChatMeetingGroupState>()
  publishedGroupStates: Map<string, ChatMeetingGroupState> = new Map<string, ChatMeetingGroupState>()
  lastGroupPublish: Map<string, number> = new Map<string, number>()
  private groupPublishRequests: Map<string, string> = new Map<string, string>()
  groupWriteByteLimits: Map<string, number> = new Map<string, number>()
  publishJob?: number = undefined

  reset(): void {
    this.receivedGroupStates.clear()
    this.pendingGroupStates.clear()
    this.publishedGroupStates.clear()
    this.lastGroupPublish.clear()
    this.groupPublishRequests.clear()
    this.groupWriteByteLimits.clear()
    if (this.publishJob !== undefined) {
      clearTimeout(this.publishJob)
    }
    this.publishJob = undefined
  }

  lastReceivedState(meetingID: string): ChatMeetingGroupState | undefined {
    return this.receivedGroupStates.get(meetingID)
  }

  rememberRemoteState(state: ChatMeetingGroupState): boolean {
    const previous = this.receivedGroupStates.get(state.meetingID)
    if (previous !== undefined && previous.updatedAt > state.updatedAt && !state.ended) {
      return false
    }
    this.receivedGroupStates.set(state.meetingID, state)
    return true
  }

  forgetRemoteState(meetingID: string): void {
    this.receivedGroupStates.delete(meetingID)
    this.publishedGroupStates.delete(meetingID)
  }

  hasInFlightWrite(groupID: string): boolean {
    return this.groupPublishRequests.has(groupID)
  }

  beginWrite(groupID: string, requestID: string): void {
    this.groupPublishRequests.set(groupID, requestID)
  }

  isCurrentWrite(groupID: string, requestID: string): boolean {
    return this.groupPublishRequests.get(groupID) === requestID
  }

  clearWrite(groupID: string): void {
    this.groupPublishRequests.delete(groupID)
  }
}

export function sameGroupState(left: ChatMeetingGroupState | undefined, right: ChatMeetingGroupState): boolean {
  if (left === undefined) {
    return false
  }
  return left.meetingID === right.meetingID && left.roomID === right.roomID &&
    left.participantCount === right.participantCount && left.ended === right.ended &&
    JSON.stringify(left.participants) === JSON.stringify(right.participants) &&
    JSON.stringify(left.additionalParticipantIDs) === JSON.stringify(right.additionalParticipantIDs)
}

export function buildGroupStateSnapshot(message: ChatMeetingMessage, value: ChatMeetingSnapshot,
  didEnd: boolean): ChatMeetingGroupState | undefined {
  const count = didEnd ? 0 : Math.max(value.participantCount, 0)
  return ChatMeetingGroupState.build(message.meetingID, message.roomID, count, value.participants, didEnd)
}
