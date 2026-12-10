import { BackButton, ThemeState } from '../../basecomponent/Index';

@Component
export struct SearchInputBar {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Link text: string;
  placeholder: Resource = $r('app.string.search_search_placeholder');
  cancelText: Resource = $r('app.string.search_cancel');
  showBack: boolean = false;
  topInset: number = 0;
  onTextChange?: (value: string) => void;
  onSubmit?: () => void;
  onClear?: () => void;
  onBack?: () => void;
  onCancel?: () => void;

  build() {
    Row() {
      if (this.showBack) {
        BackButton({
          leadingInset: 0,
          buttonHeight: 44,
          onBack: () => {
            this.onBack?.();
          }
        })
      }

      Row() {
        Image($rawfile('search/search_icon.svg'))
          .width(18)
          .height(18)
          .fillColor(this.themeState.colors.textColorTertiary)
          .margin({ right: 6 })

        TextInput({
          placeholder: this.placeholder,
          text: $$this.text
        })
          .placeholderColor(this.themeState.colors.textColorTertiary)
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorPrimary)
          .caretColor(this.themeState.colors.buttonColorPrimaryDefault)
          .backgroundColor(Color.Transparent)
          .border({ width: 0 })
          .padding({ left: 0, right: 0 })
          .height(36)
          .layoutWeight(1)
          .onChange((value: string) => {
            this.onTextChange?.(value);
          })
          .onSubmit(() => {
            this.onSubmit?.();
          })

        Row() {
          Image($rawfile('search/contact_del.svg'))
            .width(16)
            .height(16)
            .fillColor(this.themeState.colors.textColorTertiary)
        }
        .width(24)
        .height(36)
        .justifyContent(FlexAlign.Center)
        .visibility(this.text.length > 0 ? Visibility.Visible : Visibility.Hidden)
        .onClick(() => {
          this.onClear?.();
        })
      }
      .backgroundColor(this.themeState.colors.buttonColorSecondaryDefault)
      .borderRadius(6)
      .padding({ left: 8, right: 8 })
      .height(36)
      .layoutWeight(1)

      Text(this.cancelText)
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorLink)
        .padding({ left: 8, right: 14 })
        .height(36)
        .onClick(() => {
          this.onCancel?.();
        })
    }
    .width('100%')
    .height(48)
    .padding({ left: 8 })
    .margin({ top: this.topInset, bottom: 8 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }
}
