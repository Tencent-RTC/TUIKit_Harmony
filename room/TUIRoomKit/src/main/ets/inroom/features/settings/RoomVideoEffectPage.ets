import {
  BaseBeautyStore,
  DeviceStatus,
  FillMode,
  RoomParticipantController,
  RoomParticipantState,
  RoomParticipantStore,
  RoomParticipantView,
  VideoStreamType,
} from '@tencentcloud/atomicxcore'
import { RoomNavigationBar } from '../../../base/theme/RoomNavigationBar'
import { RoomSlider } from '../../../base/theme/RoomSlider'
import { RoomDataObserver } from '../../../base/util/RoomDataObserver'
import { RoomResources } from '../../../base/util/RoomResources'
import { RoomSafeArea } from '../../../base/util/RoomSafeArea'
import { RoomTheme } from '../../../base/theme/RoomTheme'

const MAX_SLIDER_LEVEL: number = 100
const MAX_SDK_LEVEL: number = 9
const DISABLED_OPACITY: number = 0.4
const RESET_BUTTON_SIZE: number = 32
const RESET_ICON_SIZE: number = 18

@Component
export struct RoomVideoEffectPage {
  @Prop roomID: string = ''
  onBack?: () => void
  @StorageProp(RoomTheme.revisionKey) @Watch('applyTheme') private themeRevision: number = 0
  @StorageProp(RoomTheme.systemColorModeKey) @Watch('applyTheme') private systemColorMode: ColorMode = ColorMode.LIGHT
  @State   private colorMode: ThemeColorMode = RoomTheme.colorMode
  @State private participantState?: RoomParticipantState = undefined
  @State private isBeautyEnabled: boolean = false
  @State private smoothLevel: number = 0
  @State private whiteningLevel: number = 0
  @State private ruddyLevel: number = 0
  @State private isPreviewVisible: boolean = false
  @State private previewController?: RoomParticipantController = undefined
  @State private isResetPressed: boolean = false
  private beautyStore: BaseBeautyStore = BaseBeautyStore.shared()
  private unobserveParticipants?: () => void
  private previewSyncTimer: number = -1
  private hasSyncedBeauty: boolean = false

  aboutToAppear(): void {
    RoomSafeArea.observe()
    this.setupBindings()
  }

  aboutToDisappear(): void {
    clearTimeout(this.previewSyncTimer)
    this.unobserveParticipants?.()
    this.releasePreview()
    RoomSafeArea.stopObserving()
  }

  private setupBindings(): void {
    const store = RoomParticipantStore.create(this.roomID)
    this.participantState = store.state
    this.unobserveParticipants = RoomDataObserver.observe(store.state.participantList, () => {
      this.updateLocalParticipant()
    })
    this.syncBeautyState()
    this.updateLocalParticipant()
  }

  private syncBeautyState(): void {
    if (this.hasSyncedBeauty) {
      return
    }
    this.hasSyncedBeauty = true
    const state = this.beautyStore.baseBeautyState
    this.isBeautyEnabled = state.smoothLevel > 0 || state.whitenessLevel > 0 || state.ruddyLevel > 0
    this.smoothLevel = this.toSliderLevel(state.smoothLevel)
    this.whiteningLevel = this.toSliderLevel(state.whitenessLevel)
    this.ruddyLevel = this.toSliderLevel(state.ruddyLevel)
  }

  private setBeautyEnabled(enabled: boolean): void {
    if (!this.hasSyncedBeauty || this.isBeautyEnabled === enabled) {
      return
    }
    this.isBeautyEnabled = enabled
    if (enabled) {
      this.beautyStore.setSmoothLevel(this.toSdkLevel(this.smoothLevel))
      this.beautyStore.setWhitenessLevel(this.toSdkLevel(this.whiteningLevel))
      this.beautyStore.setRuddyLevel(this.toSdkLevel(this.ruddyLevel))
    } else {
      this.beautyStore.reset()
    }
  }

  private resetBeauty(): void {
    if (!this.isBeautyEnabled) {
      return
    }
    this.smoothLevel = 0
    this.whiteningLevel = 0
    this.ruddyLevel = 0
    this.beautyStore.reset()
  }

  private setSmoothLevel(level: number): void {
    this.smoothLevel = level
    if (this.isBeautyEnabled) {
      this.beautyStore.setSmoothLevel(this.toSdkLevel(level))
    }
  }

  private setWhiteningLevel(level: number): void {
    this.whiteningLevel = level
    if (this.isBeautyEnabled) {
      this.beautyStore.setWhitenessLevel(this.toSdkLevel(level))
    }
  }

  private setRuddyLevel(level: number): void {
    this.ruddyLevel = level
    if (this.isBeautyEnabled) {
      this.beautyStore.setRuddyLevel(this.toSdkLevel(level))
    }
  }

  private updateLocalParticipant(): void {
    const participant = this.participantState?.localParticipant
    if (participant === undefined || participant.userID.length === 0) {
      return
    }
    const isActive = participant.cameraStatus === DeviceStatus.on
    if (isActive && this.previewController === undefined) {
      this.previewController = RoomParticipantController.create(VideoStreamType.camera, participant)
      this.previewController.setFillMode(FillMode.fill)
    }
    if (this.isPreviewVisible === isActive) {
      return
    }
    this.isPreviewVisible = isActive
    this.previewController?.setActive(isActive)
  }

