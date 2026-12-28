import { ApplicationStateChangeCallback, common } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import {
  AtomicLiveView,
  AtomicPlayer,
  CoGuestStore,
  DeviceStatus,
  DeviceStore,
  EndedReason,
  KickedOutReason,
  LiveInfo,
  LiveSeatStore,
  LoginStore,
  PlayerListener,
  PlayerState,
  SeatUserInfo,
} from '@tencentcloud/atomicxcore'
import { BeautyPreferences } from '../common/beauty/BeautyPanel'
import { KeyMetrics } from '../common/KeyMetrics'
import { LiveKitResources, LiveKitSafeArea, LiveScreenAwake } from '../common/LiveKitResources'
import { LiveKitLog } from '../common/log/LiveKitLog'
import { dismissAllBottomSheets } from '../common/theme/BottomSheetView'
import { LiveTheme, white } from '../common/theme/LiveTheme'
import { LiveToast } from '../common/theme/LiveToastView'
import { LandscapeManager, PlayerOrientation } from '../common/LandscapeManager'
import { CoGuestIconController, CoGuestStatus } from './living/coguest/CoGuestIcon'
import { LivingView, LivingViewController } from './living/LivingView'
import { PlayerStatus } from './PlayerView'
import { PreviewView } from './preview/PreviewView'
import { SummaryView } from './summary/SummaryView'
import { PlayerVideoView, PlayerVideoViewController } from './video/PlayerVideoView'

class BackgroundCamera {
  liveID: string
  isFront: boolean

  constructor(liveID: string, isFront: boolean) {
    this.liveID = liveID
    this.isFront = isFront
  }
}

class PendingJoin {
  resolve: (liveInfo: LiveInfo) => void
  reject: (error: Error) => void

  constructor(resolve: (liveInfo: LiveInfo) => void, reject: (error: Error) => void) {
    this.resolve = resolve
    this.reject = reject
  }
}

@Observed
export class PlayerViewImplController {
  onCloseClicked?: () => void
  onJoinLiveClicked?: () => void
  readonly videoView: PlayerVideoViewController = new PlayerVideoViewController()
  readonly livingView: LivingViewController = new LivingViewController()
  status: PlayerStatus = PlayerStatus.idle
  liveInfo?: LiveInfo
  summaryReason: string = ''
  isPreviewEnabled: boolean = true
  private entranceEnabled: boolean = true
  private readonly player: AtomicPlayer = new AtomicPlayer()
  readonly playerState: PlayerState = this.player.getState()
  isLandscapeAvailable: boolean = false
  orientation: PlayerOrientation = PlayerOrientation.portrait
  private readonly playerListener: PlayerListener = new PlayerListener()
  private readonly statusListeners: Set<(status: PlayerStatus) => void> = new Set()
  private readonly orientationListeners: Set<(isLandscape: boolean) => void> = new Set()
  private activeToast?: LiveToast
  private isJoinedChannel: boolean = false
  private joiningLiveID?: string
  private isClosing: boolean = false
  private activatedRoomLiveID?: string
  private playingLiveID?: string
  private backgroundCamera?: BackgroundCamera
  private cameraRestoreID: number = 0
  private isCameraRestoring: boolean = false
  private backgroundMicrophone?: string
  private microphoneRestoreID: number = 0
  private isMicrophoneRestoring: boolean = false
  private pendingJoinCompletions: PendingJoin[] = []
  private readonly screenAwakeOwner: string = util.generateRandomUUID(true)
  private isAttached: boolean = false
  isAppActive: boolean = true
  private isPageActive: boolean = true
  private uiOwner: number = 0
  private applicationStateCallback?: ApplicationStateChangeCallback

  constructor() {
    this.livingView.onSwitchLandscape = () => this.switchLandscape()
    this.livingView.onSwitchPortrait = () => this.switchPortrait()
  }

  switchLandscape(): void {
    this.setLandscapeStreamOffsetY(0)
    if (!this.isLandscapeAvailable) return
    if (this.orientation === PlayerOrientation.landscape) return
    this.orientation = PlayerOrientation.landscape
    this.orientationListeners.forEach((listener: (isLandscape: boolean) => void) => listener(true))
    LandscapeManager.apply(PlayerOrientation.landscape)
    this.livingView.setLandscapeMode(true)
  }

