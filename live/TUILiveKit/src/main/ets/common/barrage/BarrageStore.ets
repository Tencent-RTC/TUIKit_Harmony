import { ApplicationStateChangeCallback } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import {
  Barrage, BarrageStore, CoGuestLayoutTemplate, CoGuestStore, CoHostStatus, CoHostStore, Gift, GiftListener, GiftStore,
  LiveAudienceStore, LiveSeatStore, LiveUserInfo, LoginStore, Role, SeatUserInfo,
} from '@tencentcloud/atomicxcore'
import { LiveKitErrorText } from '../LiveKitErrorText'
import { LiveKitDataObserver, LiveKitResources } from '../LiveKitResources'
import { LiveKitLog } from '../log/LiveKitLog'

export class LiveGiftBarrage {
  id: string
  giftID: string
  giftName: string
  giftIconURL: string
  count: number
  senderID: string
  senderName: string
  senderLevel: number
  receiverID: string
  receiverName: string
  receivedAt: number

  constructor(giftID: string, giftName: string, giftIconURL: string, count: number, senderID: string,
    senderName: string, senderLevel: number, id: string = util.generateRandomUUID(), receiverID: string = '',
    receiverName: string = '', receivedAt: number = Date.now() / 1000) {
    this.id = id
    this.giftID = giftID
    this.giftName = giftName
    this.giftIconURL = giftIconURL
    this.count = count
    this.senderID = senderID
    this.senderName = senderName
    this.senderLevel = senderLevel
    this.receiverID = receiverID
    this.receiverName = receiverName
    this.receivedAt = receivedAt
  }
}

export class Comment {
  id: string
  senderName: string
  text: string
  level: number
  isHost: boolean
  gift?: LiveGiftBarrage
  timestamp: number

  constructor(id: string, senderName: string, text: string, level: number, isHost: boolean, timestamp: number,
    gift?: LiveGiftBarrage) {
    this.id = id
    this.senderName = senderName
    this.text = text
    this.level = level
    this.isHost = isHost
    this.timestamp = timestamp
    this.gift = gift
  }
}

export class BarrageUIState {
  readonly liveID: string
  readonly comments: Comment[]

  constructor(liveID: string = '', comments: Comment[] = []) {
    this.liveID = liveID
    this.comments = comments
  }
}

class ComboKey {
  readonly key: string

  constructor(senderID: string, receiverID: string, giftID: string) {
    this.key = `${senderID}\u0000${receiverID}\u0000${giftID}`
  }
}

class PendingBarrage {
  barrage: LiveGiftBarrage
  timerID: number
  timer: number

  constructor(barrage: LiveGiftBarrage, timerID: number, timer: number) {
    this.barrage = barrage
    this.timerID = timerID
    this.timer = timer
  }
}

export class BarrageUIStore {
  onSendError?: (message: string) => void
  private stateChanged?: (state: BarrageUIState) => void
  private sessionID: string = util.generateRandomUUID()
  private pendingSends: Set<string> = new Set()
  state: BarrageUIState = new BarrageUIState()
  private barrageStore?: BarrageStore
  private unobserve?: () => void
  private hostUserID: string = ''
  private barrages: Barrage[] = []
  private textComments: Comment[] = []
  private giftBarrages: Comment[] = []
  private giftStore?: GiftStore
  private giftListener?: GiftListener
  private pendingGiftBarrages: Map<string, PendingBarrage> = new Map()
  private giftCollectionID: number = 0
  private giftTimerID: number = 0
  private usesGiftReceiverEvents: boolean = false
  private isGiftBarrageBound: boolean = false
  private isGiftBarrageSuspended: boolean = false
  private isApplicationActive: boolean = false
  private isViewAttached: boolean = true
  private applicationStateCallback?: ApplicationStateChangeCallback

  set onStateChanged(callback: ((state: BarrageUIState) => void) | undefined) {
    this.stateChanged = callback
    callback?.(this.state)
  }

  get onStateChanged(): ((state: BarrageUIState) => void) | undefined {
    return this.stateChanged
  }

