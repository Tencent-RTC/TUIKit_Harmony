import { RectShape } from '@kit.ArkUI'
import { BusinessError } from '@kit.BasicServicesKit'
import { image } from '@kit.ImageKit'
import { AtomicPusher, PusherConnectState, PusherState } from '@tencentcloud/atomicxcore'
import { LevelBadgeView } from '../theme/LevelBadgeView'
import { GiftDisplayConfig } from '../gift/display/GiftDisplayView'
import { AudienceWelcomeController, AudienceWelcomeView } from './AudienceWelcomeView'
import { BarrageUIState, BarrageUIStore, Comment, LiveGiftBarrage } from './BarrageStore'
import { GiftNoticeController, BarrageGiftNoticeView } from './BarrageGiftNoticeView'
import { LiveKitResources, LiveKitSafeArea } from '../LiveKitResources'
import { LevelBadgeTier } from '../theme/LevelBadgeView'
import { LiveTheme, rgba, white } from '../theme/LiveTheme'
import { BarrageEmojiConverter, BarrageEmojiSegment } from './emoji/BarrageEmojiConverter'

const defaultWidthRatio: number = 0.8

const maximumMessageCount: number = 100
const bottomThreshold: number = 8
const topFadeHeight: number = 22

class LiveInteractionLayout {
  commentHeight: number
  visibleCommentHeight: number
  welcomeTop: number
  giftNoticeBottom: number
  constructor(topBoundary: number | undefined, bottom: number, contentHeight: number,
    isWelcomeVisible: boolean, giftNoticeHeight: number, safeBottom: number) {
    this.commentHeight = topBoundary === undefined ? 184 : Math.max(0, bottom - topBoundary)
    const welcomeReservation = isWelcomeVisible ? 32 : 0
    const giftReservation = giftNoticeHeight > 0 ? giftNoticeHeight + 4 : 0
    this.visibleCommentHeight = topBoundary === undefined ? -1 : Math.max(0, bottom - topBoundary - welcomeReservation - giftReservation)
    const used = Math.min(contentHeight, this.visibleCommentHeight < 0 ? this.commentHeight : this.visibleCommentHeight)
    this.welcomeTop = bottom - used - 4 - 28
    this.giftNoticeBottom = Math.min(safeBottom, bottom - 4) - used - welcomeReservation
  }
}

class Message {
  id: string
  revision: number = 0
  userName: string
  content: string
  level: number
  isHost: boolean
  gift?: LiveGiftBarrage
  isSystemAnnouncement: boolean

  constructor(id: string, userName: string, content: string, level: number, isHost: boolean = false,
    gift?: LiveGiftBarrage, isSystemAnnouncement: boolean = false) {
    this.id = id
    this.userName = userName
    this.content = content
    this.level = level
    this.isHost = isHost
    this.gift = gift
    this.isSystemAnnouncement = isSystemAnnouncement
  }
}

export class LiveCommentRowStyle {
  static readonly background: string = LiveTheme.Color.control(0.34)
  static readonly fontSize: number = 13
  static readonly cornerRadius: number = 9
  static readonly horizontalInset: number = 6

  static displayUserName(raw: string): string {
    const name = raw.split(/\r?\n/).join(' ')
    const characters = Array.from(name)
    return characters.length > 20 ? characters.slice(0, 20).join('') + '…' : name
  }
}

function displayContent(raw: string): string {
  const content = BarrageEmojiConverter.visiblePrefix(raw, 200)
  return content === raw ? raw : content + '...'
}

function senderName(barrage: LiveGiftBarrage): string {
  const name = barrage.senderName.length === 0 ? barrage.senderID : barrage.senderName
  return name.length === 0 ? LiveKitResources.localizedString('tuilivekit.common.viewer') : name
}

class CommentBadgeCache {
  private images: Map<string, Promise<image.PixelMap>> = new Map()
  private isReleased: boolean = false

  get(key: string, context: UIContext, builder: CustomBuilder): Promise<image.PixelMap> {
    if (this.isReleased) {
      return Promise.reject(new Error('Comment badge owner released'))
    }
    const cached = this.images.get(key)
    if (cached !== undefined) {
      return cached
    }
    // Snapshot may throw before returning a Promise; keep failures in the same rejection path.
    const pending = Promise.resolve().then(() => {
      if (this.isReleased) {
        throw new Error('Comment badge owner released')
      }
      return context.getComponentSnapshot().createFromBuilder(builder, 0, true,
        { waitUntilRenderFinished: true })
    }).then((bitmap: image.PixelMap) => {
      if (this.isReleased) {
        bitmap.release()
        throw new Error('Comment badge owner released')
      }
      return bitmap
    }).catch((error: Error) => {
      this.images.delete(key)
      throw error
    })
    this.images.set(key, pending)
    return pending
  }

