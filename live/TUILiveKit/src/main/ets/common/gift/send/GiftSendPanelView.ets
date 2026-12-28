import { ApplicationStateChangeCallback } from '@kit.AbilityKit'
import { BarrageStreamController } from '../../barrage/BarrageStreamView'
import { Gift, GiftCategory, GiftStore } from '@tencentcloud/atomicxcore'
import { LiveKitDataObserver, LiveKitResources, LiveKitSafeArea } from '../../LiveKitResources'
import { LiveKitLog } from '../../log/LiveKitLog'
import { BottomSheetBackgroundView } from '../../theme/BottomSheetBackgroundView'
import { LiveTheme, white } from '../../theme/LiveTheme'
import { GiftGridPageView } from './GiftGridPageView'
import { GiftSendComboButton } from './GiftSendComboButton'

export class GiftItem {
  id: string
  name: string
  coins: number
  iconURL: string
  resourceURL: string
  categoryID: string
  categoryName: string

  constructor(gift: Gift, category: GiftCategory) {
    this.id = gift.giftID
    this.name = gift.name
    this.coins = gift.coins
    this.iconURL = gift.iconURL
    this.resourceURL = gift.resourceURL
    this.categoryID = category.categoryID
    this.categoryName = category.name
  }
}

export class GiftCategoryGroup {
  id: string
  name: string
  gifts: GiftItem[]

  constructor(id: string, name: string, gifts: GiftItem[]) {
    this.id = id
    this.name = name
    this.gifts = gifts
  }
}

const contentHeightAboveSafeArea: number = 348
const underlineInset: number = 6

export class GiftPanelStyle {
  static readonly blue: string = 'rgba(74, 158, 255, 1)'
  static readonly deepBlue: string = 'rgba(0, 82, 217, 1)'
  static readonly coin: string = 'rgba(255, 202, 76, 1)'

  static blueAlpha(alpha: number): string {
    return `rgba(74, 158, 255, ${alpha})`
  }
}

// Each Living owner keeps a separate panel. A hidden drawer may still have a running combo.
export class GiftSendPanelController {
  private liveID: string = ''
  private present?: (liveID: string) => void
  private close?: () => void

  attach(present: (liveID: string) => void, close: () => void): void {
    this.present = present
    this.close = close
    if (this.liveID.length > 0) present(this.liveID)
  }

  detach(): void {
    this.present = undefined
    this.close = undefined
    this.liveID = ''
  }

  show(liveID: string): void {
    if (liveID.length === 0) return
    this.liveID = liveID
    this.present?.(liveID)
  }

  dismiss(): void {
    if (this.liveID.length === 0) return
    this.liveID = ''
    this.close?.()
  }
}

@Component
export struct GiftSendPanelView {
  controller: GiftSendPanelController = new GiftSendPanelController()
  stream?: BarrageStreamController
  @Prop landscape: boolean = false
  onVisibilityChanged?: (shown: boolean) => void
  @StorageProp(LiveKitSafeArea.bottomKey) safeBottom: number = 0
  @State @Watch('onCategoriesChanged') private categories: GiftCategoryGroup[] = []
  @State private isLoading: boolean = false
  @State private floatingCombo?: GiftItem = undefined
  @State private floatingComboID: number = 0
  @State private isShowing: boolean = false
  @State private offsetY: number = 0
  @State private dimmingOpacity: number = 0
  @State private selectedCategoryIndex: number = 0
  @State private selectedGiftID: string = ''
  @State private comboGiftID: string = ''
  @State private tabTextWidths: number[] = []
  private swiperController: SwiperController = new SwiperController()
  private tabsScroller: Scroller = new Scroller()

  private giftStore?: GiftStore
  private unobserve?: () => void
  private activationID: number = 0

  private animationID: number = 0
  @State private isHiding: boolean = false
  private removeLifecycle?: () => void

  aboutToAppear(): void {
    this.controller.attach((liveID: string) => this.present(liveID), () => this.dismiss())
  }

  aboutToDisappear(): void {
    this.controller.detach()
    this.animationID++
    this.unbind()
    this.finishHiding()
  }

  private bind(liveID: string): void {
    const activationID = ++this.activationID
    this.categories = []
    this.isLoading = true
    const lifecycle: ApplicationStateChangeCallback = {
      onApplicationForeground: () => {},
      onApplicationBackground: () => {
        if (activationID === this.activationID) this.controller.dismiss()
      },
    }
    const context = this.getUIContext().getHostContext()?.getApplicationContext()
    if (context !== undefined) {
      context.on('applicationStateChange', lifecycle)
      this.removeLifecycle = () => context.off('applicationStateChange', lifecycle)
    }
    const store = GiftStore.create(liveID)
    this.giftStore = store
    store.setLanguage(LiveKitResources.giftLanguageCode)
    this.unobserve = LiveKitDataObserver.observe(store.giftState.usableGifts, () => {
      if (activationID === this.activationID) this.applyGiftState()
    })
    this.applyGiftState()
    store.refreshUsableGifts().catch(() => {
      if (activationID === this.activationID) LiveKitLog.warn('Gift catalog refresh failed')
    }).finally(() => {
      if (this.activationID === activationID) {
        this.isLoading = false
      }
    })
  }

