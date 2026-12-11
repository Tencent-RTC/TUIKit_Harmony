import { RoomTheme } from '../../../../base/theme/RoomTheme'

@Component
export struct RoomChatActionPopoverView {
  @StorageProp(RoomTheme.revisionKey) @Watch('applyTheme') private themeRevision: number = 0
  @StorageProp(RoomTheme.systemColorModeKey) @Watch('applyTheme') private systemColorMode: ColorMode = ColorMode.LIGHT
  @State private colorMode: ThemeColorMode = RoomTheme.colorMode
  @Prop isPresented: boolean = false
  onClose?: () => void
  @BuilderParam anchor: () => void
  @BuilderParam content: () => void

  private applyTheme(): void {
    this.colorMode = RoomTheme.resolveColorMode(this.systemColorMode, RoomTheme.colorMode)
  }

  @Builder
  private popupContent() {
    WithTheme({ colorMode: this.colorMode }) {
      Row() {
        this.content()
      }
      .padding(4)
      .backgroundColor($r('app.color.roomkit_bg_popover_solid'))
      .border({ width: 1, color: $r('app.color.roomkit_border_strong') })
      .borderRadius(14)
    }
  }

  build() {
    Column() {
      this.anchor()
    }
    .bindPopup(this.isPresented, {
      builder: this.popupContent,
      placement: Placement.Top,
      targetSpace: 8,
      arrowPointPosition: ArrowPointPosition.CENTER,
      mask: { color: Color.Transparent },
      popupColor: $r('app.color.roomkit_bg_popover_solid'),
      enableArrow: true,
      radius: 14,
      shadow: { radius: 12, color: $r('app.color.roomkit_shadow_lg'), offsetY: 8 },
      onStateChange: (event) => {
        if (!event.isVisible) {
          this.onClose?.()
        }
      },
    })
  }
}
