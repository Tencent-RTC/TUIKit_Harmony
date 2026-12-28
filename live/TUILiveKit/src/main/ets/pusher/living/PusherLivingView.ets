import { LivingScrimDirection, LivingScrimView } from '../../common/theme/LiveSeat'
import { CoHostState, PusherCoHostStore } from './cohost/PusherCoHostStore'
import { PusherCoHostActionsView } from './cohost/PusherCoHostActionsView'
import { PusherCoHostCandidateListView } from './cohost/PusherCoHostCandidateListView'
import { PusherCoHostIncomingInviteView } from './cohost/PusherCoHostIncomingInviteView'
import { dismissAllBottomSheets } from '../../common/theme/BottomSheetView'
import { ApplicationStateChangeCallback } from '@kit.AbilityKit'
import {
  CoGuestLayoutTemplate, LikeState, LikeStore, LiveAudienceState, LoginStore, PusherState
} from '@tencentcloud/atomicxcore'
import { BarrageInputView } from '../../common/barrage/BarrageInputView'
import { BarrageScene, BarrageStreamController, BarrageStreamView } from '../../common/barrage/BarrageStreamView'
import { GiftDisplayController, GiftDisplayView } from '../../common/gift/display/GiftDisplayView'
import { LikeAnimationController, LikeAnimationView } from '../../common/like/LikeAnimationView'
import { LiveKitResources, LiveKitSafeArea } from '../../common/LiveKitResources'
import { LiveToast } from '../../common/theme/LiveToastView'
import { black } from '../../common/theme/LiveTheme'
import { PusherSettingsActionHandling, PusherSettingsState } from '../settings/PusherSettingsActionHandling'
import { Action, PusherAudienceStore, State as AudienceState, User } from './audience/PusherAudienceStore'
import { PusherAudienceListView } from './audience/PusherAudienceListView'
import { PusherAudienceManageView } from './audience/PusherAudienceManageView'
import { PusherCoGuestAudienceManageView } from './coguest/controlpanel/PusherCoGuestAudienceManageView'
import { PusherCoGuestSettingsView } from './coguest/controlpanel/PusherCoGuestSettingsView'
import {
  PusherCoGuestActionHandling,
  State as CoGuestState,
  User as CoGuestUser
} from './coguest/PusherCoGuestStore'
import { PusherEndConfirmationView } from './endconfirm/PusherEndConfirmationView'
import { LiveBottomToolbarView } from './LiveBottomToolbarView'
import { LiveHeaderView } from './LiveHeaderView'
import { PusherMusicView } from './music/PusherMusicView'
import { PusherPauseOverlayView } from './pause/PusherPauseOverlayView'
import { PusherLivingSettingsView } from './PusherLivingSettingsView'
import { Presentation, PusherDeviceStatusState } from './status/PusherDeviceStatusView'
import { PusherLiveStatusView } from './status/PusherLiveStatusView'

@Observed
export class PusherLivingViewController {
  @Track coHostStore?: PusherCoHostStore
  @Track coHostState: CoHostState = new CoHostState()
  @Track coHostPanel: string = ''
  @Track coHostCandidatesAdding: boolean = false
  @Track isCoHostActive: boolean = true
  @Track coHostElapsed: number = 0
  @Track coHostStatusTop: number = -1
  private queuedCoHostPanel: string = ''
  private isSwitchingCoHostPanel: boolean = false
  private coHostPanelRevision: number = 0