  release(): void {
    this.isReleased = true
    this.images.forEach((pending: Promise<image.PixelMap>) => {
      pending.then((bitmap: image.PixelMap) => bitmap.release()).catch(() => {
      })
    })
    this.images.clear()
  }
}

@Component
struct CommentContentView {
  @Prop @Watch('onMessageChanged') message: Message = new Message('', '', '', 0)
  cache: CommentBadgeCache = new CommentBadgeCache()
  @State private levelImage: image.PixelMap | undefined = undefined
  @State private hostImage: image.PixelMap | undefined = undefined
  @State private failedEmojiTokens: string[] = []
  private isMounted: boolean = false
  private badgeRequest: number = 0
  private badgeRetryTasks: number[] = []

  @Builder
  levelBadgeSpan(width: number) {
    ImageSpan(this.levelImage ?? '')
      .width(width)
      .height(18)
      .objectFit(ImageFit.Contain)
      .margin({ right: 4 })
      .verticalAlign(ImageSpanAlignment.CENTER)
  }

  @Builder
  messageRow(message: Message, badgeWidth: number) {
    Text() {
      if (message.isSystemAnnouncement) {
        Span(message.content).fontColor(LiveTheme.Color.nickname)
      } else {
        this.levelBadgeSpan(badgeWidth)
        if (message.isHost) {
          ImageSpan(this.hostImage ?? '').width(35).height(18).objectFit(ImageFit.Contain)
            .margin({ right: 4 }).verticalAlign(ImageSpanAlignment.CENTER)
        }
        Span(`${LiveCommentRowStyle.displayUserName(message.userName)}：`).fontColor(LiveTheme.Color.nickname)
        this.commentContent(displayContent(message.content))
      }
    }
    .fontSize(LiveCommentRowStyle.fontSize)
    .fontWeight(600)
    .wordBreak(WordBreak.BREAK_ALL)
    .padding({
      left: 6,
      right: 6,
      top: 3,
      bottom: 3
    })
    .backgroundColor(LiveCommentRowStyle.background)
    .borderRadius(LiveCommentRowStyle.cornerRadius)
    .accessibilityText(`${message.userName}：${displayContent(message.content)}`)
  }

  @Builder
  commentContent(content: string) {
    ForEach(BarrageEmojiConverter.parse(content), (segment: BarrageEmojiSegment) => {
      if (segment.emoji === undefined) {
        Span(segment.text).fontColor(white(0.94))
      } else if (this.failedEmojiTokens.includes(segment.emoji.token)) {
        Span(segment.emoji.token).fontColor(white(0.94))
      } else {
        ImageSpan(LiveKitResources.image(segment.emoji.assetName))
          .width(18)
          .height(18)
          .objectFit(ImageFit.Contain)
          .verticalAlign(ImageSpanAlignment.CENTER)
          .onError(() => {
            const token = segment.emoji?.token ?? ''
            if (token.length > 0 && !this.failedEmojiTokens.includes(token)) {
              this.failedEmojiTokens = this.failedEmojiTokens.concat([token])
            }
          })
      }
    }, (segment: BarrageEmojiSegment, index: number) => `${index}:${segment.emoji?.token ?? segment.text}`)
  }

  @Builder
  giftBarrageRow(barrage: LiveGiftBarrage, badgeWidth: number) {
    Text() {
      this.levelBadgeSpan(badgeWidth)
      Span(LiveCommentRowStyle.displayUserName(senderName(barrage)))
        .fontColor(LiveTheme.Color.nickname)
      Span(` ${LiveKitResources.localizedString('tuilivekit.common.gift.sent')} `)
        .fontColor(rgba(1, 0.957, 0.812))
      Span(`${barrage.giftName} `)
        .fontColor(rgba(1, 0.906, 0.639))
      if (barrage.giftIconURL.length > 0) {
        ImageSpan(barrage.giftIconURL)
          .width(22)
          .height(22)
          .objectFit(ImageFit.Contain)
          .verticalAlign(ImageSpanAlignment.CENTER)
        Span(' ')
      }
      Span(`×${barrage.count}`)
        .fontColor(rgba(1, 0.906, 0.639))
        .fontWeight(FontWeight.Bold)
    }
    .fontSize(LiveCommentRowStyle.fontSize)
    .fontWeight(600)
    .wordBreak(WordBreak.BREAK_ALL)
    .padding({
      left: 6,
      right: 6,
      top: 3,
      bottom: 3
    })
    .backgroundColor(LiveCommentRowStyle.background)
    .borderRadius(LiveCommentRowStyle.cornerRadius)
    .clip(true)
    .accessibilityText(`${senderName(barrage)} ${LiveKitResources.localizedString(
      'tuilivekit.common.gift.sent')} ${barrage.giftName} ×${barrage.count}`)
  }

  @Builder
  levelBadgeImage(level: number) {
    Stack() {
      LevelBadgeView({ level: level, isInline: true }).scale({ x: 1.2, y: 1.2 })
    }.width(LevelBadgeTier.width(level, this.getUIContext()) * 1.2).height(18)
  }

