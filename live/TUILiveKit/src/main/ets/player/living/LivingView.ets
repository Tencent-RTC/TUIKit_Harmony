import { LivingScrimView, LivingScrimDirection } from '../../common/theme/LiveSeat'
import { AtomicPlayer, AtomicPusher, LikeState, LikeStore, LiveInfo, PusherState } from '@tencentcloud/atomicxcore'
import { BarrageInputView, canOpenComposer } from '../../common/barrage/BarrageInputView'
import { BarrageScene, BarrageStreamController, BarrageStreamView } from '../../common/barrage/BarrageStreamView'
import { GiftDisplayController, GiftDisplayView } from '../../common/gift/display/GiftDisplayView'
import { GiftSendPanelController, GiftSendPanelView } from '../../common/gift/send/GiftSendPanelView'
import { LikeAnimationController, LikeAnimationView } from '../../common/like/LikeAnimationView'
import { PlayerOrientation } from '../../common/LandscapeManager'
import { LiveKitResources, LiveKitSafeArea } from '../../common/LiveKitResources'
import { MorePanel } from './more/MorePanel'
import { QualityController } from './more/QualityPanel'
import { rgba, white } from '../../common/theme/LiveTheme'
import { CleanScreenAnimationState, SwipeCleanScreenView } from '../../common/SwipeCleanScreenView'
import { AudienceListPanel } from './audience/AudienceListPanel'
import { AudienceView } from './audience/AudienceView'
import { CoGuestIcon, CoGuestIconController, CoGuestStatus } from './coguest/CoGuestIcon'
import { CoGuestingPanel } from './coguest/CoGuestingPanel'
import { applyForSeat, RequestingPanel } from './coguest/RequestingPanel'
import { Mode, SettingsPanel } from './coguest/SettingsPanel'
import { HostInfoView } from './hostinfo/HostInfoView'

const bottomBarBottomInset: number = 3
const bottomBarHeight: number = 39
const toolbarHorizontalInset: number = 12

@Observed
export class LivingViewController {
  readonly cleanScreen: CleanScreenAnimationState = new CleanScreenAnimationState()

  onToast?: (message: string) => void
  player?: AtomicPlayer
  isMorePanelPresented: boolean = false
  readonly quality: QualityController = new QualityController()
  readonly coGuest: CoGuestIconController = new CoGuestIconController()
  readonly likeAnimation: LikeAnimationController = new LikeAnimationController()
  liveInfo?: LiveInfo
  isJoinedChannel: boolean = false
  isLandscapeMode: boolean = false
  isLandscapeAvailable: boolean = false
  onSwitchLandscape?: () => void
  onSwitchPortrait?: () => void
  onOrientationStyleApplied?: (landscape: boolean) => void
  isCoHostConnected: boolean = false
  connectionStatusTop: number = -1
  videoSeatRegions?: () => Area[]
  private hostOriginY: number = 0
  isCommentComposerPresented: boolean = false
  commentResetToken: number = 0
  commentStartsWithEmoji: boolean = false
  commentModeRequestToken: number = 0
  isGiftPanelPresented: boolean = false
  isAudienceListPresented: boolean = false
  isAuxiliaryPanelPresented: boolean = false
  likeState: LikeState = new LikeState()
  audienceListLiveID: string = ''
  likeButtonCenter: Position = { x: 0, y: 0 }
  viewWidth: number = 1
  private activatedRoomLiveID?: string
  private applicationActive: boolean = true
  readonly stream: BarrageStreamController = new BarrageStreamController(BarrageScene.playerPortrait)
  readonly giftDisplay: GiftDisplayController = new GiftDisplayController()
  readonly giftSendPanel: GiftSendPanelController = new GiftSendPanelController()

  constructor() {
    this.stream.onSendError = (message: string) => {
      if (this.isJoinedChannel && this.activatedRoomLiveID === this.liveInfo?.liveID) {
        this.onToast?.(message)
      }
    }
    this.likeAnimation.enableTouchInteraction()
    this.cleanScreen.onSwipeRight = (): void => {
      this.onSwipeRight()
    }
    this.cleanScreen.onSwipeLeft = (): void => {
      this.onSwipeLeft()
    }
  }