  updateCoHost(state: CoHostState): void {
    this.coHostState = state
    this.updateCoHostElapsed()
    if (state.applicant && this.isCoHostActive && this.coGuestState.connected.length === 0) {
      this.showCoHostPanel('incoming')
    } else if (this.coHostPanel === 'incoming' || this.queuedCoHostPanel === 'incoming') this.showCoHostPanel('')
    else if (!state.isConnected && (this.coHostPanel === 'actions' || this.coHostPanel === 'adding')) {
      this.showCoHostPanel('')
    }
    this.updateInteractionLayout()
  }
  updateCoHostElapsed(): void {
    const start = this.coHostState.connectionStartedAt
    this.coHostElapsed = start > 0 ? Math.max(0, Math.floor((Date.now() - start) / 1000)) : 0
  }
  showCoHost(): void {
    if (this.coGuestState.connected.length > 0 && !this.coHostState.isConnected) {
      LiveToast.show(LiveKitResources.localizedString('tuilivekit.pusher.coguest.end_before_cohost'))
      return
    }
    if (this.coHostState.applicant) {
      if (this.coGuestState.connected.length === 0) this.showCoHostPanel('incoming')
    } else this.showCoHostPanel(this.coHostState.isConnected ? 'actions' : 'candidates')
  }
  showCoHostPanel(panel: string): void {
    if ((!this.isSwitchingCoHostPanel && this.coHostPanel === panel) ||
      (this.isSwitchingCoHostPanel && this.queuedCoHostPanel === panel)) return
    const revision = ++this.coHostPanelRevision
    this.isSwitchingCoHostPanel = true
    this.queuedCoHostPanel = panel
    this.coHostPanel = ''
    dismissAllBottomSheets(() => {
      if (revision !== this.coHostPanelRevision) return
      this.isSwitchingCoHostPanel = false
      if (!this.isCoHostActive) return
      if (this.queuedCoHostPanel === 'candidates' || this.queuedCoHostPanel === 'adding') {
        this.coHostCandidatesAdding = this.queuedCoHostPanel === 'adding'
      }
      this.coHostPanel = this.queuedCoHostPanel
      this.queuedCoHostPanel = ''
    })
  }
  setCoHostActive(active: boolean): void {
    this.isCoHostActive = active
    if (active && !this.isSwitchingCoHostPanel && this.queuedCoHostPanel.length > 0) {
      const panel = this.queuedCoHostPanel
      this.queuedCoHostPanel = ''
      this.showCoHostPanel(panel)
    }
  }
  dismissCoHostPanel(): void {
    if (!this.isSwitchingCoHostPanel) this.showCoHostPanel('')
  }
  resetCoHost(): void {
    this.coHostPanelRevision++
    this.isSwitchingCoHostPanel = false
    this.queuedCoHostPanel = ''
    this.coHostPanel = ''
    this.coHostState = new CoHostState()
    this.coHostStatusTop = -1
  }
  coHostStatusText(): string {
    const minutes = `${Math.floor(this.coHostElapsed / 60)}`.padStart(2, '0')
    const seconds = `${this.coHostElapsed % 60}`.padStart(2, '0')
    return LiveKitResources.localizedFormat('tuilivekit.pusher.cohost.duration', `${minutes}:${seconds}`)
  }
  @Track onShowBeauty?: () => void
  @Track onEnd?: () => void
  @Track onToggleMute?: () => void
  @Track onPause?: () => void
  @Track onResume?: () => void
  @Track onFlipCamera?: () => void
  @Track settingsActionHandler?: PusherSettingsActionHandling
  @Track coGuestActionHandler?: PusherCoGuestActionHandling
  @Track onCoGuestStageTap?: (x: number, y: number) => boolean
  @Track coGuestSmallWindowRegions?: () => Area[]
  @Track coGuestGridRegions?: () => Area[]
  @Track private viewOriginY: number = 0

  @Track readonly liveID: string
  @Track readonly giftDisplay: GiftDisplayController
  @Track readonly likeAnimation: LikeAnimationController = new LikeAnimationController()
  @Track hostName: string = ''
  @Track hostAvatarURL: string = ''
  @Track settings: PusherSettingsState = new PusherSettingsState()
  @Track devicePresentation: Presentation = new Presentation()
  @Track elapsedSeconds: number = 0
  @Track isPaused: boolean = false
  @Track pausedSeconds: number = 0
  @Track likeState: LikeState = new LikeState()
  @Track audienceUsers: User[] = []
  @Track audienceCount: number = 0
  @Track networkQuality: number = 0
  @Track hasCoGuestUnread: boolean = false
  @Track audienceState: AudienceState = new AudienceState()
  @Track coGuestState: CoGuestState = new CoGuestState()
  @Track isCoGuestStageActive: boolean = false
  @Track commentResetToken: number = 0
  @Track isMusicActive: boolean = false
  @Track isMusicSuspended: boolean = false
  @Track selectedAudienceUserID: string = ''
  @Track completedAudienceAction: string = ''
  @Track selectedCoGuestUserID: string = ''
  @Track isSettingsPresented: boolean = false
  @Track isCommentComposerPresented: boolean = false
  @Track isMusicPresented: boolean = false
  @Track isAudienceListPresented: boolean = false
  @Track isAudienceManagePresented: boolean = false
  @Track isEndConfirmationPresented: boolean = false
  @Track isCoGuestSettingsPresented: boolean = false
  @Track isLiveStatusPresented: boolean = false
  @Track isCoGuestAudienceManagePresented: boolean = false