  switchPortrait(): void {
    this.setLandscapeStreamOffsetY(this.isLandscapeAvailable ? -150 : 0)
    if (this.orientation === PlayerOrientation.portrait) return
    this.orientation = PlayerOrientation.portrait
    this.orientationListeners.forEach((listener: (isLandscape: boolean) => void) => listener(false))
    LandscapeManager.apply(PlayerOrientation.portrait)
    this.livingView.setLandscapeMode(false)
  }

  setLandscapeStreamOffsetY(offsetY: number): void {
    this.player.enableAdvancedFeature('setLandscapeStreamOffsetY', offsetY)
  }

  reset(): void {
    this.isLandscapeAvailable = false
    this.livingView.setLandscapeAvailable(false)
  }

  resetOrientation(): void {
    this.reset()
    this.switchPortrait()
  }

  handleStatistics(videoWidth: number, videoHeight: number): void {
    const available = videoWidth > 0 && videoHeight > 0 && videoWidth > videoHeight
    LiveKitLog.info(
      `StatisticsChanged: liveID=${this.liveID ?? ''}, available=${available}, width=${videoWidth}, height=${videoHeight}`
    )
    if (!this.isAttached || this.playingLiveID === undefined || this.playingLiveID !== this.liveID) return
    if (available === this.isLandscapeAvailable) return
    this.isLandscapeAvailable = available
    this.livingView.setLandscapeAvailable(available)
    if (!available && this.orientation === PlayerOrientation.landscape) {
      this.switchPortrait()
    } else {
      this.setLandscapeStreamOffsetY(
        this.isLandscapeAvailable && this.orientation === PlayerOrientation.portrait ? -150 : 0
      )
    }
  }

  get joinLiveEntranceEnabled(): boolean {
    return this.entranceEnabled
  }

  set joinLiveEntranceEnabled(enabled: boolean) {
    this.entranceEnabled = enabled
  }

  get liveID(): string | undefined {
    return this.liveInfo?.liveID
  }

  addStatusListener(listener: (status: PlayerStatus) => void): () => void {
    this.statusListeners.add(listener)
    listener(this.status)
    return () => this.statusListeners.delete(listener)
  }

  addOrientationListener(listener: (isLandscape: boolean) => void): () => void {
    this.orientationListeners.add(listener)
    listener(this.orientation === PlayerOrientation.landscape)
    return () => this.orientationListeners.delete(listener)
  }

  attach(): number {
    const owner = ++this.uiOwner
    if (this.playingLiveID !== undefined) this.player.setView(this.videoView.coreView)
    if (this.isJoinedChannel && this.liveInfo !== undefined) {
      this.livingView.updateLiveInfo(this.liveInfo)
      this.livingView.setJoinedChannel(true)
      this.activateRoomFeatures(this.liveInfo.liveID)
    }
    this.livingView.player = this.player
    this.livingView.videoSeatRegions = () => this.videoView.unitAdapter.seatRegions()
    this.videoView.unitAdapter.onGeometryChanged = () => {
      const connected = this.videoView.unitAdapter.isCoHostConnected
      this.videoView.isCoHostConnected = connected
      this.livingView.isCoHostConnected = connected
      this.livingView.updateInteractionLayout()
    }
    if (this.isAttached) {
      return owner
    }
    this.isAttached = true
    this.updateScreenAwake()
    this.livingView.onToast = (message: string) => {
      if (this.isJoinedChannel) {
        this.showToast(message)
      }
    }
    this.livingView.onCoGuestUiStateChanged = (state: CoGuestStatus) => this.handleCoGuestUiState(state)
    this.playerListener.liveEnded = (reason: EndedReason) => this.handleLiveEnded()
    this.playerListener.kickedOut = (reason: KickedOutReason, message: string) => this.handleKickedOut(reason)
    this.player.removeListener(this.playerListener)
    this.player.addListener(this.playerListener)
    const callback: ApplicationStateChangeCallback = {
      onApplicationForeground: () => {
        this.isAppActive = true
        this.updateScreenAwake()
        this.restoreCaptureIfNeeded()
        this.restoreMicrophoneIfNeeded()
      },
      onApplicationBackground: () => {
        this.isAppActive = false
        this.updateScreenAwake()
        this.suspendCapture()
      },
    }
    this.applicationStateCallback = callback
    getContext().getApplicationContext().on('applicationStateChange', callback)
    this.restoreCaptureIfNeeded()
    this.restoreMicrophoneIfNeeded()
    return owner
  }