  set onCoGuestUiStateChanged(callback: ((state: CoGuestStatus) => void) | undefined) {
    this.coGuest.onUiStateChanged = callback
  }

  get onCoGuestUiStateChanged(): ((state: CoGuestStatus) => void) | undefined {
    return this.coGuest.onUiStateChanged
  }

  get hasPresentedPanel(): boolean {
    return this.isCommentComposerPresented || this.isGiftPanelPresented || this.isMorePanelPresented ||
      this.isAudienceListPresented || this.isAuxiliaryPanelPresented
  }

  setAuxiliaryPanelPresented(isPresented: boolean): void {
    this.isAuxiliaryPanelPresented = isPresented
  }

  bind(liveInfo: LiveInfo): void {
    this.updateLiveInfo(liveInfo)
  }

  updateLiveInfo(liveInfo: LiveInfo): void {
    this.liveInfo = liveInfo
    this.coGuest.activate(liveInfo)
    if (this.activatedRoomLiveID === liveInfo.liveID && this.stream.isBound) {
      this.activateRoomFeatures(liveInfo.liveID, liveInfo.liveOwner.userID, this.applicationActive)
    }
  }

  setJoinedChannel(joined: boolean): void {
    if (this.isJoinedChannel === joined) {
      return
    }
    this.isJoinedChannel = joined
    this.updateInteractionLayout()
    if (!joined) {
      this.dismissInteractionOverlays(true)
      if (this.cleanScreen.isCleanMode) {
        this.setCleanMode(false, false)
      }
    }
  }

  deactivateCoGuest(): void {
    this.coGuest.deactivate()
  }

  invalidateCoGuestCameraRequests(allowRestore: boolean): boolean {
    return this.coGuest.invalidateCameraRequests(allowRestore)
  }

  invalidateCoGuestMicrophoneRequests(): void {
    this.coGuest.invalidateMicrophoneRequests()
  }

  activateRoomFeatures(liveID: string, hostUserID: string, applicationActive: boolean): void {
    this.applicationActive = applicationActive
    const suspended = this.cleanScreen.isCleanMode && !this.isLandscapeMode
    if (this.activatedRoomLiveID === liveID && this.stream.isBound) {
      this.stream.bind(liveID, hostUserID, applicationActive, undefined, suspended, () =>
        this.isJoinedChannel && !this.cleanScreen.isCleanMode && !this.isLandscapeMode)
      return
    }
    this.deactivateRoomFeatures()
    this.stream.attach()
    this.stream.bind(liveID, hostUserID, applicationActive, true, suspended, () =>
      this.isJoinedChannel && !this.cleanScreen.isCleanMode && !this.isLandscapeMode)
    this.giftDisplay.setLandscapeMode(this.isLandscapeMode)
    this.giftDisplay.bind(liveID, this.cleanScreen.isCleanMode, applicationActive)
    this.audienceListLiveID = liveID
    this.activateLikeCount(liveID)
    this.likeAnimation.bind(liveID)
    this.activatedRoomLiveID = liveID
    this.updateInteractionLayout()
  }

  deactivateRoomFeatures(): void {
    if (this.activatedRoomLiveID === undefined) {
      return
    }
    this.dismissInteractionOverlays(true)
    this.giftDisplay.unbind()
    this.stream.unbind()
    this.audienceListLiveID = ''
    this.isAudienceListPresented = false
    this.deactivateLikeCount()
    this.likeAnimation.unbind()
    this.activatedRoomLiveID = undefined
  }

  activateLikeCount(liveID: string): void {
    this.likeState = LikeStore.create(liveID).likeState
  }

  deactivateLikeCount(): void {
    this.likeState = new LikeState()
  }

  prepareForReuse(): void {
    this.setCleanMode(false, false)
    this.dismissInteractionOverlays(true)
    this.likeAnimation.removeAllAnimations()
    this.likeAnimation.resetStageTap()
    this.liveInfo = undefined
    this.isJoinedChannel = false
    this.coGuest.deactivate()
  }

  setCleanMode(clean: boolean, animated: boolean, uiContext?: UIContext): void {
    this.cleanScreen.setCleanMode(clean, animated, uiContext)
  }