  private readonly audienceStore?: PusherAudienceStore
  @Track readonly stream: BarrageStreamController = new BarrageStreamController(BarrageScene.pusher)
  private commentToast?: LiveToast
  private isLikeActive: boolean = false
  private isCommentActive: boolean = false
  private isMusicInBackground: boolean = false
  private musicLifecycleCallback?: ApplicationStateChangeCallback
  private lastStageTapTime: number = 0
  private actionSeed: number = 0

  constructor(liveID: string) {
    this.liveID = liveID
    this.giftDisplay = new GiftDisplayController()
    if (liveID.length > 0) {
      this.audienceStore = new PusherAudienceStore(liveID)
    }
  }

  bindPresentationCallbacks(): void {
    // Called through @ObjectLink after construction so callbacks retain the observed proxy.
    this.bindAudienceStore()
    this.updateInteractionLayout()
  }

  unbindPresentationCallbacks(): void {
    if (this.audienceStore !== undefined) {
      this.audienceStore.onStateChanged = undefined
      this.audienceStore.onActionCompleted = undefined
    }
  }

  get viewerCount(): number {
    return this.audienceCount
  }

  get audienceSDKStore(): PusherAudienceStore | undefined {
    return this.audienceStore
  }

  updateHost(name: string, avatarURL: string): void {
    this.hostName = name
    this.hostAvatarURL = avatarURL
  }

  updateSettings(settings: PusherSettingsState): void {
    if (this.settings.isMirrorEnabled !== settings.isMirrorEnabled ||
      this.settings.isFrontCamera !== settings.isFrontCamera || this.settings.isMuted !== settings.isMuted ||
      this.settings.captureVolume !== settings.captureVolume) {
      this.settings = new PusherSettingsState(settings.isMirrorEnabled, settings.isFrontCamera, settings.isMuted,
        settings.captureVolume)
    }
  }

  updateDeviceStatus(status: PusherDeviceStatusState, isMuted: boolean, captureVolume: number): void {
    this.networkQuality = status.networkQuality
    if (this.devicePresentation.status.equals(status) && this.devicePresentation.isMuted === isMuted &&
      this.devicePresentation.captureVolume === captureVolume) {
      return
    }
    const presentation = new Presentation()
    presentation.status = status.copy()
    presentation.isMuted = isMuted
    presentation.captureVolume = captureVolume
    this.devicePresentation = presentation
  }

  updateElapsedSeconds(seconds: number): void {
    this.elapsedSeconds = seconds
  }

  updatePause(isPaused: boolean, seconds: number): void {
    this.isPaused = isPaused
    this.pausedSeconds = seconds
    this.stream.setSuspended(isPaused)
    this.giftDisplay.setSuspended(isPaused)
    this.updateMusicSuspension()
  }

  activateAudience(): void {
    this.audienceStore?.activate()
  }

  refreshAudience(): void {
    this.audienceStore?.refresh()
  }

  deactivateAudience(resetState: boolean): void {
    this.audienceStore?.deactivate(resetState)
  }

  activateLikeCount(liveID: string): void {
    if (liveID.length === 0) {
      this.deactivateLikeCount()
      return
    }
    this.likeState = LikeStore.create(liveID).likeState
  }

  deactivateLikeCount(): void {
    this.likeState = new LikeState()
  }

  activateLikes(): void {
    if (this.isLikeActive) {
      return
    }
    this.isLikeActive = true
    this.activateLikeCount(this.liveID)
    this.likeAnimation.bind(this.liveID)
  }

