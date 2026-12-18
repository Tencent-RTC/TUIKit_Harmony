import { common } from '@kit.AbilityKit'
import { i18n } from '@kit.LocalizationKit'
import {
  AITranscriberStore,
  CreateRoomOptions,
  EventEmitter,
  LoginEvent,
  LoginStatus,
  LoginStore,
  RoomStore,
  UserProfile,
} from '@tencentcloud/atomicxcore'
import {
  RoomKitContact,
  RoomKitCreateOptions,
  RoomKitCredentials,
  RoomKitEvent,
  RoomKitEventOnRoomExited,
  RoomKitExitedPayload,
  RoomKitExitReason,
  RoomKitInterceptorAction,
  RoomKitInterceptorHandler,
  RoomKitJoinOptions,
  RoomKitScheduleOptions,
  RoomKitShareLinkBuilder,
  RoomKitShareLinkUrl,
  RoomKitTheme,
  RoomKitUIConfig,
} from '../RoomKitManager'
import { RoomKitNavigator } from './RoomKitNavigator'
import { RoomTheme, RoomThemeMode } from '../../base/theme/RoomTheme'
import { RoomBehavior, RoomConnectConfig } from '../../inroom/views/MeetingView'

export class RoomKitManagerImpl {
  static instance: RoomKitManagerImpl | undefined = undefined

  contactList: RoomKitContact[] | undefined = undefined
  roomEventPublisher: EventEmitter<RoomKitEvent> = new EventEmitter<RoomKitEvent>()
  private context: common.Context
  private credentials: RoomKitCredentials
  private interceptors: Map<RoomKitInterceptorAction, RoomKitInterceptorHandler> =
    new Map<RoomKitInterceptorAction, RoomKitInterceptorHandler>()
  private uiConfig: RoomKitUIConfig | undefined = undefined
  private closeMeeting: (() => void) | undefined = undefined
  private currentRoomID: string = ''
  private isSelfInfoUpdated: boolean = false
  private unsubscribeLoginEvents: (() => void) | undefined = undefined

  private constructor(context: common.Context, credentials: RoomKitCredentials) {
    this.context = context
    this.credentials = credentials
    this.unsubscribeLoginEvents = LoginStore.shared().loginEventEmitter.subscribe(this, (event: LoginEvent) => {
      this.handleLoginEvent(event)
    })
  }

  static getInstance(context: common.Context, credentials: RoomKitCredentials): RoomKitManagerImpl {
    if (!RoomKitManagerImpl.instance) {
      RoomKitManagerImpl.instance = new RoomKitManagerImpl(context, credentials)
    }
    return RoomKitManagerImpl.instance
  }

  static destroyInstance(): void {
    RoomKitManagerImpl.instance?.release()
    RoomKitManagerImpl.instance = undefined
  }

  async createAndJoin(roomID: string, options: RoomKitCreateOptions): Promise<void> {
    await this.login()
    this.closeMeetingPage()
    const createOptions = new CreateRoomOptions(
      options.roomName ?? roomID,
      options.password ?? '',
      options.isAllMicrophoneDisabled ?? false,
      options.isAllCameraDisabled ?? false,
      options.isAllScreenShareDisabled ?? false,
      options.isAllMessageDisabled ?? false,
    )
    RoomKitNavigator.pushMeeting(roomID, RoomBehavior.createAndJoinRoom(createOptions),
      new RoomConnectConfig(options.autoOpenMicrophone ?? false, options.autoOpenCamera ?? false, false))
  }

  async join(roomID: string, options: RoomKitJoinOptions): Promise<void> {
    await this.login()
    this.closeMeetingPage()
    RoomKitNavigator.pushMeeting(roomID, RoomBehavior.join,
      new RoomConnectConfig(options.autoOpenMicrophone ?? false, options.autoOpenCamera ?? false, false,
        options.password ?? ''))
  }

  async schedule(roomID: string, options: RoomKitScheduleOptions): Promise<void> {
    await this.login()
    RoomKitNavigator.pushSchedule(roomID, options.defaultRoomName ?? '', false)
  }

  async leave(): Promise<void> {
    await this.exitRoom(RoomKitExitReason.roomLeave, () => RoomStore.shared().leaveRoom())
  }

  async end(): Promise<void> {
    await this.exitRoom(RoomKitExitReason.roomDismiss, () => RoomStore.shared().endRoom())
  }

  setUIConfig(options: RoomKitUIConfig): void {
    this.uiConfig = options
    if (options.theme !== undefined) {
      RoomTheme.setMode(this.toThemeMode(options.theme))
    }
    if (options.language !== undefined) {
      try {
        i18n.System.setAppPreferredLanguage(options.language)
      } catch (error) {
      }
    }
  }

