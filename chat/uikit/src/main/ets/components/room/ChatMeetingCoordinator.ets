import {
  CallEventListener,
  CallParticipantStatus,
  CallRejectionReason,
  CallStore,
  CompletionHandler,
  ErrorInfo,
  CustomSendMessagePayload,
  LoginEvent,
  LoginStatus,
  LoginStore,
  MessageInputStore,
  RoomCall,
  RoomCallResult,
  RoomCallStatus,
  ListResult,
  RoomUser,
  RoomInfo,
  RoomListener,
  RoomParticipant,
  RoomParticipantListener,
  RoomParticipantStatus,
  RoomParticipantStore,
  RoomStore,
  SendMessageOption,
} from '@tencentcloud/atomicxcore'
import { MessageOfflinePushInfoFactory } from '@tencentcloud/atomicx/src/main/ets/messagelist/utils/MessageOfflinePushInfoFactory'
import { ChatMeetingEndedRenderer } from './ChatMeetingEndedRenderer'
import { MMKV } from '@tencent/mmkv'
import { V2TIMAdvancedMsgListener, V2TIMGroupListener, V2TIMManager, V2TIMMessage, V2TIMUserFullInfo } from '@tencentcloud/imsdk'
import { UIContext } from '@kit.ArkUI'
import {
  ChatMeetingDirectCall,
  ChatMeetingGroupState,
  ChatMeetingMessage,
  ChatMeetingPerson,
  ChatMeetingPushInvitation,
  ChatMeetingSnapshot,
  ChatMeetingStatus,
  byteLength,
  bounded,
  directPeerIDOf,
  groupIDOf,
} from './ChatMeetingMessage'
import { applyAttendanceNotice, decodeMeetingMessage, refreshAttendance } from './ChatMeetingAttendance'
import { ChatMeetingRosterSync, MeetingRosterPage, readMeetingRoster, selectOutsideMeetingRoster } from './ChatMeetingRoster'
import { ChatMeetingGroupStateSync, buildGroupStateSnapshot, sameGroupState } from './ChatMeetingGroupState'

export const GROUP_HEARTBEAT_INTERVAL_MS: number = 10000
export const INVITATION_TIMEOUT_SECONDS: number = 45
export const ROOM_QUERY_TIMEOUT_MS: number = 10000
export const REFRESH_THROTTLE_MS: number = 15000
export const CARD_POLL_INTERVAL_MS: number = 20000
export const GROUP_STATE_DEBOUNCE_MS: number = 500
export const INVITATION_LIMIT: number = 20
export const PROFILE_CACHE_LIFETIME_MS: number = 300000
export const PROFILE_RETRY_DELAY_MS: number = 30000
export const TOAST_DURATION_MS: number = 1500
export const MEMBERSHIP_SYNC_INTERVAL_MS: number = 1000
export const ENDED_STORAGE_NAME: string = 'demo_meeting'

export class ChatMeetingProfileLookup {
  profileCache: Map<string, ChatMeetingPerson> = new Map<string, ChatMeetingPerson>()
  profileFetchedAt: Map<string, number> = new Map<string, number>()
  profileRequests: Map<string, string> = new Map<string, string>()
  profileRetryAfter: Map<string, number> = new Map<string, number>()

  reset(): void {
    this.profileCache.clear()
    this.profileFetchedAt.clear()
    this.profileRequests.clear()
    this.profileRetryAfter.clear()
  }
}

export function meetingInvitationTargets(ids: string[], excluded: Set<string>): string[] {
  const result: string[] = []
  ids.forEach((id: string) => {
    if (id.trim().length > 0 && !excluded.has(id) && result.indexOf(id) < 0 && result.length < INVITATION_LIMIT) {
      result.push(id)
    }
  })
  return result
}

export class ChatMeetingToastRouter {
  static uiContext?: UIContext = undefined

  static setContext(context: UIContext): void {
    ChatMeetingToastRouter.uiContext = context
  }
}

class ChatMeetingSendHandler implements CompletionHandler {
  private readonly done: (success: boolean, code: number, desc: string) => void

  constructor(done: (success: boolean, code: number, desc: string) => void) {
    this.done = done
  }

  onSuccess(): void {
    this.done(true, 0, '')
  }

  onFailure(code: number, desc: string): void {
    this.done(false, code, desc)
  }
}

class ChatMeetingSimpleHandler implements CompletionHandler {
  private readonly done: (success: boolean, code: number) => void

  constructor(done: (success: boolean, code: number) => void) {
    this.done = done
  }

  onSuccess(): void {
    this.done(true, 0)
  }

  onFailure(code: number, desc: string): void {
    this.done(false, code)
  }
}

export class ChatMeetingSendFailure {
  code: number
  description: string

  constructor(code: number, description: string) {
    this.code = code
    this.description = description
  }
}

export class ChatRoomViewRequest {
  roomID: string
  createsRoom: boolean
  restoring: boolean
  title: string

  constructor(roomID: string, createsRoom: boolean, restoring: boolean, title: string) {
    this.roomID = roomID
    this.createsRoom = createsRoom
    this.restoring = restoring
    this.title = title
  }
}

export class ChatMeetingLiveInvitation {
  message: ChatMeetingMessage
  room: RoomInfo
  caller: RoomUser
  expiresAt: number
  roomOnlyWire: boolean
  offline: boolean

  constructor(message: ChatMeetingMessage, room: RoomInfo, caller: RoomUser, expiresAt: number,
    roomOnlyWire: boolean, offline: boolean = false) {
    this.message = message
    this.room = room
    this.caller = caller
    this.expiresAt = expiresAt
    this.roomOnlyWire = roomOnlyWire
    this.offline = offline
  }
}

export class ChatMeetingSession {
  message: ChatMeetingMessage
  createsRoom: boolean
  attachesToJoinedRoom: boolean
  joined: boolean = false
  joinedAt: number = 0
  sending: boolean = false
  announced: boolean
  announcementAttempted: boolean = false
  directInvitationAttempted: boolean = false
  invitationFailure?: ChatMeetingSendFailure = undefined
  endedConfirmed: boolean = false
  lastParticipantCount: number = -1
  lastOwnerID: string = ''
  hosted: boolean = false
  subscriptionTimer?: number = undefined
  heartbeatTimer?: number = undefined
  participantStore?: RoomParticipantStore = undefined
  participantListener?: RoomParticipantListener = undefined
  participantIDs: string[] = []
  callingParticipants: ChatMeetingPerson[] = []
  outgoingInvitations: Map<string, string> = new Map<string, string>()
  inactiveParticipants: ChatMeetingPerson[] = []
  observedInRoomIDs: Set<string> = new Set<string>()
  minimized: boolean = false
  launching: boolean = false
  releasing: boolean = false

  constructor(message: ChatMeetingMessage, createsRoom: boolean, attachesToJoinedRoom: boolean = false) {
    this.message = message
    this.createsRoom = createsRoom
    this.attachesToJoinedRoom = attachesToJoinedRoom
    this.announced = !createsRoom
  }
}

export class ChatMeetingCoordinator {
  static session?: ChatMeetingSession = undefined
  private static registered: boolean = false
  private static loginEventOwner: Object = new Object()
  static accountKey: string = ''
  static accountGeneration: number = 0
  static openRequest?: ChatRoomViewRequest = undefined
  static knownMeetings: Map<string, ChatMeetingMessage> = new Map<string, ChatMeetingMessage>()
  static snapshots: Map<string, ChatMeetingSnapshot> = new Map<string, ChatMeetingSnapshot>()
  static ended: Set<string> = new Set<string>()
  static publishedEndNotices: Set<string> = new Set<string>()
  static groupStateSync: ChatMeetingGroupStateSync = new ChatMeetingGroupStateSync()
  static profileLookup: ChatMeetingProfileLookup = new ChatMeetingProfileLookup()
  static isInvitePickerOpen: boolean = false
  static incomingInvitation?: ChatMeetingLiveInvitation = undefined
  static rosterSync: ChatMeetingRosterSync = new ChatMeetingRosterSync()
  private static roomQueries: Map<string, string> = new Map<string, string>()
  static lastRoomRefreshAt: Map<string, number> = new Map<string, number>()
  private static attendanceRequests: Map<string, number> = new Map<string, number>()
  private static syncedAttendance: Set<string> = new Set<string>()
  private static attendancePublishers: Map<string, string> = new Map<string, string>()
  static attendance: Map<string, string[]> = new Map<string, string[]>()
  static entryRequestID: string = ''
  static announcementFailureShown: boolean = false
  static changeListeners: Set<() => void> = new Set<() => void>()

  static addChangeListener(listener: () => void): void {
    ChatMeetingCoordinator.changeListeners.add(listener)
  }

  static removeChangeListener(listener: () => void): void {
    ChatMeetingCoordinator.changeListeners.delete(listener)
  }

  static notifyChanged(): void {
    ChatMeetingCoordinator.changeListeners.forEach((listener: () => void) => listener())
    ChatMeetingCoordinator.syncAppStorage()
  }

  private static syncAppStorage(): void {
    const current = ChatMeetingCoordinator.session
    AppStorage.setOrCreate('ChatMeetingVersion', Date.now())
    AppStorage.setOrCreate('ChatMeetingViewRoomID', ChatMeetingCoordinator.openRequest?.roomID ?? '')
    AppStorage.setOrCreate('ChatMeetingActive', current !== undefined)
    AppStorage.setOrCreate('ChatMeetingMinimized', current?.minimized === true)
    AppStorage.setOrCreate('ChatMeetingJoined', current?.joined === true)
    AppStorage.setOrCreate('ChatMeetingCurrentID', current?.message.meetingID ?? '')
    AppStorage.setOrCreate('ChatMeetingStartedAt', current?.joinedAt ?? 0)
  }

  static async prepareForLogout(): Promise<boolean> {
    ChatMeetingCoordinator.synchronizeAccount()
    const current = ChatMeetingCoordinator.session
    if (ChatMeetingCoordinator.entryRequestID.length > 0 || (current !== undefined && !current.joined)) {
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_busy'))
      return false
    }
    if (RoomStore.shared().state.currentRoom === undefined) {
      return true
    }
    const generation = ChatMeetingCoordinator.accountGeneration
    try {
      await RoomStore.shared().leaveRoom()
      if (generation !== ChatMeetingCoordinator.accountGeneration) {
        return false
      }
      if (current !== undefined) {
        ChatMeetingCoordinator.finishSession(current, false)
      }
      return true
    } catch (error) {
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_still_in_meeting'))
      return false
    }
  }

  static currentUserID(): string {
    return LoginStore.shared().state.loginUserInfo?.userID ?? ''
  }

  static hasMeetingActivity(): boolean {
    return ChatMeetingCoordinator.session !== undefined || ChatMeetingCoordinator.incomingInvitation !== undefined ||
      ChatMeetingCoordinator.entryRequestID.length > 0 || RoomStore.shared().state.currentRoom !== undefined
  }

  static isLoggedIn(): boolean {
    return LoginStore.shared().state.loginStatus === LoginStatus.LOGINED
  }

  static synchronizeAccount(): void {
    const userID = ChatMeetingCoordinator.currentUserID()
    const loggedIn = ChatMeetingCoordinator.isLoggedIn()
    const next = loggedIn && userID.length > 0 ? `${LoginStore.shared().sdkAppID}:${userID}` : ''
    if (next === ChatMeetingCoordinator.accountKey) {
      return
    }
    ChatMeetingCoordinator.resetAccount(next)
  }

  static resetAccount(next: string): void {
    ChatMeetingCoordinator.accountGeneration++
    ChatMeetingCoordinator.clearIncomingInvitation()
    ChatMeetingCoordinator.closeInvitePicker()
    ChatMeetingCoordinator.accountKey = next
    ChatMeetingCoordinator.entryRequestID = ''
    const current = ChatMeetingCoordinator.session
    if (current !== undefined) {
      ChatMeetingCoordinator.closeSessionUI(current)
    }
    ChatMeetingCoordinator.session = undefined
    ChatMeetingCoordinator.knownMeetings.clear()
    ChatMeetingCoordinator.snapshots.clear()
    ChatMeetingCoordinator.ended.clear()
    ChatMeetingCoordinator.publishedEndNotices.clear()
    ChatMeetingCoordinator.groupStateSync.reset()
    ChatMeetingCoordinator.rosterSync.reset()
    ChatMeetingCoordinator.profileLookup.reset()
    ChatMeetingCoordinator.lastRoomRefreshAt.clear()
    ChatMeetingCoordinator.roomQueries.clear()
    ChatMeetingCoordinator.attendance.clear()
    ChatMeetingCoordinator.attendancePublishers.clear()
    ChatMeetingCoordinator.attendanceRequests.clear()
    ChatMeetingCoordinator.syncedAttendance.clear()
    if (next.length > 0) {
      const raw = MMKV.defaultMMKV().decodeString(`${ENDED_STORAGE_NAME}_ended_${next}`, '') ?? ''
      if (raw.length > 0) {
        raw.split(',').forEach((id: string) => {
          if (id.length > 0) {
            ChatMeetingCoordinator.ended.add(id)
          }
        })
      }
    }
    ChatMeetingCoordinator.notifyChanged()
  }

  private static persistEnded(): void {
    const accountKey = ChatMeetingCoordinator.accountKey
    if (accountKey.length === 0) {
      return
    }
    const ids: string[] = []
    ChatMeetingCoordinator.ended.forEach((id: string) => ids.push(id))
    MMKV.defaultMMKV().encodeString(`${ENDED_STORAGE_NAME}_ended_${accountKey}`, ids.join(','))
  }

