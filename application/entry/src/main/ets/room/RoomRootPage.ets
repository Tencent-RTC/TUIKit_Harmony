import { CreateRoomOptions } from '@tencentcloud/atomicxcore'
import {
  EnterRoomParams, MeetingView, RoomBehavior, RoomConnectConfig, RoomScheduleDetailPage, RoomSchedulePage,
  RoomSettingsPage,
} from 'tuiroomkit'
import { RoomHomePage } from './RoomHomePage'
import { RoomJoinPage } from './RoomJoinPage'
import { RoomPageTheme } from './RoomPageComponents'
import { RoomQuickStartPage } from './RoomQuickStartPage'

@Component
export struct RoomRootPage {
  @Prop active: boolean = true
  onFullscreen: (fullscreen: boolean) => void = () => {}
  onBackReady: (handler: (() => boolean) | undefined) => void = () => {}
  @State private quickActive: boolean = false
  @State private joinActive: boolean = false
  @State private settingsVisible: boolean = false
  @State private routeName: string = ''
  private stack: NavPathStack = new NavPathStack()

  aboutToAppear(): void {
    this.onBackReady(() => {
      if (this.settingsVisible) { this.settingsVisible = false; return true }
      if (this.stack.size() === 0) { return false }
      this.back()
      return true
    })
  }

  aboutToDisappear(): void {
    this.onBackReady(undefined)
    this.onFullscreen(false)
  }

  private isFullScreenPage(name: string): boolean {
    return name === 'meeting' || name === 'schedule' || name === 'detail'
  }

  private back(): void {
    const names: string[] = this.stack.getAllPathName()
    this.onFullscreen(this.isFullScreenPage(names.length >= 2 ? names[names.length - 2] : ''))
    this.stack.pop()
  }

  private open(name: string, param: Object = '', replace: boolean = false): void {
    if (this.isFullScreenPage(name)) { this.onFullscreen(true) }
    if (replace) {
      this.stack.replacePath({ name, param })
    } else {
      this.stack.pushPath({ name, param })
    }
  }

  private openMeeting(request: EnterRoomParams, replace: boolean = false): void {
    this.open('meeting', request, replace)
  }

  private closeMeeting(): void {
    this.stack.clear()
    this.quickActive = false
    this.joinActive = false
    this.routeName = ''
    this.onFullscreen(false)
  }

  @Builder
  destination(name: string, parameter: Object) {
    NavDestination() {
      if (name === 'quick') {
        RoomQuickStartPage({ active: this.active && this.quickActive, onBack: () => this.back(),
          onStart: (roomID: string, roomName: string, microphoneOn: boolean, cameraOn: boolean, speakerOn: boolean) => {
            this.openMeeting(new EnterRoomParams(roomID,
              RoomBehavior.createAndJoinRoom(new CreateRoomOptions(roomName)),
              new RoomConnectConfig(microphoneOn, cameraOn, speakerOn)))
          } })
      } else if (name === 'join') {
        RoomJoinPage({ active: this.active && this.joinActive, onBack: () => this.back(),
          onJoin: (roomID: string, microphoneOn: boolean, cameraOn: boolean, speakerOn: boolean) => {
            this.openMeeting(new EnterRoomParams(roomID, RoomBehavior.join,
              new RoomConnectConfig(microphoneOn, cameraOn, speakerOn)))
          } })
      } else if (name === 'schedule') {
        RoomSchedulePage({ active: this.active && this.routeName === 'schedule', roomID: parameter as string,
          onBack: () => this.back(),
          onCreated: (roomID: string) => this.open('detail', roomID, true),
          onUpdated: () => this.back(), onRemoved: () => this.back() })
      } else if (name === 'detail') {
        RoomScheduleDetailPage({ active: this.active && this.routeName === 'detail', roomID: parameter as string,
          onBack: () => this.back(), onEdit: (roomID: string) => this.open('schedule', roomID),
          onEnter: (roomID: string) => this.openMeeting(new EnterRoomParams(roomID, RoomBehavior.join,
            new RoomConnectConfig(true, false, true)), true), onCancelled: () => this.back() })
      } else {
        MeetingView({ roomID: (parameter as EnterRoomParams).roomID,
          behavior: (parameter as EnterRoomParams).behavior, config: (parameter as EnterRoomParams).config,
          onClose: () => this.closeMeeting() })
      }
    }
    .hideTitleBar(true)
    .backgroundColor(name === 'meeting' ? Color.Black : RoomPageTheme.canvas)
    .onShown(() => {
      this.routeName = name
      this.quickActive = name === 'quick'
      this.joinActive = name === 'join'
      this.onFullscreen(this.isFullScreenPage(name))
    })
    .onHidden(() => {
      if (this.routeName === name) { this.routeName = '' }
      if (name === 'quick') { this.quickActive = false }
      if (name === 'join') { this.joinActive = false }
    })
    .onBackPressed(() => { this.back(); return true })
  }

  @Builder
  private settingsPage() {
    RoomSettingsPage({ onBack: () => this.settingsVisible = false })
  }

  build() {
    Navigation(this.stack) {
      RoomHomePage({ active: this.active && this.routeName.length === 0,
        onQuickMeeting: () => this.open('quick'),
        onJoinMeeting: () => this.open('join'),
        onSchedule: () => this.open('schedule'),
        onOpenScheduleDetail: (roomID: string) => this.open('detail', roomID),
        onEnterScheduledRoom: (roomID: string) => this.openMeeting(new EnterRoomParams(roomID, RoomBehavior.join,
          new RoomConnectConfig(true, false, true))),
        onSettings: () => this.settingsVisible = true,
      })
    }
    .hideTitleBar(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .navDestination(this.destination)
    .width('100%')
    .height('100%')
    .backgroundColor(RoomPageTheme.canvas)
    .bindContentCover(this.settingsVisible, this.settingsPage(), {
      modalTransition: ModalTransition.DEFAULT,
      onDisappear: () => this.settingsVisible = false,
    })
  }
}