  setContactList(contactList: RoomKitContact[]): void {
    this.contactList = contactList
  }

  onWill(action: RoomKitInterceptorAction, handler: RoomKitInterceptorHandler): () => void {
    this.interceptors.set(action, handler)
    return () => {
      if (this.interceptors.get(action) === handler) {
        this.interceptors.delete(action)
      }
    }
  }

  async isIntercepted(action: RoomKitInterceptorAction): Promise<boolean> {
    const handler = this.interceptors.get(action)
    if (handler === undefined) {
      return false
    }
    return !(await handler())
  }

  attachMeeting(roomID: string, close: () => void): void {
    this.currentRoomID = roomID
    this.closeMeeting = close
  }

  detachMeeting(roomID: string): void {
    if (this.currentRoomID !== roomID) {
      return
    }
    this.currentRoomID = ''
    this.closeMeeting = undefined
  }

  onMeetingExited(roomID: string, reason: RoomKitExitReason): void {
    this.roomEventPublisher.emit(new RoomKitEventOnRoomExited(new RoomKitExitedPayload(roomID, reason)))
  }

  shareLinkFor(roomID: string): string | undefined {
    const shareLink = this.uiConfig?.shareLink
    if (shareLink instanceof RoomKitShareLinkUrl) {
      return shareLink.value
    }
    if (shareLink instanceof RoomKitShareLinkBuilder) {
      return shareLink.build(roomID)
    }
    return undefined
  }

  private async login(): Promise<void> {
    const loginState = LoginStore.shared().state
    const isLoggedIn = loginState.loginStatus === LoginStatus.LOGINED &&
      loginState.loginUserInfo?.userID === this.credentials.userID
    if (!isLoggedIn) {
      await LoginStore.shared().login(this.credentials.sdkAppID, this.credentials.userID, this.credentials.userSig,
        this.context)
    }
    await this.updateSelfInfo()
  }

  private async updateSelfInfo(): Promise<void> {
    if (this.isSelfInfoUpdated) {
      return
    }
    if (this.credentials.userName === undefined && this.credentials.avatarUrl === undefined) {
      return
    }
    const selfInfo = LoginStore.shared().state.loginUserInfo
    if (selfInfo?.nickname === this.credentials.userName && selfInfo?.avatarURL === this.credentials.avatarUrl) {
      this.isSelfInfoUpdated = true
      return
    }
    const profile = new UserProfile()
    profile.userID = this.credentials.userID
    if (this.credentials.userName !== undefined) {
      profile.nickname = this.credentials.userName
    }
    if (this.credentials.avatarUrl !== undefined) {
      profile.avatarURL = this.credentials.avatarUrl
    }
    this.isSelfInfoUpdated = await LoginStore.shared().setSelfInfo(profile).then(() => true).catch(() => false)
  }

  private async exitRoom(reason: RoomKitExitReason, exit: () => Promise<void>): Promise<void> {
    if (this.currentRoomID.length === 0) {
      return
    }
    const roomID = this.currentRoomID
    AITranscriberStore.create(roomID).stopTranscription().catch(() => {})
    const isExited = await exit().then(() => true).catch(() => false)
    this.closeMeetingPage()
    if (isExited) {
      this.onMeetingExited(roomID, reason)
    }
  }

  private handleLoginEvent(event: LoginEvent): void {
    if (event === LoginEvent.KICKED_OFFLINE) {
      this.onLoginExit(RoomKitExitReason.kickedOffline)
    } else if (event === LoginEvent.LOGIN_EXPIRED) {
      this.onLoginExit(RoomKitExitReason.userSigExpired)
    }
  }

  private onLoginExit(reason: RoomKitExitReason): void {
    if (this.currentRoomID.length === 0) {
      return
    }
    const roomID = this.currentRoomID
    this.closeMeetingPage()
    this.onMeetingExited(roomID, reason)
  }

  private closeMeetingPage(): void {
    this.closeMeeting?.()
  }

  private toThemeMode(theme: RoomKitTheme): RoomThemeMode {
    switch (theme) {
      case RoomKitTheme.light:
        return RoomThemeMode.LIGHT
      case RoomKitTheme.dark:
        return RoomThemeMode.DARK
      default:
        return RoomThemeMode.SYSTEM
    }
  }

  private release(): void {
    this.unsubscribeLoginEvents?.()
    this.unsubscribeLoginEvents = undefined
    RoomStore.shared().leaveRoom().catch(() => {})
    LoginStore.shared().logout().catch(() => {})
    this.closeMeetingPage()
    this.closeMeeting = undefined
    this.currentRoomID = ''
    this.interceptors.clear()
    this.uiConfig = undefined
    this.contactList = undefined
    this.roomEventPublisher.clear()
  }
}
