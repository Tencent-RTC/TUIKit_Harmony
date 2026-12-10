import { ThemeState } from '../theme/ThemeState';
import { LanguageState } from '../language/LanguageState';

@Component
export struct BackButton {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  onBack?: () => void;
  leadingInset: number = 12;
  buttonHeight: number = 44;

  build() {
    Row() {
      Row() {
        Image($rawfile('basecomponent/common_back_icon.svg'))
          .scale({
            x: this.languageState.getLayoutDirection() === LayoutDirection.RTL ? -1 : 1,
            y: 1
          })
          .width(10)
          .height(19)
          .fillColor(this.themeState.colors.textColorPrimary)
      }
      .height(this.buttonHeight)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 4, right: 4 })
      .onClick(() => {
        this.onBack?.();
      })
    }
    .height(this.buttonHeight)
    .padding({ left: this.leadingInset })
    .alignItems(VerticalAlign.Center)
  }
}
