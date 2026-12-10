import { ThemeState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index'
import { ChatMeetingCoordinator } from './ChatMeetingCoordinator'

const FLOATING_WIDTH: number = 64
const FLOATING_HEIGHT: number = 80
const FLOATING_MARGIN_RIGHT: number = 12
const FLOATING_MARGIN_TOP: number = 16
const FLOATING_MARGIN_BOTTOM: number = 24

@Component
export struct ChatMeetingFloatingView {
  @Prop availableWidth: number = 0
  @Prop availableHeight: number = 0
  @StorageLink('ChatMeetingFloatingSide') private side: number = 1
  @StorageLink('ChatMeetingFloatingRatio') private verticalRatio: number = 0.35
  @State private dragX: number = -1
  @State private dragY: number = -1
  private startX: number = 0
  private startY: number = 0
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()
  @StorageLink('ChatMeetingStartedAt') startedAt: number = 0
  @State private elapsed: string = '00:00'
  private timer?: number

  aboutToAppear(): void {
    this.refresh()
    this.timer = setInterval(() => this.refresh(), 1000)
  }

  aboutToDisappear(): void {
    if (this.timer !== undefined) {
      clearInterval(this.timer)
      this.timer = undefined
    }
  }

  private refresh(): void {
    const seconds = Math.max(0, Math.floor((Date.now() - this.startedAt) / 1000))
    const hours = Math.floor(seconds / 3600)
    const minutes = Math.floor((seconds % 3600) / 60)
    const rest = seconds % 60
    const two = (value: number): string => value < 10 ? `0${value}` : `${value}`
    if (hours > 0) {
      this.elapsed = `${hours}:${two(minutes)}:${two(rest)}`
      return
    }
    this.elapsed = `${two(minutes)}:${two(rest)}`
  }

  private fontSize(): number {
    return this.elapsed.length >= 8 ? 10 : (this.elapsed.length >= 6 ? 11 : 12)
  }

  private maxX(): number {
    return Math.max(FLOATING_MARGIN_RIGHT, this.availableWidth - FLOATING_WIDTH - FLOATING_MARGIN_RIGHT)
  }

  private maxY(): number {
    return Math.max(FLOATING_MARGIN_TOP, this.availableHeight - FLOATING_HEIGHT - FLOATING_MARGIN_BOTTOM)
  }

  private x(): number {
    return this.dragX >= 0 ? this.dragX : (this.side === 0 ? FLOATING_MARGIN_RIGHT : this.maxX())
  }

  private y(): number {
    return this.dragY >= 0 ? this.dragY :
      FLOATING_MARGIN_TOP + (this.maxY() - FLOATING_MARGIN_TOP) * this.verticalRatio
  }

  build() {
    Column({ space: 6 }) {
      Image($rawfile('meeting_camera.svg'))
        .width(24)
        .height(16)
        .fillColor(this.themeState.currentPrimaryColor ?? this.themeState.colors.buttonColorPrimaryDefault)
      Text(this.elapsed)
        .fontSize(this.fontSize())
        .fontColor(this.themeState.currentPrimaryColor ?? this.themeState.colors.buttonColorPrimaryDefault)
        .maxLines(1)
    }
    .width(FLOATING_WIDTH)
    .height(FLOATING_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .borderRadius(12)
    .borderWidth(1)
    .borderColor(this.themeState.colors.strokeColorPrimary)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .shadow({ radius: 12, color: '#33000000', offsetY: 2 })
    .position({ x: this.x(), y: this.y() })
    .accessibilityText($r('app.string.demo_meeting_return_meeting'))
    .priorityGesture(PanGesture()
        .onActionStart(() => { this.startX = this.x(); this.startY = this.y() })
        .onActionUpdate((event: GestureEvent) => {
          this.dragX = Math.min(this.maxX(), Math.max(FLOATING_MARGIN_RIGHT, this.startX + event.offsetX))
          this.dragY = Math.min(this.maxY(), Math.max(FLOATING_MARGIN_TOP, this.startY + event.offsetY))
        })
        .onActionEnd(() => {
          if (this.dragX < 0 || this.dragY < 0) {
            return
          }
          this.getUIContext().animateTo({ duration: 200 }, () => {
            this.side = this.dragX + FLOATING_WIDTH / 2 < this.availableWidth / 2 ? 0 : 1
            this.verticalRatio = (this.dragY - FLOATING_MARGIN_TOP) / Math.max(1, this.maxY() - FLOATING_MARGIN_TOP)
            this.dragX = -1
            this.dragY = -1
          })
        })
        .onActionCancel(() => { this.dragX = -1; this.dragY = -1 })
    )
    .onClick(() => ChatMeetingCoordinator.restore())
  }
}