  @Builder
  hostBadgeImage() {
    Text(LiveKitResources.localizedString('tuilivekit.common.host'))
      .fontSize(10)
      .fontWeight(FontWeight.Bold)
      .fontColor(Color.White)
      .textAlign(TextAlign.Center)
      .width(35)
      .height(18)
      .borderRadius(9)
      .borderWidth(this.getUIContext().px2vp(1))
      .borderColor(rgba(0.61, 0.93, 1, 0.49))
      .backgroundColor(rgba(0.196, 0.4, 0.643))
  }

  private onMessageChanged(): void {
    this.failedEmojiTokens = []
    if (this.isMounted) this.loadBadges()
  }

  aboutToAppear(): void {
    this.isMounted = true
    this.loadBadges()
  }

  private loadBadges(): void {
    if (this.message.isSystemAnnouncement) return
    const request = ++this.badgeRequest
    const level = this.message.gift?.senderLevel ?? this.message.level
    this.loadBadge(`level:${level}`, () => this.levelBadgeImage(level), false, request)
    if (this.message.isHost && this.message.gift === undefined) {
      this.loadBadge('host', () => this.hostBadgeImage(), true, request)
    }
  }

  private loadBadge(key: string, builder: CustomBuilder, isHost: boolean, request: number, attempt: number = 0): void {
    if (!this.isMounted || request !== this.badgeRequest) {
      return
    }
    this.cache.get(key, this.getUIContext(), builder).then((bitmap: image.PixelMap) => {
      if (!this.isMounted || request !== this.badgeRequest) {
        return
      }
      if (isHost) {
        this.hostImage = bitmap
      } else {
        this.levelImage = bitmap
      }
    }).catch((error: BusinessError) => {
      if (!this.isMounted || request !== this.badgeRequest) {
        return
      }
      if (error.code === 160001 && attempt < 2) {
        this.badgeRetryTasks.push(setTimeout(() => {
          this.loadBadge(key, builder, isHost, request, attempt + 1)
        }, 80 * (attempt + 1)))
      } else {
        console.error(`Comment ${isHost ? 'host' : 'level'} badge: code=${error.code}, ${error.message}`)
      }
    })
  }

  aboutToDisappear(): void {
    this.isMounted = false
    this.badgeRequest += 1
    this.badgeRetryTasks.forEach((task: number) => clearTimeout(task))
    this.badgeRetryTasks = []
  }

  build() {
    if (this.message.gift !== undefined) {
      this.giftBarrageRow(this.message.gift,
        LevelBadgeTier.width(this.message.gift.senderLevel, this.getUIContext()) * 1.2)
    } else {
      this.messageRow(this.message,
        LevelBadgeTier.width(this.message.level, this.getUIContext()) * 1.2)
    }
  }
}

export enum BarrageScene {
  pusher,
  playerPortrait,
  playerLandscape,
}

@Observed
export class BarrageStreamController {
  @Track scene: BarrageScene
  private readonly store: BarrageUIStore = new BarrageUIStore()
  @Track readonly welcomes: AudienceWelcomeController = new AudienceWelcomeController()
  @Track readonly giftNotices: GiftNoticeController = new GiftNoticeController()
  @Track messages: Message[] = []
  @Track isBarrageEnabled: boolean = true
  onSendError?: (message: string) => void
  private readonly showsSystemAnnouncementOnConnect: boolean
  private hasConnectedForSystemAnnouncement: boolean = false
  private isPresentationSuspended: boolean = false
  private isLandscapeMode: boolean = false
  private isViewAttached: boolean = true
  private unsubscribeGiftDisplayConfig?: () => void
  @Track private showsAnnouncement: boolean = false
  @Track private seatRegions: Area[] = []
  @Track private smallWindows: Area[] = []
  @Track private originX: number = 0
  @Track private originY: number = 0
  @Track private safeBottom: number = 0
  @Track private toolbarHeight: number = 0
  @Track private contentHeight: number = 0
  @Track private contentBeforeEditing?: number
  @Track private heightBeforeEditing: number = 0
  @Track private composerBottom: number = 0
  @Track private welcomeVisible: boolean = false
  @Track private giftPanelHeight: number = 0
  @Track width: number = 0
  @Track height: number = 0
  @Track listWidth: number = 0
  @Track listBottom: number = 0
  @Track listHeight: number = 184
  @Track visibleHeight: number = -1
  @Track welcomeTop: number = 0
  @Track giftTop: number = 0
  @Track topBoundary: number = 0

  constructor(scene: BarrageScene, showsSystemAnnouncementOnConnect: boolean = true) {
    this.scene = scene
    this.showsSystemAnnouncementOnConnect = showsSystemAnnouncementOnConnect
  }

  get isBound(): boolean {
    return this.store.state.liveID.length > 0
  }

