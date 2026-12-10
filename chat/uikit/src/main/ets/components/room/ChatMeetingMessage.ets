import { util } from '@kit.ArkTS'

const MAX_JSON_BYTES: number = 12 * 1024
const MAX_GROUP_JSON_BYTES: number = 4096
const LEGACY_PREVIEW_SIZE: number = 4
const MAX_ROSTER_SIZE: number = 100
const WRITE_BYTE_LIMIT: number = 3 * 1024
const MINIMUM_WRITE_BYTE_LIMIT: number = 512
const UUID_PATTERN: RegExp = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/
const ROOM_ID_PATTERN: RegExp = /^chat_[0-9a-f]{32}$/

export function byteLength(value: string): number {
  if (value.length === 0) {
    return 0
  }
  return new util.TextEncoder().encodeInto(value).length
}

export function bounded(value: string, limit: number): boolean {
  return byteLength(value) <= limit
}

export function groupIDOf(conversationID: string): string {
  return conversationID.startsWith('group_') && conversationID.length > 6 ? conversationID.substring(6) : ''
}

export function directPeerIDOf(conversationID: string): string {
  if (!conversationID.startsWith('c2c_')) {
    return ''
  }
  const peer = conversationID.substring(4)
  return peer.length > 0 && bounded(peer, 256) ? peer : ''
}

export function roomIDOf(meetingID: string): string {
  return `chat_${meetingID.toLowerCase().split('-').join('')}`
}

export class ChatMeetingPerson {
  id: string = ''
  name: string = ''
  avatar: string = ''

  constructor(id: string = '', name: string = '', avatar: string = '') {
    this.id = id
    this.name = name
    this.avatar = avatar
  }

  displayName(fallback: string = ''): string {
    const candidates: string[] = [this.name.trim(), fallback.trim(), this.id.trim()]
    for (let i = 0; i < candidates.length; i++) {
      if (candidates[i].length > 0) {
        return candidates[i]
      }
    }
    return '?'
  }

  static ordered(incoming: ChatMeetingPerson[], previous: ChatMeetingPerson[]): ChatMeetingPerson[] {
    const latest: Map<string, ChatMeetingPerson> = new Map<string, ChatMeetingPerson>()
    incoming.forEach((person: ChatMeetingPerson) => {
      if (person.id.length > 0) {
        latest.set(person.id, person)
      }
    })
    const order: string[] = []
    previous.forEach((person: ChatMeetingPerson) => {
      if (order.indexOf(person.id) < 0) {
        order.push(person.id)
      }
    })
    latest.forEach((_person: ChatMeetingPerson, id: string) => {
      if (order.indexOf(id) < 0) {
        order.push(id)
      }
    })
    const result: ChatMeetingPerson[] = []
    order.forEach((id: string) => {
      const person = latest.get(id)
      if (person !== undefined) {
        result.push(person)
      }
    })
    return result
  }
}

export class ChatMeetingMessage {
  businessID: string = ''
  version: number = 1
  meetingID: string = ''
  roomID: string = ''
  conversationID: string = ''
  creatorID: string = ''
  creatorName: string = ''
  creatorAvatar: string = ''
  title: string = ''
  createdAt: number = 0
  attendeeIDs: string[] = []

  static readonly INVITATION_ID: string = 'demo.meeting.invitation'
  static readonly ENDED_ID: string = 'demo.meeting.ended'

  hasGroupContext(): boolean {
    return groupIDOf(this.conversationID).length > 0
  }

  directPeerID(): string {
    return directPeerIDOf(this.conversationID)
  }

  valid(): boolean {
    const businessOK = this.businessID === ChatMeetingMessage.INVITATION_ID ||
      this.businessID === ChatMeetingMessage.ENDED_ID
    const contextOK = this.hasGroupContext() ||
      (this.businessID === ChatMeetingMessage.INVITATION_ID && this.directPeerID().length > 0)
    const attendeeOK = this.attendeeIDs.length === 0 || this.businessID === ChatMeetingMessage.ENDED_ID
    return this.version === 1 && businessOK && UUID_PATTERN.test(this.meetingID) &&
      this.roomID === roomIDOf(this.meetingID) && contextOK &&
      bounded(this.conversationID, MAX_JSON_BYTES) &&
      this.creatorID.length > 0 && bounded(this.creatorID, 256) &&
      bounded(this.creatorName, MAX_JSON_BYTES) &&
      this.title.length > 0 && this.title.length <= 512 &&
      Number.isFinite(this.createdAt) && this.createdAt > 0 && attendeeOK
  }