  onSwipeRight(): void {
    this.applyCleanModeBusiness()
  }

  onSwipeLeft(): void {
    this.applyCleanModeBusiness()
  }

  private applyCleanModeBusiness(): void {
    this.dismissInteractionOverlays()
    this.likeAnimation.resetStageTap()
    this.stream.setSuspended(this.cleanScreen.isCleanMode)
    this.giftDisplay.setSuspended(this.cleanScreen.isCleanMode)
  }

  setLandscapeAvailable(available: boolean): void {
    this.isLandscapeAvailable = available
  }

  applyOrientationStyle(orientation: PlayerOrientation): void {
    this.onOrientationStyleApplied?.(orientation === PlayerOrientation.landscape)
  }

  setLandscapeMode(landscape: boolean): void {
    if (this.isLandscapeMode === landscape) return
    this.closePanel()
    this.isLandscapeMode = landscape
    this.cleanScreen.setCleanAppearanceSuspended(landscape)
    this.stream.setLandscapeMode(landscape)
    this.stream.setScene(landscape ? BarrageScene.playerLandscape : BarrageScene.playerPortrait)
    this.giftDisplay.setLandscapeMode(landscape)
    this.likeAnimation.enableTouchInteraction(!landscape)
    if (this.activatedRoomLiveID !== undefined && this.liveInfo !== undefined) {
      this.activateRoomFeatures(this.activatedRoomLiveID, this.liveInfo.liveOwner.userID, this.applicationActive)
      if (landscape) this.stream.bindGiftBarrage()
    }
    if (landscape) this.stream.resetPresentation()
    this.applyOrientationStyle(landscape ? PlayerOrientation.landscape : PlayerOrientation.portrait)
  }

  closePanel(): void {
    this.isGiftPanelPresented = false
    this.dismissInteractionOverlays()
  }

  dismissInteractionOverlays(resetCommentDraft: boolean = false): void {
    if (resetCommentDraft) {
      this.commentResetToken++
    }
    this.dismissCommentComposer()
    this.giftSendPanel.dismiss()
    this.isAudienceListPresented = false
    this.isMorePanelPresented = false
    this.isAuxiliaryPanelPresented = false
  }

  dismissCommentComposer(): void {
    this.isCommentComposerPresented = false
  }

  presentCommentComposer(showEmojiPanel: boolean = false): void {
    if (!canOpenComposer(this.stream)) return
    this.isAudienceListPresented = false
    this.giftSendPanel.dismiss()
    this.commentStartsWithEmoji = showEmojiPanel
    this.commentModeRequestToken++
    this.isCommentComposerPresented = true
  }

  presentGiftSendPanel(): void {
    this.isAudienceListPresented = false
    this.dismissCommentComposer()
    this.giftSendPanel.show(this.activatedRoomLiveID ?? '')
  }

  presentAudienceList(): void {
    this.dismissCommentComposer()
    this.giftSendPanel.dismiss()
    this.isAudienceListPresented = true
  }

  toggleBarrage(): void {
    this.stream.isBarrageEnabled = !this.stream.isBarrageEnabled
  }

  updateInteractionBounds(area: Area): void {
    this.hostOriginY = Number(area.globalPosition.y)
    this.updateInteractionLayout()
  }

  updateInteractionLayout(): void {
    const regions = this.isJoinedChannel ? (this.videoSeatRegions?.() ?? []) : []
    this.connectionStatusTop = this.isCoHostConnected && regions.length > 0 ?
      Math.min(...regions.map((area: Area) => Number(area.globalPosition.y))) - this.hostOriginY - 22 : -1
    this.stream.updateSeatRegions(regions)
  }

  sendLikeFromButton(origin?: Position): void {
    if (origin !== undefined) {
      this.likeAnimation.showButtonLike(origin)
    }
  }

  handleStageTap(x: number, y: number, height: number): void {
    if (!this.isJoinedChannel || this.cleanScreen.isCleanMode || this.isLandscapeMode || this.liveInfo === undefined) {
      return
    }
    const point: Position = {
      x: Math.min(Math.max(x, 28), Math.max(this.viewWidth - 28, 28)),
      y: Math.min(Math.max(y - 8, 62), Math.max(height - 24, 62)),
    }
    this.likeAnimation.handleStageTap(point)
  }

