import { ThemeState } from '../../basecomponent/Index';
import { LengthMetrics } from '@kit.ArkUI';

@Component
export struct ListenPlaybackBar {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Prop isLoading: boolean = false;
  @Prop currentText: string = '';
  @State private expanded: boolean = true;
  onClose?: () => void;

  build() {
    Row() {
      Stack() {
        if (this.isLoading) {
          LoadingProgress()
            .width(20)
            .height(20)
            .color(this.themeState.colors.buttonColorPrimaryDefault)
        } else {
          Image($rawfile('messagelist/listen_playback_icon.svg'))
            .width(20)
            .height(20)
            .objectFit(ImageFit.Contain)
            .fillColor(this.themeState.colors.buttonColorPrimaryDefault)
        }
      }
      .width(20)
      .height(20)

      if (this.expanded) {
        Text(this.currentText)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(this.themeState.fonts.fontSummary.size)
          .fontColor(this.themeState.colors.textColorPrimary)
          .margin({ start: LengthMetrics.vp(10) })

        Image($rawfile('messagelist/listen_playback_close.svg'))
          .width(18)
          .height(18)
          .objectFit(ImageFit.Contain)
          .fillColor(this.themeState.colors.textColorTertiary)
          .margin({ start: LengthMetrics.vp(10) })
          .onClick(() => {
            this.onClose?.();
          })
      }
    }
    .constraintSize({ maxWidth: 351 })
    .height(48)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.themeState.colors.listColorDefault)
    .borderRadius(8)
    .shadow({
      radius: 12,
      color: this.themeState.colors.shadowColor,
      offsetX: 0,
      offsetY: 2
    })
    .onClick(() => {
      this.expanded = !this.expanded;
    })
  }
}