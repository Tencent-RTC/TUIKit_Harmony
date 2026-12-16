import { MessageRenderContext } from '@tencentcloud/atomicx/src/main/ets/messagelist/Index'
import { ThemeState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index'
import { display } from '@kit.ArkUI'
import { CustomMessagePayload, MessageStatus } from '@tencentcloud/atomicxcore'
import { ChatMeetingMessage, ChatMeetingPerson, ChatMeetingStatus, groupIDOf } from './ChatMeetingMessage'
import { CARD_POLL_INTERVAL_MS, ChatMeetingCoordinator } from './ChatMeetingCoordinator'

const CARD_HEADER_HEIGHT: number = 108
const CARD_FOOTER_HEIGHT: number = 52
const CARD_MAX_WIDTH: number = 280
const CARD_AVATAR_SIZE: number = 32
const CARD_AVATAR_GAP: number = 8
const CARD_PADDING: number = 16
const CARD_JOIN_HEIGHT: number = 32
const CARD_JOIN_FONT: number = 14

enum ChatMeetingPersonStatus {
  CALLING = 0,
  DISCONNECTED = 1,
}

@Builder
export function ChatMeetingCardView(context: MessageRenderContext) {
  ChatMeetingCard({ context: context })
}

class ChatMeetingCardSnapshot {
  status: ChatMeetingStatus = ChatMeetingStatus.CHECKING
  participantCount: number = -1
  participants: ChatMeetingPerson[] = []
  joined: boolean = false
  busy: boolean = false
}

@Component
struct ChatMeetingCard {
  context?: MessageRenderContext = undefined
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()
  @StorageLink('ChatMeetingVersion') version: number = 0
  @State private cardWidth: number = CARD_MAX_WIDTH
  private pollTimer?: number
  private changeListener: () => void = (): void => {
    this.version = Date.now()
  }

  aboutToAppear(): void {
    try {
      const screen = px2vp(display.getDefaultDisplaySync().width)
      this.cardWidth = Math.min(CARD_MAX_WIDTH, Math.round(screen * 5 / 8))
    } catch (error) {
      this.cardWidth = CARD_MAX_WIDTH
    }
    ChatMeetingCoordinator.addChangeListener(this.changeListener)
    const message = this.message()
    if (message !== undefined) {
      ChatMeetingCoordinator.refresh(message, true)
      this.pollTimer = setInterval(() => {
        const current = this.message()
        if (current !== undefined) {
          ChatMeetingCoordinator.refresh(current, false)
        }
      }, CARD_POLL_INTERVAL_MS)
    }
  }

  aboutToDisappear(): void {
    ChatMeetingCoordinator.removeChangeListener(this.changeListener)
    if (this.pollTimer !== undefined) {
      clearInterval(this.pollTimer)
      this.pollTimer = undefined
    }
  }

  private message(): ChatMeetingMessage | undefined {
    const raw = this.context?.message
    if (raw === undefined) {
      return undefined
    }
    const payload = raw.messagePayload as CustomMessagePayload | undefined
    const meeting = ChatMeetingMessage.decode(payload?.customData)
    if (meeting === undefined || meeting.businessID !== ChatMeetingMessage.INVITATION_ID) {
      return undefined
    }
    if (meeting.hasGroupContext()) {
      const groupID = raw.rawMessage?.groupID ?? raw.to
      return groupID === groupIDOf(meeting.conversationID) && raw.from.userID === meeting.creatorID ? meeting : undefined
    }
    const peerID = raw.rawMessage?.userID ?? (raw.isSentBySelf ? raw.to : raw.from.userID)
    return meeting.localDirectIMInvitation(raw.from.userID, peerID, raw.isSentBySelf,
      ChatMeetingCoordinator.currentUserID())
  }

  private snapshot(): ChatMeetingCardSnapshot {
    const message = this.message()
    const model = new ChatMeetingCardSnapshot()
    if (this.version < 0) {
      return model
    }
    if (message === undefined) {
      return model
    }
    const value = ChatMeetingCoordinator.snapshot(message)
    model.status = value.status
    model.participantCount = value.participantCount
    model.participants = value.participants
    model.joined = value.joined
    model.busy = value.busy
    return model
  }

  private isFailed(): boolean {
    return this.context?.message.isSentBySelf === true && this.context?.message.status === MessageStatus.SEND_FAIL
  }

  private isSending(): boolean {
    return this.context?.message.isSentBySelf === true && this.context?.message.status === MessageStatus.SENDING
  }

  private isFinished(): boolean {
    return this.snapshot().status === ChatMeetingStatus.ENDED
  }

  private isRunning(): boolean {
    const value = this.snapshot()
    return value.status !== ChatMeetingStatus.ENDED && (value.status === ChatMeetingStatus.RUNNING || value.joined)
  }

  private isStarting(): boolean {
    const value = this.snapshot()
    return value.status === ChatMeetingStatus.STARTING || (this.isSending() && !this.isRunning())
  }

  private isLoading(): boolean {
    if (this.isFinished() || this.isFailed()) {
      return false
    }
    return this.isStarting() || this.snapshot().busy
  }

  private statusText(): string {
    const base = this.stringOf($r('app.string.demo_meeting_meeting'))
    if (!this.isRunning()) {
      return base
    }
    return `${base} · ${this.stringOf($r('app.string.demo_meeting_running'))}`
  }

  private statusColor(): ResourceColor {
    if (this.isFinished()) {
      return this.themeState.colors.textColorSecondary
    }
    return this.isRunning() ? this.themeState.colors.textColorSuccess : this.themeState.colors.tagColorLevel1
  }

  private detailText(): ResourceStr {
    const value = this.snapshot()
    if (this.isFailed()) {
      return $r('app.string.demo_meeting_invitation_failed')
    }
    if (value.status === ChatMeetingStatus.UNAVAILABLE) {
      return ''
    }
    if (value.joined && value.participantCount === 1) {
      return $r('app.string.demo_meeting_waiting')
    }
    if (value.participantCount > 0) {
      return $r('app.string.demo_meeting_count_format', value.participantCount)
    }
    if (value.joined) {
      return $r('app.string.demo_meeting_waiting')
    }
    if (value.status === ChatMeetingStatus.RUNNING) {
      return $r('app.string.demo_meeting_count_unavailable')
    }
    return $r('app.string.demo_meeting_checking')
  }

  private joinLabel(): string {
    if (this.snapshot().joined) {
      return this.stringOf($r('app.string.demo_meeting_joined'))
    }
    return this.isFailed() ? this.stringOf($r('app.string.demo_meeting_retry')) :
      this.stringOf($r('app.string.demo_meeting_join'))
  }

  private stringOf(resource: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(resource.id)
    } catch (error) {
      return ''
    }
  }

  private displayTitle(): string {
    const message = this.message()
    if (message === undefined) {
      return this.stringOf($r('app.string.demo_meeting_invalid'))
    }
    return message.title
  }

  private fallbackNameOf(person: ChatMeetingPerson): string {
    const message = this.message()
    if (message !== undefined && person.id === message.creatorID) {
      return message.creatorName
    }
    return ''
  }

  private avatarFor(person: ChatMeetingPerson): string {
    if (person.avatar.length > 0) {
      return person.avatar
    }
    const message = this.message()
    if (message === undefined || person.id !== message.creatorID) {
      return ''
    }
    const sender = this.context?.message.from
    if (sender !== undefined && sender.userID === message.creatorID && (sender.avatarURL ?? '').length > 0) {
      return sender.avatarURL ?? ''
    }
    return message.creatorAvatar
  }

  private people(): ChatMeetingPerson[] {
    const message = this.message()
    if (message === undefined) {
      return []
    }
    const value = this.snapshot()
    let base = value.participants
    if (base.length === 0) {
      if (this.isFinished() || ChatMeetingCoordinator.rosterSync.hasLeft(message.meetingID)) {
        base = []
      } else {
        base = [new ChatMeetingPerson(message.creatorID, message.creatorName, '')]
      }
    }
    const participantIDs = base.map((person: ChatMeetingPerson): string => person.id)
    const calling = ChatMeetingCoordinator.callingPeople(message)
      .filter((person: ChatMeetingPerson): boolean => participantIDs.indexOf(person.id) < 0)
    const inactive = ChatMeetingCoordinator.inactivePeople(message)
      .filter((person: ChatMeetingPerson): boolean => participantIDs.indexOf(person.id) < 0)
    return ChatMeetingCoordinator.displayPeople(base.concat(calling).concat(inactive))
  }

  private personStatus(person: ChatMeetingPerson): ChatMeetingPersonStatus | undefined {
    const message = this.message()
    if (message === undefined) {
      return undefined
    }
    const participantIDs = this.snapshot().participants.map((item: ChatMeetingPerson): string => item.id)
    if (participantIDs.indexOf(person.id) >= 0) {
      return undefined
    }
    const calling = ChatMeetingCoordinator.callingPeople(message)
    if (calling.some((item: ChatMeetingPerson): boolean => item.id === person.id)) {
      return ChatMeetingPersonStatus.CALLING
    }
    const inactive = ChatMeetingCoordinator.inactivePeople(message)
    if (inactive.some((item: ChatMeetingPerson): boolean => item.id === person.id)) {
      return ChatMeetingPersonStatus.DISCONNECTED
    }
    return undefined
  }

  private canInvite(): boolean {
    const message = this.message()
    if (message === undefined || this.isFinished()) {
      return false
    }
    return ChatMeetingCoordinator.canInvite(message)
  }

  private joinWidth(): number {
    return this.joinLabel().length * CARD_JOIN_FONT + CARD_PADDING * 2
  }

  private open(): void {
    const message = this.message()
    if (message === undefined || this.snapshot().busy) {
      return
    }
    ChatMeetingCoordinator.join(message)
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        Row()
          .width('100%')
          .height(CARD_HEADER_HEIGHT)
          .backgroundColor(this.isRunning() ? this.themeState.colors.tagColorLevel1 :
            this.themeState.colors.bgColorEntryCard)
          .opacity(this.isRunning() ? 0.1 : 1)

        Image($rawfile('meeting_camera.svg'))
          .width(16)
          .height(12)
          .margin({ left: CARD_PADDING, top: 14 })
          .fillColor(this.statusColor())

        Text(this.statusText())
          .fontSize(12)
          .fontColor(this.statusColor())
          .maxLines(1)
          .margin({ left: 32, top: CARD_PADDING })
          .width(this.cardWidth - 32 - CARD_PADDING)

        Text(this.displayTitle())
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: CARD_PADDING, top: 32 })
          .width(this.cardWidth - CARD_PADDING * 2)

        Row() {
          Scroll() {
            Row({ space: CARD_AVATAR_GAP }) {
              ForEach(this.people(), (person: ChatMeetingPerson) => {
                this.AvatarBuilder(person)
              }, (person: ChatMeetingPerson) => person.id)
              if (this.canInvite()) {
                Stack({ alignContent: Alignment.Center }) {
                  Column()
                    .width(18)
                    .height(1.4)
                    .backgroundColor(this.themeState.colors.textColorLinkDisabled)
                  Column()
                    .width(1.4)
                    .height(18)
                    .backgroundColor(this.themeState.colors.textColorLinkDisabled)
                }
                .width(CARD_AVATAR_SIZE)
                .height(CARD_AVATAR_SIZE)
                .borderRadius(4)
                .backgroundColor(this.themeState.colors.bgColorEntryCard)
                .accessibilityText($r('app.string.demo_meeting_invite'))
                .onClick(() => {
                  const message = this.message()
                  if (message !== undefined) {
                    ChatMeetingCoordinator.invite(message)
                  }
                })
              }
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .align(Alignment.Start)
          .layoutWeight(1)
          .height(CARD_AVATAR_SIZE)
        }
        .alignItems(VerticalAlign.Center)
        .margin({ left: CARD_PADDING, right: CARD_PADDING, top: 64 })
        .width(this.cardWidth - CARD_PADDING * 2)
        .height(CARD_AVATAR_SIZE)
      }
      .width('100%')
      .height(CARD_HEADER_HEIGHT)

      Stack({ alignContent: Alignment.Start }) {
        if (this.message() === undefined || this.isFinished()) {
          Row() {
            Text(this.message() === undefined ? $r('app.string.demo_meeting_invalid') : $r('app.string.demo_meeting_ended'))
              .fontSize(CARD_JOIN_FONT)
              .fontColor(this.themeState.colors.textColorSummary)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.isLoading()) {
          Row({ space: CARD_AVATAR_GAP }) {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(this.themeState.colors.textColorSummary)
            Text(this.isStarting() ? $r('app.string.demo_meeting_starting') : $r('app.string.demo_meeting_joining'))
              .fontSize(CARD_JOIN_FONT)
              .fontColor(this.themeState.colors.textColorSecondary)
              .maxLines(2)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ left: CARD_PADDING, right: CARD_PADDING })
        } else {
          Text(this.detailText())
            .fontSize(CARD_JOIN_FONT)
            .fontColor(this.themeState.colors.textColorSecondary)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ left: CARD_PADDING, right: this.joinWidth() + 20 })
            .width(this.cardWidth - CARD_PADDING - this.joinWidth() - 20)

          Row() {
            Text(this.joinLabel())
              .fontSize(CARD_JOIN_FONT)
              .fontColor(this.snapshot().joined ? this.themeState.colors.textColorSecondary :
                this.themeState.colors.textColorButton)
              .maxLines(1)
          }
          .height(CARD_JOIN_HEIGHT)
          .padding({ left: CARD_PADDING, right: CARD_PADDING })
          .borderRadius(8)
          .position({ x: this.cardWidth - CARD_PADDING - this.joinWidth(), y: (CARD_FOOTER_HEIGHT - CARD_JOIN_HEIGHT) / 2 })
          .backgroundColor(this.snapshot().joined ? this.themeState.colors.buttonColorSecondaryDefault :
            (this.isFailed() ? this.themeState.colors.buttonColorPrimaryDefault : this.themeState.colors.tagColorLevel1))
          .onClick(() => this.open())
        }
      }
      .width('100%')
      .height(CARD_FOOTER_HEIGHT)
      .backgroundColor(this.themeState.colors.bgColorOperate)
    }
    .width(this.cardWidth)
    .height(CARD_HEADER_HEIGHT + CARD_FOOTER_HEIGHT)
    .borderRadius(8)
    .clip(true)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .onClick(() => this.open())
  }

  @Builder
  private AvatarBuilder(person: ChatMeetingPerson) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.avatarFor(person).length > 0) {
        Image(this.avatarFor(person))
          .width(CARD_AVATAR_SIZE)
          .height(CARD_AVATAR_SIZE)
          .borderRadius(4)
          .objectFit(ImageFit.Cover)
      } else {
        Column()
          .width(CARD_AVATAR_SIZE)
          .height(CARD_AVATAR_SIZE)
          .borderRadius(4)
          .backgroundColor(this.themeState.colors.tagColorLevel1)

        Text(person.displayName(this.fallbackNameOf(person)).substring(0, 1).toUpperCase())
          .fontSize(13)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (this.personStatus(person) === ChatMeetingPersonStatus.CALLING) {
        Column() {
          Text('···').fontSize(10).fontColor(Color.White)
        }
        .width(CARD_AVATAR_SIZE)
        .height(CARD_AVATAR_SIZE)
        .borderRadius(4)
        .backgroundColor('#66000000')
        .justifyContent(FlexAlign.Center)
      } else if (this.personStatus(person) === ChatMeetingPersonStatus.DISCONNECTED) {
        Column() {
          Text('×').fontSize(14).fontColor(Color.White)
        }
        .width(CARD_AVATAR_SIZE)
        .height(CARD_AVATAR_SIZE)
        .borderRadius(4)
        .backgroundColor('#66000000')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width(CARD_AVATAR_SIZE)
    .height(CARD_AVATAR_SIZE)
  }
}
