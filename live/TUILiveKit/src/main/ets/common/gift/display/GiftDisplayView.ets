import { ApplicationStateChangeCallback } from '@kit.AbilityKit'
import { Gift, GiftListener, GiftStore, LiveUserInfo } from '@tencentcloud/atomicxcore'
import { LiveKitResources } from '../../LiveKitResources'
import { GiftAnimationController, GiftAnimationView } from './GiftAnimationView'

export class GiftDisplayItem {
  giftID: string
  name: string
  iconURL: string
  resourceURL: string
  coins: number
  count: number
  senderID: string
  senderName: string
  senderAvatarURL: string
  receiverID: string
  receiverName: string

  constructor(giftID: string, name: string, iconURL: string, resourceURL: string, coins: number, count: number,
    senderID: string, senderName: string, senderAvatarURL: string, receiverID: string = '', receiverName: string = '') {
    this.giftID = giftID
    this.name = name
    this.iconURL = iconURL
    this.resourceURL = resourceURL
    this.coins = coins
    this.count = count
    this.senderID = senderID
    this.senderName = senderName
    this.senderAvatarURL = senderAvatarURL
    this.receiverID = receiverID
    this.receiverName = receiverName
  }

  get comboKey(): string {
    return `${this.senderID}\u0000${this.receiverID}\u0000${this.giftID}`
  }

  get isAdvanced(): boolean {
    return this.resourceURL.length > 0
  }
}

export class GiftDisplayConfig {
  private static landscapeGiftAnimationEnabled: boolean = false
  private static listeners: Set<() => void> = new Set()

  static get isLandscapeGiftAnimationEnabled(): boolean {
    return GiftDisplayConfig.landscapeGiftAnimationEnabled
  }

  static set isLandscapeGiftAnimationEnabled(enabled: boolean) {
    if (GiftDisplayConfig.landscapeGiftAnimationEnabled === enabled) return
    GiftDisplayConfig.landscapeGiftAnimationEnabled = enabled
    GiftDisplayConfig.listeners.forEach((listener: () => void) => listener())
  }

  static addListener(listener: () => void): () => void {
    GiftDisplayConfig.listeners.add(listener)
    return () => { GiftDisplayConfig.listeners.delete(listener) }
  }
}

@Observed
export class GiftDisplayController {
  @Track animationController?: GiftAnimationController
  private liveID: string = ''
  private giftStore?: GiftStore
  private listener?: GiftListener
  private generation: number = 0
  private lifecycleGeneration: number = 0
  private viewCount: number = 0
  private viewPresentationSuspended: boolean = false
  private suspended: boolean = true
  private landscape: boolean = false
  private isApplicationActive: boolean = true
  private unsubscribe?: () => void
  private applicationStateCallback?: ApplicationStateChangeCallback

  attach(): void {
    this.viewCount++
    if (this.viewCount === 1) this.viewPresentationSuspended = false
    this.updatePresentation()
  }

  detach(): void {
    if (this.viewCount === 0) return
    this.viewCount--
    if (this.viewCount > 0) return
    this.viewPresentationSuspended = true
    this.updatePresentation()
  }

  bind(liveID: string, suspended: boolean, applicationActive: boolean = true): void {
    if (liveID.length === 0) {
      this.unbind()
      return
    }
    const isNewBinding = this.liveID.length === 0
    if (this.liveID !== liveID) {
      this.stopPresentation()
      this.animationController = undefined
      this.liveID = liveID
    }
    this.suspended = suspended
    if (isNewBinding) {
      this.isApplicationActive = applicationActive
      // A binding may precede its first view and startPush; only an actual last-view detach suspends it.
      this.viewPresentationSuspended = false
      this.startLifecycle()
    }
    this.updatePresentation()
  }

  unbind(): void {
    this.liveID = ''
    this.suspended = true
    this.lifecycleGeneration++
    this.unsubscribe?.()
    this.unsubscribe = undefined
    if (this.applicationStateCallback !== undefined) {
      getContext().getApplicationContext().off('applicationStateChange', this.applicationStateCallback)
      this.applicationStateCallback = undefined
    }
    this.stopPresentation()
    this.animationController = undefined
  }

  private startLifecycle(): void {
    if (this.unsubscribe === undefined) {
      this.unsubscribe = GiftDisplayConfig.addListener(() => this.updatePresentation())
    }
    if (this.applicationStateCallback === undefined) {
      const lifecycleGeneration = this.lifecycleGeneration
      const callback: ApplicationStateChangeCallback = {
        onApplicationForeground: () => {
          if (lifecycleGeneration === this.lifecycleGeneration) this.setApplicationActive(true)
        },
        onApplicationBackground: () => {
          if (lifecycleGeneration === this.lifecycleGeneration) this.setApplicationActive(false)
        },
      }
      this.applicationStateCallback = callback
      getContext().getApplicationContext().on('applicationStateChange', callback)
    }
  }

  setSuspended(suspended: boolean): void {
    if (this.suspended === suspended) return
    this.suspended = suspended
    this.updatePresentation()
  }

  setLandscapeMode(landscape: boolean): void {
    if (this.landscape === landscape) return
    this.landscape = landscape
    this.updatePresentation()
  }

  private setApplicationActive(active: boolean): void {
    if (this.isApplicationActive === active) return
    this.isApplicationActive = active
    this.updatePresentation()
  }

  private updatePresentation(): void {
    if (this.unsubscribe === undefined || this.liveID.length === 0 || this.viewPresentationSuspended || this.suspended ||
      !this.isApplicationActive || (this.landscape && !GiftDisplayConfig.isLandscapeGiftAnimationEnabled)) {
      this.stopPresentation()
      return
    }
    if (this.listener !== undefined) return
    const generation = ++this.generation
    const store = GiftStore.create(this.liveID)
    store.setLanguage(LiveKitResources.giftLanguageCode)
    const listener = new GiftListener()
    listener.onReceiveGift = (liveID: string, gift: Gift, count: number, sender: LiveUserInfo) => {
      if (generation !== this.generation || liveID !== this.liveID || count <= 0 || gift.resourceURL.length === 0) return
      const item = new GiftDisplayItem(gift.giftID, gift.name, gift.iconURL, gift.resourceURL, gift.coins, count,
        sender.userID, sender.userName, sender.avatarURL)
      if (this.animationController === undefined) this.animationController = new GiftAnimationController()
      this.animationController.enqueue(item.resourceURL)
    }
    this.giftStore = store
    this.listener = listener
    store.addGiftListener(listener)
  }

  private stopPresentation(): void {
    this.generation++
    if (this.listener !== undefined) this.giftStore?.removeGiftListener(this.listener)
    this.listener = undefined
    this.giftStore = undefined
    this.animationController?.reset()
  }
}

@Component
export struct GiftDisplayView {
  @ObjectLink controller: GiftDisplayController

  aboutToAppear(): void {
    this.controller.attach()
  }

  aboutToDisappear(): void {
    this.controller.detach()
  }

  build() {
    Stack() {
      if (this.controller.animationController !== undefined) {
        GiftAnimationView({ controller: this.controller.animationController })
      }
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}