  setScene(scene: BarrageScene): void {
    this.scene = scene
  }

  resetPresentation(): void {
    this.contentBeforeEditing = undefined
    this.heightBeforeEditing = 0
    this.composerBottom = 0
    this.giftPanelHeight = 0
    this.visibleHeight = -1
    this.layoutStream()
  }

  get selfMessageBanError(): string | undefined {
    return this.store.isSelfMessageBanned() ? BarrageUIStore.sendErrorMessage(10017) : undefined
  }

  bind(liveID: string, hostUserID: string, applicationActive: boolean = true,
    bindsGiftBarrage: boolean | undefined = true, presentationSuspended: boolean = false,
    canPresentWelcome?: () => boolean, usesGiftReceiverEvents: boolean = false): void {
    if (liveID.length === 0) {
      this.unbind()
      return
    }
    const liveChanged = this.store.state.liveID !== liveID
    if (liveChanged) {
      this.showsAnnouncement = this.scene !== BarrageScene.pusher
      this.hasConnectedForSystemAnnouncement = false
    }
    this.isPresentationSuspended = presentationSuspended
    this.store.onStateChanged = (state: BarrageUIState) => {
      if (state.liveID.length > 0) this.renderComments(state.comments)
    }
    this.store.onSendError = (message: string) => {
      if (this.store.state.liveID === liveID) this.onSendError?.(message)
    }
    this.giftNotices.onLayoutChanged = () => this.layoutStream()
    this.store.bind(liveID, hostUserID, applicationActive, usesGiftReceiverEvents)
    this.store.setGiftBarrageSuspended(presentationSuspended)
    if (bindsGiftBarrage !== undefined) {
      if (bindsGiftBarrage) this.store.bindGiftBarrage()
      else this.store.unbindGiftBarrage()
    }
    if (this.scene === BarrageScene.playerLandscape) {
      this.giftNotices.unbind()
      this.welcomes.unbind()
      this.layoutStream()
      return
    }
    if (this.unsubscribeGiftDisplayConfig === undefined) {
      this.unsubscribeGiftDisplayConfig = GiftDisplayConfig.addListener(() => this.updateGiftNoticeSuspension())
    }
    this.giftNotices.bind(liveID, hostUserID, usesGiftReceiverEvents, applicationActive,
      this.isGiftNoticeSuspended)
    this.welcomes.bind(liveID, () => {
      if (!this.isViewAttached) return false
      return canPresentWelcome?.() ?? true
    }, applicationActive, this.isWelcomeSuspended)
    if (this.scene === BarrageScene.pusher) {
      this.updatePusherState(AtomicPusher.shared().getState())
    }
    this.layoutStream()
  }

  unbind(keepingMessages: boolean = false): void {
    this.unsubscribeGiftDisplayConfig?.()
    this.unsubscribeGiftDisplayConfig = undefined
    this.giftNotices.unbind()
    this.welcomes.unbind()
    this.store.onStateChanged = undefined
    this.store.onSendError = undefined
    this.store.unbind()
    this.isPresentationSuspended = false
    this.reset(keepingMessages)
  }

  attach(): void {
    if (this.isViewAttached) return
    this.isViewAttached = true
    this.store.setViewAttached(true)
    this.updateGiftNoticeSuspension()
    this.updateWelcomeSuspension()
    this.giftNotices.attach()
    this.welcomes.attach()
  }

  detach(): void {
    if (!this.isViewAttached) return
    this.isViewAttached = false
    this.store.setViewAttached(false)
    this.giftNotices.detach()
    this.welcomes.detach()
  }

  bindGiftBarrage(): void {
    this.store.bindGiftBarrage()
  }

  unbindGiftBarrage(): void {
    this.store.unbindGiftBarrage()
  }

  setSuspended(suspended: boolean): void {
    this.isPresentationSuspended = suspended
    this.store.setGiftBarrageSuspended(suspended)
    this.updateGiftNoticeSuspension()
    this.updateWelcomeSuspension()
  }

  setLandscapeMode(landscape: boolean): void {
    if (this.isLandscapeMode === landscape) return
    this.isLandscapeMode = landscape
    this.updateGiftNoticeSuspension()
    this.updateWelcomeSuspension()
  }

  updatePusherState(state: PusherState): void {
    if (this.scene !== BarrageScene.pusher || !this.showsSystemAnnouncementOnConnect ||
      this.hasConnectedForSystemAnnouncement || state.pusherInfo.liveID !== this.store.state.liveID ||
      state.networkState !== PusherConnectState.CONNECTED) {
      return
    }
    this.hasConnectedForSystemAnnouncement = true
    this.showSystemAnnouncement()
  }

  sendComment(text: string): void {
    this.store.sendComment(text)
  }

