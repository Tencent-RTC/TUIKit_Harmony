@Observed
export class CleanScreenAnimationState {
  isCleanMode: boolean = false
  progress: number = 0
  cleanAppearanceSuspended: boolean = false
  onSwipeRight: () => void = () => {}
  onSwipeLeft: () => void = () => {}

  get effectiveProgress(): number {
    return this.cleanAppearanceSuspended ? 0 : this.progress
  }

  setCleanAppearanceSuspended(suspended: boolean): void {
    this.cleanAppearanceSuspended = suspended
  }

  setCleanMode(clean: boolean, animated: boolean, uiContext?: UIContext): void {
    if (this.isCleanMode === clean) return
    this.isCleanMode = clean
    if (clean) {
      this.onSwipeRight()
    } else {
      this.onSwipeLeft()
    }
    const target = clean ? 1 : 0
    if (animated && uiContext !== undefined) {
      uiContext.animateTo({ duration: 300, curve: Curve.EaseOut }, () => this.progress = target)
    } else {
      this.progress = target
    }
  }
}

@Component
export struct SwipeCleanScreenView {
  @ObjectLink cleanScreen: CleanScreenAnimationState
  @Prop swipeEnabled: boolean = true
  @Prop swipeTravelDistance: number = 1
  @BuilderParam content: () => void = this.emptyContent

  private swipeConsumed: boolean = false

  @Builder
  emptyContent() {}

  private handleSwipeRight(): void {
    if (this.cleanScreen.isCleanMode) return
    this.cleanScreen.setCleanMode(true, true, this.getUIContext())
  }

  private handleSwipeLeft(): void {
    if (!this.cleanScreen.isCleanMode) return
    this.cleanScreen.setCleanMode(false, true, this.getUIContext())
  }

  build() {
    Stack() {
      this.content()
    }
    .width('100%')
    .height('100%')
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal })
        .onActionStart(() => {
          this.swipeConsumed = false
        })
        .onActionUpdate((event: GestureEvent) => {
          if (!this.swipeEnabled || this.swipeConsumed) {
            return
          }
          const threshold = Math.min(54, Math.max(this.swipeTravelDistance, 1) * 0.14)
          if (event.offsetX >= threshold) {
            this.swipeConsumed = true
            this.handleSwipeRight()
          } else if (event.offsetX <= -threshold) {
            this.swipeConsumed = true
            this.handleSwipeLeft()
          }
        })
        .onActionEnd(() => {
          this.swipeConsumed = false
        })
        .onActionCancel(() => {
          this.swipeConsumed = false
        }),
      this.cleanScreen.isCleanMode ? GestureMask.IgnoreInternal : GestureMask.Normal)
  }
}