  deactivateLikes(resetState: boolean): void {
    this.isLikeActive = false
    this.likeAnimation.unbind()
    if (resetState) {
      this.deactivateLikeCount()
    }
  }

  activateComments(applicationActive: boolean): void {
    if (this.isCommentActive || this.liveID.length === 0) return
    this.isCommentActive = true
    this.stream.onSendError = (message: string) => {
      if (this.isCommentActive) this.commentToast = LiveToast.show(message)
    }
    this.stream.attach()
    this.stream.bind(this.liveID, LoginStore.shared().state.loginUserInfo?.userID ?? '', applicationActive, true,
      this.isPaused, () => !this.isPaused)
    this.giftDisplay.bind(this.liveID, this.isPaused, applicationActive)
  }

  deactivateComments(resetState: boolean): void {
    this.isCommentActive = false
    this.giftDisplay.unbind()
    this.stream.onSendError = undefined
    this.stream.unbind(!resetState)
    this.isCommentComposerPresented = false
    this.commentResetToken++
    this.commentToast?.dismiss()
    this.commentToast = undefined
  }

  activateMusic(): void {
    this.removeMusicLifecycle()
    this.isMusicInBackground = false
    this.isMusicActive = true
    this.updateMusicSuspension()
    const callback: ApplicationStateChangeCallback = {
      onApplicationForeground: () => {
        this.isMusicInBackground = false
        this.updateMusicSuspension()
      },
      onApplicationBackground: () => {
        this.isMusicInBackground = true
        this.updateMusicSuspension()
      },
    }
    this.musicLifecycleCallback = callback
    getContext().getApplicationContext().on('applicationStateChange', callback)
  }

  deactivateMusic(): void {
    this.removeMusicLifecycle()
    this.isMusicActive = false
  }

  resetAfterStartFailure(): void {
    this.lastStageTapTime = 0
    this.deactivateAudience(true)
    this.deactivateLikes(true)
    this.deactivateComments(true)
    this.deactivateMusic()
    this.updatePause(false, 0)
    this.updateElapsedSeconds(0)
    this.isSettingsPresented = false
    this.isMusicPresented = false
    this.isAudienceListPresented = false
    this.isAudienceManagePresented = false
    this.isEndConfirmationPresented = false
    this.isCoGuestSettingsPresented = false
    this.isLiveStatusPresented = false
    this.isCoGuestAudienceManagePresented = false
  }

  updateCoGuest(state: CoGuestState): void {
    const needsLayoutUpdate =
      this.coGuestState.layout.templateId !== state.layout.templateId ||
      this.coGuestState.connected.length !== state.connected.length
    this.hasCoGuestUnread = state.hasUnreadApplicant
    if (!this.coGuestState.equals(state)) {
      this.coGuestState = state.copy()
    }
    if (needsLayoutUpdate) {
      this.updateInteractionLayout()
    }
    if (state.hasUnreadApplicant && this.isCoGuestSettingsPresented) {
      this.coGuestActionHandler?.markApplicantsSeen()
    }
  }

  setCoGuestStageActive(isActive: boolean): void {
    this.isCoGuestStageActive = isActive
  }

  showCoGuestActions(userID: string): void {
    if (!this.coGuestState.connected.some((user: CoGuestUser) => user.userID === userID)) {
      return
    }
    this.selectedCoGuestUserID = userID
    this.isCoGuestAudienceManagePresented = true
  }

  showCoGuestSettings(): void {
    if (this.coHostState.isConnected) {
      LiveToast.show(LiveKitResources.localizedString('tuilivekit.pusher.cohost.end_before_coguest'))
      return
    }
    this.isCoGuestSettingsPresented = true
    this.coGuestActionHandler?.markApplicantsSeen()
  }

  updateInteractionLayout(): void {
    // The provider also exposes the host frame in an empty dynamic layout.
    const template = this.coGuestState.layout.templateId
    const grid = this.coHostState.isConnected || template === CoGuestLayoutTemplate.gridLayout.templateId ||
      (template === CoGuestLayoutTemplate.dynamicLayout.templateId && this.coGuestState.connected.length > 0)
    const regions = grid ? (this.coGuestGridRegions?.() ?? []) : []
    this.coHostStatusTop = this.coHostState.isConnected && regions.length > 0 ?
      Math.min(...regions.map((area: Area) => Number(area.globalPosition.y))) - this.viewOriginY - 22 : -1
    this.stream.updateSeatRegions(regions, this.coGuestSmallWindowRegions?.() ?? [])
  }