  private unbind(): void {
    this.activationID++
    this.removeLifecycle?.()
    this.removeLifecycle = undefined
    this.floatingComboID++
    this.comboGiftID = ''
    this.unobserve?.()
    this.unobserve = undefined
    this.giftStore = undefined
    this.floatingCombo = undefined
  }

  private applyGiftState(): void {
    const usableGifts = this.giftStore?.giftState.usableGifts.getAllData() ?? []
    this.categories = usableGifts.map((category: GiftCategory) => new GiftCategoryGroup(category.categoryID,
      category.name, category.giftList.map((gift: Gift) => new GiftItem(gift, category))))
    if (usableGifts.length > 0) {
      this.isLoading = false
    }
  }

  private sendGift(id: string, count: number = 1): void {
    const store = this.giftStore
    if (store === undefined) {
      return
    }
    const activationID = this.activationID
    store.sendGift(id, Math.max(1, count), '').catch((error: Error) => {
      if (activationID !== this.activationID) return
      LiveKitLog.error(`Gift send failed: gift=${id}, error=${error.message}`)
    })
  }

  private beginFloatingCombo(gift: GiftItem): void {
    this.floatingCombo = gift
    this.floatingComboID++
  }

  private endFloatingCombo(comboID: number): void {
    if (this.floatingComboID === comboID) this.controller.dismiss()
  }

  private panelHeight(): number {
    return contentHeightAboveSafeArea + this.safeBottom
  }

  private onCategoriesChanged(): void {
    if (this.selectedCategoryIndex >= this.categories.length) {
      this.selectedCategoryIndex = 0
    }
    const gifts = this.categories.flatMap((group: GiftCategoryGroup) => group.gifts)
    if (!gifts.some((gift: GiftItem) => gift.id === this.selectedGiftID)) {
      this.selectedGiftID = ''
    }
    if (!gifts.some((gift: GiftItem) => gift.id === this.comboGiftID)) {
      this.comboGiftID = ''
    }
  }

  private present(liveID: string): void {
    this.animationID++
    this.isHiding = false
    this.unbind()
    this.selectedGiftID = ''
    this.bind(liveID)
    if (!this.isShowing) {
      this.isShowing = true
      this.stream?.updateGiftPanelHeight(contentHeightAboveSafeArea)
      this.onVisibilityChanged?.(true)
      this.offsetY = this.panelHeight()
      this.dimmingOpacity = 0
    }
    this.getUIContext().animateTo({ duration: 250, curve: Curve.EaseOut }, () => {
      this.dimmingOpacity = 1
      this.offsetY = 0
    })
  }

  private dismiss(): void {
    this.unbind()
    this.hidePanel()
  }

  private hidePanel(): void {
    if (!this.isShowing || this.isHiding) return
    this.isHiding = true
    const animationID = ++this.animationID
    this.getUIContext().animateTo({
      duration: 200, curve: Curve.EaseIn, onFinish: () => {
        if (this.animationID === animationID) this.finishHiding()
      },
    }, () => {
      this.dimmingOpacity = 0
      this.offsetY = this.panelHeight()
    })
  }

  private finishHiding(): void {
    if (!this.isShowing) return
    this.isShowing = false
    this.isHiding = false
    this.offsetY = 0
    this.selectedGiftID = ''
    this.comboGiftID = ''
    this.stream?.updateGiftPanelHeight(0)
    this.onVisibilityChanged?.(false)
  }

  private selectCategory(index: number): void {
    if (index < 0 || index >= this.categories.length) {
      return
    }
    if (index !== this.selectedCategoryIndex) {
      this.selectedCategoryIndex = index
      this.comboGiftID = ''
      this.selectedGiftID = ''
    }
    this.swiperController.changeIndex(index, true)
  }

  private handleCellTapped(gift: GiftItem): void {
    if (this.isHiding || this.giftStore === undefined) return
    this.comboGiftID = ''
    if (this.selectedGiftID !== gift.id) {
      this.selectedGiftID = gift.id
      return
    }
    this.selectedGiftID = ''
    if (gift.resourceURL.length > 0) {
      this.beginFloatingCombo(gift)
      this.hidePanel()
    } else {
      this.comboGiftID = gift.id
    }
  }

  private handleComboExpired(): void {
    if (this.comboGiftID.length === 0) {
      return
    }
    this.selectedGiftID = this.comboGiftID
    this.comboGiftID = ''
  }

