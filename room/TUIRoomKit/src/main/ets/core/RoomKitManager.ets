import { common } from '@kit.AbilityKit'
import { EventEmitter } from '@tencentcloud/atomicxcore'
import { RoomKitManagerImpl } from './impl/RoomKitManagerImpl'

export interface RoomKitCredentials {
  sdkAppID: number
  userID: string
  userSig: string
  userName?: string
  avatarUrl?: string
}

export interface RoomKitCreateOptions {
  password?: string
  roomName?: string
  autoOpenMicrophone?: boolean
  autoOpenCamera?: boolean
  isAllMicrophoneDisabled?: boolean
  isAllCameraDisabled?: boolean
  isAllScreenShareDisabled?: boolean
  isAllMessageDisabled?: boolean
}

export interface RoomKitJoinOptions {
  password?: string
  autoOpenMicrophone?: boolean
  autoOpenCamera?: boolean
}

export interface RoomKitScheduleOptions {
  defaultRoomName?: string
}

export enum RoomKitExitReason {
  roomLeave = 'roomLeave',
  roomDismiss = 'roomDismiss',
  kickedOut = 'kickedOut',
  kickedOffline = 'kickedOffline',
  userSigExpired = 'userSigExpired',
}

export class RoomKitExitedPayload {
  roomID: string
  reason: RoomKitExitReason

  constructor(roomID: string, reason: RoomKitExitReason) {
    this.roomID = roomID
    this.reason = reason
  }
}

export abstract class RoomKitEvent {
}

export class RoomKitEventOnRoomExited extends RoomKitEvent {
  payload: RoomKitExitedPayload

  constructor(payload: RoomKitExitedPayload) {
    super()
    this.payload = payload
  }
}

export enum RoomKitInterceptorAction {
  startScreenShare = 'startScreenShare',
}

export type RoomKitInterceptorHandler = () => boolean | Promise<boolean>

export enum RoomKitTheme {
  auto = 'auto',
  light = 'light',
  dark = 'dark',
}

export interface RoomKitContact {
  userID: string
  userName?: string
  avatarUrl?: string
}

export class RoomKitShareLinkUrl {
  value: string

  constructor(value: string) {
    this.value = value
  }
}

export class RoomKitShareLinkBuilder {
  build: (roomID: string) => string

  constructor(build: (roomID: string) => string) {
    this.build = build
  }
}

export type RoomKitShareLink = RoomKitShareLinkUrl | RoomKitShareLinkBuilder

export enum RoomKitLanguage {
  zhCN = 'zh-CN',
  enUS = 'en-US',
}

export interface RoomKitUIConfig {
  theme?: RoomKitTheme
  language?: RoomKitLanguage
  shareLink?: RoomKitShareLink
}

export class RoomKitManager {
  roomEventPublisher: EventEmitter<RoomKitEvent>
  private impl: RoomKitManagerImpl

  private constructor(impl: RoomKitManagerImpl) {
    this.impl = impl
    this.roomEventPublisher = impl.roomEventPublisher
  }

  static getInstance(context: common.Context, credentials: RoomKitCredentials): RoomKitManager {
    return new RoomKitManager(RoomKitManagerImpl.getInstance(context, credentials))
  }

  static destroyInstance(): void {
    RoomKitManagerImpl.destroyInstance()
  }

  async createAndJoin(roomID: string, options: RoomKitCreateOptions): Promise<void> {
    await this.impl.createAndJoin(roomID, options)
  }

  async join(roomID: string, options: RoomKitJoinOptions): Promise<void> {
    await this.impl.join(roomID, options)
  }

  async schedule(roomID: string, options?: RoomKitScheduleOptions): Promise<void> {
    await this.impl.schedule(roomID, options ?? {})
  }

  async leave(): Promise<void> {
    await this.impl.leave()
  }

  async end(): Promise<void> {
    await this.impl.end()
  }

  setUIConfig(options: RoomKitUIConfig): void {
    this.impl.setUIConfig(options)
  }

  setContactList(contactList: RoomKitContact[]): void {
    this.impl.setContactList(contactList)
  }

  onWill(action: RoomKitInterceptorAction, handler: RoomKitInterceptorHandler): () => void {
    return this.impl.onWill(action, handler)
  }
}