  updateInteractionBounds(area: Area): void {
    this.viewOriginY = Number(area.globalPosition.y)
    this.updateInteractionLayout()
  }

  handleStageTap(globalX: number, globalY: number, localX: number, localY: number): void {
    if (!this.canHandleStageLike) {
      this.lastStageTapTime = 0
      return
    }
    const now = Date.now() / 1000
    if (this.onCoGuestStageTap?.(globalX, globalY) === true) {
      this.lastStageTapTime = 0
      return
    }
    const isContinuousTap = now - this.lastStageTapTime <= 0.42
    this.lastStageTapTime = now
    if (!isContinuousTap) {
      return
    }
    this.likeAnimation.showStageLike({ x: localX, y: localY })
  }

  private get canHandleStageLike(): boolean {
    return !this.isPaused && !this.isSettingsPresented && !this.isCommentComposerPresented && !this.isMusicPresented &&
      !this.isAudienceListPresented && !this.isAudienceManagePresented && !this.isEndConfirmationPresented &&
      !this.isCoGuestSettingsPresented && !this.isLiveStatusPresented && !this.isCoGuestAudienceManagePresented
  }

  private removeMusicLifecycle(): void {
    if (this.musicLifecycleCallback !== undefined) {
      getContext().getApplicationContext().off('applicationStateChange', this.musicLifecycleCallback)
      this.musicLifecycleCallback = undefined
    }
  }

  private updateMusicSuspension(): void {
    this.isMusicSuspended = this.isPaused || this.isMusicInBackground
  }

  private bindAudienceStore(): void {
    const audienceStore = this.audienceStore
    if (audienceStore === undefined) {
      return
    }
    audienceStore.onStateChanged = (state: AudienceState) => {
      this.audienceCount = state.count
      if (this.audienceUsers.length !== state.users.length ||
        this.audienceUsers.some((user: User, index: number) => !user.equals(state.users[index]))) {
        this.audienceUsers = state.users.map((user: User) =>
          new User(user.userID, user.userName, user.avatarURL, user.level))
      }
      if (!this.audienceState.equals(state)) {
        this.audienceState = state.copy()
      }
    }
    audienceStore.onActionCompleted = (userID: string, action: Action, succeeded: boolean) => {
      this.completedAudienceAction = `${userID}|${action}|${succeeded ? 1 : 0}|${++this.actionSeed}`
      if (!succeeded || action === Action.follow || action === Action.unfollow) {
        return
      }
      const toastKey = action === Action.mute ? 'tuilivekit.pusher.audience.muted_toast' :
        action === Action.unmute ? 'tuilivekit.pusher.audience.unmuted_toast' :
          'tuilivekit.pusher.audience.removed_toast'
      const user = this.audienceState.users.find((item: User) => item.userID === userID)
      const name = user === undefined ? userID : (user.userName.length === 0 ? user.userID : user.userName)
      LiveToast.show(LiveKitResources.localizedFormat(toastKey, name))
    }
  }
}

@Component
export struct PusherLivingView {
  @ObjectLink controller: PusherLivingViewController
  @ObjectLink pusherState: PusherState
  @StorageProp(LiveKitSafeArea.topKey) safeTop: number = 0
  @StorageProp(LiveKitSafeArea.bottomKey) safeBottom: number = 0
  @State @Watch('onAudienceCountChanged') private audienceSDKState: LiveAudienceState = new LiveAudienceState()
  aboutToAppear(): void {
    this.controller.bindPresentationCallbacks()
    const store = this.controller.audienceSDKStore
    if (store !== undefined) {
      this.audienceSDKState = store.sdkState
    }
  }

  aboutToDisappear(): void {
    this.controller.unbindPresentationCallbacks()
  }

  private onAudienceCountChanged(): void {
    this.controller.audienceSDKStore?.apply()
  }