  resetStageTap(): void {
    this.likeAnimation.resetStageTap()
  }
}

@Component
export struct LivingView {
  @ObjectLink controller: LivingViewController
  @State private pusherState: PusherState = AtomicPusher.shared().getState()
  @ObjectLink cleanScreen: CleanScreenAnimationState
  @ObjectLink coGuest: CoGuestIconController
  @StorageProp(LiveKitSafeArea.topKey) safeTop: number = 0
  @StorageProp(LiveKitSafeArea.bottomKey) @Watch('updateLikeButtonCenter') safeBottom: number = 0
  @State private viewHeight: number = 0
  @State private commentScale: number = 1
  @State private giftScale: number = 1
  @State private likeScale: number = 1
  @State private moreScale: number = 1
  @State private controlsVisible: boolean = true
  private isMounted: boolean = false
  private likeLayerWidth: number = 0
  private likeLayerHeight: number = 0
  private idleTimer: number = 0
  private idleGeneration: number = 0

  aboutToAppear(): void {
    this.isMounted = true
    this.controller.onOrientationStyleApplied = (landscape: boolean): void => {
      if (landscape) {
        this.showControls()
      } else {
        clearTimeout(this.idleTimer)
        this.idleGeneration++
        this.controlsVisible = true
      }
    }
    if (this.controller.isLandscapeMode) this.showControls()
  }

  aboutToDisappear(): void {
    this.isMounted = false
    clearTimeout(this.idleTimer)
    this.idleGeneration++
    this.controller.onOrientationStyleApplied = undefined
  }

  private cleanProgress(): number {
    return this.cleanScreen.effectiveProgress
  }

  private updateLikeButtonCenter(): void {
    if (this.likeLayerWidth <= 0 || this.likeLayerHeight <= 0) {
      return
    }
    this.controller.likeButtonCenter = {
      x: this.likeLayerWidth - toolbarHorizontalInset - bottomBarHeight / 2,
      y: this.likeLayerHeight - this.bottomBarBottom() - bottomBarHeight / 2,
    }
  }

  private buttonLikeOrigin(): Position | undefined {
    if (this.likeLayerWidth <= 0 || this.likeLayerHeight <= 0) {
      return undefined
    }
    if (this.controller.isLandscapeMode) {
      return { x: this.controller.viewWidth - 47, y: this.viewHeight - 55 }
    }
    this.updateLikeButtonCenter()
    return {
      x: this.controller.likeButtonCenter.x as number,
      y: (this.controller.likeButtonCenter.y as number) - bottomBarHeight,
    }
  }

  private showBusiness(): boolean {
    return this.controller.isJoinedChannel && !this.cleanScreen.isCleanMode && !this.controller.isLandscapeMode
  }

  private movableVisible(): boolean {
    return this.controller.isJoinedChannel && !this.controller.isLandscapeMode &&
      (!this.cleanScreen.isCleanMode || this.cleanProgress() < 1)
  }

  private bottomBarBottom(): number {
    return this.safeBottom + bottomBarBottomInset
  }

  private controlsShown(): boolean {
    return this.controlsVisible && !this.controller.isGiftPanelPresented && this.controller.isLandscapeMode
  }

  private showControls(): void {
    if (!this.controller.isLandscapeMode) return
    this.controlsVisible = true
    this.scheduleControlsHide()
  }

  private hideControls(): void {
    clearTimeout(this.idleTimer)
    this.idleGeneration++
    this.controlsVisible = false
  }

  private toggleControls(): void {
    if (!this.controller.isLandscapeMode) return
    if (this.controller.isCommentComposerPresented || this.controller.isGiftPanelPresented) {
      this.controller.closePanel()
      this.showControls()
      return
    }
    if (this.controlsVisible) this.hideControls()
    else this.showControls()
  }