  detach(owner?: number): void {
    if (owner !== undefined && owner !== this.uiOwner) return
    this.livingView.videoSeatRegions = undefined
    this.videoView.unitAdapter.onGeometryChanged = undefined
    this.videoView.unitAdapter.clearGeometry()
    this.videoView.isCoHostConnected = false
    this.livingView.isCoHostConnected = false
    this.isAttached = false
    this.updateScreenAwake()
    this.player.removeListener(this.playerListener)
    this.playerListener.liveEnded = undefined
    this.playerListener.kickedOut = undefined
    this.livingView.onToast = undefined
    this.livingView.onCoGuestUiStateChanged = undefined
    if (this.applicationStateCallback !== undefined) {
      getContext().getApplicationContext().off('applicationStateChange', this.applicationStateCallback)
      this.applicationStateCallback = undefined
    }
    this.activeToast?.dismiss()
    this.backgroundCamera = undefined
    this.cameraRestoreID++
    this.clearBackgroundMicrophone()
    this.livingView.invalidateCoGuestCameraRequests(false)
    this.livingView.invalidateCoGuestMicrophoneRequests()
  }

  setLiveInfo(liveInfo: LiveInfo): void {
    if (this.liveInfo?.liveID === liveInfo.liveID) {
      this.liveInfo = liveInfo
      this.videoView.setLiveInfo(liveInfo)
      this.livingView.updateLiveInfo(liveInfo)
      return
    }
    this.activeToast?.dismiss()
    this.backgroundCamera = undefined
    this.cameraRestoreID++
    this.clearBackgroundMicrophone()
    this.resetOrientation()
    this.stopPlay()
    this.leaveChannelSilently()
    this.isJoinedChannel = false
    this.livingView.prepareForReuse()
    this.livingView.dismissInteractionOverlays(true)
    this.liveInfo = liveInfo
    this.videoView.setLiveInfo(liveInfo)
    this.livingView.bind(liveInfo)
    this.livingView.setJoinedChannel(this.isJoinedChannel)
    this.updateStatus(PlayerStatus.idle)
  }

  startPlay(): void {
    const liveID = this.liveInfo?.liveID ?? ''
    if (liveID.length === 0) {
      return
    }
    this.clearEndedState()
    if (this.playingLiveID === liveID) {
      return
    }
    this.stopPlay()
    this.playingLiveID = liveID
    this.player.setView(this.videoView.coreView)
    this.player.startPlay(`livekit://liveid=${liveID}`)
    if (!this.isJoinedChannel) {
      this.updateStatus(PlayerStatus.playing)
    }
  }

  stopPlay(): void {
    this.activeToast?.dismiss()
    if (this.playingLiveID === undefined) {
      return
    }
    this.player.stopPlay()
    this.resetOrientation()
    this.playingLiveID = undefined
    if (this.status === PlayerStatus.playing) {
      this.updateStatus(PlayerStatus.idle)
    }
  }

  setVolume(volume: number): void {
    this.player.setVolume(volume)
  }

  joinChannel(): Promise<LiveInfo> {
    const liveInfo = this.liveInfo
    if (liveInfo === undefined) {
      return Promise.reject(new Error('noLiveInfo'))
    }
    if (this.isJoinedChannel) {
      return Promise.resolve(liveInfo)
    }
    const promise = new Promise<LiveInfo>((resolve: (liveInfo: LiveInfo) => void, reject: (error: Error) => void) =>
    this.pendingJoinCompletions.push(new PendingJoin(resolve, reject)))
    if (this.joiningLiveID === liveInfo.liveID) {
      return promise
    }
    this.joiningLiveID = liveInfo.liveID
    this.videoView.setLiveInfo(liveInfo)
    KeyMetrics.reportAtomicMetrics(KeyMetrics.liveIntegrationSuccessful)
    KeyMetrics.setComponent(KeyMetrics.componentLiveStream)
    this.player.joinChannel(liveInfo.liveID).then(() => {
      if (this.joiningLiveID === liveInfo.liveID && this.liveInfo?.liveID === liveInfo.liveID) {
        this.joiningLiveID = undefined
        this.handleJoinSuccess(liveInfo)
      }
    }).catch((error: Error) => {
      if (this.joiningLiveID === liveInfo.liveID && this.liveInfo?.liveID === liveInfo.liveID) {
        this.joiningLiveID = undefined
        this.showSummaryView()
        this.drainPendingJoinCompletions(undefined, error)
      }
    })
    return promise
  }

  leaveChannel(): Promise<void> {
    this.activeToast?.dismiss()
    if (this.liveInfo?.liveID !== undefined && this.isJoinedChannel) {
      this.performLeave()
    }
    return Promise.resolve()
  }