  conflictsWith(other: ChatMeetingMessage): boolean {
    return this.roomID === other.roomID && this.conversationID.length > 0 && other.conversationID.length > 0 &&
      (this.conversationID !== other.conversationID ||
        (this.directPeerID().length > 0 && this.creatorID !== other.creatorID))
  }

  localDirectInvitation(senderID: string, recipientID: string, localUserID: string): ChatMeetingMessage | undefined {
    if (!this.valid() || this.directPeerID() !== recipientID || senderID !== this.creatorID ||
      senderID === recipientID) {
      return undefined
    }
    let peer = ''
    if (localUserID === senderID) {
      peer = recipientID
    } else if (localUserID === recipientID) {
      peer = senderID
    } else {
      return undefined
    }
    const copy = this.copy()
    copy.conversationID = `c2c_${peer}`
    return copy
  }

  localDirectIMInvitation(senderID: string, sdkPeerID: string, isSelf: boolean,
    localUserID: string): ChatMeetingMessage | undefined {
    if (localUserID.length === 0 || sdkPeerID === localUserID) {
      return undefined
    }
    if (isSelf) {
      if (senderID !== localUserID) {
        return undefined
      }
      return this.localDirectInvitation(senderID, sdkPeerID, localUserID)
    }
    if (senderID !== sdkPeerID) {
      return undefined
    }
    return this.localDirectInvitation(senderID, localUserID, localUserID)
  }

  encoded(): string {
    const value: Record<string, Object> = {
      'businessID': this.businessID,
      'version': this.version,
      'meetingID': this.meetingID,
      'roomID': this.roomID,
      'conversationID': this.conversationID,
      'creatorID': this.creatorID,
      'creatorName': this.creatorName,
      'title': this.title,
      'createdAt': this.createdAt
    }
    if (this.attendeeIDs.length > 0) {
      value['attendeeIDs'] = this.attendeeIDs
    }
    return JSON.stringify(value)
  }

  refreshedInvitation(): ChatMeetingMessage {
    const copy = this.copy()
    copy.createdAt = Date.now() / 1000
    return copy
  }

  endNotice(attendees: string[]): ChatMeetingMessage {
    const ids: string[] = []
    attendees.forEach((id: string) => {
      if (id.length > 0 && bounded(id, 256) && ids.indexOf(id) < 0) {
        ids.push(id)
      }
    })
    const copy = this.copy()
    copy.businessID = ChatMeetingMessage.ENDED_ID
    copy.attendeeIDs = ids
    if (!bounded(copy.encoded(), MAX_JSON_BYTES)) {
      copy.attendeeIDs = []
    }
    return copy
  }

  copy(): ChatMeetingMessage {
    const message = new ChatMeetingMessage()
    message.businessID = this.businessID
    message.version = this.version
    message.meetingID = this.meetingID
    message.roomID = this.roomID
    message.conversationID = this.conversationID
    message.creatorID = this.creatorID
    message.creatorName = this.creatorName
    message.creatorAvatar = this.creatorAvatar
    message.title = this.title
    message.createdAt = this.createdAt
    message.attendeeIDs = this.attendeeIDs.slice()
    return message
  }

  withAvatar(avatar: string): ChatMeetingMessage {
    const copy = this.copy()
    copy.creatorAvatar = avatar
    return copy
  }

  static create(conversationID: string, creatorID: string, creatorName: string, title: string): ChatMeetingMessage {
    const identifier = util.generateRandomUUID().toLowerCase()
    const message = new ChatMeetingMessage()
    message.businessID = ChatMeetingMessage.INVITATION_ID
    message.version = 1
    message.meetingID = identifier
    message.roomID = roomIDOf(identifier)
    message.conversationID = conversationID
    message.creatorID = creatorID
    message.creatorName = creatorName
    message.title = title
    message.createdAt = Date.now() / 1000
    return message
  }

