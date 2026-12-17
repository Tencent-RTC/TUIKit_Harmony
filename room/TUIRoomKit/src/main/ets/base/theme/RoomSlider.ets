const THUMB_DIAMETER: number = 16
const THUMB_STROKE_WIDTH: number = 2
const THUMB_SHADOW_BLUR: number = 6
const THUMB_SHADOW_OFFSET_Y: number = 2
const TRACK_HEIGHT: number = 4
const DRAGGING_SCALE: number = 1.1
const DISABLED_OPACITY: number = 0.45

@Component
export struct RoomSlider {
  @Prop @Watch('updateFraction') value: number = 0
  @Prop min: number = 0
  @Prop max: number = 100
  @Prop isEnabled: boolean = true
  onChange?: (value: number) => void
  @State private fraction: number = 0
  @State private isDragging: boolean = false
  @State private sliderHeight: number = 0
  private trackWidth: number = 0

  aboutToAppear(): void {
    this.updateFraction()
  }

  private updateFraction(): void {
    const span = this.max - this.min
    const next = span > 0 ? (this.value - this.min) / span : 0
    this.fraction = Math.min(1, Math.max(0, next))
  }

  private updateValue(positionX: number): void {
    const travel = this.trackWidth - THUMB_DIAMETER
    if (travel <= 0) {
      return
    }
    const next = Math.min(1, Math.max(0, (positionX - THUMB_DIAMETER / 2) / travel))
    const level = Math.round(this.min + next * (this.max - this.min))
    if (level !== this.value) {
      this.onChange?.(level)
    }
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row() {
        Column()
          .height(TRACK_HEIGHT)
          .layoutWeight(this.fraction)
          .backgroundColor($r('app.color.roomkit_accent'))
        Column()
          .height(TRACK_HEIGHT)
          .layoutWeight(1 - this.fraction)
          .backgroundColor($r('app.color.roomkit_bg_surface_2'))
      }
      .width('100%')
      .height(TRACK_HEIGHT)
      .borderRadius(TRACK_HEIGHT / 2)
      .clip(true)
      .alignItems(VerticalAlign.Center)
      .position({ x: 0, y: (this.sliderHeight - TRACK_HEIGHT) / 2 })
      Stack()
        .width(THUMB_DIAMETER)
        .height(THUMB_DIAMETER)
        .borderRadius(THUMB_DIAMETER / 2)
        .border({ width: THUMB_STROKE_WIDTH, color: $r('app.color.roomkit_accent') })
        .backgroundColor($r('app.color.roomkit_bg_raised'))
        .shadow({
          radius: THUMB_SHADOW_BLUR,
          offsetY: THUMB_SHADOW_OFFSET_Y,
          color: $r('app.color.roomkit_slider_thumb_shadow'),
        })
        .scale({
          x: this.isDragging ? DRAGGING_SCALE : 1,
          y: this.isDragging ? DRAGGING_SCALE : 1,
        })
        .position({
          x: (this.trackWidth - THUMB_DIAMETER) * this.fraction,
          y: (this.sliderHeight - THUMB_DIAMETER) / 2,
        })
    }
    .width('100%')
    .height('100%')
    .padding(0)
    .opacity(this.isEnabled ? 1 : DISABLED_OPACITY)
    .enabled(this.isEnabled)
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      this.trackWidth = Number(newValue.width)
      this.sliderHeight = Number(newValue.height)
    })
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        PanGesture({ direction: PanDirection.Horizontal, distance: 0 })
          .onActionStart((event: GestureEvent) => {
            this.isDragging = true
            this.updateValue(event.fingerList[0].localX)
          })
          .onActionUpdate((event: GestureEvent) => this.updateValue(event.fingerList[0].localX))
          .onActionEnd(() => {
            this.isDragging = false
          })
          .onActionCancel(() => {
            this.isDragging = false
          }),
        TapGesture()
          .onAction((event: GestureEvent) => this.updateValue(event.fingerList[0].localX)),
      ),
    )
  }
}