  handleClickJoinChannelButton(): void {
    if (this.isJoinedChannel) {
      return
    }
    this.isPreviewEnabled = false
    this.joinChannel().then(() => {
      this.onJoinLiveClicked?.()
    }).catch(() => {
    })
  }

  handleClose(): void {
    if (this.isClosing) {
      return
    }
    this.isClosing = true
    this.activeToast?.dismiss()
    this.leaveChannel().then(() => {
      dismissAllBottomSheets()
      this.isClosing = false
      this.onCloseClicked?.()
    })
  }

  private leaveChannelSilently(): void {
    if (this.isJoinedChannel && this.liveInfo?.liveID !== undefined) {
      this.performLeave()
    }
  }

  private performLeave(): void {
    this.activeToast?.dismiss()
    this.backgroundCamera = undefined
    this.cameraRestoreID++
    this.clearBackgroundMicrophone()
    this.livingView.deactivateCoGuest()
    this.deactivateRoomFeatures()
    this.livingView.setJoinedChannel(false)
    this.isJoinedChannel = false
    this.player.leaveChannel()
    if (this.status !== PlayerStatus.end) {
      this.updateStatus(this.playingLiveID !== undefined ? PlayerStatus.playing : PlayerStatus.idle)
    }
  }

  private handleJoinSuccess(liveInfo: LiveInfo): void {
    CoGuestStore.create(liveInfo.liveID).disconnect().catch(() => {
    })
    this.isJoinedChannel = true
    this.activateRoomFeatures(liveInfo.liveID)
    this.livingView.setJoinedChannel(true)
    this.livingView.bind(liveInfo)
    this.updateStatus(PlayerStatus.inRoom)
    this.drainPendingJoinCompletions(liveInfo)
  }

  private showSummaryView(reason: string = ''): void {
    if (this.liveInfo === undefined) {
      return
    }
    this.summaryReason = reason
    this.updateStatus(PlayerStatus.end)
  }

  private clearEndedState(): void {
    if (this.status === PlayerStatus.end) {
      this.updateStatus(this.playingLiveID !== undefined ? PlayerStatus.playing : PlayerStatus.idle)
    }
  }

  private handleLiveEnded(): void {
    if ((!this.isJoinedChannel && this.joiningLiveID === undefined && this.playingLiveID === undefined) ||
      this.status === PlayerStatus.end) {
      return
    }
    this.finishRoom()
    this.showSummaryView()
  }

  private handleKickedOut(reason: KickedOutReason): void {
    if (!this.isJoinedChannel && this.joiningLiveID === undefined) {
      return
    }
    const keys: string[] = ['removed', 'other_device', 'server', 'network', 'expired']
    const message = LiveKitResources.localizedString(`tuilivekit.player.interruption.${keys[reason] ?? 'removed'}`)
    this.finishRoom()
    this.showSummaryView(message)
  }

  private selfSeat(liveID: string): SeatUserInfo | undefined {
    const userID = LoginStore.shared().state.loginUserInfo?.userID ?? ''
    return userID.length === 0 ? undefined : CoGuestStore.create(liveID).coGuestState.connected.getAllData()
      .find((seat: SeatUserInfo) => seat.userID === userID)
  }

  private suspendCapture(): void {
    const liveID = this.liveInfo?.liveID
    if (!this.isAttached || !this.isJoinedChannel || this.status !== PlayerStatus.coGuest || liveID === undefined) {
      return
    }
    const seat = this.selfSeat(liveID)
    const state = DeviceStore.shared().state
    if (seat !== undefined && this.backgroundCamera === undefined && state.cameraStatus === DeviceStatus.on) {
      this.backgroundCamera = new BackgroundCamera(liveID, state.isFrontCamera)
    }
    this.cameraRestoreID++
    this.isCameraRestoring = false
    const wasOpening = this.livingView.invalidateCoGuestCameraRequests(this.backgroundCamera !== undefined)
    if ((seat !== undefined && this.backgroundCamera !== undefined) || wasOpening) {
      DeviceStore.shared().closeLocalCamera()
    }
    this.microphoneRestoreID++
    this.isMicrophoneRestoring = false
    if (seat?.microphoneStatus === DeviceStatus.on) {
      this.backgroundMicrophone = this.backgroundMicrophone ?? liveID
      LiveSeatStore.create(liveID).muteMicrophone()
    }
  }

  private canRestore(liveID: string): boolean {
    return this.isAttached && this.isAppActive && this.isJoinedChannel && this.status === PlayerStatus.coGuest &&
      this.liveInfo?.liveID === liveID
  }