  static canEnter(accepting?: ChatMeetingLiveInvitation): boolean {
    ChatMeetingCoordinator.synchronizeAccount()
    if (!ChatMeetingCoordinator.isLoggedIn()) {
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_login_required'))
      return false
    }
    if (ChatMeetingCoordinator.accountKey.length === 0) {
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_login_info_loading'))
      return false
    }
    if (ChatMeetingCoordinator.session !== undefined || ChatMeetingCoordinator.incomingInvitation !== accepting ||
      ChatMeetingCoordinator.entryRequestID.length > 0 || RoomStore.shared().state.currentRoom !== undefined ||
      CallStore.shared().state.selfInfo.status !== CallParticipantStatus.none) {
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_busy'))
      return false
    }
    return true
  }

  static snapshot(message: ChatMeetingMessage): ChatMeetingSnapshot {
    const stored = ChatMeetingCoordinator.snapshots.get(message.meetingID)
    const value = stored?.next(stored.status, stored.busy, stored.participantCount, stored.participants,
      stored.joined) ?? ChatMeetingSnapshot.empty()
    if (ChatMeetingCoordinator.ended.has(message.meetingID)) {
      const ids = message.hasGroupContext() ? ChatMeetingCoordinator.attendeeIDs(message) : []
      const people = ids.map((id: string): ChatMeetingPerson =>
        new ChatMeetingPerson(id, id === message.creatorID ? message.creatorName : '', ''))
      return value.next(ChatMeetingStatus.ENDED, false, people.length > 0 ? people.length : -1, people, false)
    }
    const current = ChatMeetingCoordinator.session
    const joined = current !== undefined && current.message.meetingID === message.meetingID && current.joined
    return value.next(value.status, value.busy, value.participantCount, value.participants, joined)
  }

  private static storeSnapshot(message: ChatMeetingMessage, value: ChatMeetingSnapshot): void {
    ChatMeetingCoordinator.snapshots.set(message.meetingID, value)
  }

  static attendeeIDs(message: ChatMeetingMessage): string[] {
    const key = `${message.conversationID}/${message.meetingID}`
    const cached = ChatMeetingCoordinator.attendance.get(key)
    if (cached !== undefined) {
      return cached
    }
    const accountKey = ChatMeetingCoordinator.accountKey
    if (accountKey.length === 0) {
      return []
    }
    const raw = MMKV.defaultMMKV().decodeString(`attendance_${accountKey}/${key}`, '') ?? ''
    const ids = raw.length > 0 ? raw.split(',') : []
    ChatMeetingCoordinator.attendance.set(key, ids)
    return ids
  }

  static recordAttendance(message: ChatMeetingMessage, ids: string[]): void {
    if (!message.hasGroupContext() || ChatMeetingCoordinator.accountKey.length === 0 || ids.length === 0) {
      return
    }
    const key = `${message.conversationID}/${message.meetingID}`
    const previous = ChatMeetingCoordinator.attendeeIDs(message)
    const updated: string[] = previous.slice()
    ids.forEach((id: string) => {
      if (id.length > 0 && updated.indexOf(id) < 0) {
        updated.push(id)
      }
    })
    if (updated.length === previous.length) {
      return
    }
    ChatMeetingCoordinator.attendance.set(key, updated)
    MMKV.defaultMMKV().encodeString(`attendance_${ChatMeetingCoordinator.accountKey}/${key}`, updated.join(','))
  }

  static hasActiveMembership(message: ChatMeetingMessage): boolean {
    const room = RoomStore.shared().state.currentRoom
    if (room === undefined || room.roomID !== message.roomID) {
      return false
    }
    const local = RoomParticipantStore.create(message.roomID).state.localParticipant
    return local !== undefined && local.roomStatus === RoomParticipantStatus.inRoom
  }

  static inRoomPeople(roomID: string): ChatMeetingPerson[] {
    const state = RoomParticipantStore.create(roomID).state
    const list: RoomParticipant[] = state.participantList.toArray()
    const result: ChatMeetingPerson[] = []
    list.forEach((participant: RoomParticipant) => {
      if (participant.roomStatus === RoomParticipantStatus.inRoom) {
        result.push(new ChatMeetingPerson(participant.userID, participant.userName, participant.avatarURL))
      }
    })
    return result
  }

  static start(conversationID: string): boolean {
    ChatMeetingCoordinator.synchronizeAccount()
    const isGroup = groupIDOf(conversationID).length > 0
    const peer = directPeerIDOf(conversationID)
    if (!isGroup && (peer.length === 0 || peer === ChatMeetingCoordinator.currentUserID())) {
      return false
    }
    if (!ChatMeetingCoordinator.canEnter()) {
      return false
    }
    const userID = ChatMeetingCoordinator.currentUserID()
    if (userID.length === 0) {
      return false
    }
    const nickname = LoginStore.shared().state.loginUserInfo?.nickname ?? ''
    const creatorName = nickname.length > 0 ? nickname : userID
    if (!isGroup) {
      ChatMeetingCoordinator.beginMeeting(conversationID, userID, creatorName)
      return true
    }
    const request = `${Date.now()}_${Math.random()}`
    const generation = ChatMeetingCoordinator.accountGeneration
    ChatMeetingCoordinator.entryRequestID = request
    const complete = (attributes?: Map<string, string>): void => {
      if (generation !== ChatMeetingCoordinator.accountGeneration || ChatMeetingCoordinator.entryRequestID !== request) {
        return
      }
      ChatMeetingCoordinator.entryRequestID = ''
      if (attributes === undefined) {
        ChatMeetingCoordinator.toast($r('app.string.demo_meeting_query_failed'))
        return
      }
      let busy = false
      try {
        const info = JSON.parse(attributes.get('inner_attr_kit_info') ?? '{}') as Record<string, Object>
        busy = info['business_type'] === 'callkit' && typeof info['call_id'] === 'string' && info['call_id'] !== ''
      } catch (error) {
        busy = false
      }
      if (busy) {
        ChatMeetingCoordinator.toast($r('app.string.demo_meeting_busy'))
      } else if (ChatMeetingToastRouter.uiContext !== undefined && ChatMeetingCoordinator.canEnter()) {
        ChatMeetingCoordinator.beginMeeting(conversationID, userID, creatorName)
      }
    }
    const timer = setTimeout(() => complete(), ROOM_QUERY_TIMEOUT_MS)
    ChatMeetingCoordinator.readAttributes(groupIDOf(conversationID), ['inner_attr_kit_info'],
      (attributes: Map<string, string> | undefined): void => {
        clearTimeout(timer)
        complete(attributes)
      })
    return true
  }

  private static beginMeeting(conversationID: string, creatorID: string, creatorName: string): void {
    const manager = ChatMeetingToastRouter.uiContext?.getHostContext()?.resourceManager
    const title = manager?.getStringSync($r('app.string.demo_meeting_title_format').id, creatorName) ?? creatorName
    const message = ChatMeetingMessage.create(conversationID, creatorID, creatorName, title)
    const current = new ChatMeetingSession(message, true)
    ChatMeetingCoordinator.session = current
    ChatMeetingCoordinator.knownMeetings.set(message.meetingID, message)
    ChatMeetingCoordinator.storeSnapshot(message, ChatMeetingSnapshot.empty()
      .next(ChatMeetingStatus.STARTING, true, -1, [], false))
    ChatMeetingCoordinator.notifyChanged()
    ChatMeetingCoordinator.publishMeetingInvitation(current)
  }

  static publishMeetingInvitation(current: ChatMeetingSession): void {
    if (ChatMeetingCoordinator.session !== current || current.sending || current.announced) {
      return
    }
    if (current.announcementAttempted) {
      current.message = current.message.refreshedInvitation()
    }
    current.announcementAttempted = true
    current.sending = true
    current.invitationFailure = undefined
    ChatMeetingCoordinator.announcementFailureShown = false
    const message = current.message
    ChatMeetingCoordinator.knownMeetings.set(message.meetingID, message)
    ChatMeetingCoordinator.storeSnapshot(message, ChatMeetingCoordinator.snapshot(message)
      .next(ChatMeetingStatus.STARTING, true, ChatMeetingCoordinator.snapshot(message).participantCount,
        ChatMeetingCoordinator.snapshot(message).participants, false))
    ChatMeetingCoordinator.notifyChanged()
    const generation = ChatMeetingCoordinator.accountGeneration
    ChatMeetingCoordinator.sendMessage(message, (success: boolean, code: number, desc: string) => {
      if (generation !== ChatMeetingCoordinator.accountGeneration || ChatMeetingCoordinator.session !== current) {
        return
      }
      current.sending = false
      if (success) {
        current.invitationFailure = undefined
        current.announced = true
        ChatMeetingCoordinator.launchHost(current)
        return
      }
      current.invitationFailure = new ChatMeetingSendFailure(code, desc)
      ChatMeetingCoordinator.storeSnapshot(message, ChatMeetingCoordinator.snapshot(message)
        .next(ChatMeetingStatus.UNAVAILABLE, false, ChatMeetingCoordinator.snapshot(message).participantCount,
          ChatMeetingCoordinator.snapshot(message).participants, false))
      ChatMeetingCoordinator.notifyChanged()
      ChatMeetingCoordinator.showAnnouncementFailure()
    })
  }