  private updateTabTextWidth(index: number, width: number): void {
    if (this.tabTextWidths[index] === width) {
      return
    }
    const widths = this.tabTextWidths.slice()
    widths[index] = width
    this.tabTextWidths = widths
  }

  private underlineWidth(index: number): number {
    return Math.max((this.tabTextWidths[index] ?? 0) - underlineInset * 2, 0)
  }

  @Builder
  categoryTabs() {
    Scroll(this.tabsScroller) {
      Row({ space: 24 }) {
        ForEach(this.categories, (category: GiftCategoryGroup, index: number) => {
          Stack({ alignContent: Alignment.Bottom }) {
            Text(category.name)
              .fontSize(14)
              .fontWeight(index === this.selectedCategoryIndex ? FontWeight.Bold : FontWeight.Regular)
              .fontColor(index === this.selectedCategoryIndex ? Color.White : white(0.5))
              .padding({ left: 1, right: 1 })
              .height('100%')
              .onAreaChange((_: Area, area: Area) => this.updateTabTextWidth(index, area.width as number))
            if (index === this.selectedCategoryIndex && this.underlineWidth(index) > 0) {
              Column()
                .height(2)
                .width(this.underlineWidth(index))
                .borderRadius(1)
                .linearGradient({ angle: 90, colors: [[GiftPanelStyle.blue, 0], [GiftPanelStyle.deepBlue, 1]] })
            }
          }
          .height('100%')
          .onClick(() => this.selectCategory(index))
        }, (category: GiftCategoryGroup) => category.id)
      }
      .height('100%')
      .padding({ left: 17, right: 17 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .align(Alignment.Start)
    .width('100%')
    .height(32)
    .margin({ top: 10 })
  }

  build() {
    if (this.isShowing || this.floatingCombo !== undefined) {
      Stack({ alignContent: Alignment.Bottom }) {
        if (this.floatingCombo !== undefined) {
          ForEach([this.floatingComboID], (comboID: number) => {
            GiftSendComboButton({
              giftID: this.floatingCombo!.id,
              iconURL: this.floatingCombo!.iconURL,
              onSendOnce: () => {
                if (comboID === this.floatingComboID && this.floatingCombo !== undefined) {
                  this.sendGift(this.floatingCombo.id)
                }
              },
              onExpired: () => this.endFloatingCombo(comboID),
            })
              .width(72)
              .height(96)
              .position({ right: 16, bottom: this.safeBottom + 72 })
          }, (comboID: number) => `${comboID}`)
        }
        if (this.isShowing) {
          Stack({ alignContent: Alignment.Bottom }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor(LiveTheme.Color.sheetScrim)
              .opacity(this.dimmingOpacity)
              .onClick(() => this.controller.dismiss())
            Stack({ alignContent: Alignment.Top }) {
              BottomSheetBackgroundView()
              Column() {
                Text(LiveKitResources.localizedString('tuilivekit.player.gift.title'))
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(white(0.94))
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .height(32)
                  .margin({ top: 14 })
                this.categoryTabs()
                Stack() {
                  Swiper(this.swiperController) {
                    ForEach(this.categories, (category: GiftCategoryGroup) => {
                      GiftGridPageView({
                        gifts: category.gifts,
                        selectedGiftID: this.selectedGiftID,
                        comboGiftID: this.comboGiftID,
                        onCellTapped: (gift: GiftItem) => this.handleCellTapped(gift),
                        onComboSend: (gift: GiftItem) => this.sendGift(gift.id, 1),
                        onComboExpired: () => this.handleComboExpired(),
                      })
                    }, (category: GiftCategoryGroup) => category.id)
                  }
                  .index(this.selectedCategoryIndex)
                  .loop(false)
                  .indicator(false)
                  .width('100%')
                  .height('100%')
                  .onChange((index: number) => {
                    if (index !== this.selectedCategoryIndex) {
                      this.selectedCategoryIndex = index
                      this.comboGiftID = ''
                      this.selectedGiftID = ''
                      this.tabsScroller.scrollToIndex(index, true)
                    }
                  })
                  if (this.isLoading && this.categories.length === 0) {
                    LoadingProgress().width(24).height(24).color(white(0.7))
                  } else if (!this.isLoading && this.categories.length === 0) {
                    Text(LiveKitResources.localizedString('tuilivekit.player.gift.empty'))
                      .fontSize(14)
                      .fontColor(white(0.5))
                      .textAlign(TextAlign.Center)
                      .padding({ left: 24, right: 24 })
                  }
                }
                .width('100%')
                .layoutWeight(1)
                .margin({ top: 10, bottom: this.safeBottom + 20 })
              }
              .width('100%')
              .height('100%')
            }
            .width('100%')
            .height(this.landscape ? '100%' : this.panelHeight())
            .constraintSize({ maxHeight: '100%' })
            .enabled(!this.isHiding)
            .translate({ y: this.offsetY })
          }
          .width('100%')
          .height('100%')
        }
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Transparent)
    }
  }
}