  private get isGiftNoticeSuspended(): boolean {
    return this.isPresentationSuspended || !this.isViewAttached ||
      (this.isLandscapeMode && !GiftDisplayConfig.isLandscapeGiftAnimationEnabled)
  }

  private get isWelcomeSuspended(): boolean {
    return this.isPresentationSuspended || this.isLandscapeMode || !this.isViewAttached
  }

  private updateWelcomeSuspension(): void {
    this.welcomes.setSuspended(this.isWelcomeSuspended)
  }

  private updateGiftNoticeSuspension(): void {
    this.giftNotices.setSuspended(this.isGiftNoticeSuspended)
  }

  private reset(keepingMessages: boolean): void {
    this.giftNotices.onLayoutChanged = undefined
    this.showsAnnouncement = false
    this.hasConnectedForSystemAnnouncement = false
    this.contentBeforeEditing = undefined
    this.welcomeVisible = false
    if (!keepingMessages) {
      this.messages = []
      this.contentHeight = 0
    }
    this.layoutStream()
  }

  private showSystemAnnouncement(): void {
    if (this.showsAnnouncement || this.store.state.liveID.length === 0) return
    this.showsAnnouncement = true
    this.renderComments(this.store.state.comments)
  }

  private renderComments(comments: Comment[]): void {
    const previous = new Map<string, Message>()
    this.messages.forEach((message: Message) => previous.set(message.id, message))
    const messages = comments.map((comment: Comment) => {
      const message = previous.get(comment.id)
      if (message !== undefined && message.userName === comment.senderName && message.content === comment.text &&
        message.level === comment.level && message.isHost === comment.isHost &&
        this.sameGift(message.gift, comment.gift)) {
        return message
      }
      const gift = comment.gift
      const snapshot = gift === undefined ? undefined : new LiveGiftBarrage(gift.giftID, gift.giftName,
        gift.giftIconURL, gift.count, gift.senderID, gift.senderName, gift.senderLevel, gift.id,
        gift.receiverID, gift.receiverName, gift.receivedAt)
      const row = new Message(comment.id, comment.senderName, comment.text, comment.level, comment.isHost, snapshot)
      row.revision = (message?.revision ?? 0) + 1
      return row
    })
    if (this.showsAnnouncement) {
      const role = this.scene === BarrageScene.pusher ? 'pusher' : 'player'
      const id = `${role}-system-${this.store.state.liveID}`
      messages.unshift(previous.get(id) ?? new Message(id, '',
        LiveKitResources.localizedString(`tuilivekit.${role}.system_announcement`), 0, false, undefined, true))
    }
    if (messages.length !== this.messages.length ||
      messages.some((message: Message, index: number) => message !== this.messages[index])) {
      this.messages = messages
    }
  }

  private sameGift(left: LiveGiftBarrage | undefined, right: LiveGiftBarrage | undefined): boolean {
    if (left === undefined || right === undefined) {
      return left === right
    }
    return left.id === right.id && left.giftID === right.giftID && left.giftName === right.giftName &&
      left.giftIconURL === right.giftIconURL && left.count === right.count && left.senderID === right.senderID &&
      left.senderName === right.senderName && left.senderLevel === right.senderLevel &&
      left.receiverID === right.receiverID && left.receiverName === right.receiverName &&
      left.receivedAt === right.receivedAt
  }

  updateBounds(area: Area, safeBottom: number, toolbarHeight: number): void {
    this.width = Number(area.width)
    this.height = Number(area.height)
    this.originX = Number(area.globalPosition.x)
    this.originY = Number(area.globalPosition.y)
    this.toolbarHeight = toolbarHeight
    this.updateSafeBottom(safeBottom)
  }

  updateSafeBottom(value: number): void {
    this.safeBottom = value
    this.layoutStream()
  }

  updateSeatRegions(regions: Area[], smallWindows: Area[] = []): void {
    this.seatRegions = regions
    this.smallWindows = smallWindows
    this.layoutStream()
  }

  updateGiftPanelHeight(height: number): void {
    this.giftPanelHeight = height
    this.layoutStream()
  }

  updateWelcomeVisibility(visible: boolean): void {
    this.welcomeVisible = visible
    this.layoutStream()
  }

  updateContentHeight(height: number): void {
    this.contentHeight = height
    this.layoutStream()
  }

  setComposerPresented(presented: boolean): void {
    if (presented === (this.contentBeforeEditing !== undefined)) return
    this.heightBeforeEditing = this.visibleHeight < 0 ? this.listHeight : Math.min(this.visibleHeight, this.listHeight)
    this.contentBeforeEditing = presented ? this.contentHeight : undefined
    this.layoutStream()
  }

  updateComposerBottom(bottom: number): void {
    this.composerBottom = bottom
    if (this.contentBeforeEditing !== undefined) this.layoutStream()
  }