  bind(liveID: string, hostUserID: string, applicationActive: boolean = true,
    usesGiftReceiverEvents: boolean = false): void {
    if (liveID.length === 0) {
      this.unbind()
      return
    }
    if (this.state.liveID === liveID && this.usesGiftReceiverEvents === usesGiftReceiverEvents &&
      this.barrageStore !== undefined) {
      const hostChanged = this.hostUserID !== hostUserID
      this.hostUserID = hostUserID
      if (hostChanged) {
        this.rebuildTextComments()
      }
      return
    }
    this.unbind()
    this.state = new BarrageUIState(liveID)
    this.hostUserID = hostUserID
    this.usesGiftReceiverEvents = usesGiftReceiverEvents
    this.isApplicationActive = applicationActive
    this.giftStore = GiftStore.create(liveID)
    this.giftStore.setLanguage(LiveKitResources.giftLanguageCode)
    const sessionID = this.sessionID
    const barrageStore = BarrageStore.create(liveID)
    this.barrageStore = barrageStore
    this.unobserve = LiveKitDataObserver.observe(barrageStore.barrageState.messageList, () => {
      if (this.sessionID === sessionID && this.state.liveID === liveID) {
        this.apply(barrageStore.barrageState.messageList.getAllData())
      }
    })
    const callback: ApplicationStateChangeCallback = {
      onApplicationForeground: () => this.setApplicationActive(true, sessionID),
      onApplicationBackground: () => this.setApplicationActive(false, sessionID),
    }
    this.applicationStateCallback = callback
    getContext().getApplicationContext().on('applicationStateChange', callback)
    this.apply(barrageStore.barrageState.messageList.getAllData())
  }

  unbind(): void {
    this.sessionID = util.generateRandomUUID()
    this.pendingSends.clear()
    this.unobserve?.()
    this.unobserve = undefined
    this.barrageStore = undefined
    if (this.applicationStateCallback !== undefined) {
      getContext().getApplicationContext().off('applicationStateChange', this.applicationStateCallback)
      this.applicationStateCallback = undefined
    }
    this.isApplicationActive = false
    this.isGiftBarrageBound = false
    this.isGiftBarrageSuspended = false
    this.updateGiftCollection()
    this.giftStore = undefined
    this.usesGiftReceiverEvents = false
    this.hostUserID = ''
    this.barrages = []
    this.textComments = []
    this.giftBarrages = []
    this.state = new BarrageUIState()
    this.notify()
  }

  bindGiftBarrage(): void {
    if (this.state.liveID.length === 0 || this.isGiftBarrageBound) return
    this.isGiftBarrageBound = true
    this.updateGiftCollection()
  }

  unbindGiftBarrage(): void {
    if (!this.isGiftBarrageBound) return
    this.isGiftBarrageBound = false
    this.updateGiftCollection()
  }

  setGiftBarrageSuspended(suspended: boolean): void {
    if (this.state.liveID.length === 0 || this.isGiftBarrageSuspended === suspended) return
    this.isGiftBarrageSuspended = suspended
    this.updateGiftCollection()
  }

  setViewAttached(attached: boolean): void {
    if (this.isViewAttached === attached) return
    this.isViewAttached = attached
    this.updateGiftCollection()
  }

  sendComment(text: string): void {
    const value = text.trim()
    const barrageStore = this.barrageStore
    if (value.length === 0 || barrageStore === undefined) {
      return
    }
    if (this.isSelfMessageBanned()) {
      this.onSendError?.(BarrageUIStore.sendErrorMessage(10017))
      return
    }
    const sessionID = this.sessionID
    const requestID = util.generateRandomUUID()
    const liveID = this.state.liveID
    this.pendingSends.add(requestID)
    barrageStore.sendTextMessage(value, new Map()).then(() => {
      this.pendingSends.delete(requestID)
    }).catch((error: Error) => {
      if (this.sessionID !== sessionID || !this.pendingSends.delete(requestID)) {
        return
      }
      const code = LiveKitErrorText.code(error)
      LiveKitLog.error(`[BarrageUIStore] send comment failed liveID=${liveID} code=${code} message=${error.message}`)
      this.onSendError?.(BarrageUIStore.sendErrorMessage(code))
    })
  }

