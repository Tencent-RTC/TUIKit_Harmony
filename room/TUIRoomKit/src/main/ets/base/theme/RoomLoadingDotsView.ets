@Component
export struct RoomLoadingDotsView {
  @Prop dotColor: ResourceColor = $r('app.color.roomkit_fg_tertiary')
  @State private opacities: number[] = [0.28, 0.28, 0.28]
  private timer: number = -1
  private step: number = 0

  aboutToAppear(): void {
    this.timer = setInterval(() => {
      this.step++
      this.opacities = [0, 1, 2].map((index: number) => {
        const phase = (this.step + index * 2) % 14
        return 0.28 + Math.abs(phase - 7) / 7 * 0.72
      })
    }, 100)
  }

  aboutToDisappear(): void {
    clearInterval(this.timer)
  }

  build() {
    Row({ space: 3 }) {
      Column()
        .width(3)
        .height(3)
        .borderRadius(1.5)
        .backgroundColor(this.dotColor)
        .opacity(this.opacities[0])
      Column()
        .width(3)
        .height(3)
        .borderRadius(1.5)
        .backgroundColor(this.dotColor)
        .opacity(this.opacities[1])
      Column()
        .width(3)
        .height(3)
        .borderRadius(1.5)
        .backgroundColor(this.dotColor)
        .opacity(this.opacities[2])
    }
    .width(15)
    .height(12)
    .alignItems(VerticalAlign.Center)
  }
}