  private seatBoundary(normalBottom: number): number | undefined {
    let edge: number | undefined
    this.seatRegions.forEach((area: Area) => {
      const top = Number(area.globalPosition.y) - this.originY
      const left = Number(area.globalPosition.x) - this.originX
      const bottom = top + Number(area.height)
      if (Number(area.height) > 0 && Number(area.width) > 0 && top < this.height && bottom > 0 &&
        left < this.width && left + Number(area.width) > 0) edge = Math.max(edge ?? 0, bottom)
    })
    if (edge === undefined) {
      return this.scene === BarrageScene.pusher && this.store.isGridActive ? this.height : undefined
    }
    const top = Math.min(this.height, edge + 8)
    return this.scene === BarrageScene.pusher || normalBottom - top >= 184 ? top : undefined
  }

  private layoutStream(): void {
    if (this.scene === BarrageScene.playerLandscape || this.height <= 0 || this.width <= 0) return
    const safe = this.height - this.safeBottom
    const normalBottom = safe - this.toolbarHeight - 14
    const boundary = this.seatBoundary(normalBottom)
    const bottom = this.giftPanelHeight > 0 ?
      Math.max(0, Math.min(normalBottom, safe - this.giftPanelHeight - 4)) : normalBottom
    const layout = new LiveInteractionLayout(boundary, bottom, this.contentBeforeEditing ?? this.contentHeight,
      this.welcomeVisible, this.giftNotices.reservedHeight, safe)
    const editing = this.contentBeforeEditing !== undefined
    this.topBoundary = boundary ?? 0
    this.listBottom = editing ? this.composerBottom + 6 : this.height - bottom
    this.listHeight = editing ? this.heightBeforeEditing : layout.commentHeight
    this.visibleHeight = editing ? -1 : layout.visibleCommentHeight
    this.welcomeTop = layout.welcomeTop
    this.giftTop = layout.giftNoticeBottom - 92

    const viewportBottom = this.originY + this.height - this.listBottom
    let width = Math.min(this.width * defaultWidthRatio, this.width - 24)
    this.smallWindows.forEach((area: Area) => {
      const y = Number(area.globalPosition.y)
      if (y < viewportBottom && y + Number(area.height) > viewportBottom - this.listHeight) {
        width = Math.min(width, Number(area.globalPosition.x) - this.originX - 12 - 8)
      }
    })
    this.listWidth = Math.max(17, width)
  }
}

@Component
export struct BarrageStreamView {
  @ObjectLink controller: BarrageStreamController
  @ObjectLink @Watch('onPusherStateChanged') pusherState: PusherState
  @StorageProp(LiveKitSafeArea.bottomKey) @Watch('onSafeBottomChanged') safeBottom: number = 0
  @Prop toolbarHeight: number = 0
  @Prop controlsVisible: boolean = true
  @Prop cleanScreenProgress: number = 0

  aboutToAppear(): void {
    this.controller.attach()
    this.onPusherStateChanged()
  }

  aboutToDisappear(): void {
    this.controller.detach()
  }

  private onPusherStateChanged(): void {
    this.controller.updatePusherState(this.pusherState)
  }

  private onSafeBottomChanged(): void {
    this.controller.updateSafeBottom(this.safeBottom)
  }

  private noticeClip(top: number, height: number): RectShape {
    const clipped = Math.min(height, Math.max(0, this.controller.topBoundary - top))
    return new RectShape({ width: this.controller.width, height: height - clipped }).offset({ x: 0, y: clipped })
  }

  build() {
    if (this.controller.scene === BarrageScene.playerLandscape) {
      BarrageList({ messages: this.controller.messages })
        .visibility(this.controller.isBarrageEnabled ? Visibility.Visible : Visibility.Hidden)
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        Stack({ alignContent: Alignment.TopStart }) {
          BarrageList({
            messages: this.controller.messages,
            maximumVisibleHeight: this.controller.visibleHeight,
            onContentHeightChanged: (height: number) => this.controller.updateContentHeight(height),
          })
            .width(this.controller.listWidth)
            .height(this.controller.listHeight)
            .position({ left: 12, bottom: this.controller.listBottom })
          AudienceWelcomeView({
            controller: this.controller.welcomes,
            onVisibilityChanged: (visible: boolean) => this.controller.updateWelcomeVisibility(visible),
          })
            .width('100%')
            .height(28)
            .clipShape(this.noticeClip(this.controller.welcomeTop, 28))
            .position({ left: 0, top: this.controller.welcomeTop })
        }
        .width('100%')
        .height('100%')
        .visibility(this.controlsVisible ? Visibility.Visible : Visibility.Hidden)
        .hitTestBehavior(HitTestMode.Transparent)
        .enabled(this.cleanScreenProgress === 0)
        .opacity(1 - this.cleanScreenProgress)
        .translate({ x: this.controller.width * this.cleanScreenProgress })
        BarrageGiftNoticeView({ controller: this.controller.giftNotices })
          .height(92)
          .padding({ left: 12, right: 12 })
          .clipShape(this.noticeClip(this.controller.giftTop, 92))
          .position({ left: 0, top: this.controller.giftTop })
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Transparent)
      .onAreaChange((_: Area, area: Area) => this.controller.updateBounds(area, this.safeBottom, this.toolbarHeight))
    }
  }
}