  static decode(json?: string): ChatMeetingMessage | undefined {
    if (json === undefined || json.length === 0 || !bounded(json, MAX_JSON_BYTES)) {
      return undefined
    }
    try {
      const value = JSON.parse(json) as Record<string, Object>
      const message = new ChatMeetingMessage()
      message.businessID = ChatMeetingMessage.text(value['businessID'])
      message.version = Number(value['version'])
      message.meetingID = ChatMeetingMessage.text(value['meetingID'])
      message.roomID = ChatMeetingMessage.text(value['roomID'])
      message.conversationID = ChatMeetingMessage.text(value['conversationID'])
      message.creatorID = ChatMeetingMessage.text(value['creatorID'])
      message.creatorName = ChatMeetingMessage.text(value['creatorName'])
      message.title = ChatMeetingMessage.text(value['title'])
      message.createdAt = Number(value['createdAt'])
      const attendees: Object[] = (value['attendeeIDs'] as Object[] | undefined) ?? []
      const ids: string[] = []
      attendees.forEach((item: Object) => {
        if (typeof item === 'string') {
          const id = item as string
          if (id.length > 0 && bounded(id, 256) && ids.indexOf(id) < 0) {
            ids.push(id)
          }
        }
      })
      message.attendeeIDs = ids
      return message.valid() ? message : undefined
    } catch (error) {
      return undefined
    }
  }

  private static text(value: Object | undefined): string {
    return typeof value === 'string' ? value as string : ''
  }
}

export class ChatMeetingDirectCall {
  static readonly BUSINESS_ID: string = 'demo.meeting.direct.call'

  static isRoomID(roomID: string): boolean {
    return ROOM_ID_PATTERN.test(roomID)
  }

  static encode(roomID: string): string {
    if (!ChatMeetingDirectCall.isRoomID(roomID)) {
      return ''
    }
    const value: Record<string, Object> = {
      'businessID': ChatMeetingDirectCall.BUSINESS_ID,
      'roomID': roomID
    }
    return JSON.stringify(value)
  }

  static matches(payload: string, sdkRoomID: string): boolean {
    if (!ChatMeetingDirectCall.isRoomID(sdkRoomID) || !bounded(payload, 256)) {
      return false
    }
    try {
      const value = JSON.parse(payload) as Record<string, Object>
      const keys = Object.keys(value)
      if (keys.length !== 2) {
        return false
      }
      for (let i = 0; i < keys.length; i++) {
        const key = keys[i]
        if ((key !== 'businessID' && key !== 'roomID') || typeof value[key] !== 'string') {
          return false
        }
      }
      return (value['businessID'] as string) === ChatMeetingDirectCall.BUSINESS_ID &&
        (value['roomID'] as string) === sdkRoomID
    } catch (error) {
      return false
    }
  }

  static localMeeting(roomID: string, title: string, ownerName: string): ChatMeetingMessage {
    const raw = roomID.startsWith('chat_') ? roomID.substring(5) : ''
    const message = new ChatMeetingMessage()
    message.businessID = ChatMeetingMessage.INVITATION_ID
    message.version = 1
    message.meetingID = raw.length === 32 ?
      `${raw.substring(0, 8)}-${raw.substring(8, 12)}-${raw.substring(12, 16)}-${raw.substring(16, 20)}-${raw.substring(20)}` : ''
    message.roomID = roomID
    message.conversationID = ''
    message.creatorID = ''
    message.creatorName = ownerName
    message.title = title
    message.createdAt = Date.now() / 1000
    return message
  }
}

export class ChatMeetingPushInvitation {
  roomID: string
  title: string
  ownerName: string

  constructor(roomID: string, title: string, ownerName: string) {
    this.roomID = roomID
    this.title = title
    this.ownerName = ownerName
  }

  static decode(ext: string): ChatMeetingPushInvitation | undefined {
    if (!bounded(ext, 4096)) {
      return undefined
    }
    try {
      const value = JSON.parse(ext) as Record<string, Object>
      const roomID = value['RoomId']
      if (value['NotificationType'] !== 'conference_invitation' || typeof roomID !== 'string' ||
        !ChatMeetingDirectCall.isRoomID(roomID)) {
        return undefined
      }
      const title = value['RoomName']
      const owner = value['OwnerName']
      return new ChatMeetingPushInvitation(roomID, typeof title === 'string' ? title.slice(0, 512) : '',
        typeof owner === 'string' ? owner.slice(0, 256) : '')
    } catch (error) {
      return undefined
    }
  }
}

export enum ChatMeetingStatus {
  STARTING = 0,
  CHECKING = 1,
  RUNNING = 2,
  ENDED = 3,
  UNAVAILABLE = 4
}

export class ChatMeetingSnapshot {
  status: ChatMeetingStatus = ChatMeetingStatus.CHECKING
  participants: ChatMeetingPerson[] = []
  participantCount: number = -1
  joined: boolean = false
  busy: boolean = false

  hasCount(): boolean {
    return this.participantCount >= 0
  }

  static empty(): ChatMeetingSnapshot {
    return new ChatMeetingSnapshot()
  }

