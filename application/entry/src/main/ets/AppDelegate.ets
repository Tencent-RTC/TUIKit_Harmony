import { Configuration, ConfigurationConstant, UIAbility } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'
import { MMKV } from '@tencent/mmkv'
import { ContextProvider } from '@tencentcloud/atomicx'

export default class AppDelegate extends UIAbility {
  private mainWindow?: window.Window
  private lightContent: boolean = false
  private onStyle: (light: boolean) => void = (light: boolean) => {
    this.lightContent = light
    this.applyWindowStyle()
  }
  private onAvoidChange: () => void = () => this.publishInsets()
  private onSizeChange: () => void = () => {
    this.publishInsets()
    this.scheduleWindowStyleRestore()
  }
  private styleRestoreTimer?: number
  private scheduleWindowStyleRestore(): void {
    this.applyWindowStyle()
    if (this.styleRestoreTimer !== undefined) { clearTimeout(this.styleRestoreTimer) }
    this.styleRestoreTimer = setTimeout(() => {
      this.styleRestoreTimer = undefined
      this.applyWindowStyle()
    }, 400)
  }
  private onKeyboard: (height: number) => void = (height: number) => {
    AppStorage.setOrCreate('tuilivekit.keyboard.height', px2vp(height))
  }
  private updateColorMode(config: Configuration): void {
    AppStorage.setOrCreate('app.uikit.darkMode',
      config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK)
    AppStorage.setOrCreate('colorMode', config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ?
      ColorMode.DARK : ColorMode.LIGHT)
  }

  onCreate(): void {
    this.updateColorMode(this.context.config)
    this.context.eventHub.on('app.uikit.lightContent', this.onStyle)
    MMKV.initialize(this.context.getApplicationContext())
    ContextProvider.init(this.context)
  }

  onDestroy(): void {
    this.context.eventHub.off('app.uikit.lightContent', this.onStyle)
    ContextProvider.clear()
  }

  onConfigurationUpdate(config: Configuration): void {
    ContextProvider.onConfigurationUpdate(config)
    this.updateColorMode(config)
    this.scheduleWindowStyleRestore()
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    this.mainWindow = stage.getMainWindowSync()
    this.mainWindow.setWindowLayoutFullScreen(true)
    AppStorage.setOrCreate('tuilivekit.safeArea.hostManaged', true)
    this.applyWindowStyle()
    this.publishInsets()
    this.mainWindow.on('avoidAreaChange', this.onAvoidChange)
    this.mainWindow.on('windowSizeChange', this.onSizeChange)
    this.mainWindow.on('keyboardHeightChange', this.onKeyboard)
    AppStorage.setOrCreate('app.active', true)
    stage.loadContent('AppCoordinator', () => this.onStyle(this.lightContent))
  }

  onForeground(): void { AppStorage.setOrCreate('app.active', true) }
  onBackground(): void { AppStorage.setOrCreate('app.active', false) }

  onWindowStageDestroy(): void {
    if (this.styleRestoreTimer !== undefined) { clearTimeout(this.styleRestoreTimer) }
    this.styleRestoreTimer = undefined
    this.mainWindow?.off('avoidAreaChange', this.onAvoidChange)
    this.mainWindow?.off('windowSizeChange', this.onSizeChange)
    this.mainWindow?.off('keyboardHeightChange', this.onKeyboard)
    this.mainWindow = undefined
  }

  private applyWindowStyle(): void {
    this.mainWindow?.setWindowSystemBarProperties({ statusBarColor: '#00000000',
      navigationBarColor: '#00000000', statusBarContentColor: this.lightContent ? '#FFFFFF' : '#171822',
      navigationBarContentColor: this.lightContent ? '#FFFFFF' : '#171822' }).catch(() => {})
  }

  private publishInsets(): void {
    if (this.mainWindow === undefined) { return }
    AppStorage.setOrCreate('app.windowHeight', px2vp(this.mainWindow.getWindowProperties().windowRect.height))
    const system = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM)
    const navigation = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR)
    const bottom = Math.max(system.bottomRect.height, navigation.bottomRect.height)
    AppStorage.setOrCreate('tuilivekit.safeArea.top', px2vp(system.topRect.height))
    AppStorage.setOrCreate('tuilivekit.safeArea.bottom', px2vp(bottom))
    AppStorage.setOrCreate('topAvoidHeightPx', system.topRect.height)
    AppStorage.setOrCreate('bottomAvoidHeightPx', bottom)
  }
}