  private restoreCaptureIfNeeded(): void {
    const camera = this.backgroundCamera
    if (camera === undefined || this.isCameraRestoring || !this.canRestore(camera.liveID) ||
      this.selfSeat(camera.liveID) === undefined) {
      return
    }
    const operationID = ++this.cameraRestoreID
    this.isCameraRestoring = true
    BeautyPreferences.restore()
    DeviceStore.shared().openLocalCamera(camera.isFront).then(() => true).catch(() => false).then((isSuccess: boolean) => {
      if (this.cameraRestoreID !== operationID) {
        if (!this.isAppActive || (this.liveInfo?.liveID === camera.liveID &&
          (!this.isJoinedChannel || this.status !== PlayerStatus.coGuest))) {
          DeviceStore.shared().closeLocalCamera()
        }
        return
      }
      this.isCameraRestoring = false
      this.backgroundCamera = undefined
      if (!this.canRestore(camera.liveID) || this.selfSeat(camera.liveID) === undefined || !isSuccess) {
        DeviceStore.shared().closeLocalCamera()
      }
    })
  }

  private clearBackgroundMicrophone(): void {
    this.backgroundMicrophone = undefined
    this.microphoneRestoreID++
    this.isMicrophoneRestoring = false
  }

  private restoreMicrophoneIfNeeded(): void {
    const liveID = this.backgroundMicrophone
    if (liveID === undefined || this.isMicrophoneRestoring || !this.canRestore(liveID)) {
      return
    }
    const seat = this.selfSeat(liveID)
    if (seat === undefined) {
      return
    }
    if (!seat.allowOpenMicrophone) {
      this.clearBackgroundMicrophone()
      return
    }
    const operationID = ++this.microphoneRestoreID
    this.isMicrophoneRestoring = true
    LiveSeatStore.create(liveID).unmuteMicrophone().then(() => true).catch(() => false).then((isSuccess: boolean) => {
      if (this.microphoneRestoreID !== operationID) {
        if (this.backgroundMicrophone === liveID && !this.isAppActive) {
          LiveSeatStore.create(liveID).muteMicrophone()
        }
        return
      }
      this.isMicrophoneRestoring = false
      const currentSeat = this.selfSeat(liveID)
      if (!isSuccess || this.backgroundMicrophone !== liveID || !this.canRestore(liveID) ||
        currentSeat?.allowOpenMicrophone !== true) {
        this.clearBackgroundMicrophone()
        if (currentSeat !== undefined && this.liveInfo?.liveID === liveID && !this.isAppActive) {
          LiveSeatStore.create(liveID).muteMicrophone()
        }
        return
      }
      this.backgroundMicrophone = undefined
    })
  }

  private handleCoGuestUiState(uiState: CoGuestStatus): void {
    if (!this.isJoinedChannel) {
      return
    }
    if (uiState === CoGuestStatus.idle) {
      this.backgroundCamera = undefined
      this.cameraRestoreID++
      this.clearBackgroundMicrophone()
      if (this.status === PlayerStatus.coGuest) {
        this.updateStatus(PlayerStatus.inRoom)
      }
      return
    }
    this.updateStatus(PlayerStatus.coGuest)
    if (uiState === CoGuestStatus.coGuesting) {
      this.restoreMicrophoneIfNeeded()
    }
  }

  setPageActive(active: boolean): void {
    this.isPageActive = active
    this.updateScreenAwake()
  }

  private updateScreenAwake(): void {
    const playing = this.status === PlayerStatus.playing || this.status === PlayerStatus.inRoom ||
      this.status === PlayerStatus.coGuest
    LiveScreenAwake.setEnabled(this.screenAwakeOwner, this.isAttached && this.isAppActive && this.isPageActive && playing,
      getContext() as common.UIAbilityContext)
  }

  private updateStatus(newValue: PlayerStatus): void {
    if (newValue === PlayerStatus.idle || newValue === PlayerStatus.playing) {
      this.isPreviewEnabled = true
    }
    if (this.status === newValue) {
      return
    }
    this.status = newValue
    if (newValue === PlayerStatus.end) this.resetOrientation()
    this.updateScreenAwake()
    this.videoView.setPlayerStatus(newValue)
    this.statusListeners.forEach((listener: (status: PlayerStatus) => void) => listener(newValue))
  }

  private showToast(message: string): void {
    if (!this.isAttached) {
      return
    }
    this.activeToast?.dismiss()
    this.activeToast = LiveToast.show(message)
  }

