import { LiveKitResources } from '../../../common/LiveKitResources'
import { BottomSheetView } from '../../../common/theme/BottomSheetView'
import { white } from '../../../common/theme/LiveTheme'
import { QualityController, QualityPanel } from './QualityPanel'

@Component
export struct MorePanel {
  @Prop @Watch('onPresentedChanged') isPresented: boolean = false
  @ObjectLink controller: QualityController
  onDismiss?: () => void
  onPresentationChanged?: (isPresented: boolean) => void
  @State private isQualityPanelPresented: boolean = false

  private onPresentedChanged(): void {
    if (this.isPresented) {
      this.controller.refresh()
    }
    this.notifyPresentation()
  }

  private notifyPresentation(): void {
    this.onPresentationChanged?.(this.isPresented || this.isQualityPanelPresented)
  }

  private openQualityPanel(): void {
    this.onDismiss?.()
    this.isQualityPanelPresented = true
    this.notifyPresentation()
  }

  @Builder
  moreItem(icon: string, title: string, accessibilityKey: string, action: () => void) {
    Column({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        Image(LiveKitResources.image(icon))
          .width(22)
          .height(22)
          .objectFit(ImageFit.Contain)
          .opacity(0.9)
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .backgroundColor(white(0.08))
      Text(title)
        .fontSize(11)
        .fontColor(white(0.75))
        .lineHeight(14)
        .maxLines(1)
        .textAlign(TextAlign.Center)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(64)
    .padding(4)
    .alignItems(HorizontalAlign.Center)
    .accessibilityText(LiveKitResources.localizedString(accessibilityKey))
    .onClick(action)
  }

  build() {
    Stack() {
      BottomSheetView({
        isPresented: this.isPresented,
        sheetHeight: 160,
        onDismiss: () => this.onDismiss?.(),
      }) {
        Row({ space: 16 }) {
          this.moreItem('livekit_ic_audience_cap_quality',
            LiveKitResources.localizedString('tuilivekit.player.more.resolution'),
            'tuilivekit.player.more.quality', () => this.openQualityPanel())
        }
        .margin({ top: 40, left: 16 })
        .alignItems(VerticalAlign.Top)
      }
      QualityPanel({
        isPresented: this.isQualityPanelPresented,
        controller: this.controller,
        onDismiss: () => {
          this.isQualityPanelPresented = false
          this.notifyPresentation()
        },
      })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}
