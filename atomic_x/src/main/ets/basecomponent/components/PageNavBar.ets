import { ThemeState } from '../theme/ThemeState';
import { BackButton } from './BackButton';

@Component
export struct PageNavBar {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  title: string | Resource = '';
  onBack?: () => void;
  navBackground?: ResourceColor;
  rightText?: string | Resource;
  onRightClick?: () => void;

  private statusBarOverlayId: number = -1;

  aboutToAppear(): void {
    if (typeof this.navBackground === 'string') {
      const color: string = this.navBackground;
      this.statusBarOverlayId = this.themeState.pushStatusBarOverlay(() => color);
    }
  }

  aboutToDisappear(): void {
    if (this.statusBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.statusBarOverlayId);
      this.statusBarOverlayId = -1;
    }
  }

  build() {
    Stack() {
      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '60%' })

      Row() {
        BackButton({
          leadingInset: 12,
          buttonHeight: 44,
          onBack: () => {
            this.onBack?.();
          }
        })
      }
      .width('100%')
      .height(44)
      .justifyContent(FlexAlign.Start)

      if (this.rightText) {
        Row() {
          Text(this.rightText)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeState.colors.buttonColorPrimaryDefault)
            .onClick(() => {
              this.onRightClick?.();
            })
        }
        .width('100%')
        .height(44)
        .padding({ right: 16 })
        .justifyContent(FlexAlign.End)
        .hitTestBehavior(HitTestMode.Transparent)
      }
    }
    .width('100%')
    .height(44)
    .backgroundColor(this.navBackground ?? this.themeState.colors.bgColorTopBar)
  }
}