  next(status: ChatMeetingStatus, busy: boolean, participantCount: number,
    participants: ChatMeetingPerson[], joined: boolean): ChatMeetingSnapshot {
    const value = new ChatMeetingSnapshot()
    value.status = status
    value.busy = busy
    value.participantCount = participantCount
    value.participants = participants
    value.joined = joined
    return value
  }
}

export class ChatMeetingGroupState {
  version: number = 1
  meetingID: string = ''
  roomID: string = ''
  participantCount: number = 0
  participants: ChatMeetingPerson[] = []
  additionalParticipantIDs: string[] = []
  ended: boolean = false
  updatedAt: number = 0

  valid(): boolean {
    if (this.version !== 1 || this.roomID !== roomIDOf(this.meetingID)) {
      return false
    }
    if (this.participantCount < 0 || this.participantCount > 100000) {
      return false
    }
    if (!this.ended && this.participantCount <= 0) {
      return false
    }
    if (this.participants.length > LEGACY_PREVIEW_SIZE) {
      return false
    }
    if (!Number.isFinite(this.updatedAt) || this.updatedAt < 0) {
      return false
    }
    for (let i = 0; i < this.participants.length; i++) {
      const person = this.participants[i]
      if (person.id.length === 0 || !bounded(person.id, 256) || !bounded(person.name, 128)) {
        return false
      }
    }
    return true
  }

  rosterParticipants(): ChatMeetingPerson[] {
    const limit = Math.min(MAX_ROSTER_SIZE, this.participantCount) - this.participants.length
    if (this.ended || this.additionalParticipantIDs.length === 0 || this.additionalParticipantIDs.length > limit) {
      return this.participants.slice()
    }
    const seen: Set<string> = new Set<string>()
    this.participants.forEach((person: ChatMeetingPerson) => seen.add(person.id))
    const extra: ChatMeetingPerson[] = []
    for (let i = 0; i < this.additionalParticipantIDs.length; i++) {
      const id = this.additionalParticipantIDs[i]
      if (id.length === 0 || !bounded(id, 256) || seen.has(id)) {
        return this.participants.slice()
      }
      seen.add(id)
      extra.push(new ChatMeetingPerson(id, '', ''))
    }
    return this.participants.concat(extra)
  }

  copy(): ChatMeetingGroupState {
    const value = new ChatMeetingGroupState()
    value.version = this.version
    value.meetingID = this.meetingID
    value.roomID = this.roomID
    value.participantCount = this.participantCount
    value.participants = this.participants.slice()
    value.additionalParticipantIDs = this.additionalParticipantIDs.slice()
    value.ended = this.ended
    value.updatedAt = this.updatedAt
    return value
  }

  static readonly ATTRIBUTE_KEY: string = 'demo_meeting_states'
  static readonly WRITE_BYTE_LIMIT: number = WRITE_BYTE_LIMIT
  static readonly MINIMUM_WRITE_BYTE_LIMIT: number = MINIMUM_WRITE_BYTE_LIMIT

  static decodeStates(json: string): Map<string, ChatMeetingGroupState> {
    const result: Map<string, ChatMeetingGroupState> = new Map<string, ChatMeetingGroupState>()
    if (json.length === 0 || !bounded(json, MAX_GROUP_JSON_BYTES)) {
      return result
    }
    try {
      const value = JSON.parse(json) as Record<string, Record<string, Object>>
      Object.keys(value).forEach((key: string) => {
        const state = ChatMeetingGroupState.decodeState(value[key])
        if (state !== undefined && state.valid() && key === state.meetingID) {
          result.set(key, state)
        }
      })
    } catch (error) {
      return new Map<string, ChatMeetingGroupState>()
    }
    return result
  }

  private static decodeState(item: Record<string, Object>): ChatMeetingGroupState | undefined {
    try {
      const people = item['participants'] as Object[] | undefined
      if (people === undefined || typeof item['ended'] !== 'boolean') {
        return undefined
      }
      const state = new ChatMeetingGroupState()
      state.version = Number(item['version'])
      state.meetingID = String(item['meetingID'])
      state.roomID = String(item['roomID'])
      state.participantCount = Number(item['participantCount'])
      state.ended = item['ended'] as boolean
      state.updatedAt = Number(item['updatedAt'])
      const participants: ChatMeetingPerson[] = []
      people.forEach((person: Object) => {
        const entry = person as Record<string, Object>
        participants.push(new ChatMeetingPerson(String(entry['id'] ?? ''), String(entry['name'] ?? ''), ''))
      })
      state.participants = participants
      const extraIDs: string[] = []
      const extra: Object[] = (item['additionalParticipantIDs'] as Object[] | undefined) ?? []
      extra.forEach((id: Object) => {
        if (typeof id === 'string') {
          extraIDs.push(id as string)
        }
      })
      state.additionalParticipantIDs = extraIDs
      return state
    } catch (error) {
      return undefined
    }
  }