  private finishRoom(): void {
    this.joiningLiveID = undefined
    this.backgroundCamera = undefined
    this.cameraRestoreID++
    this.clearBackgroundMicrophone()
    this.isJoinedChannel = false
    this.stopPlay()
    this.livingView.deactivateCoGuest()
    this.deactivateRoomFeatures()
    this.livingView.setJoinedChannel(false)
    dismissAllBottomSheets()
    this.drainPendingJoinCompletions(undefined, new Error('roomEnded'))
  }

  private drainPendingJoinCompletions(liveInfo?: LiveInfo, error?: Error): void {
    const completions = this.pendingJoinCompletions
    this.pendingJoinCompletions = []
    completions.forEach((completion: PendingJoin) => liveInfo !== undefined ? completion.resolve(liveInfo) :
      completion.reject(error ?? new Error('joinFailed')))
  }

  private activateRoomFeatures(liveID: string): void {
    if (this.activatedRoomLiveID === liveID) {
      return
    }
    this.livingView.activateRoomFeatures(liveID, this.liveInfo?.liveOwner.userID ?? '', this.isAppActive)
    this.activatedRoomLiveID = liveID
  }

  private deactivateRoomFeatures(): void {
    if (this.activatedRoomLiveID === undefined) {
      return
    }
    this.livingView.deactivateRoomFeatures()
    this.activatedRoomLiveID = undefined
  }
}

@Component
export struct PlayerViewImpl {
  @ObjectLink controller: PlayerViewImplController
  @ObjectLink livingView: LivingViewController
  @ObjectLink coGuest: CoGuestIconController
  @ObjectLink @Watch('onPlayerStatisticsChanged') playerState: PlayerState
  @Prop @Watch('onPageActiveChanged') isPageActive: boolean = true
  @StorageProp(LiveKitSafeArea.topKey) safeTop: number = 0
  private uiOwner: number = 0

  private onPageActiveChanged(): void {
    this.controller.setPageActive(this.isPageActive)
  }

  private onPlayerStatisticsChanged(): void {
    const statistics = this.playerState.statistics
    this.getUIContext().runScopedTask(() => {
      this.controller.handleStatistics(statistics.videoWidth, statistics.videoHeight)
    })
  }

  aboutToAppear(): void {
    LiveKitSafeArea.observe()
    this.onPageActiveChanged()
    this.uiOwner = this.controller.attach()
    this.onPlayerStatisticsChanged()
  }

  aboutToDisappear(): void {
    this.controller.detach(this.uiOwner)
  }

  private showsEntrance(): boolean {
    return this.controller.joinLiveEntranceEnabled &&
      (this.controller.status === PlayerStatus.idle || this.controller.status === PlayerStatus.playing)
  }

  private showsOverlay(): boolean {
    return this.controller.status === PlayerStatus.inRoom || this.controller.status === PlayerStatus.coGuest
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (this.controller.status !== PlayerStatus.end) {
        PlayerVideoView({ controller: this.controller.videoView })
      }
      LivingView({ controller: this.controller.livingView, cleanScreen: this.controller.livingView.cleanScreen,
        coGuest: this.controller.livingView.coGuest })
        .visibility(this.showsOverlay() ? Visibility.Visible : Visibility.Hidden)
      if (this.showsEntrance() && this.controller.liveInfo !== undefined) {
        PreviewView({
          liveInfo: this.controller.liveInfo,
          isEnabled: this.controller.isPreviewEnabled,
          isShowing: this.showsEntrance(),
          onClickJoinChanged: () => this.controller.handleClickJoinChannelButton(),
        })
      }
      if (this.controller.status === PlayerStatus.end && this.controller.liveInfo !== undefined) {
        SummaryView({ liveInfo: this.controller.liveInfo, reason: this.controller.summaryReason })
      }
      if (this.showsOverlay() && this.controller.orientation === PlayerOrientation.portrait) {
        Image(LiveKitResources.image('livekit_living_close'))
          .width(26)
          .height(26)
          .objectFit(ImageFit.Contain)
          .padding(5)
          .borderRadius(13)
          .borderWidth(1)
          .borderColor(white(0.08))
          .backgroundColor(LiveTheme.Color.overlay(0.22))
          .margin({ top: this.safeTop + 13, right: 12 })
          .zIndex(3)
          .accessibilityText(LiveKitResources.localizedString('tuilivekit.player.close_room'))
          .onClick(() => this.controller.handleClose())
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(LiveTheme.Color.canvasBackground)
  }
}