@Component
struct BarrageList {
  @Prop @Watch('onMessagesChanged') messages: Message[] = []
  onContentHeightChanged?: (height: number) => void
  @Prop @Watch('onViewportChanged') maximumVisibleHeight: number = -1
  @State private viewportWidth: number = 0
  private rowAreas: Map<string, Area> = new Map()
  private readingID?: string
  private readingDistance: number = 0
  private layoutClipTop: number = 0
  private layoutViewportHeight: number = 0
  private lastContentHeight: number = -1
  private pendingAnimation: boolean = false

  @State private rows: Message[] = []
  @State private unreadCount: number = 0
  @State private viewportHeight: number = 0
  private isFollowingLatest: boolean = true
  private isUserScrolling: boolean = false
  private didUserScroll: boolean = false
  private scrollRequest: number = 0
  private scrollTasks: number[] = []
  private contentHeight: number = 0
  private scroller: Scroller = new Scroller()
  private badgeCache: CommentBadgeCache = new CommentBadgeCache()

  aboutToAppear(): void {
    this.badgeCache = new CommentBadgeCache()
    this.onMessagesChanged()
  }

  aboutToDisappear(): void {
    this.badgeCache.release()
    this.cancelScrollTasks()
  }

  private cancelScrollTasks(): void {
    this.scrollRequest += 1
    this.scrollTasks.forEach((task: number) => clearTimeout(task))
    this.scrollTasks = []
  }

  private onMessagesChanged(): void {
    const next = this.messages.slice(-maximumMessageCount)
    if (next.length === this.rows.length && next.every((message: Message, index: number) =>
      message.id === this.rows[index].id && message.revision === this.rows[index].revision)) {
      return
    }
    if (next.length === 0) {
      this.prepareForReuse()
      return
    }
    const wasEmpty = this.rows.length === 0
    const addedCount = this.numberOfNewMessages(this.rows, next)
    const latestIsHost = next.length > 0 && next[next.length - 1].isHost &&
      !this.rows.some((m: Message) => m.id === next[next.length - 1].id)
    this.captureReadingAnchor(next)
    const ids = new Set(next.map((m: Message) => m.id))
    this.rowAreas.forEach((_: Area, id: string) => { if (!ids.has(id)) this.rowAreas.delete(id) })
    this.rows = next
    if (wasEmpty || this.isFollowingLatest || latestIsHost) {
      this.isFollowingLatest = true
      this.unreadCount = 0
      this.scheduleScrollToLatest(!wasEmpty)
    } else if (addedCount > 0) {
      this.unreadCount += addedCount
      this.scheduleLayoutCommit()
    } else {
      this.scheduleLayoutCommit()
    }
  }

  private prepareForReuse(): void {
    this.cancelScrollTasks()
    this.rows = []
    this.rowAreas.clear()
    this.readingID = undefined
    this.lastContentHeight = -1
    this.unreadCount = 0
    this.isFollowingLatest = true
    this.isUserScrolling = false
    this.contentHeight = 0
  }

  private numberOfNewMessages(previous: Message[], next: Message[]): number {
    const ids = new Set(previous.map((m: Message) => m.id))
    return next.filter((m: Message) => !ids.has(m.id)).length
  }

  private visibleHeight(): number {
    return Math.min(this.viewportHeight, this.maximumVisibleHeight < 0 ? this.viewportHeight : this.maximumVisibleHeight)
  }
  private clipTop(): number { return Math.max(0, this.viewportHeight - this.visibleHeight()) }
  private onViewportChanged(): void {
    this.captureReadingAnchor(this.rows)
    this.scheduleLayoutCommit()
  }
  private captureReadingAnchor(retained: Message[]): void {
    if (this.isFollowingLatest) return
    const offset = this.scroller.currentOffset().yOffset
    const ids = new Set(retained.map((m: Message) => m.id))
    const anchor = this.rows.find((m: Message) => {
      const area = this.rowAreas.get(m.id)
      return ids.has(m.id) && area !== undefined &&
        (area.position.y as number) + (area.height as number) + topFadeHeight >= offset
    })
    this.readingID = anchor?.id
    const area = anchor === undefined ? undefined : this.rowAreas.get(anchor.id)
    this.readingDistance = area === undefined ? 0 :
      this.layoutViewportHeight - ((area.position.y as number) + topFadeHeight + this.layoutClipTop - offset)
  }
  private scheduleScrollToLatest(animated: boolean): void {
    this.pendingAnimation = animated
    this.scheduleLayoutCommit()
  }
  private scheduleLayoutCommit(): void {
    if (this.scrollTasks.length > 0) return
    const request = this.scrollRequest
    this.scrollTasks.push(setTimeout(() => {
      this.scrollTasks = []
      if (request !== this.scrollRequest || this.isUserScrolling) return
      if (this.isFollowingLatest) {
        this.scroller.scrollEdge(Edge.Bottom, { velocity: this.pendingAnimation ? 1200 : 0 })
      } else {
        const area = this.readingID === undefined ? undefined : this.rowAreas.get(this.readingID)
        const offset = area === undefined ? 0 :
          (area.position.y as number) + topFadeHeight + this.clipTop() - this.viewportHeight + this.readingDistance
        this.scroller.scrollTo({ xOffset: 0, yOffset: Math.max(0, offset) })
      }
      this.layoutClipTop = this.clipTop()
      this.layoutViewportHeight = this.viewportHeight
      this.pendingAnimation = false
    }, 0))
  }