  static showAnnouncementFailure(): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || current.invitationFailure === undefined) {
      return
    }
    if (current.sending || current.announced || ChatMeetingCoordinator.announcementFailureShown) {
      return
    }
    ChatMeetingCoordinator.announcementFailureShown = true
    AppStorage.setOrCreate('ChatMeetingAnnouncementFailure',
      `${current.invitationFailure.code}\n${current.invitationFailure.description}`)
  }

  static retryInvitation(): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined) {
      return
    }
    ChatMeetingCoordinator.announcementFailureShown = false
    AppStorage.setOrCreate('ChatMeetingAnnouncementFailure', '')
    ChatMeetingCoordinator.publishMeetingInvitation(current)
  }

  static cancelFailedStart(): void {
    const current = ChatMeetingCoordinator.session
    ChatMeetingCoordinator.announcementFailureShown = false
    AppStorage.setOrCreate('ChatMeetingAnnouncementFailure', '')
    if (current === undefined || current.hosted) {
      return
    }
    ChatMeetingCoordinator.markEnded(current.message)
    ChatMeetingCoordinator.closeSessionUI(current)
    ChatMeetingCoordinator.session = undefined
    ChatMeetingCoordinator.notifyChanged()
  }

  static launchHost(current: ChatMeetingSession): void {
    if (ChatMeetingCoordinator.session !== current || current.launching || current.hosted) {
      return
    }
    current.launching = true
    const restoring = current.attachesToJoinedRoom || current.joined
    ChatMeetingCoordinator.openRequest = new ChatRoomViewRequest(current.message.roomID,
      current.createsRoom && !restoring, restoring, current.message.title)
    ChatMeetingCoordinator.attachHost(current.message)
    ChatMeetingCoordinator.notifyChanged()
  }

  static attachHost(message: ChatMeetingMessage): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || current.message.meetingID !== message.meetingID) {
      return
    }
    current.hosted = true
    current.launching = false
    if (current.participantStore !== undefined) {
      return
    }
    const store = RoomParticipantStore.create(message.roomID)
    current.participantStore = store
    ChatMeetingCoordinator.observeParticipantEvents(current, store)
    ChatMeetingCoordinator.observeRoomMembership(current, store)
    if (message.hasGroupContext()) {
      ChatMeetingCoordinator.scheduleGroupHeartbeat(current, store)
    }
  }

  static join(message: ChatMeetingMessage): boolean {
    ChatMeetingCoordinator.synchronizeAccount()
    if (ChatMeetingToastRouter.uiContext === undefined) {
      return false
    }
    const current = ChatMeetingCoordinator.session
    if (current !== undefined) {
      if (current.message.meetingID !== message.meetingID) {
        return false
      }
      if (current.joined) {
        current.minimized = false
        if (!current.hosted) {
          ChatMeetingCoordinator.launchHost(current)
        }
        ChatMeetingCoordinator.notifyChanged()
        return true
      }
      if (current.announced) {
        ChatMeetingCoordinator.launchHost(current)
      } else {
        ChatMeetingCoordinator.publishMeetingInvitation(current)
      }
      return true
    }
    if (ChatMeetingCoordinator.hasContextConflict(message)) {
      return false
    }
    if (ChatMeetingCoordinator.snapshot(message).status === ChatMeetingStatus.ENDED) {
      return false
    }
    if (!ChatMeetingCoordinator.canEnter()) {
      return false
    }
    ChatMeetingCoordinator.syncKnownMeeting(message)
    ChatMeetingCoordinator.storeSnapshot(message, ChatMeetingCoordinator.snapshot(message)
      .next(ChatMeetingStatus.RUNNING, true, -1, [], false))
    ChatMeetingCoordinator.notifyChanged()
    const requestID = `${Date.now()}_${Math.floor(Math.random() * 1000)}`
    ChatMeetingCoordinator.entryRequestID = requestID
    const generation = ChatMeetingCoordinator.accountGeneration
    let settled = false
    const timer = setTimeout(() => {
      if (settled || generation !== ChatMeetingCoordinator.accountGeneration ||
        ChatMeetingCoordinator.entryRequestID !== requestID) {
        return
      }
      settled = true
      ChatMeetingCoordinator.entryRequestID = ''
      ChatMeetingCoordinator.storeSnapshot(message, ChatMeetingCoordinator.snapshot(message)
        .next(ChatMeetingStatus.UNAVAILABLE, false, -1, [], false))
      ChatMeetingCoordinator.notifyChanged()
    }, ROOM_QUERY_TIMEOUT_MS)
    RoomStore.shared().getRoomInfo(message.roomID)
      .then((info: RoomInfo): void => {
        if (settled || generation !== ChatMeetingCoordinator.accountGeneration ||
          ChatMeetingCoordinator.entryRequestID !== requestID) {
          return
        }
        settled = true
        clearTimeout(timer)
        ChatMeetingCoordinator.entryRequestID = ''
        if (info.roomID !== message.roomID) {
          ChatMeetingCoordinator.storeSnapshot(message, ChatMeetingCoordinator.snapshot(message)
            .next(ChatMeetingStatus.UNAVAILABLE, false, -1, [], false))
          ChatMeetingCoordinator.notifyChanged()
          return
        }
        if (ChatMeetingCoordinator.ended.has(message.meetingID) || ChatMeetingToastRouter.uiContext === undefined ||
          !ChatMeetingCoordinator.canEnter()) {
          ChatMeetingCoordinator.markQueryUnavailable(message)
          return
        }
        ChatMeetingCoordinator.updateSnapshotFromRoom(message, info)
        const joined = new ChatMeetingSession(message, false)
        ChatMeetingCoordinator.session = joined
        const value = ChatMeetingCoordinator.snapshot(message)
        ChatMeetingCoordinator.storeSnapshot(message,
          value.next(ChatMeetingStatus.RUNNING, true, value.participantCount, value.participants, false))
        ChatMeetingCoordinator.notifyChanged()
        ChatMeetingCoordinator.launchHost(joined)
      })
      .catch((error: Error): void => {
        if (settled || generation !== ChatMeetingCoordinator.accountGeneration) {
          return
        }
        settled = true
        clearTimeout(timer)
        ChatMeetingCoordinator.entryRequestID = ''
        if ((error as ErrorInfo).code === 100004) {
          ChatMeetingCoordinator.handleMissingRoom(message, 2, 1)
        } else {
          ChatMeetingCoordinator.markQueryUnavailable(message)
        }
        if (!ChatMeetingCoordinator.ended.has(message.meetingID)) {
          ChatMeetingCoordinator.toast($r('app.string.demo_meeting_query_failed'))
        }
      })
    return true
  }

  static hasContextConflict(message: ChatMeetingMessage): boolean {
    let conflict = false
    ChatMeetingCoordinator.knownMeetings.forEach((known: ChatMeetingMessage) => {
      if (message.conflictsWith(known)) {
        conflict = true
      }
    })
    const current = ChatMeetingCoordinator.session
    if (current !== undefined && message.conflictsWith(current.message)) {
      conflict = true
    }
    return conflict
  }

  static syncKnownMeeting(message: ChatMeetingMessage): void {
    const known = ChatMeetingCoordinator.knownMeetings.get(message.meetingID)
    if (known === undefined || known.conversationID.length === 0) {
      ChatMeetingCoordinator.knownMeetings.set(message.meetingID, message)
    }
  }

  static refresh(message: ChatMeetingMessage, force: boolean, remaining: number = 2, missing: number = 0): void {
    ChatMeetingCoordinator.synchronizeAccount()
    if (ChatMeetingCoordinator.accountKey.length === 0 || ChatMeetingCoordinator.hasContextConflict(message)) {
      return
    }
    ChatMeetingCoordinator.syncKnownMeeting(message)
    const id = message.meetingID
    const current = ChatMeetingCoordinator.session
    if (ChatMeetingCoordinator.ended.has(id)) {
      ChatMeetingCoordinator.refreshMeetingAttendance(message)
      return
    }
    if (ChatMeetingCoordinator.roomQueries.has(id) ||
      ChatMeetingCoordinator.entryRequestID.length > 0 || (current?.message.meetingID === id && !current.joined)) {
      return
    }
    const last = ChatMeetingCoordinator.lastRoomRefreshAt.get(id) ?? 0
    if (!force && Date.now() - last < REFRESH_THROTTLE_MS) {
      return
    }
    const generation = ChatMeetingCoordinator.accountGeneration
    const request = `${Date.now()}_${Math.random()}`
    ChatMeetingCoordinator.lastRoomRefreshAt.set(id, Date.now())
    ChatMeetingCoordinator.roomQueries.set(id, request)
    ChatMeetingCoordinator.refreshGroupState(message, generation)
    const complete = (): boolean => {
      if (generation !== ChatMeetingCoordinator.accountGeneration ||
        ChatMeetingCoordinator.roomQueries.get(id) !== request) {
        return false
      }
      ChatMeetingCoordinator.roomQueries.delete(id)
      ChatMeetingCoordinator.lastRoomRefreshAt.set(id, Date.now())
      return ChatMeetingCoordinator.entryRequestID.length === 0 && !ChatMeetingCoordinator.ended.has(id)
    }
    const timer = setTimeout(() => {
      if (complete()) {
        ChatMeetingCoordinator.markQueryUnavailable(message)
      }
    }, ROOM_QUERY_TIMEOUT_MS)
    RoomStore.shared().getRoomInfo(message.roomID)
      .then((info: RoomInfo): void => {
        clearTimeout(timer)
        if (!complete()) {
          return
        }
        ChatMeetingCoordinator.updateSnapshotFromRoom(message, info)
        if (info.roomID === message.roomID) {
          ChatMeetingCoordinator.refreshOutsideMeetingRoster(message, generation, info.participantCount)
        }
        ChatMeetingCoordinator.retryRoomQuery(message, remaining, 0)
      })
      .catch((error: Error): void => {
        clearTimeout(timer)
        if (!complete()) {
          return
        }
        if ((error as ErrorInfo).code === 100004) {
          ChatMeetingCoordinator.handleMissingRoom(message, remaining, missing + 1)
        } else {
          ChatMeetingCoordinator.markQueryUnavailable(message)
        }
      })
  }

  private static retryRoomQuery(message: ChatMeetingMessage, remaining: number, missing: number): void {
    if (remaining <= 0) {
      return
    }
    const generation = ChatMeetingCoordinator.accountGeneration
    const last = ChatMeetingCoordinator.lastRoomRefreshAt.get(message.meetingID)
    setTimeout(() => {
      if (generation !== ChatMeetingCoordinator.accountGeneration || ChatMeetingToastRouter.uiContext === undefined ||
        last !== ChatMeetingCoordinator.lastRoomRefreshAt.get(message.meetingID)) {
        return
      }
      const value = ChatMeetingCoordinator.snapshot(message)
      const retry = missing > 0 ? value.status === ChatMeetingStatus.UNAVAILABLE :
        value.status === ChatMeetingStatus.RUNNING && !value.hasCount() &&
          ChatMeetingCoordinator.recentGroupParticipantCount(message) < 0
      if (!value.joined && retry) {
        ChatMeetingCoordinator.refresh(message, true, remaining - 1, missing)
      }
    }, remaining === 2 ? 2000 : 4000)
  }

  private static handleMissingRoom(message: ChatMeetingMessage, remaining: number, missing: number): void {
    if (ChatMeetingCoordinator.ended.has(message.meetingID) || ChatMeetingCoordinator.snapshot(message).joined) {
      return
    }
    if (missing >= 3 && Date.now() / 1000 - message.createdAt >= 30) {
      ChatMeetingCoordinator.markEnded(message)
      return
    }
    ChatMeetingCoordinator.markQueryUnavailable(message)
    ChatMeetingCoordinator.retryRoomQuery(message, remaining, missing)
  }

  private static markQueryUnavailable(message: ChatMeetingMessage): void {
    const value = ChatMeetingCoordinator.snapshot(message)
    if (value.status === ChatMeetingStatus.ENDED || value.joined) {
      return
    }
    ChatMeetingCoordinator.storeSnapshot(message, value.next(ChatMeetingStatus.UNAVAILABLE, false, -1,
      value.participants, false))
    ChatMeetingCoordinator.notifyChanged()
  }

  static updateSnapshotFromRoom(message: ChatMeetingMessage, room: RoomInfo): void {
    if (ChatMeetingCoordinator.ended.has(message.meetingID)) {
      return
    }
    const current = ChatMeetingCoordinator.session
    const active = current !== undefined && current.message.meetingID === message.meetingID &&
      room.roomID === message.roomID ? current : undefined
    const value = ChatMeetingCoordinator.snapshot(message)
    const canJoin = room.roomID === message.roomID
    if (canJoin && message.hasGroupContext() && room.roomOwner.userID.length > 0) {
      ChatMeetingCoordinator.attendancePublishers.set(message.meetingID, room.roomOwner.userID)
    }
    let count = -1
    if (active !== undefined) {
      count = Math.max(room.participantCount, active.participantIDs.length, active.joined ? 1 : 0)
      if (count <= 0) {
        count = value.participantCount
      }
    } else if (canJoin) {
      count = room.participantCount > 0 ? room.participantCount :
        ChatMeetingCoordinator.recentGroupParticipantCount(message)
    }
    const status = active !== undefined && active.createsRoom && !active.joined ?
      ChatMeetingStatus.STARTING :
      (active !== undefined || canJoin ? ChatMeetingStatus.RUNNING : ChatMeetingStatus.UNAVAILABLE)
    let participants = value.participants
    if (active === undefined && !canJoin) {
      participants = []
    } else if (participants.length === 0) {
      const owner = room.roomOwner
      const departed = ChatMeetingCoordinator.session === undefined &&
        ChatMeetingCoordinator.publishedEndNotices.has(message.meetingID)
      if (owner.userID.length > 0 && !departed) {
        participants = [new ChatMeetingPerson(owner.userID, owner.userName, owner.avatarURL)]
      }
    }
    ChatMeetingCoordinator.storeSnapshot(message,
      value.next(status, false, count, participants, active?.joined === true))
    ChatMeetingCoordinator.notifyChanged()
    if (active !== undefined && active.joined) {
      ChatMeetingCoordinator.queueGroupState(message, false)
    }
  }

  static recentGroupParticipantCount(message: ChatMeetingMessage): number {
    if (!message.hasGroupContext()) {
      return -1
    }
    const state = ChatMeetingCoordinator.groupStateSync.lastReceivedState(message.meetingID)
    if (state === undefined || !state.valid() || state.ended || state.roomID !== message.roomID) {
      return -1
    }
    const age = Date.now() / 1000 - state.updatedAt
    return age >= -5 && age < 30 ? state.participantCount : -1
  }

  private static observeParticipantEvents(current: ChatMeetingSession, store: RoomParticipantStore): void {
    const message = current.message
    if (current.participantListener !== undefined) {
      store.removeRoomParticipantListener(current.participantListener)
    }
    const listener = new RoomParticipantListener()
    listener.onParticipantJoined = (participant: RoomUser): void => {
      if (ChatMeetingCoordinator.session !== current || !current.joined) {
        return
      }
      ChatMeetingCoordinator.recordAttendance(message, [participant.userID])
      current.observedInRoomIDs.add(participant.userID)
      current.inactiveParticipants =
        current.inactiveParticipants.filter((person: ChatMeetingPerson): boolean => person.id !== participant.userID)
      current.callingParticipants =
        current.callingParticipants.filter((person: ChatMeetingPerson): boolean => person.id !== participant.userID)
      ChatMeetingCoordinator.notifyChanged()
    }
    listener.onParticipantLeft = (participant: RoomUser): void => {
      if (ChatMeetingCoordinator.session !== current || !current.joined ||
        !current.observedInRoomIDs.delete(participant.userID)) {
        return
      }
      ChatMeetingCoordinator.rememberInactive(
        [new ChatMeetingPerson(participant.userID, participant.userName, participant.avatarURL)], current)
      ChatMeetingCoordinator.notifyChanged()
    }
    store.addRoomParticipantListener(listener)
    current.participantListener = listener
  }

  private static observeRoomMembership(current: ChatMeetingSession, store: RoomParticipantStore): void {
    ChatMeetingCoordinator.syncMembership(current, store)
    current.subscriptionTimer = setInterval(() => {
      ChatMeetingCoordinator.syncMembership(current, store)
    }, MEMBERSHIP_SYNC_INTERVAL_MS)
  }

  private static syncMembership(current: ChatMeetingSession, store: RoomParticipantStore): void {
    if (ChatMeetingCoordinator.session !== current) {
      return
    }
    const message = current.message
    const room = RoomStore.shared().state.currentRoom
    const local = store.state.localParticipant
    if (room !== undefined && room.roomID === message.roomID && local !== undefined &&
      local.roomStatus === RoomParticipantStatus.inRoom) {
      ChatMeetingCoordinator.applyMembership(current, store, room, local)
      ChatMeetingCoordinator.syncPendingParticipants(current, store)
    } else if (current.joined && room?.roomID !== message.roomID) {
      ChatMeetingCoordinator.finishSession(current, false)
    }
  }

  private static applyMembership(current: ChatMeetingSession, store: RoomParticipantStore, room: RoomInfo,
    local: RoomParticipant): void {
    const message = current.message
    const firstJoin = !current.joined
    current.joined = true
    if (firstJoin) {
      current.joinedAt = Date.now()
    }
    current.lastOwnerID = room.roomOwner.userID
    if (message.hasGroupContext() && current.lastOwnerID.length > 0) {
      ChatMeetingCoordinator.attendancePublishers.set(message.meetingID, current.lastOwnerID)
    }
    const inRoom: RoomParticipant[] = store.state.participantList.toArray()
      .filter((item: RoomParticipant): boolean => item.roomStatus === RoomParticipantStatus.inRoom)
    const ids: string[] = []
    inRoom.forEach((item: RoomParticipant) => {
      if (ids.indexOf(item.userID) < 0) {
        ids.push(item.userID)
      }
    })
    if (ids.indexOf(local.userID) < 0) {
      ids.push(local.userID)
    }
    const changed = ids.length !== current.participantIDs.length ||
      ids.some((id: string): boolean => current.participantIDs.indexOf(id) < 0) ||
      room.participantCount !== current.lastParticipantCount
    current.participantIDs = ids
    ids.forEach((id: string) => current.outgoingInvitations.delete(id))
    ids.forEach((id: string) => current.observedInRoomIDs.add(id))
    ChatMeetingCoordinator.recordAttendance(message, ids)
    current.inactiveParticipants =
      current.inactiveParticipants.filter((person: ChatMeetingPerson): boolean => ids.indexOf(person.id) < 0)
    if (!changed && !firstJoin) {
      return
    }
    const incoming = inRoom.map((item: RoomParticipant): ChatMeetingPerson =>
    new ChatMeetingPerson(item.userID, item.userName, item.avatarURL))
    const old = ChatMeetingCoordinator.snapshot(message)
    const ordered = ChatMeetingPerson.ordered(incoming.length > 0 ? incoming :
      [new ChatMeetingPerson(local.userID, local.userName, local.avatarURL)], old.participants)
    current.lastParticipantCount = Math.max(room.participantCount, ids.length, 1)
    ChatMeetingCoordinator.storeSnapshot(message,
      old.next(ChatMeetingStatus.RUNNING, false, current.lastParticipantCount, ordered, true))
    ChatMeetingCoordinator.notifyChanged()
    ChatMeetingCoordinator.queueGroupState(message, false)
    if (firstJoin) {
      ChatMeetingCoordinator.inviteDirectPeer(current)
      if (current.createsRoom) {
        current.minimized = true
        ChatMeetingCoordinator.notifyChanged()
      }
    }
  }

  private static syncPendingParticipants(current: ChatMeetingSession, store: RoomParticipantStore): void {
    const pending: RoomParticipant[] = store.state.pendingParticipantList
    const calling = pending
      .filter((item: RoomParticipant): boolean => item.roomStatus === RoomParticipantStatus.inCalling)
      .map((item: RoomParticipant): ChatMeetingPerson =>
      new ChatMeetingPerson(item.userID, item.userName, item.avatarURL))
    const ordered = ChatMeetingPerson.ordered(calling, current.callingParticipants)
    const callingIDs = ordered.map((person: ChatMeetingPerson): string => person.id)
    callingIDs.forEach((id: string) => current.outgoingInvitations.delete(id))
    const previousInactive = current.inactiveParticipants
    current.inactiveParticipants =
      previousInactive.filter((person: ChatMeetingPerson): boolean => callingIDs.indexOf(person.id) < 0)
    ChatMeetingCoordinator.rememberInactive(pending
      .filter((item: RoomParticipant): boolean => item.roomStatus === RoomParticipantStatus.callRejected ||
        item.roomStatus === RoomParticipantStatus.callTimeout)
      .map((item: RoomParticipant): ChatMeetingPerson =>
      new ChatMeetingPerson(item.userID, item.userName, item.avatarURL)), current)
    const callingChanged = JSON.stringify(current.callingParticipants) !== JSON.stringify(ordered)
    const inactiveChanged = JSON.stringify(current.inactiveParticipants) !== JSON.stringify(previousInactive)
    if (callingChanged || inactiveChanged) {
      current.callingParticipants = ordered
      ChatMeetingCoordinator.notifyChanged()
    }
  }

  static rememberInactive(people: ChatMeetingPerson[], current: ChatMeetingSession): void {
    current.inactiveParticipants =
      ChatMeetingPerson.ordered(current.inactiveParticipants.concat(people), current.inactiveParticipants)
  }

  private static scheduleGroupHeartbeat(current: ChatMeetingSession, store: RoomParticipantStore): void {
    const message = current.message
    current.heartbeatTimer = setInterval(() => {
      const room = RoomStore.shared().state.currentRoom
      const local = store.state.localParticipant
      if (ChatMeetingCoordinator.session !== current || !current.joined ||
        ChatMeetingCoordinator.ended.has(message.meetingID) || room === undefined ||
        room.roomID !== message.roomID || local === undefined || local.roomStatus !== RoomParticipantStatus.inRoom) {
        return
      }
      const userID = ChatMeetingCoordinator.currentUserID()
      const canPublish = room.roomOwner.userID.length === 0 ?
        current.createsRoom && message.creatorID === userID : room.roomOwner.userID === userID
      if (canPublish) {
        ChatMeetingCoordinator.updateSnapshotFromRoom(message, room)
      }
    }, GROUP_HEARTBEAT_INTERVAL_MS)
  }

  static async openPushInvitation(payload: ChatMeetingPushInvitation): Promise<void> {
    ChatMeetingCoordinator.synchronizeAccount()
    const roomID = payload.roomID
    if (!ChatMeetingCoordinator.canEnter()) {
      return
    }
    const account = ChatMeetingCoordinator.accountKey
    const userID = ChatMeetingCoordinator.currentUserID()
    const expiresAt = Date.now() + ROOM_QUERY_TIMEOUT_MS
    const isCurrent = (): boolean => account === ChatMeetingCoordinator.accountKey && Date.now() < expiresAt &&
      ChatMeetingToastRouter.uiContext !== undefined
    try {
      const room = await RoomStore.shared().getRoomInfo(roomID)
      if (!isCurrent() || room.roomID !== roomID) {
        return
      }
      const call = await ChatMeetingCoordinator.findPendingMeetingInvitation(roomID, userID, isCurrent)
      if (!isCurrent()) {
        return
      }
      if (call !== undefined) {
        const title = room.roomName || payload.title || ChatMeetingCoordinator.stringOf($r('app.string.demo_meeting_meeting'))
        const local = ChatMeetingDirectCall.localMeeting(roomID, title, room.roomOwner.userName || payload.ownerName)
        const message = ChatMeetingCoordinator.knownMeetings.get(local.meetingID) ?? local
        ChatMeetingCoordinator.activateIncomingInvitation(new ChatMeetingLiveInvitation(message, room, call.caller,
          Date.now() + INVITATION_TIMEOUT_SECONDS * 1000, true, true))
        return
      }
    } catch (error) {
      if (isCurrent() && (error as ErrorInfo).code === 100004) {
        ChatMeetingCoordinator.toast($r('app.string.demo_meeting_ended'))
        return
      }
    }
    if (isCurrent()) {
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_query_failed'))
    }
  }

  private static async findPendingMeetingInvitation(roomID: string, userID: string,
    isCurrent: () => boolean): Promise<RoomCall | undefined> {
    const seen: Set<string> = new Set<string>()
    let cursor: string | undefined
    for (let page = 0; page < 10 && isCurrent(); page++) {
      const result = await RoomStore.shared().getPendingCalls(roomID, cursor)
      if (!isCurrent()) {
        return undefined
      }
      const call = result.data.find((item: RoomCall): boolean =>
        item.callee.userID === userID && item.status === RoomCallStatus.calling)
      if (call !== undefined) {
        return call
      }
      if (result.cursor.length === 0 || seen.has(result.cursor)) {
        break
      }
      seen.add(result.cursor)
      cursor = result.cursor
    }
    return undefined
  }

  static receiveInvitation(room: RoomInfo, call: RoomCall, payload: string): void {
    ChatMeetingCoordinator.synchronizeAccount()
    const sdkAppID = LoginStore.shared().sdkAppID
    const calleeID = call.callee.userID
    const callerID = call.caller.userID
    if (!ChatMeetingCoordinator.isLoggedIn() || sdkAppID <= 0 || calleeID.length === 0 ||
      callerID.length === 0 || callerID === calleeID) {
      return
    }
    const wire = ChatMeetingMessage.decode(payload)
    const wireMessage = wire !== undefined && wire.businessID === ChatMeetingMessage.INVITATION_ID &&
      wire.roomID === room.roomID ? wire : undefined
    const roomOnlyWire = wireMessage === undefined && ChatMeetingDirectCall.matches(payload, room.roomID)
    if (wireMessage === undefined && !roomOnlyWire) {
      return
    }
    let message = wireMessage
    if (`${sdkAppID}:${calleeID}` !== ChatMeetingCoordinator.accountKey) {
      return
    }
    if (message === undefined || !message.hasGroupContext()) {
      if (wireMessage !== undefined) {
        if (room.roomOwner.userID !== callerID) {
          return
        }
        message = wireMessage.localDirectInvitation(callerID, calleeID, ChatMeetingCoordinator.currentUserID())
      } else {
        const title = room.roomName.length > 0 ? room.roomName :
        ChatMeetingCoordinator.stringOf($r('app.string.demo_meeting_meeting'))
        message = ChatMeetingDirectCall.localMeeting(room.roomID, title, room.roomOwner.userName)
      }
    }
    if (message === undefined) {
      return
    }
    const invitation = new ChatMeetingLiveInvitation(message, room, call.caller,
      Date.now() + INVITATION_TIMEOUT_SECONDS * 1000, roomOnlyWire)
    ChatMeetingCoordinator.activateIncomingInvitation(invitation)
  }

  static alreadyInMeetingRoom(roomID: string): boolean {
    if (roomID.length === 0) {
      return false
    }
    const current = ChatMeetingCoordinator.session
    const joinedRoomID = current !== undefined && current.joined ? current.message.roomID : ''
    return roomID === joinedRoomID || roomID === RoomStore.shared().state.currentRoom?.roomID
  }

  private static activateIncomingInvitation(invitation: ChatMeetingLiveInvitation): void {
    const message = invitation.message
    const roomID = invitation.room.roomID
    if (invitation.expiresAt <= Date.now() || ChatMeetingCoordinator.ended.has(message.meetingID) ||
      ChatMeetingCoordinator.hasContextConflict(message)) {
      return
    }
    if (ChatMeetingCoordinator.alreadyInMeetingRoom(roomID)) {
      return
    }
    const existing = ChatMeetingCoordinator.incomingInvitation
    if (existing !== undefined && existing.room.roomID !== roomID) {
      RoomStore.shared().rejectCall(roomID, CallRejectionReason.inOtherRoom).catch((): void => {})
      return
    }
    if (existing !== undefined && existing.room.roomID === roomID) {
      if (existing.caller.userID === invitation.caller.userID) {
        return
      }
      existing.expiresAt = 0
    }
    if (ChatMeetingCoordinator.session !== undefined || ChatMeetingCoordinator.entryRequestID.length > 0 ||
      RoomStore.shared().state.currentRoom !== undefined ||
      CallStore.shared().state.selfInfo.status !== CallParticipantStatus.none) {
      RoomStore.shared().rejectCall(roomID, CallRejectionReason.inOtherRoom).catch((): void => {})
      return
    }
    ChatMeetingCoordinator.knownMeetings.set(message.meetingID, message)
    ChatMeetingCoordinator.incomingInvitation = invitation
    if (message.hasGroupContext()) {
      ChatMeetingCoordinator.refreshGroupState(message, ChatMeetingCoordinator.accountGeneration)
    }
    ChatMeetingCoordinator.publishIncomingDialog(invitation)
    setTimeout(() => {
      if (ChatMeetingCoordinator.incomingInvitation === invitation && ChatMeetingCoordinator.entryRequestID.length === 0) {
        ChatMeetingCoordinator.clearIncomingInvitation()
      }
    }, Math.max(invitation.expiresAt - Date.now(), 0))
  }

  private static publishIncomingDialog(invitation: ChatMeetingLiveInvitation): void {
    const message = invitation.message
    const owner = invitation.room.roomOwner
    const ownerID = owner.userID.length > 0 ? owner.userID : message.creatorID
    const caller = invitation.caller
    const people = ChatMeetingCoordinator.displayPeople([
      new ChatMeetingPerson(caller.userID, caller.userName, caller.avatarURL),
      new ChatMeetingPerson(ownerID, owner.userName.length > 0 ? owner.userName :
        (ownerID === message.creatorID ? message.creatorName : ''), owner.avatarURL)
    ])
    const count = invitation.room.participantCount > 0 ? invitation.room.participantCount :
    Math.max(ChatMeetingCoordinator.recentGroupParticipantCount(message), 0)
    AppStorage.setOrCreate('ChatMeetingIncomingTitle', invitation.room.roomName.length > 0 ?
      invitation.room.roomName : message.title)
    AppStorage.setOrCreate('ChatMeetingIncomingCaller', people.length > 0 ? people[0].displayName() : '')
    AppStorage.setOrCreate('ChatMeetingIncomingOwner', people.length > 1 ? people[1].displayName() : '')
    AppStorage.setOrCreate('ChatMeetingIncomingCount', count)
    AppStorage.setOrCreate('ChatMeetingIncomingResponding', false)
  }

  static acceptIncomingInvitation(): void {
    const invitation = ChatMeetingCoordinator.incomingInvitation
    if (invitation === undefined || ChatMeetingCoordinator.entryRequestID.length > 0) {
      return
    }
    const roomID = invitation.room.roomID
    if (ChatMeetingCoordinator.alreadyInMeetingRoom(roomID)) {
      ChatMeetingCoordinator.clearIncomingInvitation()
      return
    }
    const message = invitation.message
    if (ChatMeetingCoordinator.ended.has(message.meetingID) || !ChatMeetingCoordinator.canEnter(invitation)) {
      if (ChatMeetingCoordinator.incomingInvitation === invitation) {
        ChatMeetingCoordinator.clearIncomingInvitation()
        RoomStore.shared().rejectCall(roomID, CallRejectionReason.inOtherRoom).catch((): void => {})
      }
      return
    }
    AppStorage.setOrCreate('ChatMeetingIncomingResponding', true)
    ChatMeetingCoordinator.acceptInvitation(invitation)
  }

  private static acceptInvitation(invitation: ChatMeetingLiveInvitation): void {
    if (ChatMeetingCoordinator.entryRequestID.length > 0) {
      return
    }
    const candidate = ChatMeetingCoordinator.knownMeetings.get(invitation.message.meetingID)
    const message = invitation.roomOnlyWire && candidate?.roomID === invitation.room.roomID ? candidate : invitation.message
    const roomID = invitation.room.roomID
    ChatMeetingCoordinator.syncKnownMeeting(message)
    const requestID = `${Date.now()}_${Math.floor(Math.random() * 1000)}`
    ChatMeetingCoordinator.entryRequestID = requestID
    const generation = ChatMeetingCoordinator.accountGeneration
    let settled = false
    const timer = setTimeout(() => {
      if (settled || generation !== ChatMeetingCoordinator.accountGeneration ||
        ChatMeetingCoordinator.entryRequestID !== requestID) {
        return
      }
      settled = true
      ChatMeetingCoordinator.entryRequestID = ''
      ChatMeetingCoordinator.clearIncomingInvitation()
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_query_failed'))
    }, ROOM_QUERY_TIMEOUT_MS * 2)
    RoomStore.shared().acceptCall(roomID)
      .then((): void => {
        if (settled || generation !== ChatMeetingCoordinator.accountGeneration ||
          ChatMeetingCoordinator.entryRequestID !== requestID) {
          if (settled && generation === ChatMeetingCoordinator.accountGeneration &&
            ChatMeetingCoordinator.entryRequestID.length === 0 && ChatMeetingCoordinator.session === undefined &&
            RoomStore.shared().state.currentRoom?.roomID === roomID) {
            RoomStore.shared().leaveRoom().catch((): void => {})
          }
          return
        }
        settled = true
        clearTimeout(timer)
        ChatMeetingCoordinator.entryRequestID = ''
        const stillPending = ChatMeetingCoordinator.incomingInvitation === invitation
        if (stillPending) {
          ChatMeetingCoordinator.clearIncomingInvitation()
        }
        const joinedRoomID = RoomStore.shared().state.currentRoom?.roomID
        if (!stillPending || ChatMeetingCoordinator.ended.has(message.meetingID)) {
          if (joinedRoomID === roomID) {
            RoomStore.shared().leaveRoom().catch((): void => {})
          }
          return
        }
        if (joinedRoomID !== undefined && joinedRoomID !== roomID) {
          ChatMeetingCoordinator.toast($r('app.string.demo_meeting_busy'))
          return
        }
        ChatMeetingCoordinator.openAcceptedMeeting(message, joinedRoomID === roomID)
      })
      .catch(async (error: Error): Promise<void> => {
        const isCurrent = (): boolean => !settled && generation === ChatMeetingCoordinator.accountGeneration &&
          ChatMeetingCoordinator.entryRequestID === requestID && ChatMeetingCoordinator.incomingInvitation === invitation
        if (!isCurrent()) {
          return
        }
        let validOffline = false
        if (invitation.offline && (error as ErrorInfo).code === -2311) {
          try {
            const call = await ChatMeetingCoordinator.findPendingMeetingInvitation(roomID,
              ChatMeetingCoordinator.currentUserID(), isCurrent)
            validOffline = call !== undefined
          } catch (queryError) {
            validOffline = false
          }
        }
        if (!isCurrent()) {
          return
        }
        settled = true
        clearTimeout(timer)
        ChatMeetingCoordinator.entryRequestID = ''
        if (validOffline && ChatMeetingToastRouter.uiContext !== undefined &&
          !ChatMeetingCoordinator.ended.has(message.meetingID) && ChatMeetingCoordinator.canEnter(invitation)) {
          ChatMeetingCoordinator.clearIncomingInvitation()
          ChatMeetingCoordinator.openAcceptedMeeting(message, false)
          return
        }
        ChatMeetingCoordinator.clearIncomingInvitation()
        ChatMeetingCoordinator.toast($r('app.string.demo_meeting_query_failed'))
      })
  }

  private static openAcceptedMeeting(message: ChatMeetingMessage, alreadyJoined: boolean): void {
    const current = new ChatMeetingSession(message, false, alreadyJoined)
    ChatMeetingCoordinator.session = current
    ChatMeetingCoordinator.knownMeetings.set(message.meetingID, message)
    ChatMeetingCoordinator.storeSnapshot(message, ChatMeetingCoordinator.snapshot(message)
      .next(ChatMeetingStatus.RUNNING, true, ChatMeetingCoordinator.snapshot(message).participantCount,
        ChatMeetingCoordinator.snapshot(message).participants, false))
    ChatMeetingCoordinator.notifyChanged()
    ChatMeetingCoordinator.launchHost(current)
  }

  static declineIncomingInvitation(): void {
    const invitation = ChatMeetingCoordinator.incomingInvitation
    if (invitation === undefined || ChatMeetingCoordinator.entryRequestID.length > 0) {
      return
    }
    ChatMeetingCoordinator.clearIncomingInvitation()
    if (!ChatMeetingCoordinator.alreadyInMeetingRoom(invitation.room.roomID)) {
      RoomStore.shared().rejectCall(invitation.room.roomID, CallRejectionReason.rejected).catch((): void => {})
    }
  }

  static clearIncomingInvitation(): void {
    ChatMeetingCoordinator.incomingInvitation = undefined
    AppStorage.setOrCreate('ChatMeetingIncomingTitle', '')
    AppStorage.setOrCreate('ChatMeetingIncomingCaller', '')
    AppStorage.setOrCreate('ChatMeetingIncomingOwner', '')
    AppStorage.setOrCreate('ChatMeetingIncomingCount', 0)
    AppStorage.setOrCreate('ChatMeetingIncomingResponding', false)
  }

  static dismissIncomingRoom(roomID: string): void {
    const invitation = ChatMeetingCoordinator.incomingInvitation
    if (invitation !== undefined && invitation.room.roomID === roomID) {
      ChatMeetingCoordinator.clearIncomingInvitation()
    }
  }

  static stringOf(resource: Resource): string {
    const context = ChatMeetingToastRouter.uiContext
    if (context === undefined) {
      return ''
    }
    try {
      return context.getHostContext()?.resourceManager.getStringSync(resource.id) ?? ''
    } catch (error) {
      return ''
    }
  }

  static minimize(): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined) {
      return
    }
    if (current.minimized) {
      return
    }
    current.minimized = true
    ChatMeetingCoordinator.notifyChanged()
  }

  static onMeetingHostVisible(): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined) {
      return
    }
    if (!current.minimized) {
      return
    }
    current.minimized = false
    ChatMeetingCoordinator.notifyChanged()
  }

  static onMeetingHostStopped(): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined || current.minimized) {
      return
    }
    current.minimized = true
    ChatMeetingCoordinator.notifyChanged()
  }

  static onChatActivityResumed(): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined || current.releasing) {
      return
    }
    if (current.minimized) {
      return
    }
    current.minimized = true
    ChatMeetingCoordinator.notifyChanged()
  }

  static restore(): void {
    ChatMeetingCoordinator.synchronizeAccount()
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined || current.releasing) {
      return
    }
    if (RoomStore.shared().state.currentRoom?.roomID !== current.message.roomID) {
      ChatMeetingCoordinator.finishSession(current, current.endedConfirmed)
      return
    }
    current.minimized = false
    if (!current.hosted) {
      ChatMeetingCoordinator.launchHost(current)
    }
    ChatMeetingCoordinator.notifyChanged()
  }

  static onHostClose(): boolean {
    const current = ChatMeetingCoordinator.session
    if (current === undefined) {
      return true
    }
    const room = RoomStore.shared().state.currentRoom
    const local = RoomParticipantStore.create(current.message.roomID).state.localParticipant
    if (room !== undefined && room.roomID === current.message.roomID && local !== undefined &&
      local.roomStatus === RoomParticipantStatus.inRoom) {
      if (!current.joined) {
        current.joined = true
        current.joinedAt = Date.now()
      }
      current.lastOwnerID = room.roomOwner.userID
      ChatMeetingCoordinator.updateSnapshotFromRoom(current.message, room)
      ChatMeetingCoordinator.storeSnapshot(current.message, ChatMeetingCoordinator.snapshot(current.message)
        .next(ChatMeetingStatus.RUNNING, false, ChatMeetingCoordinator.snapshot(current.message).participantCount,
          ChatMeetingCoordinator.snapshot(current.message).participants, true))
      current.minimized = true
      ChatMeetingCoordinator.notifyChanged()
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_still_in_meeting'))
      return false
    }
    if (current.createsRoom && !current.joined) {
      current.endedConfirmed = true
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_start_failed'))
      ChatMeetingCoordinator.finishSession(current, true)
    } else {
      ChatMeetingCoordinator.finishSession(current, current.endedConfirmed)
    }
    return true
  }

  static onMeetingViewUnavailable(): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined) {
      return
    }
    if (current.joined && ChatMeetingCoordinator.hasActiveMembership(current.message)) {
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_query_failed'))
      return
    }
    if (current.createsRoom) {
      ChatMeetingCoordinator.onHostClose()
    } else {
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_query_failed'))
      ChatMeetingCoordinator.recoverLostHost(current)
    }
  }

  static onHostDestroyed(): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined) {
      return
    }
    current.hosted = false
    current.launching = false
    if (current.joined && ChatMeetingCoordinator.hasActiveMembership(current.message)) {
      current.minimized = true
      ChatMeetingCoordinator.notifyChanged()
      return
    }
    ChatMeetingCoordinator.recoverLostHost(current)
  }

  private static recoverLostHost(current: ChatMeetingSession): void {
    if (ChatMeetingCoordinator.session !== current || current.releasing) {
      return
    }
    if (RoomStore.shared().state.currentRoom?.roomID !== current.message.roomID) {
      ChatMeetingCoordinator.finishSession(current, current.endedConfirmed)
      return
    }
    current.releasing = true
    const generation = ChatMeetingCoordinator.accountGeneration
    RoomStore.shared().leaveRoom()
      .then((): void => {
        if (!ChatMeetingCoordinator.isCurrentSession(current, generation)) {
          return
        }
        current.releasing = false
        ChatMeetingCoordinator.finishSession(current, current.endedConfirmed)
      })
      .catch((): void => {
        if (!ChatMeetingCoordinator.isCurrentSession(current, generation)) {
          return
        }
        current.releasing = false
        if (ChatMeetingCoordinator.hasActiveMembership(current.message)) {
          current.joined = true
          if (current.joinedAt === 0) {
            current.joinedAt = Date.now()
          }
          current.minimized = true
        }
        ChatMeetingCoordinator.toast($r('app.string.demo_meeting_still_in_meeting'))
        ChatMeetingCoordinator.notifyChanged()
      })
  }

  static isCurrentSession(current: ChatMeetingSession, generation: number): boolean {
    return generation === ChatMeetingCoordinator.accountGeneration && ChatMeetingCoordinator.session === current
  }

  static closeSessionUI(current: ChatMeetingSession): void {
    current.invitationFailure = undefined
    ChatMeetingCoordinator.closeInvitePicker()
    ChatMeetingCoordinator.announcementFailureShown = false
    AppStorage.setOrCreate('ChatMeetingAnnouncementFailure', '')
    if (current.subscriptionTimer !== undefined) {
      clearInterval(current.subscriptionTimer)
      current.subscriptionTimer = undefined
    }
    if (current.heartbeatTimer !== undefined) {
      clearInterval(current.heartbeatTimer)
      current.heartbeatTimer = undefined
    }
    if (current.participantListener !== undefined && current.participantStore !== undefined) {
      current.participantStore.removeRoomParticipantListener(current.participantListener)
    }
    current.participantListener = undefined
    current.participantStore = undefined
    current.hosted = false
    ChatMeetingCoordinator.openRequest = undefined
  }

  static toast(message: ResourceStr): void {
    const context = ChatMeetingToastRouter.uiContext
    if (context === undefined) {
      return
    }
    context.getPromptAction().showToast({ message: message, duration: TOAST_DURATION_MS })
  }

  static register(): void {
    if (ChatMeetingCoordinator.registered) {
      return
    }
    ChatMeetingCoordinator.registered = true
    const listener = new RoomListener()
    listener.onCallReceived = (roomInfo: RoomInfo, call: RoomCall, extensionInfo: string): void => {
      ChatMeetingCoordinator.receiveInvitation(roomInfo, call, extensionInfo)
    }
    listener.onCallAccepted = (roomInfo: RoomInfo, call: RoomCall): void => {
      ChatMeetingCoordinator.handleOutgoingCallFinished(roomInfo.roomID, call)
    }
    listener.onCallTimeout = (roomInfo: RoomInfo, call: RoomCall): void => {
      ChatMeetingCoordinator.dismissIncomingRoom(roomInfo.roomID)
      ChatMeetingCoordinator.handleUnansweredCall(roomInfo.roomID, call)
    }
    listener.onCallRejected = (roomInfo: RoomInfo, call: RoomCall): void => {
      ChatMeetingCoordinator.handleUnansweredCall(roomInfo.roomID, call)
    }
    listener.onCallCancelled = (roomInfo: RoomInfo, call: RoomCall): void => {
      ChatMeetingCoordinator.dismissIncomingRoom(roomInfo.roomID)
      ChatMeetingCoordinator.handleOutgoingCallFinished(roomInfo.roomID, call)
    }
    listener.onCallRevokedByAdmin = (roomInfo: RoomInfo, call: RoomCall): void => {
      ChatMeetingCoordinator.handleOutgoingCallFinished(roomInfo.roomID, call)
    }
    listener.onRoomEnded = (roomInfo: RoomInfo): void => {
      ChatMeetingCoordinator.dismissIncomingRoom(roomInfo.roomID)
      const current = ChatMeetingCoordinator.session
      if (current !== undefined && current.message.roomID === roomInfo.roomID) {
        current.endedConfirmed = true
        ChatMeetingCoordinator.finishSession(current, true)
        return
      }
      ChatMeetingCoordinator.knownMeetings.forEach((known: ChatMeetingMessage) => {
        if (known.roomID === roomInfo.roomID) {
          ChatMeetingCoordinator.markEnded(known)
        }
      })
    }
    listener.onCallHandledByOtherDevice = (roomInfo: RoomInfo): void => {
      ChatMeetingCoordinator.dismissIncomingRoom(roomInfo.roomID)
    }
    RoomStore.shared().addRoomListener(listener)
    const callListener = new CallEventListener()
    callListener.onCallReceived = (): void => {
      if (ChatMeetingCoordinator.hasMeetingActivity()) {
        CallStore.shared().reject().catch((): void => {})
      }
    }
    CallStore.shared().addListener(callListener)
    const groupListener: V2TIMGroupListener = {
      onGroupAttributeChanged: (groupID: string, attributes: Map<string, string>): void => {
        ChatMeetingCoordinator.synchronizeAccount()
        if (ChatMeetingCoordinator.accountKey.length === 0 || !attributes.has(ChatMeetingGroupState.ATTRIBUTE_KEY)) {
          return
        }
        const states = ChatMeetingGroupState.decodeStates(attributes.get(ChatMeetingGroupState.ATTRIBUTE_KEY) ?? '')
        ChatMeetingCoordinator.knownMeetings.forEach((message: ChatMeetingMessage, id: string): void => {
          const state = states.get(id)
          if (state !== undefined && groupIDOf(message.conversationID) === groupID) {
            ChatMeetingCoordinator.applyGroupState(state, message)
          }
        })
      }
    }
    V2TIMManager.getInstance().addGroupListener(groupListener)
    LoginStore.shared().loginEventEmitter.subscribe(ChatMeetingCoordinator.loginEventOwner, (event: LoginEvent): void => {
      if (event === LoginEvent.KICKED_OFFLINE || event === LoginEvent.LOGIN_EXPIRED) {
        ChatMeetingCoordinator.resetAccount('')
      }
    })
    const messageListener: V2TIMAdvancedMsgListener = {
      onRecvNewMessage: (raw: V2TIMMessage): void => {
        const wire = decodeMeetingMessage(raw)
        if (wire === undefined) {
          return
        }
        ChatMeetingCoordinator.synchronizeAccount()
        if (ChatMeetingCoordinator.accountKey.length === 0) {
          return
        }
        if ((raw.groupID ?? '').length > 0) {
          const known = ChatMeetingCoordinator.knownMeetings.get(wire.meetingID)
          if (known !== undefined && applyAttendanceNotice(wire, raw, known,
            ChatMeetingCoordinator.attendancePublishers.get(wire.meetingID) ?? '')) {
            ChatMeetingCoordinator.recordAttendance(known, wire.attendeeIDs)
            ChatMeetingCoordinator.syncedAttendance.add(wire.meetingID)
            ChatMeetingCoordinator.notifyChanged()
          }
          return
        }
        const message = wire.localDirectIMInvitation(raw.sender, raw.userID ?? '', raw.isSelf,
          ChatMeetingCoordinator.currentUserID())
        if (message !== undefined && !ChatMeetingCoordinator.hasContextConflict(message)) {
          ChatMeetingCoordinator.syncKnownMeeting(message)
        }
      }
    }
    V2TIMManager.getMessageManager().addAdvancedMsgListener(messageListener)
  }

  static confirmEnd(current: ChatMeetingSession, generation: number, attempts: number): void {
    const message = current.message
    if (generation !== ChatMeetingCoordinator.accountGeneration || ChatMeetingCoordinator.ended.has(message.meetingID)) {
      return
    }
    RoomStore.shared().getRoomInfo(message.roomID)
      .then((info: RoomInfo): void => {
        if (generation !== ChatMeetingCoordinator.accountGeneration ||
          ChatMeetingCoordinator.session?.message.meetingID === message.meetingID) {
          return
        }
        const groupCount = ChatMeetingCoordinator.groupStateSync.lastReceivedState(message.meetingID)?.participantCount ?? 1
        if (info.participantCount === 0 && current.lastParticipantCount === 1 && groupCount <= 1) {
          ChatMeetingCoordinator.markEnded(message)
          if (current.announced) {
            ChatMeetingCoordinator.notifyEnd(current.message)
          }
          return
        }
        ChatMeetingCoordinator.updateSnapshotFromRoom(message, info)
        if (info.roomID === message.roomID) {
          ChatMeetingCoordinator.refreshOutsideMeetingRoster(message, generation, info.participantCount)
        }
        if (attempts > 1) {
          setTimeout(() => ChatMeetingCoordinator.confirmEnd(current, generation, attempts - 1), 2000)
        }
      })
      .catch((error: Error): void => {
        if (generation !== ChatMeetingCoordinator.accountGeneration ||
          ChatMeetingCoordinator.session?.message.meetingID === message.meetingID) {
          return
        }
        const code = ((error as ErrorInfo).code ?? -1)
        if (code === 100004) {
          ChatMeetingCoordinator.markEnded(message)
          const isOwner = current.lastOwnerID === ChatMeetingCoordinator.currentUserID()
          if (current.announced && (current.lastParticipantCount === 1 || isOwner)) {
            ChatMeetingCoordinator.notifyEnd(current.message)
          }
        } else if (attempts > 1) {
          setTimeout(() => ChatMeetingCoordinator.confirmEnd(current, generation, attempts - 1), 2000)
        }
      })
  }

  static markEnded(message: ChatMeetingMessage): void {
    ChatMeetingCoordinator.dismissIncomingRoom(message.roomID)
    ChatMeetingCoordinator.rosterSync.stopTrackingDeparture(message.meetingID)
    const first = !ChatMeetingCoordinator.ended.has(message.meetingID)
    ChatMeetingCoordinator.ended.add(message.meetingID)
    ChatMeetingCoordinator.persistEnded()
    ChatMeetingCoordinator.storeSnapshot(message, ChatMeetingCoordinator.snapshot(message)
      .next(ChatMeetingStatus.ENDED, false, -1, [], false))
    AppStorage.setOrCreate('ChatMeetingEndedID', message.meetingID)
    if (first) {
      ChatMeetingCoordinator.refreshMeetingAttendance(message)
      ChatMeetingCoordinator.notifyChanged()
    }
  }

  private static refreshMeetingAttendance(message: ChatMeetingMessage): void {
    const id = message.meetingID
    const now = Date.now()
    const previous = ChatMeetingCoordinator.attendanceRequests.get(id) ?? 0
    if (!message.hasGroupContext() || ChatMeetingCoordinator.accountKey.length === 0 ||
      ChatMeetingCoordinator.syncedAttendance.has(id) || now - previous < 60000) {
      return
    }
    ChatMeetingCoordinator.attendanceRequests.set(id, now)
    const generation = ChatMeetingCoordinator.accountGeneration
    const isCurrent = (): boolean => generation === ChatMeetingCoordinator.accountGeneration &&
      ChatMeetingCoordinator.attendanceRequests.get(id) === now && !ChatMeetingCoordinator.syncedAttendance.has(id)
    refreshAttendance(message, ChatMeetingCoordinator.attendancePublishers.get(id) ?? '', isCurrent)
      .then((ids: string[]): void => {
        if (isCurrent() && ids.length > 0) {
          ChatMeetingCoordinator.recordAttendance(message, ids)
          ChatMeetingCoordinator.syncedAttendance.add(id)
          ChatMeetingCoordinator.notifyChanged()
        }
      })
      .catch((): void => {})
  }

  static notifyEnd(message: ChatMeetingMessage): void {
    if (!message.hasGroupContext()) {
      return
    }
    ChatMeetingCoordinator.queueGroupState(message, true)
    if (ChatMeetingCoordinator.publishedEndNotices.has(message.meetingID)) {
      return
    }
    ChatMeetingCoordinator.publishedEndNotices.add(message.meetingID)
    const attendees = ChatMeetingCoordinator.attendeeIDs(message)
    const notice = message.endNotice(attendees)
    ChatMeetingCoordinator.sendMessage(notice, (success: boolean) => {
      if (!success) {
        ChatMeetingCoordinator.publishedEndNotices.delete(message.meetingID)
      }
    })
  }

  static finishSession(current: ChatMeetingSession, didEnd: boolean): void {
    if (ChatMeetingCoordinator.session !== current) {
      return
    }
    const generation = ChatMeetingCoordinator.accountGeneration
    ChatMeetingCoordinator.session = undefined
    if (!didEnd && current.joined && !ChatMeetingCoordinator.ended.has(current.message.meetingID)) {
      ChatMeetingCoordinator.applyRosterAfterLeaving(current.message)
    }
    ChatMeetingCoordinator.closeSessionUI(current)
    ChatMeetingCoordinator.notifyChanged()
    if (didEnd) {
      ChatMeetingCoordinator.markEnded(current.message)
      const isOwner = current.lastOwnerID === ChatMeetingCoordinator.currentUserID()
      if (current.announced && (isOwner || (current.createsRoom && !current.joined))) {
        ChatMeetingCoordinator.notifyEnd(current.message)
      }
    } else {
      if (current.joined && current.message.hasGroupContext() &&
        !ChatMeetingCoordinator.ended.has(current.message.meetingID)) {
        ChatMeetingCoordinator.refreshGroupState(current.message, generation)
      }
      ChatMeetingCoordinator.confirmEnd(current, generation, 3)
    }
  }

  static applyRosterAfterLeaving(message: ChatMeetingMessage): void {
    ChatMeetingCoordinator.rosterSync.markLeft(message.meetingID)
    const localID = ChatMeetingCoordinator.currentUserID()
    const current = ChatMeetingCoordinator.snapshot(message)
    const known = ChatMeetingCoordinator.groupStateSync.lastReceivedState(message.meetingID)
    const cached = known !== undefined && !known.ended && known.roomID === message.roomID ? known : undefined
    const retained = current.participants.filter((person: ChatMeetingPerson): boolean => person.id !== localID)
    let participants = retained
    if (cached !== undefined) {
      const roster = cached.rosterParticipants()
      if (roster.filter((person: ChatMeetingPerson): boolean => person.id !== localID).length > retained.length) {
        participants = selectOutsideMeetingRoster(retained, roster, cached.participantCount, localID, false)
      }
    }
    ChatMeetingCoordinator.storeSnapshot(message,
      current.next(current.status, current.busy, current.participantCount, participants, current.joined))
  }

  static refreshOutsideMeetingRoster(message: ChatMeetingMessage, generation: number, count: number): void {
    const id = message.meetingID
    if (count <= 0 || !ChatMeetingCoordinator.canApplyOutsideRoster(message, generation) ||
      ChatMeetingCoordinator.rosterSync.isLoading(id)) {
      return
    }
    const token = Date.now() + Math.random()
    ChatMeetingCoordinator.rosterSync.track(id, token)
    const store = RoomParticipantStore.create(message.roomID)
    const localID = ChatMeetingCoordinator.currentUserID()
    let timedOut = false
    const timer = setTimeout(() => {
      timedOut = true
      ChatMeetingCoordinator.rosterSync.untrack(id, token)
    }, ROOM_QUERY_TIMEOUT_MS)
    readMeetingRoster(count, localID, (cursor: string): Promise<MeetingRosterPage | undefined> =>
    store.getParticipantList(cursor.length > 0 ? cursor : undefined)
      .then((result: ListResult<RoomParticipant>): MeetingRosterPage | undefined => {
        const people = result.data
          .filter((item: RoomParticipant): boolean => item.roomStatus === RoomParticipantStatus.inRoom)
          .map((item: RoomParticipant): ChatMeetingPerson =>
          new ChatMeetingPerson(item.userID, item.userName, item.avatarURL))
        return new MeetingRosterPage(people, result.cursor)
      })
      .catch((): MeetingRosterPage | undefined => undefined))
      .then((participants: ChatMeetingPerson[] | undefined): void => {
        clearTimeout(timer)
        const tracked = ChatMeetingCoordinator.rosterSync.isTracked(id, token)
        ChatMeetingCoordinator.rosterSync.untrack(id, token)
        if (timedOut || !tracked || participants === undefined ||
          !ChatMeetingCoordinator.canApplyOutsideRoster(message, generation)) {
          return
        }
        const value = ChatMeetingCoordinator.snapshot(message)
        const expected = value.participantCount > 0 ? value.participantCount : count
        const displayed = selectOutsideMeetingRoster(value.participants, participants, expected, localID,
          participants.length >= expected)
        if (JSON.stringify(displayed) !== JSON.stringify(value.participants)) {
          ChatMeetingCoordinator.storeSnapshot(message, value.next(value.status, value.busy,
            value.participantCount, displayed, value.joined))
          ChatMeetingCoordinator.notifyChanged()
        }
      })
  }

  static handleOutgoingCallFinished(roomID: string, call: RoomCall): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined || current.message.roomID !== roomID) {
      return
    }
    if (call.caller.userID !== ChatMeetingCoordinator.currentUserID()) {
      return
    }
    if (current.outgoingInvitations.delete(call.callee.userID)) {
      ChatMeetingCoordinator.notifyChanged()
    }
  }

  static handleUnansweredCall(roomID: string, call: RoomCall): void {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined || current.message.roomID !== roomID) {
      return
    }
    if (call.caller.userID !== ChatMeetingCoordinator.currentUserID()) {
      return
    }
    current.outgoingInvitations.delete(call.callee.userID)
    current.callingParticipants =
      current.callingParticipants.filter((person: ChatMeetingPerson): boolean => person.id !== call.callee.userID)
    if (current.participantIDs.indexOf(call.callee.userID) < 0) {
      ChatMeetingCoordinator.rememberInactive(
        [new ChatMeetingPerson(call.callee.userID, call.callee.userName, call.callee.avatarURL)], current)
    }
    ChatMeetingCoordinator.notifyChanged()
  }

  static displayPeople(people: ChatMeetingPerson[]): ChatMeetingPerson[] {
    if (ChatMeetingCoordinator.accountKey.length > 0) {
      const now = Date.now()
      const lookup = ChatMeetingCoordinator.profileLookup
      const missing: string[] = []
      people.forEach((person: ChatMeetingPerson) => {
        if (person.id.length === 0 || lookup.profileRequests.has(person.id) || missing.indexOf(person.id) >= 0) {
          return
        }
        if (now < (lookup.profileRetryAfter.get(person.id) ?? 0)) {
          return
        }
        const fetchedAt = lookup.profileFetchedAt.get(person.id)
        if (fetchedAt !== undefined && now - fetchedAt < PROFILE_CACHE_LIFETIME_MS) {
          return
        }
        missing.push(person.id)
      })
      for (let i = 0; i < missing.length; i += 100) {
        ChatMeetingCoordinator.requestProfiles(missing.slice(i, i + 100))
      }
    }
    return people.map((person: ChatMeetingPerson): ChatMeetingPerson => {
      const profile = ChatMeetingCoordinator.profileLookup.profileCache.get(person.id)
      const name = profile !== undefined && profile.name.trim().length > 0 ? profile.name : person.name
      const avatar = profile !== undefined && profile.avatar.trim().length > 0 ? profile.avatar : person.avatar
      return new ChatMeetingPerson(person.id, name, avatar)
    })
  }

  private static requestProfiles(ids: string[]): void {
    if (ids.length === 0) {
      return
    }
    const request = `${Date.now()}_${Math.floor(Math.random() * 100000)}`
    const generation = ChatMeetingCoordinator.accountGeneration
    ids.forEach((id: string) => ChatMeetingCoordinator.profileLookup.profileRequests.set(id, request))
    setTimeout(() => ChatMeetingCoordinator.completeProfiles(undefined, ids, request, generation),
    ROOM_QUERY_TIMEOUT_MS)
    V2TIMManager.getInstance().getUsersInfo(ids)
      .then((profiles: V2TIMUserFullInfo[]): void =>
      ChatMeetingCoordinator.completeProfiles(profiles, ids, request, generation))
      .catch((): void => ChatMeetingCoordinator.completeProfiles(undefined, ids, request, generation))
  }

  private static completeProfiles(profiles: V2TIMUserFullInfo[] | undefined, ids: string[], request: string,
    generation: number): void {
    if (generation !== ChatMeetingCoordinator.accountGeneration) {
      return
    }
    const now = Date.now()
    const lookup = ChatMeetingCoordinator.profileLookup
    let updated = false
    ids.forEach((id: string) => {
      if (lookup.profileRequests.get(id) !== request) {
        return
      }
      lookup.profileRequests.delete(id)
      const profile = (profiles ?? []).find((item: V2TIMUserFullInfo): boolean => item.userID === id)
      if (profile !== undefined) {
        const person = new ChatMeetingPerson(id, profile.nickName ?? '', profile.faceURL ?? '')
        const cached = lookup.profileCache.get(id)
        if (cached === undefined || cached.name !== person.name || cached.avatar !== person.avatar) {
          updated = true
        }
        lookup.profileCache.set(id, person)
        lookup.profileFetchedAt.set(id, now)
        lookup.profileRetryAfter.delete(id)
      } else {
        lookup.profileRetryAfter.set(id, now + PROFILE_RETRY_DELAY_MS)
      }
    })
    if (updated) {
      ChatMeetingCoordinator.notifyChanged()
    }
  }

  private static canApplyOutsideRoster(message: ChatMeetingMessage, generation: number): boolean {
    return generation === ChatMeetingCoordinator.accountGeneration &&
      ChatMeetingCoordinator.rosterSync.hasLeft(message.meetingID) &&
      !ChatMeetingCoordinator.ended.has(message.meetingID) &&
      ChatMeetingCoordinator.session?.message.roomID !== message.roomID &&
      RoomStore.shared().state.currentRoom?.roomID !== message.roomID
  }

  static refreshGroupState(message: ChatMeetingMessage, generation: number): void {
    if (!message.hasGroupContext()) {
      return
    }
    ChatMeetingCoordinator.readAttributes(groupIDOf(message.conversationID), [ChatMeetingGroupState.ATTRIBUTE_KEY],
      (attributes: Map<string, string> | undefined): void => {
        if (generation !== ChatMeetingCoordinator.accountGeneration || attributes === undefined) {
          return
        }
        const states = ChatMeetingGroupState.decodeStates(attributes.get(ChatMeetingGroupState.ATTRIBUTE_KEY) ?? '')
        const state = states.get(message.meetingID)
        if (state !== undefined) {
          ChatMeetingCoordinator.applyGroupState(state, message)
        }
      })
  }

  static applyGroupState(state: ChatMeetingGroupState, message: ChatMeetingMessage): void {
    if (state.meetingID !== message.meetingID || state.roomID !== message.roomID ||
      !ChatMeetingCoordinator.groupStateSync.rememberRemoteState(state)) {
      return
    }
    if (state.ended) {
      const current = ChatMeetingCoordinator.session
      const active = current !== undefined && current.message.meetingID === message.meetingID ? current : undefined
      if (active !== undefined && active.joined && RoomStore.shared().state.currentRoom?.roomID === message.roomID) {
        ChatMeetingCoordinator.confirmRemoteEnd(active)
      } else {
        ChatMeetingCoordinator.markEnded(message)
        if (active !== undefined) {
          ChatMeetingCoordinator.finishSession(active, true)
        }
      }
    } else if (!ChatMeetingCoordinator.ended.has(message.meetingID)) {
      const value = ChatMeetingCoordinator.snapshot(message)
      const departedUserID = ChatMeetingCoordinator.rosterSync.hasLeft(message.meetingID) ?
      ChatMeetingCoordinator.currentUserID() : ''
      const count = !value.joined && value.status === ChatMeetingStatus.RUNNING && !value.hasCount() ?
      ChatMeetingCoordinator.recentGroupParticipantCount(message) : value.participantCount
      const participants = value.joined ? value.participants : selectOutsideMeetingRoster(value.participants,
        state.rosterParticipants(), Math.max(state.participantCount, value.participantCount), departedUserID, false)
      ChatMeetingCoordinator.storeSnapshot(message,
        value.next(value.status, value.busy, count, participants, value.joined))
      ChatMeetingCoordinator.notifyChanged()
    }
  }

  private static confirmRemoteEnd(current: ChatMeetingSession): void {
    if (current.releasing || ChatMeetingCoordinator.session !== current) {
      return
    }
    const generation = ChatMeetingCoordinator.accountGeneration
    RoomStore.shared().getRoomInfo(current.message.roomID)
      .then((info: RoomInfo): void => {
        if (ChatMeetingCoordinator.isCurrentSession(current, generation) && info.participantCount > 0) {
          ChatMeetingCoordinator.groupStateSync.forgetRemoteState(current.message.meetingID)
          ChatMeetingCoordinator.updateSnapshotFromRoom(current.message, info)
        }
      })
      .catch((error: Error): void => {
        const code = ((error as ErrorInfo).code ?? -1)
        if (!ChatMeetingCoordinator.isCurrentSession(current, generation) || code !== 100004) {
          return
        }
        current.endedConfirmed = true
        current.releasing = true
        RoomStore.shared().leaveRoom()
          .then((): void => {
            if (ChatMeetingCoordinator.isCurrentSession(current, generation)) {
              current.releasing = false
              ChatMeetingCoordinator.finishSession(current, true)
            }
          })
          .catch((): void => {
            if (!ChatMeetingCoordinator.isCurrentSession(current, generation)) {
              return
            }
            current.releasing = false
            if (RoomStore.shared().state.currentRoom?.roomID !== current.message.roomID) {
              ChatMeetingCoordinator.finishSession(current, true)
            } else {
              ChatMeetingCoordinator.toast($r('app.string.demo_meeting_still_in_meeting'))
            }
          })
      })
  }

  private static canPublishRunningState(message: ChatMeetingMessage): boolean {
    const room = RoomStore.shared().state.currentRoom
    const userID = ChatMeetingCoordinator.currentUserID()
    if (room?.roomID !== message.roomID || userID.length === 0 || !ChatMeetingCoordinator.hasActiveMembership(message)) {
      return false
    }
    const ownerID = room.roomOwner.userID
    return ownerID.length > 0 ? ownerID === userID :
      ChatMeetingCoordinator.session?.createsRoom === true && message.creatorID === userID
  }

  static queueGroupState(message: ChatMeetingMessage, didEnd: boolean): void {
    if (!message.hasGroupContext()) {
      return
    }
    const value = ChatMeetingCoordinator.snapshot(message)
    if (!didEnd && (!value.joined || Math.max(value.participantCount, 0) <= 0 ||
      !ChatMeetingCoordinator.canPublishRunningState(message))) {
      return
    }
    const state = buildGroupStateSnapshot(message, value, didEnd)
    const sync = ChatMeetingCoordinator.groupStateSync
    const last = sync.lastGroupPublish.get(message.meetingID)
    const fresh = last !== undefined && Date.now() - last < GROUP_HEARTBEAT_INTERVAL_MS
    if (state === undefined) {
      return
    }
    if (sameGroupState(sync.publishedGroupStates.get(message.meetingID), state) &&
      !sync.hasInFlightWrite(groupIDOf(message.conversationID)) && fresh) {
      return
    }
    sync.pendingGroupStates.set(message.meetingID, state)
    if (sync.publishJob !== undefined) {
      return
    }
    const generation = ChatMeetingCoordinator.accountGeneration
    sync.publishJob = setTimeout(() => {
      sync.publishJob = undefined
      if (generation !== ChatMeetingCoordinator.accountGeneration) {
        return
      }
      const ids: string[] = []
      sync.pendingGroupStates.forEach((_state: ChatMeetingGroupState, id: string) => ids.push(id))
      ids.forEach((id: string) => {
        const known = ChatMeetingCoordinator.knownMeetings.get(id)
        if (known !== undefined) {
          ChatMeetingCoordinator.publishGroupState(known, generation, 3)
        }
      })
    }, GROUP_STATE_DEBOUNCE_MS)
  }

  private static publishGroupState(message: ChatMeetingMessage, generation: number, attempts: number): void {
    if (generation !== ChatMeetingCoordinator.accountGeneration) {
      return
    }
    const sync = ChatMeetingCoordinator.groupStateSync
    const state = sync.pendingGroupStates.get(message.meetingID)
    if (state === undefined) {
      return
    }
    const group = groupIDOf(message.conversationID)
    if (sync.hasInFlightWrite(group)) {
      return
    }
    if (!state.ended && !ChatMeetingCoordinator.canPublishRunningState(message)) {
      sync.pendingGroupStates.delete(message.meetingID)
      return
    }
    const request = `${Date.now()}_${Math.floor(Math.random() * 100000)}`
    sync.beginWrite(group, request)
    const finish = (success: boolean, written: boolean): void =>
    ChatMeetingCoordinator.finishGroupPublish(message, state, group, request, generation, attempts, success, written)
    setTimeout(() => finish(false, false), ROOM_QUERY_TIMEOUT_MS)
    ChatMeetingCoordinator.readAttributes(group, [ChatMeetingGroupState.ATTRIBUTE_KEY],
      (attributes: Map<string, string> | undefined): void => {
        ChatMeetingCoordinator.writeGroupState(state, message, group, request, generation, attributes, finish)
      })
  }

  private static finishGroupPublish(message: ChatMeetingMessage, state: ChatMeetingGroupState, group: string,
    request: string, generation: number, attempts: number, success: boolean, written: boolean): void {
    const sync = ChatMeetingCoordinator.groupStateSync
    if (generation !== ChatMeetingCoordinator.accountGeneration || !sync.isCurrentWrite(group, request)) {
      return
    }
    sync.clearWrite(group)
    if (written) {
      sync.publishedGroupStates.set(message.meetingID, state)
      sync.lastGroupPublish.set(message.meetingID, Date.now())
      if (sync.pendingGroupStates.get(message.meetingID) === state) {
        sync.pendingGroupStates.delete(message.meetingID)
      }
    }
    setTimeout(() => {
      if (generation !== ChatMeetingCoordinator.accountGeneration) {
        return
      }
      const ids: string[] = []
      sync.pendingGroupStates.forEach((_state: ChatMeetingGroupState, id: string) => ids.push(id))
      ids.forEach((id: string) => {
        const other = ChatMeetingCoordinator.knownMeetings.get(id)
        if (other === undefined || groupIDOf(other.conversationID) !== group) {
          return
        }
        if (id !== message.meetingID) {
          ChatMeetingCoordinator.publishGroupState(other, generation, 3)
        } else if (success || attempts > 1) {
          ChatMeetingCoordinator.publishGroupState(other, generation, success ? 3 : attempts - 1)
        }
      })
    }, 1000)
  }

  private static writeGroupState(state: ChatMeetingGroupState, message: ChatMeetingMessage, group: string,
    request: string, generation: number, attributes: Map<string, string> | undefined,
    finish: (success: boolean, written: boolean) => void): void {
    const sync = ChatMeetingCoordinator.groupStateSync
    if (generation !== ChatMeetingCoordinator.accountGeneration || !sync.isCurrentWrite(group, request)) {
      return
    }
    if (attributes === undefined) {
      finish(false, false)
      return
    }
    if (!state.ended && !ChatMeetingCoordinator.canPublishRunningState(message)) {
      sync.pendingGroupStates.delete(message.meetingID)
      finish(true, false)
      return
    }
    const states = ChatMeetingGroupState.decodeStates(attributes.get(ChatMeetingGroupState.ATTRIBUTE_KEY) ?? '')
    const existing = states.get(message.meetingID)
    if (existing !== undefined && existing.ended) {
      sync.pendingGroupStates.delete(message.meetingID)
      ChatMeetingCoordinator.applyGroupState(existing, message)
      finish(true, false)
      return
    }
    const stamped = state.copy()
    stamped.updatedAt = Date.now() / 1000
    states.set(message.meetingID, stamped)
    const byteLimit = sync.groupWriteByteLimits.get(group) ?? ChatMeetingGroupState.WRITE_BYTE_LIMIT
    const json = ChatMeetingGroupState.encodeStates(states, message.meetingID, byteLimit)
    if (json === undefined) {
      finish(false, false)
      return
    }
    const bytes = byteLength(json)
    const next = new Map<string, string>()
    next.set(ChatMeetingGroupState.ATTRIBUTE_KEY, json)
    V2TIMManager.getGroupManager().setGroupAttributes(group, next)
      .then((): void => finish(true, true))
      .catch((error: Error): void => {
        if (generation !== ChatMeetingCoordinator.accountGeneration || !sync.isCurrentWrite(group, request)) {
          return
        }
        const code = ((error as ErrorInfo).code ?? -1)
        const minimum = ChatMeetingGroupState.MINIMUM_WRITE_BYTE_LIMIT
        if (code === 10046 && byteLimit > minimum) {
          sync.groupWriteByteLimits.set(group, Math.max(minimum, Math.floor(Math.min(byteLimit, bytes) / 2)))
        }
        finish(false, false)
      })
  }

  static readAttributes(group: string, keys: string[],
    completion: (attributes: Map<string, string> | undefined) => void): void {
    V2TIMManager.getGroupManager().getGroupAttributes(group, keys)
      .then((value: Map<string, string>): void => completion(value ?? new Map<string, string>()))
      .catch((): void => completion(undefined))
  }

  static callingPeople(message: ChatMeetingMessage): ChatMeetingPerson[] {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined || current.message.meetingID !== message.meetingID ||
      ChatMeetingCoordinator.ended.has(message.meetingID)) {
      return []
    }
    return current.callingParticipants.filter((person: ChatMeetingPerson): boolean =>
    current.participantIDs.indexOf(person.id) < 0)
  }

  static inactivePeople(message: ChatMeetingMessage): ChatMeetingPerson[] {
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !current.joined || current.message.meetingID !== message.meetingID ||
      ChatMeetingCoordinator.ended.has(message.meetingID)) {
      return []
    }
    const callingIDs = current.callingParticipants.map((person: ChatMeetingPerson): string => person.id)
    return current.inactiveParticipants.filter((person: ChatMeetingPerson): boolean =>
    current.participantIDs.indexOf(person.id) < 0 && callingIDs.indexOf(person.id) < 0)
  }

  static getExcluded(message: ChatMeetingMessage): Set<string> {
    const result: Set<string> = new Set<string>()
    const userID = ChatMeetingCoordinator.currentUserID()
    if (userID.length > 0) {
      result.add(userID)
    }
    const current = ChatMeetingCoordinator.session
    if (current !== undefined && current.message.roomID === message.roomID && current.joined) {
      current.participantIDs.forEach((id: string) => result.add(id))
      current.callingParticipants.forEach((person: ChatMeetingPerson) => result.add(person.id))
      current.outgoingInvitations.forEach((_request: string, id: string) => result.add(id))
      const state = RoomParticipantStore.create(message.roomID).state
      state.participantList.toArray().forEach((item: RoomParticipant) => {
        if (item.roomStatus === RoomParticipantStatus.inRoom) {
          result.add(item.userID)
        }
      })
      state.pendingParticipantList.forEach((item: RoomParticipant) => {
        if (item.roomStatus === RoomParticipantStatus.inCalling) {
          result.add(item.userID)
        }
      })
    }
    return result
  }

  private static releaseInvitations(current: ChatMeetingSession, request: string, ids: string[]): void {
    let removed = false
    ids.forEach((id: string) => {
      if (current.outgoingInvitations.get(id) === request) {
        current.outgoingInvitations.delete(id)
        removed = true
      }
    })
    if (removed) {
      ChatMeetingCoordinator.notifyChanged()
    }
  }

  private static trackInvitations(current: ChatMeetingSession, generation: number, targets: string[]): string {
    const request = `${Date.now()}_${Math.floor(Math.random() * 100000)}`
    targets.forEach((id: string) => current.outgoingInvitations.set(id, request))
    ChatMeetingCoordinator.notifyChanged()
    setTimeout(() => {
      if (ChatMeetingCoordinator.isCurrentSession(current, generation)) {
        ChatMeetingCoordinator.releaseInvitations(current, request, targets)
      }
    }, INVITATION_TIMEOUT_SECONDS * 1000)
    return request
  }

  static inviteDirectPeer(current: ChatMeetingSession): void {
    const message = current.message
    if (ChatMeetingCoordinator.session !== current || !current.createsRoom || !current.announced ||
      current.directInvitationAttempted || !ChatMeetingCoordinator.hasActiveMembership(message)) {
      return
    }
    const userID = ChatMeetingCoordinator.currentUserID()
    const target = message.directPeerID()
    if (target.length === 0 || message.creatorID !== userID) {
      return
    }
    current.directInvitationAttempted = true
    const generation = ChatMeetingCoordinator.accountGeneration
    const targets: string[] = [target]
    const request = ChatMeetingCoordinator.trackInvitations(current, generation, targets)
    const fail = (): void => {
      if (!ChatMeetingCoordinator.isCurrentSession(current, generation)) {
        return
      }
      ChatMeetingCoordinator.releaseInvitations(current, request, targets)
      ChatMeetingCoordinator.toast($r('app.string.demo_meeting_invitation_failed'))
    }
    RoomStore.shared().callUserToRoom(message.roomID, targets, INVITATION_TIMEOUT_SECONDS, message.encoded())
      .then((result: Map<string, RoomCallResult>): void => {
        if (!result.has(target)) {
          fail()
        }
      })
      .catch((): void => fail())
  }

  static canInvite(message: ChatMeetingMessage): boolean {
    const current = ChatMeetingCoordinator.session
    if (current === undefined) {
      return false
    }
    const active = current.message
    return current.joined && !current.releasing && !ChatMeetingCoordinator.ended.has(message.meetingID) &&
      active.meetingID === message.meetingID && active.roomID === message.roomID &&
      active.conversationID === message.conversationID && active.creatorID === message.creatorID
  }

  static invite(message: ChatMeetingMessage): void {
    ChatMeetingCoordinator.synchronizeAccount()
    if (!ChatMeetingCoordinator.canInvite(message) || !ChatMeetingCoordinator.hasActiveMembership(message) ||
      ChatMeetingCoordinator.isInvitePickerOpen) {
      return
    }
    ChatMeetingCoordinator.isInvitePickerOpen = true
    AppStorage.setOrCreate('ChatMeetingInviteMeetingID', message.meetingID)
  }

  static closeInvitePicker(): void {
    ChatMeetingCoordinator.isInvitePickerOpen = false
    AppStorage.setOrCreate('ChatMeetingInviteMeetingID', '')
  }

  static invitePeople(message: ChatMeetingMessage, ids: string[], completion: (failed: Set<string>) => void): void {
    ChatMeetingCoordinator.synchronizeAccount()
    const current = ChatMeetingCoordinator.session
    if (current === undefined || !ChatMeetingCoordinator.canInvite(message) ||
      !ChatMeetingCoordinator.hasActiveMembership(message)) {
      completion(new Set<string>(ids))
      return
    }
    const payload = current.message.hasGroupContext() ? current.message.encoded() :
    ChatMeetingDirectCall.encode(message.roomID)
    if (payload.length === 0) {
      completion(new Set<string>(ids))
      return
    }
    const generation = ChatMeetingCoordinator.accountGeneration
    ChatMeetingCoordinator.loadParticipants(current, '', new Set<string>(), [], (success: boolean): void => {
      if (!ChatMeetingCoordinator.isCurrentSession(current, generation)) {
        return
      }
      const targets = meetingInvitationTargets(ids, ChatMeetingCoordinator.getExcluded(message))
      if (targets.length === 0) {
        completion(new Set<string>())
        return
      }
      if (!success || !ChatMeetingCoordinator.canInvite(message) ||
        !ChatMeetingCoordinator.hasActiveMembership(message)) {
        completion(new Set<string>(targets))
        return
      }
      const request = ChatMeetingCoordinator.trackInvitations(current, generation, targets)
      const complete = (failed: string[]): void => {
        if (!ChatMeetingCoordinator.isCurrentSession(current, generation)) {
          return
        }
        ChatMeetingCoordinator.releaseInvitations(current, request, failed)
        const excluded = ChatMeetingCoordinator.getExcluded(message)
        completion(new Set<string>(failed.filter((id: string): boolean => !excluded.has(id))))
      }
      RoomStore.shared().callUserToRoom(message.roomID, targets, INVITATION_TIMEOUT_SECONDS, payload)
        .then((result: Map<string, RoomCallResult>): void =>
        complete(targets.filter((id: string): boolean => !result.has(id))))
        .catch((): void => complete(targets))
    })
  }

  private static loadParticipants(current: ChatMeetingSession, cursor: string, visited: Set<string>,
    collected: string[], completion: (success: boolean) => void): void {
    const generation = ChatMeetingCoordinator.accountGeneration
    RoomParticipantStore.create(current.message.roomID).getParticipantList(cursor.length > 0 ? cursor : undefined)
      .then((result: ListResult<RoomParticipant>): void => {
        if (!ChatMeetingCoordinator.isCurrentSession(current, generation)) {
          return
        }
        const joinedIDs = result.data
          .filter((item: RoomParticipant): boolean => item.roomStatus === RoomParticipantStatus.inRoom)
          .map((item: RoomParticipant): string => item.userID)
        ChatMeetingCoordinator.recordAttendance(current.message, joinedIDs)
        const ids = collected.slice()
        joinedIDs.forEach((id: string) => {
          if (ids.indexOf(id) < 0) {
            ids.push(id)
          }
        })
        if (result.cursor.length === 0) {
          current.participantIDs = ids
          ids.forEach((id: string) => current.outgoingInvitations.delete(id))
          ChatMeetingCoordinator.notifyChanged()
          completion(true)
        } else if (visited.has(result.cursor) || visited.size >= 100) {
          completion(false)
        } else {
          const nextVisited = new Set<string>(visited)
          nextVisited.add(result.cursor)
          ChatMeetingCoordinator.loadParticipants(current, result.cursor, nextVisited, ids, completion)
        }
      })
      .catch((): void => {
        if (ChatMeetingCoordinator.isCurrentSession(current, generation)) {
          completion(false)
        }
      })
  }

  private static sendMessage(message: ChatMeetingMessage,
    done: (success: boolean, code: number, desc: string) => void): void {
    const description = message.businessID === ChatMeetingMessage.ENDED_ID ?
      ChatMeetingEndedRenderer.endedText(message.title) : message.title
    const payload = new CustomSendMessagePayload(message.encoded(), description)
    const option = new SendMessageOption()
    option.onlineUserOnly = false
    option.needReadReceipt = false
    if (message.hasGroupContext()) {
      const push = MessageOfflinePushInfoFactory.create(message.conversationID, message.title)
      push.description = MessageOfflinePushInfoFactory.trimDescription(description)
      option.offlinePushInfo = push
    }
    MessageInputStore.create(message.conversationID)
      .sendMessage(payload, option, new ChatMeetingSendHandler(done))
  }
}