  get isGridActive(): boolean {
    const liveID = this.state.liveID
    if (liveID.length === 0) return false
    if (CoHostStore.create(liveID).coHostState.coHostStatus === CoHostStatus.CONNECTED) return true
    const template = LiveSeatStore.create(liveID).liveSeatState.canvas.templateID
    if (template === CoGuestLayoutTemplate.gridLayout.templateId) return true
    if (template !== CoGuestLayoutTemplate.dynamicLayout.templateId) return false
    const localID = LoginStore.shared().state.loginUserInfo?.userID
    return CoGuestStore.create(liveID).coGuestState.connected.getAllData().some((user: SeatUserInfo) =>
      user.role !== Role.OWNER && user.userID.length > 0 && user.userID !== localID &&
      (user.liveID.length === 0 || user.liveID === liveID))
  }

  isSelfMessageBanned(): boolean {
    const userID = LoginStore.shared().state.loginUserInfo?.userID ?? ''
    if (this.state.liveID.length === 0 || userID.length === 0) {
      return false
    }
    return LiveAudienceStore.create(this.state.liveID).liveAudienceState.messageBannedUserList.getAllData()
      .some((user: LiveUserInfo) => user.userID === userID)
  }

  static sendErrorMessage(code: number): string {
    let key = 'send_failed'
    if (code === 10017 || code === -2381) {
      key = 'muted'
    } else if (code === -2380) {
      key = 'all_muted'
    } else if ([10023, 10006, 7008, 9506, -2].includes(code)) {
      key = 'too_frequent'
    } else if (code === 7015 || code === 80001) {
      key = 'content_rejected'
    } else if (code === 8001 || code === 80002) {
      key = 'too_long'
    } else if ([6014, 6206, -1002].includes(code)) {
      key = 'login_expired'
    } else if (code === 6208) {
      key = 'login_elsewhere'
    } else if (code === -2101) {
      key = 'not_joined'
    } else if (code === 10010) {
      key = 'room_unavailable'
    } else if (code === 10007) {
      key = 'no_permission'
    } else if (code === 9508 || code === 9512) {
      key = 'network_error'
    } else if (code === 9510 || (code >= 9518 && code <= 9521) || (code >= 9523 && code <= 9525)) {
      key = 'timeout'
    } else if (code === 10016) {
      key = 'send_rejected'
    }
    return LiveKitResources.localizedString(`tuilivekit.comment.${key}`)
  }

  private setApplicationActive(active: boolean, sessionID?: string): void {
    if ((sessionID !== undefined && this.sessionID !== sessionID) || this.isApplicationActive === active) return
    this.isApplicationActive = active
    this.updateGiftCollection()
  }

  private updateGiftCollection(): void {
    this.giftCollectionID++
    if (this.giftListener !== undefined) {
      this.giftStore?.removeGiftListener(this.giftListener)
      this.giftListener = undefined
    }
    this.pendingGiftBarrages.forEach((pending: PendingBarrage) => clearTimeout(pending.timer))
    this.pendingGiftBarrages.clear()
    if (!this.isGiftBarrageBound || this.isGiftBarrageSuspended || !this.isApplicationActive ||
      !this.isViewAttached || this.state.liveID.length === 0 || this.giftStore === undefined) {
      return
    }
    const collectionID = this.giftCollectionID
    const listener = new GiftListener()
    listener.onReceiveGift = (liveID: string, gift: Gift, count: number, sender: LiveUserInfo) => {
      if (!this.usesGiftReceiverEvents && collectionID === this.giftCollectionID && liveID === this.state.liveID) {
        this.mergeIntoCombo(gift, count, sender, undefined)
      }
    }
    listener.onReceiveGiftWithReceiver = (liveID: string, gift: Gift, count: number, sender: LiveUserInfo,
      receiver: LiveUserInfo) => {
      if (this.usesGiftReceiverEvents && collectionID === this.giftCollectionID && liveID === this.state.liveID) {
        this.mergeIntoCombo(gift, count, sender, this.receiverIfNotHost(receiver))
      }
    }
    this.giftListener = listener
    this.giftStore.addGiftListener(listener)
  }