  private applyTheme(): void {
    this.colorMode = RoomTheme.resolveColorMode(this.systemColorMode, RoomTheme.colorMode)
  }

  private schedulePreviewSync(): void {
    clearTimeout(this.previewSyncTimer)
    this.previewController?.setActive(false)
    this.previewSyncTimer = setTimeout(() => {
      if (this.isPreviewVisible) {
        this.previewController?.setActive(true)
      }
    }, 0)
  }

  private releasePreview(): void {
    clearTimeout(this.previewSyncTimer)
    this.previewController?.setActive(false)
    this.previewController = undefined
    this.isPreviewVisible = false
  }

  private toSdkLevel(level: number): number {
    return level / MAX_SLIDER_LEVEL * MAX_SDK_LEVEL
  }

  private toSliderLevel(level: number): number {
    return Math.round(level / MAX_SDK_LEVEL * MAX_SLIDER_LEVEL)
  }

  @Builder
  beautyToggle(isOn: boolean) {
    Toggle({ type: ToggleType.Switch, isOn: isOn })
      .width(40)
      .height(22)
      .selectedColor($r('app.color.roomkit_accent'))
      .onChange((value: boolean) => {
        this.setBeautyEnabled(value)
      })
  }

  build() {
    WithTheme({ colorMode: this.colorMode }) {
      Column() {
        RoomNavigationBar({
          title: RoomResources.string('roomkit_settings_video_effect_title'),
          onBack: () => this.onBack?.(),
        })
        Scroll() {
          Column() {
            Stack() {
              if (this.isPreviewVisible) {
                RoomParticipantView({ controller: this.previewController })
                  .width('100%')
                  .height('100%')
                  .onAppear(() => this.schedulePreviewSync())
              }
            }
            .width('100%')
            .aspectRatio(1)
            .backgroundColor($r('app.color.roomkit_bg_video_preview'))
            .borderRadius(12)
            .clip(true)
            Row({ space: 12 }) {
              Text(RoomResources.string('roomkit_beauty_title'))
                .fontSize(15)
                .fontColor($r('app.color.roomkit_fg_primary'))
              Blank()
              Stack() {
                Image(RoomResources.image('roomkit_icon_reset'))
                  .width(RESET_ICON_SIZE)
                  .height(RESET_ICON_SIZE)
              }
              .width(RESET_BUTTON_SIZE)
              .height(RESET_BUTTON_SIZE)
              .borderRadius(8)
              .backgroundColor(this.isResetPressed && this.isBeautyEnabled ?
                $r('app.color.roomkit_bg_press') : Color.Transparent)
              .opacity(this.isBeautyEnabled ? 1 : DISABLED_OPACITY)
              .enabled(this.isBeautyEnabled)
              .accessibilityText(RoomResources.string('roomkit_beauty_reset'))
              .onTouch((event: TouchEvent) => {
                this.isResetPressed = event.type === TouchType.Down
              })
              .onClick(() => this.resetBeauty())
              if (this.isBeautyEnabled) {
                this.beautyToggle(true)
              } else {
                this.beautyToggle(false)
              }
            }
            .width('100%')
            .height(44)
            .alignItems(VerticalAlign.Center)
            .margin({ top: 12 })
            RoomVideoEffectBeautyRow({
              name: RoomResources.string('roomkit_beauty_smooth'),
              level: this.smoothLevel,
              isEnabled: this.isBeautyEnabled,
              onLevelChange: (level: number) => this.setSmoothLevel(level),
            })
            RoomVideoEffectBeautyRow({
              name: RoomResources.string('roomkit_beauty_whitening'),
              level: this.whiteningLevel,
              isEnabled: this.isBeautyEnabled,
              onLevelChange: (level: number) => this.setWhiteningLevel(level),
            })
            RoomVideoEffectBeautyRow({
              name: RoomResources.string('roomkit_beauty_ruddy'),
              level: this.ruddyLevel,
              isEnabled: this.isBeautyEnabled,
              onLevelChange: (level: number) => this.setRuddyLevel(level),
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({
            left: 16,
            right: 16,
            top: 12,
            bottom: 12 + RoomSafeArea.bottomClearance(0),
          })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.roomkit_bg_canvas'))
    }
  }
}

@Component
struct RoomVideoEffectBeautyRow {
  @Prop name: string = ''
  @Prop level: number = 0
  @Prop isEnabled: boolean = true
  onLevelChange?: (level: number) => void

  build() {
    Row({ space: 12 }) {
      Text(this.name)
        .fontSize(13)
        .fontColor($r('app.color.roomkit_fg_secondary'))
        .constraintSize({ minWidth: 40 })
      RoomSlider({ value: this.level, isEnabled: this.isEnabled, onChange: this.onLevelChange })
        .layoutWeight(1)
        .height(44)
      Text(`${this.level}`)
        .fontSize(13)
        .fontColor($r('app.color.roomkit_fg_tertiary'))
        .textAlign(TextAlign.End)
        .constraintSize({ minWidth: 28 })
    }
    .width('100%')
    .height(44)
    .alignItems(VerticalAlign.Center)
    .opacity(this.isEnabled ? 1 : DISABLED_OPACITY)
  }
}