  private scheduleControlsHide(): void {
    clearTimeout(this.idleTimer)
    this.idleGeneration++
    const generation: number = this.idleGeneration
    if (!this.controller.isLandscapeMode || this.controller.isGiftPanelPresented) return
    this.idleTimer = setTimeout(() => {
      if (generation !== this.idleGeneration || !this.controller.isLandscapeMode ||
        this.controller.isGiftPanelPresented) return
      this.controlsVisible = false
    }, 4000)
  }

  private onGiftVisibilityChanged(shown: boolean): void {
    this.controller.isGiftPanelPresented = shown
    if (!shown) this.showControls()
  }

  @Builder
  barButton(image: string, accessibilityKey: string, scale: number, onPress: (scale: number) => void, action: () => void) {
    Image(LiveKitResources.image(image))
      .width(39)
      .height(39)
      .objectFit(ImageFit.Contain)
      .scale({ x: scale, y: scale })
      .accessibilityText(LiveKitResources.localizedString(accessibilityKey))
      .onTouch((event: TouchEvent) => this.animatePress(event, 0.92, onPress))
      .onClick(action)
  }

  private animatePress(event: TouchEvent, scale: number, apply: (scale: number) => void): void {
    if (event.type === TouchType.Down) {
      this.getUIContext().animateTo({ duration: 120 }, () => apply(scale))
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.getUIContext().animateTo({ duration: 120 }, () => apply(1))
    }
  }