  private toolbarHeight(): number {
    return this.safeBottom + 68
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      LivingScrimView({ scrimDirection: LivingScrimDirection.top }).width('100%').height(170)
      Column() {
        LivingScrimView({ scrimDirection: LivingScrimDirection.bottom }).width('100%').height(186)
      }
        .position({ left: 0, bottom: 0 })
        .hitTestBehavior(HitTestMode.None)

      if (this.controller.coHostStatusTop >= 0) {
        LivingScrimView({ scrimDirection: LivingScrimDirection.horizontalCenter })
          .width('100%').height(22).position({ x: 0, y: this.controller.coHostStatusTop })
        Text(this.controller.coHostStatusText()).fontSize(12).fontWeight(FontWeight.Medium).fontColor('#F6FAFF')
          .width('100%').height(22).textAlign(TextAlign.Center)
          .position({ x: 0, y: this.controller.coHostStatusTop }).hitTestBehavior(HitTestMode.None)
      }
      LiveHeaderView({
        hostName: this.controller.hostName,
        avatarURL: this.controller.hostAvatarURL,
        audience: this.controller.audienceUsers,
        audienceCount: this.controller.audienceCount,
        likeState: this.controller.likeState,
        elapsedSeconds: this.controller.elapsedSeconds,
        networkQuality: this.controller.networkQuality,
        onClose: () => this.controller.isEndConfirmationPresented = true,
        onAudience: () => this.controller.isAudienceListPresented = true,
        onStatus: () => this.controller.isLiveStatusPresented = true,
      })
        .width('calc(100% - 24vp)')
        .position({ x: 12, y: this.safeTop - 1 })
      BarrageStreamView({
        controller: this.controller.stream,
        pusherState: this.pusherState,
        toolbarHeight: 68,
      })
      LiveBottomToolbarView({
        isCoGuestStageActive: this.controller.isCoGuestStageActive,
        hasCoGuestUnread: this.controller.hasCoGuestUnread,
        onCoHost: () => this.controller.showCoHost(),
        onFlipCamera: () => this.controller.onFlipCamera?.(),
        onShowBackgroundMusic: () => this.controller.isMusicPresented = true,
        onCoGuest: () => this.controller.showCoGuestSettings(),
        onMore: () => this.controller.isSettingsPresented = true,
      })
        .width('100%')
        .height(this.toolbarHeight())
        .position({ left: 0, bottom: 0 })
      LikeAnimationView({ controller: this.controller.likeAnimation })
        .hitTestBehavior(HitTestMode.None)
      GiftDisplayView({ controller: this.controller.giftDisplay })
        .hitTestBehavior(HitTestMode.None)
      PusherLivingSettingsView({
        isPresented: this.controller.isSettingsPresented,
        settings: this.controller.settings,
        settingsActionHandler: this.controller.settingsActionHandler,
        onDismiss: () => this.controller.isSettingsPresented = false,
        onToggleMute: () => this.controller.onToggleMute?.(),
        onPause: () => this.controller.onPause?.(),
        onShowBeauty: () => this.controller.onShowBeauty?.(),
        onShowComment: () => this.controller.isCommentComposerPresented = true,
      })
      BarrageInputView({
        isPresented: this.controller.isCommentComposerPresented,
        resetToken: this.controller.commentResetToken,
        stream: this.controller.stream,
        onDismiss: () => this.controller.isCommentComposerPresented = false,
      })
      PusherMusicView({
        isPresented: this.controller.isMusicPresented,
        liveID: this.controller.liveID,
        isActive: this.controller.isMusicActive,
        isSuspended: this.controller.isMusicSuspended,
        onDismiss: () => this.controller.isMusicPresented = false,
      })
      if (this.controller.isPaused) {
        PusherPauseOverlayView({ seconds: this.controller.pausedSeconds, onResume: () => this.controller.onResume?.() })
      }
      PusherAudienceListView({
        isPresented: this.controller.isAudienceListPresented,
        audience: this.controller.audienceUsers,
        onDismiss: () => this.controller.isAudienceListPresented = false,
        onRefresh: () => this.controller.refreshAudience(),
        onSelectAudience: (user: User) => {
          if (!this.controller.audienceState.users.some((current: User) => current.userID === user.userID)) {
            return
          }
          this.controller.selectedAudienceUserID = user.userID
          this.controller.isAudienceManagePresented = true
          this.controller.audienceSDKStore?.refreshFollowStatus(user.userID)
        },
      })
      PusherAudienceManageView({
        isPresented: this.controller.isAudienceManagePresented,
        state: this.controller.audienceState,
        selectedUserID: this.controller.selectedAudienceUserID,
        completedAction: this.controller.completedAudienceAction,
        onDismiss: () => this.controller.isAudienceManagePresented = false,
        onToggleFollow: (userID: string) => this.controller.audienceSDKStore?.toggleFollow(userID),
        onToggleMessagePermission: (userID: string) => this.controller.audienceSDKStore?.toggleMessagePermission(
          userID),
        onRemoveFromRoom: (userID: string) => this.controller.audienceSDKStore?.removeFromRoom(userID),
      })
      PusherEndConfirmationView({
        isPresented: this.controller.isEndConfirmationPresented,
        viewerCount: this.controller.audienceCount,
        onDismiss: () => this.controller.isEndConfirmationPresented = false,
        onConfirmEnd: () => this.controller.onEnd?.(),
      })
      PusherCoHostActionsView({
        isPresented: this.controller.coHostPanel === 'actions', state: this.controller.coHostState,
        onDismiss: () => this.controller.dismissCoHostPanel(),
        onInviteMore: () => this.controller.showCoHostPanel('adding'),
        onEnd: () => this.controller.coHostStore?.exitConnection()
      })
      PusherCoHostCandidateListView({
        isPresented: this.controller.coHostPanel === 'candidates' || this.controller.coHostPanel === 'adding',
        isAdding: this.controller.coHostCandidatesAdding, active: this.controller.isCoHostActive,
        state: this.controller.coHostState, hostAvatar: this.controller.hostAvatarURL,
        onDismiss: () => this.controller.dismissCoHostPanel(),
        onBack: () => this.controller.showCoHostPanel('actions'),
        onRefresh: () => this.controller.coHostStore?.refresh(),
        onLoadMore: () => this.controller.coHostStore?.loadMore(),
        onInvite: (id: string) => this.controller.coHostStore?.invite(id),
        onCancel: (id: string) => this.controller.coHostStore?.cancelInvitation(id)
      })
      PusherCoHostIncomingInviteView({
        isPresented: this.controller.coHostPanel === 'incoming', state: this.controller.coHostState,
        onAccept: () => this.controller.coHostStore?.acceptInvitation(),
        onReject: () => this.controller.coHostStore?.rejectInvitation()
      })
      PusherCoGuestSettingsView({
        isPresented: this.controller.isCoGuestSettingsPresented,
        state: this.controller.coGuestState,
        actionHandler: this.controller.coGuestActionHandler,
        onDismiss: () => this.controller.isCoGuestSettingsPresented = false,
      })
      PusherLiveStatusView({
        isPresented: this.controller.isLiveStatusPresented,
        liveID: this.controller.liveID,
        elapsedSeconds: this.controller.elapsedSeconds,
        onlineCount: this.controller.audienceCount,
        likeState: this.controller.likeState,
        devicePresentation: this.controller.devicePresentation,
        onDismiss: () => this.controller.isLiveStatusPresented = false,
        onSetCaptureVolume: (volume: number) => this.controller.settingsActionHandler?.setCaptureVolume(volume),
      })
      PusherCoGuestAudienceManageView({
        isPresented: this.controller.isCoGuestAudienceManagePresented,
        state: this.controller.coGuestState,
        selectedUserID: this.controller.selectedCoGuestUserID,
        actionHandler: this.controller.coGuestActionHandler,
        onDismiss: () => this.controller.isCoGuestAudienceManagePresented = false,
      })
    }
      .width('100%')
      .height('100%')
      .onAreaChange((_: Area, area: Area) => {
        this.controller.updateInteractionBounds(area)
      })
      .gesture(TapGesture().onAction((event: GestureEvent) => {
        const finger = event.fingerList[0]
        this.controller.handleStageTap(finger.globalX, finger.globalY, finger.localX, finger.localY)
      }), GestureMask.Normal)
  }
}