  static encodeStates(states: Map<string, ChatMeetingGroupState>, keeping: string,
    byteLimit: number = WRITE_BYTE_LIMIT): string | undefined {
    const retained: Map<string, ChatMeetingGroupState> = new Map<string, ChatMeetingGroupState>()
    states.forEach((state: ChatMeetingGroupState, key: string) => {
      if (key === state.meetingID && state.valid()) {
        retained.set(key, state.copy())
      }
    })
    if (!retained.has(keeping)) {
      return undefined
    }
    while (true) {
      const record: Record<string, Object> = {}
      retained.forEach((state: ChatMeetingGroupState, key: string) => {
        record[key] = ChatMeetingGroupState.encode(state)
      })
      const json = JSON.stringify(record)
      if (bounded(json, byteLimit)) {
        return json
      }
      let victim = ''
      let victimEnded = false
      let victimTime = Number.MAX_VALUE
      retained.forEach((state: ChatMeetingGroupState, key: string) => {
        if (key === keeping) {
          return
        }
        const better = victim.length === 0 || (state.ended && !victimEnded) ||
          (state.ended === victimEnded && state.updatedAt < victimTime)
        if (better) {
          victim = key
          victimEnded = state.ended
          victimTime = state.updatedAt
        }
      })
      if (victim.length > 0) {
        retained.delete(victim)
        continue
      }
      const state = retained.get(keeping)
      if (state === undefined) {
        return undefined
      }
      const shrunk = state.copy()
      if (shrunk.additionalParticipantIDs.length > 0) {
        shrunk.additionalParticipantIDs =
          shrunk.additionalParticipantIDs.slice(0, shrunk.additionalParticipantIDs.length - 1)
        retained.set(keeping, shrunk)
      } else if (shrunk.participants.length > 0) {
        shrunk.participants = []
        retained.set(keeping, shrunk)
      } else {
        return undefined
      }
    }
  }

  private static encode(state: ChatMeetingGroupState): Record<string, Object> {
    const people: Object[] = state.participants.map((person: ChatMeetingPerson): Object => {
      const entry: Record<string, Object> = { 'id': person.id, 'name': person.name }
      return entry
    })
    const entry: Record<string, Object> = {
      'version': state.version,
      'meetingID': state.meetingID,
      'roomID': state.roomID,
      'participantCount': state.participantCount,
      'participants': people,
      'ended': state.ended,
      'updatedAt': state.updatedAt
    }
    if (state.additionalParticipantIDs.length > 0 && !state.ended) {
      entry['additionalParticipantIDs'] = state.additionalParticipantIDs
    }
    return entry
  }

  static build(meetingID: string, roomID: string, participantCount: number, people: ChatMeetingPerson[],
    ended: boolean): ChatMeetingGroupState | undefined {
    const state = new ChatMeetingGroupState()
    state.meetingID = meetingID
    state.roomID = roomID
    state.ended = ended
    state.updatedAt = Date.now() / 1000
    const unique: ChatMeetingPerson[] = []
    people.forEach((person: ChatMeetingPerson) => {
      if (person.id.length === 0 || !bounded(person.id, 256)) {
        return
      }
      if (!unique.some((item: ChatMeetingPerson): boolean => item.id === person.id)) {
        unique.push(person)
      }
    })
    const total = Math.min(Math.max(participantCount, 0), MAX_ROSTER_SIZE, unique.length)
    const preview: ChatMeetingPerson[] = []
    for (let i = 0; i < total && preview.length < LEGACY_PREVIEW_SIZE; i++) {
      const person = unique[i]
      const name = person.name.length > 32 ? person.name.substring(0, 32) : person.name
      preview.push(new ChatMeetingPerson(person.id, bounded(name, 128) ? name : '', ''))
    }
    state.participants = preview
    const extra: string[] = []
    for (let i = LEGACY_PREVIEW_SIZE; i < total; i++) {
      extra.push(unique[i].id)
    }
    state.additionalParticipantIDs = ended ? [] : extra
    state.participantCount = ended ? 0 : Math.max(participantCount, 0)
    return state.valid() ? state : undefined
  }
}