  private isNearBottom(): boolean {
    return this.contentHeight + this.clipTop() - this.scroller.currentOffset().yOffset - this.viewportHeight <= bottomThreshold
  }

  private updateFollowingState(): void {
    this.isFollowingLatest = this.isNearBottom()
    if (this.isFollowingLatest) {
      this.unreadCount = 0
    }
  }

  private notifyContentHeightIfNeeded(): void {
    const rawHeight = Math.max(0, this.contentHeight - topFadeHeight)
    if (Math.abs(rawHeight - this.lastContentHeight) > 0.5) {
      this.lastContentHeight = rawHeight
      this.onContentHeightChanged?.(rawHeight)
    }
  }

  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Stack() {
        Scroll(this.scroller) {
          Column() {
            Column({ space: 2 }) {
              ForEach(this.rows, (message: Message) => {
                CommentContentView({ message: message, cache: this.badgeCache })
                  .onAreaChange((_: Area, area: Area) => { this.rowAreas.set(message.id, area); this.scheduleLayoutCommit() })
              }, (message: Message) => message.id + '-' + message.revision)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .onAreaChange((_: Area, area: Area) => {
              this.contentHeight = (area.height as number) + topFadeHeight
              this.notifyContentHeightIfNeeded()
              this.scheduleLayoutCommit()
            })
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .padding({ top: topFadeHeight + this.clipTop() })
          .constraintSize({ minHeight: this.viewportHeight })
        }
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        .width('100%')
        .height('100%')
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down) { this.cancelScrollTasks(); this.isUserScrolling = true; this.didUserScroll = false }
          if ((event.type === TouchType.Up || event.type === TouchType.Cancel) && !this.didUserScroll) {
            this.isUserScrolling = false
            this.scheduleLayoutCommit()
          }
        })
        .onDidScroll(() => {
          if (this.isUserScrolling) {
            this.didUserScroll = true
            this.updateFollowingState()
          }
        })
        .onScrollStop(() => {
          if (this.isUserScrolling) this.updateFollowingState()
          this.isUserScrolling = false
          this.captureReadingAnchor(this.rows)
        })

        Column()
          .width('100%')
          .height(this.visibleHeight())
          .position({ bottom: 0 })
          .linearGradient({
            angle: 180,
            colors: [['rgba(0,0,0,0)', 0],
              ['rgba(0,0,0,1)', Math.min(0.5, topFadeHeight / Math.max(1, this.visibleHeight()))],
              ['rgba(0,0,0,1)', 1]],
          })
          .blendMode(BlendMode.DST_IN, BlendApplyType.OFFSCREEN)
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .height('100%')
      .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
      .clipShape(new RectShape({ width: this.viewportWidth, height: this.visibleHeight() }).offset({ x: 0, y: this.clipTop() }))
      .onAreaChange((_: Area, area: Area) => {
        this.captureReadingAnchor(this.rows)
        this.viewportWidth = area.width as number
        this.viewportHeight = area.height as number
        this.notifyContentHeightIfNeeded()
        if (this.isFollowingLatest && this.rows.length > 0) {
          this.scheduleScrollToLatest(false)
        }
      })

      if (this.unreadCount > 0) {
        Button(LiveKitResources.localizedFormat('tuilivekit.pusher.living.new_messages', this.unreadCount))
          .fontSize(11)
          .fontWeight(600)
          .fontColor(Color.White)
          .height(26)
          .padding({ left: 10, right: 10 })
          .backgroundColor(LiveTheme.Color.overlay(0.96))
          .borderRadius(13)
          .borderWidth(1)
          .borderColor(rgba(0.61, 0.93, 1, 0.34))
          .shadow({ radius: 8, color: 'rgba(0,0,0,0.38)', offsetY: 5 })
          .onClick(() => {
            this.isFollowingLatest = true
            this.unreadCount = 0
            this.scheduleScrollToLatest(true)
          })
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .visibility(this.rows.length === 0 ? Visibility.Hidden : Visibility.Visible)
  }
}
