import { ApplicationStateChangeCallback, common } from '@kit.AbilityKit'
import { util } from '@kit.ArkTS'
import { LiveInfo, LiveListStore, LoginStore } from '@tencentcloud/atomicxcore'
import { LiveKitErrorText, LiveScreenAwake, LiveKitLog, LiveTheme, LiveToast, LiveListView } from 'tuilivekit'

@Component
export struct PlayerViewController {
  liveID: string = ''
  autoEnterRoom: boolean = true
  onExit: () => void = () => {}
  onLoginRequired?: () => void
  @State private liveList: LiveInfo[] = []
  @State private isContentEnabled: boolean = false
  private readonly screenOwner: string = util.generateRandomUUID(true)
  private readonly store: LiveListStore = LiveListStore.shared()
  private isMounted: boolean = false
  private isAppActive: boolean = true
  private isLoading: boolean = false
  private hasFirstData: boolean = false
  private loadMorePending: boolean = false
  private requestID: number = 0
  private userID: string = ''
  private loginHandled: boolean = false
  private applicationCallback?: ApplicationStateChangeCallback
  private toast?: LiveToast

  aboutToAppear(): void {
    this.isMounted = true
    this.initializeContent()
    const callback: ApplicationStateChangeCallback = {
      onApplicationForeground: () => {
        this.getUIContext().runScopedTask(() => {
          this.isAppActive = true
          this.ensureLoggedIn()
          this.updateScreenAwake()
        })
      },
      onApplicationBackground: () => {
        this.isAppActive = false
        this.updateScreenAwake()
      },
    }
    this.applicationCallback = callback
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    context.getApplicationContext().on('applicationStateChange', callback)
    if (!this.ensureLoggedIn()) { return }
    if (this.liveID.length === 0) {
      this.isContentEnabled = false
      this.onExit()
      return
    }
    this.fetchData(true)
    this.updateScreenAwake()
  }

  aboutToDisappear(): void {
    this.isMounted = false
    this.requestID++
    this.loadMorePending = false
    this.updateScreenAwake()
    if (this.applicationCallback !== undefined) {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext
      context.getApplicationContext().off('applicationStateChange', this.applicationCallback)
      this.applicationCallback = undefined
    }
    this.toast?.dismiss()
    this.toast = undefined
  }

  private initializeContent(): void {
    this.requestID++
    this.isLoading = false
    this.hasFirstData = false
    this.loadMorePending = false
    this.loginHandled = false
    this.toast?.dismiss()
    this.toast = undefined
    this.liveList = []
    this.userID = LoginStore.shared().state.loginUserInfo?.userID ?? ''
    this.isContentEnabled = this.userID.length > 0 && this.liveID.length > 0
    if (this.isContentEnabled) this.mergeData(this.store.liveState.liveList.getAllData())
  }

  private ensureLoggedIn(): boolean {
    if (!this.isMounted || this.loginHandled) return false
    const userID = LoginStore.shared().state.loginUserInfo?.userID ?? ''
    if (userID.length > 0 && userID === this.userID) return true
    this.loginHandled = true
    this.isContentEnabled = false
    this.requestID++
    this.onExit()
    this.onLoginRequired?.()
    return false
  }

  private updateScreenAwake(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext
    LiveScreenAwake.setEnabled(this.screenOwner,
      this.isMounted && this.isAppActive && this.isContentEnabled, context)
  }

  private fetchData(refresh: boolean = false): void {
    if (!this.isContentEnabled || !this.ensureLoggedIn()) return
    if (this.isLoading) {
      if (!refresh) this.loadMorePending = true
      return
    }
    const firstPage = refresh || !this.hasFirstData
    const cursor = firstPage ? '' : this.store.liveState.liveListCursor
    if (!firstPage && cursor.length === 0) return
    const oldSize = this.liveList.length
    const request = ++this.requestID
    const uiContext = this.getUIContext()
    this.isLoading = true
    this.store.fetchLiveList(cursor, 6).then(() => {
      uiContext.runScopedTask(() => {
        if (!this.isMounted || request !== this.requestID) return
        this.isLoading = false
        if (!this.ensureLoggedIn()) return
        this.hasFirstData = true
        this.mergeData(this.store.liveState.liveList.getAllData())
        const nextCursor = this.store.liveState.liveListCursor
        const cursorAdvanced = nextCursor.length > 0 && nextCursor !== cursor
        const duplicatePage = !firstPage && this.liveList.length === oldSize
        if (cursorAdvanced && (this.loadMorePending || duplicatePage)) {
          this.loadMorePending = false
          this.fetchData()
        } else {
          this.loadMorePending = false
        }
      })
    }).catch((error: Error) => {
      uiContext.runScopedTask(() => {
        if (!this.isMounted || request !== this.requestID) return
        this.isLoading = false
        this.loadMorePending = false
        if (!this.ensureLoggedIn()) return
        LiveKitLog.error(`[PlayerViewController] fetchLiveList: ${LiveKitErrorText.message(error)}`)
        this.toast?.dismiss()
        this.toast = LiveToast.show(LiveKitErrorText.message(error))
      })
    })
  }

  private mergeData(list: LiveInfo[]): void {
    const merged = this.liveList.slice()
    list.forEach((info: LiveInfo) => {
      if (info.liveID.length === 0) return
      const index = merged.findIndex((item: LiveInfo) => item.liveID === info.liveID)
      if (index < 0) merged.push(info)
      else merged[index] = info
    })
    this.liveList = merged
  }

  build() {
    Stack() {
      if (this.isContentEnabled) {
        LiveListView({
          liveID: this.liveID,
          autoEnterRoom: this.autoEnterRoom,
          isPageActive: true,
          liveList: this.liveList,
          onLoadMore: () => this.fetchData(),
          onClose: () => this.onExit(),
        })
      }
    }.width('100%').height('100%').backgroundColor(LiveTheme.Color.canvasBackground)
  }
}