  @Builder
  bottomBar() {
    Row({ space: 8.5 }) {
      Stack({ alignContent: Alignment.End }) {
        Text(LiveKitResources.localizedString('tuilivekit.player.comment_placeholder'))
          .fontSize(12.5)
          .fontColor(white(0.50))
          .maxLines(1)
          .width('100%')
          .height(39)
          .padding({ left: 15, right: 48 })
          .borderRadius(19.5)
          .borderWidth(1)
          .borderColor(white(0.06))
          .backgroundColor(rgba(0.04, 0.04, 0.06, 0.18))
          .shadow({ radius: 3, color: 'rgba(0,0,0,0.2)' })
          .accessibilityText(LiveKitResources.localizedString('tuilivekit.player.comment'))
          .onClick(() => this.controller.presentCommentComposer())
        Image(LiveKitResources.image('livekit_comment_emoji'))
          .width(28)
          .height(28)
          .objectFit(ImageFit.Contain)
          .margin({ right: 10 })
          .accessibilityText(LiveKitResources.localizedString('tuilivekit.player.comment'))
          .onClick(() => this.controller.presentCommentComposer(true))
      }
      .layoutWeight(1)
      .height(39)
      .scale({ x: this.commentScale, y: this.commentScale })
      .onTouch((event: TouchEvent) => this.animatePress(event, 0.99, (scale: number) => this.commentScale = scale))
      CoGuestIcon({ controller: this.coGuest })
      this.barButton('livekit_player_gift', 'tuilivekit.player.gift', this.giftScale,
        (scale: number) => this.giftScale = scale, () => this.controller.presentGiftSendPanel())
      this.barButton('livekit_player_floating', 'tuilivekit.player.floating_play', this.moreScale,
        (scale: number) => this.moreScale = scale, () => {
          this.controller.dismissInteractionOverlays()
          this.controller.quality.configure(this.controller.player, this.controller.liveInfo?.liveID ?? '')
          this.controller.isMorePanelPresented = true
        })
      this.barButton('livekit_player_like', 'tuilivekit.player.like', this.likeScale,
        (scale: number) => this.likeScale = scale, () => this.controller.sendLikeFromButton(this.buttonLikeOrigin()))
    }
    .width('100%')
    .height(bottomBarHeight)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  landscapeTopBar() {
    Row() {
      Image($r('app.media.livekit_return_arrow_icon'))
        .width(28)
        .height(36)
        .objectFit(ImageFit.Contain)
        .onClick(() => this.controller.onSwitchPortrait?.())
      HostInfoView({
        liveInfo: this.controller.liveInfo ?? new LiveInfo(),
        likeState: this.controller.likeState,
      })
        .margin({ left: 12 })
      Blank()
    }
    .width('calc(100% - 60vp)')
    .height(36)
    .opacity(this.controlsShown() ? 1 : 0)
    .enabled(this.controlsShown())
    .position({ x: 30, y: 28 })
  }

  @Builder
  landscapeBottomBar() {
    Row() {
      if (this.controller.stream.isBarrageEnabled) {
        Stack({ alignContent: Alignment.End }) {
          Text(LiveKitResources.localizedString('tuilivekit.player.comment_placeholder'))
            .fontSize(12)
            .fontColor('#80FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .height(40)
            .padding({ left: 14, right: 48 })
            .border({ width: 1, color: '#0FFFFFFF' })
            .borderRadius(18)
            .backgroundColor('#2E0A0A0F')
            .onClick(() => {
              this.controller.presentCommentComposer(false)
              this.showControls()
            })
          Image(LiveKitResources.image('livekit_comment_emoji'))
            .width(28)
            .height(28)
            .objectFit(ImageFit.Contain)
            .margin({ right: 10 })
            .onClick(() => {
              this.controller.presentCommentComposer(true)
              this.showControls()
            })
        }
        .width(120)
        .height(40)
      }
      Image(this.controller.stream.isBarrageEnabled ? $r('app.media.livekit_barrage_toggle_on') :
        $r('app.media.livekit_barrage_toggle_off'))
        .width(34)
        .height(34)
        .objectFit(ImageFit.Contain)
        .margin({ left: 14 })
        .onClick(() => this.controller.toggleBarrage())
      Blank()
      Image($r('app.media.livekit_player_gift'))
        .width(34)
        .height(34)
        .objectFit(ImageFit.Contain)
        .onClick(() => this.controller.presentGiftSendPanel())
      Image($r('app.media.livekit_player_like'))
        .width(34)
        .height(34)
        .objectFit(ImageFit.Contain)
        .margin({ left: 14 })
        .onClick(() => this.controller.sendLikeFromButton(this.buttonLikeOrigin()))
    }
    .width('calc(100% - 60vp)')
    .height(40)
    .opacity(this.controlsShown() ? 1 : 0)
    .enabled(this.controlsShown())
    .position({ x: 30, y: this.viewHeight - 58 })
  }

  build() {
    SwipeCleanScreenView({
      cleanScreen: this.cleanScreen,
      swipeEnabled: this.controller.isJoinedChannel && !this.controller.isLandscapeMode,
      swipeTravelDistance: this.controller.viewWidth,
    }) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.controller.isLandscapeMode) {
          Row()
            .width('100%')
            .height(105)
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [['#A3000000', 0], ['#38000000', 0.52], ['#00000000', 1]],
            })
            .opacity(this.controlsShown() ? 1 : 0)
            .hitTestBehavior(HitTestMode.None)
            .position({ x: 0, y: 0 })
          Row()
            .width('100%')
            .height(96)
            .linearGradient({
              direction: GradientDirection.Top,
              colors: [['#C7000000', 0], ['#6B000000', 0.55], ['#00000000', 1]],
            })
            .opacity(this.controlsShown() ? 1 : 0)
            .hitTestBehavior(HitTestMode.None)
            .position({ x: 0, y: this.viewHeight - 96 })
        }
        if (this.movableVisible()) {
          Stack({ alignContent: Alignment.TopStart }) {
            if (this.controller.isCoHostConnected && this.controller.connectionStatusTop >= 0) {
              LivingScrimView({ scrimDirection: LivingScrimDirection.horizontalCenter })
                .width('100%').height(22).position({ x: 0, y: this.controller.connectionStatusTop })
              Text(LiveKitResources.localizedString('tuilivekit.player.cohost.connected'))
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor('#F6FAFF')
                .width('100%').height(22).textAlign(TextAlign.Center)
                .position({ x: 0, y: this.controller.connectionStatusTop }).hitTestBehavior(HitTestMode.None)
            }
            HostInfoView({
              liveInfo: this.controller.liveInfo ?? new LiveInfo(),
              likeState: this.controller.likeState,
              onError: (message: string) => {
                if (this.controller.isJoinedChannel) {
                  this.controller.onToast?.(message)
                }
              },
            })
              .position({ x: 20, y: this.safeTop + 10 })
            Row() {
              this.bottomBar()
            }
            .position({ left: toolbarHorizontalInset, bottom: this.bottomBarBottom() })
            .width(this.controller.viewWidth - toolbarHorizontalInset * 2)
          }
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.Transparent)
          .enabled(this.showBusiness() && this.cleanProgress() === 0)
          .opacity(1 - this.cleanProgress())
          .translate({ x: this.controller.viewWidth * this.cleanProgress() })
        }
        LikeAnimationView({ controller: this.controller.likeAnimation })
          .hitTestBehavior(HitTestMode.None)
          .onAreaChange((_: Area, area: Area) => {
            this.likeLayerWidth = area.width as number
            this.likeLayerHeight = area.height as number
            this.updateLikeButtonCenter()
          })
        BarrageStreamView({
          controller: this.controller.stream,
          pusherState: this.pusherState,
          toolbarHeight: bottomBarBottomInset + bottomBarHeight,
          controlsVisible: this.movableVisible(),
          cleanScreenProgress: this.cleanProgress(),
        })
          .width(this.controller.isLandscapeMode ? 200 : '100%')
          .height(this.controller.isLandscapeMode ? 150 : '100%')
          .position(this.controller.isLandscapeMode ? { x: 30, y: this.viewHeight - 218 } : { x: 0, y: 0 })
        if (this.controller.isLandscapeMode) {
          this.landscapeTopBar()
          this.landscapeBottomBar()
        }
        if (this.controller.isJoinedChannel && !this.controller.isLandscapeMode) {
          AudienceView({
            liveID: this.controller.liveInfo?.liveID ?? '',
            cleanScreenProgress: this.cleanProgress(),
            travelDistance: this.controller.viewWidth,
            onToast: (message: string) => {
              if (this.controller.isJoinedChannel) {
                this.controller.onToast?.(message)
              }
            },
            onAudience: () => this.controller.presentAudienceList(),
          })
            .position({ right: 42, top: this.safeTop + 15 })
        }
        if (this.controller.isJoinedChannel && !this.controller.isLandscapeMode &&
          (this.cleanScreen.isCleanMode || this.cleanProgress() > 0)) {
          Image(LiveKitResources.image('livekit_ic_controls_restore'))
            .width(56)
            .height(56)
            .objectFit(ImageFit.Contain)
            .opacity(this.cleanProgress())
            .position({ right: 18, bottom: this.safeBottom + 10 })
            .accessibilityText(LiveKitResources.localizedString('tuilivekit.player.restore_controls_accessibility'))
            .onClick(() => this.controller.setCleanMode(false, true, this.getUIContext()))
        }
        if (!this.controller.isLandscapeMode) {
          MorePanel({
            isPresented: this.controller.isMorePanelPresented,
            controller: this.controller.quality,
            onDismiss: () => this.controller.isMorePanelPresented = false,
            onPresentationChanged: (isPresented: boolean) => this.controller.setAuxiliaryPanelPresented(isPresented),
          })
            .zIndex(3)
            .hitTestBehavior(HitTestMode.None)
        }
        if (this.controller.isJoinedChannel) {
          GiftDisplayView({ controller: this.controller.giftDisplay })
            .zIndex(this.controller.isGiftPanelPresented ? 2 : 0)
            .hitTestBehavior(HitTestMode.None)
        }
        if (this.controller.isLandscapeMode) {
          BarrageInputView({
            isPresented: this.controller.isCommentComposerPresented,
            resetToken: this.controller.commentResetToken,
            initialEmojiMode: this.controller.commentStartsWithEmoji,
            modeRequestToken: this.controller.commentModeRequestToken,
            stream: this.controller.stream,
            focusKey: 'live-landscape-barrage-input',
            onDismiss: () => {
              this.controller.dismissCommentComposer()
              this.showControls()
            },
          })
            .width(360)
            .height('100%')
            .position({ x: this.controller.viewWidth - 360, y: 0 })
            .zIndex(1)
            .hitTestBehavior(HitTestMode.None)
          GiftSendPanelView({
            controller: this.controller.giftSendPanel,
            landscape: true,
            onVisibilityChanged: (shown: boolean) => this.onGiftVisibilityChanged(shown),
          })
            .width(360)
            .height('100%')
            .position({ x: this.controller.viewWidth - 360, y: 0 })
            .zIndex(1)
            .hitTestBehavior(HitTestMode.None)
        } else {
          BarrageInputView({
            isPresented: this.controller.isCommentComposerPresented,
            resetToken: this.controller.commentResetToken,
            initialEmojiMode: this.controller.commentStartsWithEmoji,
            modeRequestToken: this.controller.commentModeRequestToken,
            stream: this.controller.stream,
            onDismiss: () => this.controller.dismissCommentComposer(),
          })
            .zIndex(1)
            .hitTestBehavior(HitTestMode.None)
          GiftSendPanelView({
            controller: this.controller.giftSendPanel,
            stream: this.controller.stream,
            onVisibilityChanged: (shown: boolean) => this.onGiftVisibilityChanged(shown),
          })
            .zIndex(1)
            .hitTestBehavior(HitTestMode.None)
          AudienceListPanel({
            isPresented: this.controller.isAudienceListPresented,
            liveID: this.controller.audienceListLiveID,
            onDismiss: () => this.controller.isAudienceListPresented = false,
          })
            .zIndex(1)
            .hitTestBehavior(HitTestMode.None)
          RequestingPanel({
            controller: this.coGuest,
            liveInfo: this.controller.liveInfo ?? new LiveInfo(),
            onDismiss: () => this.coGuest.isApplyPanelPresented = false,
            onRequestSettings: () => this.coGuest.presentSettingsPanel(Mode.preview),
          })
            .zIndex(1)
            .hitTestBehavior(HitTestMode.None)
          CoGuestingPanel({
            isPresented: this.coGuest.isConnectedPanelPresented,
            liveID: this.controller.liveInfo?.liveID ?? '',
            openCameraAfterAccept: this.coGuest.openCameraAfterAccept,
            controller: this.coGuest.connectedPanel,
            onDismiss: () => this.coGuest.isConnectedPanelPresented = false,
            onShowSettings: () => {
              this.coGuest.isConnectedPanelPresented = false
              this.coGuest.presentSettingsPanel(Mode.connected)
            },
          })
            .zIndex(1)
            .hitTestBehavior(HitTestMode.None)
          SettingsPanel({
            isPresented: this.coGuest.isSettingsPanelPresented,
            mode: this.coGuest.settingsMode,
            onDismiss: () => this.coGuest.isSettingsPanelPresented = false,
            onDidDismiss: () => {
              if (this.coGuest.uiState === CoGuestStatus.coGuesting) {
                this.coGuest.isConnectedPanelPresented = true
              }
            },
            onApply: () => {
              applyForSeat(this.coGuest, true)
              this.coGuest.isSettingsPanelPresented = false
            },
          })
            .zIndex(1)
            .hitTestBehavior(HitTestMode.None)
        }
        if (!this.controller.isLandscapeMode && this.controller.isLandscapeAvailable &&
          !this.controller.hasPresentedPanel && !this.coGuest.hasPresentedPanel) {
          Image($r('app.media.livekit_landscape_switch'))
            .width(28)
            .height(28)
            .objectFit(ImageFit.Contain)
            .accessibilityText('切换横屏')
            .onClick(() => this.controller.onSwitchLandscape?.())
            .position({ x: '100%', y: '50%' })
            .markAnchor({ x: 28, y: 14 })
            .translate({ x: -20, y: -80 })
            .zIndex(4)
        }
      }
      .width('100%')
      .height('100%')
      .clip(this.controller.isLandscapeMode)
      .onAreaChange((_: Area, area: Area) => {
        this.controller.viewWidth = Math.max(area.width as number, 1)
        this.viewHeight = area.height as number
        this.controller.updateInteractionBounds(area)
      })
      .gesture(TapGesture().onAction((event: GestureEvent) => {
        if (this.controller.isLandscapeMode) {
          this.toggleControls()
          return
        }
        const finger = event.fingerList[0]
        this.controller.handleStageTap(finger.localX, finger.localY, this.viewHeight)
      }))
      .onTouch((event: TouchEvent) => {
        if (this.controller.isLandscapeMode && event.type === TouchType.Down) this.scheduleControlsHide()
      })
    }
  }
}