  private receiverIfNotHost(receiver: LiveUserInfo): LiveUserInfo | undefined {
    if (this.hostUserID.length === 0 || receiver.userID.length === 0 || receiver.userID === this.hostUserID) {
      return undefined
    }
    return receiver
  }

  private mergeIntoCombo(gift: Gift, count: number, sender: LiveUserInfo, receiver?: LiveUserInfo): void {
    if (count <= 0) return
    const receiverID = receiver?.userID ?? ''
    const key = new ComboKey(sender.userID, receiverID, gift.giftID).key
    const pending = this.pendingGiftBarrages.get(key)
    const receiverName = receiver === undefined ? '' :
      (receiver.userName.length === 0 ? receiver.userID : receiver.userName)
    const barrage = pending?.barrage ?? new LiveGiftBarrage(gift.giftID, gift.name, gift.iconURL, 0, sender.userID,
      sender.userName, sender.level, util.generateRandomUUID(), receiverID, receiverName)
    barrage.count = Math.min(Number.MAX_SAFE_INTEGER, barrage.count + count)
    if (pending !== undefined) {
      clearTimeout(pending.timer)
    }
    const collectionID = this.giftCollectionID
    const timerID = ++this.giftTimerID
    const timer = setTimeout(() => {
      const settled = this.pendingGiftBarrages.get(key)
      if (this.giftCollectionID !== collectionID || settled?.timerID !== timerID) {
        return
      }
      this.pendingGiftBarrages.delete(key)
      this.appendGiftBarrage(settled.barrage)
    }, 2000)
    this.pendingGiftBarrages.set(key, new PendingBarrage(barrage, timerID, timer))
  }

  private appendGiftBarrage(gift: LiveGiftBarrage): void {
    if (this.state.liveID.length === 0 || this.giftBarrages.some((item: Comment) => item.id === `gift-${gift.id}`)) {
      return
    }
    const senderName = gift.senderName.length === 0 ? gift.senderID : gift.senderName
    this.giftBarrages.push(new Comment(`gift-${gift.id}`,
      senderName.length === 0 ? LiveKitResources.localizedString('tuilivekit.common.viewer') : senderName, '',
      gift.senderLevel, this.hostUserID.length > 0 && gift.senderID === this.hostUserID, Date.now() / 1000, gift))
    this.giftBarrages = this.giftBarrages.slice(-100)
    this.rebuildComments()
  }

  private apply(messageList: Barrage[]): void {
    this.barrages = messageList.slice(-100)
    this.rebuildTextComments()
  }

  private rebuildTextComments(): void {
    this.textComments = this.barrages.map((barrage: Barrage) => {
      const senderName = barrage.sender.userName.length === 0 ? barrage.sender.userID : barrage.sender.userName
      return new Comment(`${barrage.sequence}-${barrage.timestampInSecond}`,
        senderName.length === 0 ? LiveKitResources.localizedString('tuilivekit.common.viewer') : senderName,
        barrage.textContent, barrage.sender.level,
        this.hostUserID.length > 0 && barrage.sender.userID === this.hostUserID, barrage.timestampInSecond)
    })
    this.giftBarrages = this.giftBarrages.map((comment: Comment) => new Comment(comment.id, comment.senderName,
      comment.text, comment.level,
      comment.gift !== undefined && this.hostUserID.length > 0 && comment.gift.senderID === this.hostUserID,
      comment.timestamp, comment.gift))
    this.rebuildComments()
  }

  private rebuildComments(): void {
    const comments = this.textComments.concat(this.giftBarrages).sort((lhs: Comment, rhs: Comment) =>
      lhs.timestamp === rhs.timestamp ? (lhs.id < rhs.id ? -1 : lhs.id > rhs.id ? 1 : 0) : lhs.timestamp - rhs.timestamp)
      .slice(-100)
    this.state = new BarrageUIState(this.state.liveID, comments)
    this.notify()
  }

  private notify(): void {
    this.stateChanged?.(this.state)
  }
}
