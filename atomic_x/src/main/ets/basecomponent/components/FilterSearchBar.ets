import { ThemeState } from '../theme/ThemeState';

@Component
export struct FilterSearchBar {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Link text: string;
  placeholder: Resource = $r('app.string.search_placeholder');
  onTextChange?: (value: string) => void;
  @State private focused: boolean = false;
  private readonly inputId: string = `filter_search_bar_input_${Math.random()}`;

  build() {
    Row() {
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
          .id(this.inputId)
          .placeholderColor(this.themeState.colors.textColorTertiary)
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorPrimary)
          .caretColor(this.themeState.colors.buttonColorPrimaryDefault)
          .backgroundColor(Color.Transparent)
          .border({ width: 0 })
          .padding(0)
          .height(36)
          .width(this.focused || this.text.length > 0 ? '100%' : 36)
          .layoutWeight(this.focused || this.text.length > 0 ? 1 : 0)
          .onChange((value: string) => {
            this.onTextChange?.(value);
          })
          .onFocus(() => {
            this.focused = true;
          })
          .onBlur(() => {
            this.focused = false;
          })

        if (this.text.length > 0) {
          Text('×')
            .fontSize(14)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .width(16)
            .height(16)
            .borderRadius(8)
            .backgroundColor(this.themeState.colors.textColorTertiary)
            .onClick(() => {
              this.text = '';
              this.onTextChange?.('');
            })
        }
      }
      .width('100%')
      .height(36)
      .borderRadius(6)
      .backgroundColor(this.themeState.colors.bgColorInput)
      .padding({ left: 8, right: 8 })
      .justifyContent(this.focused || this.text.length > 0 ? FlexAlign.Start : FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        focusControl.requestFocus(this.inputId);
      })
    }
    .width('100%')
    .padding({ left: 8, right: 8, bottom: 8 })
    .backgroundColor(this.themeState.colors.bgColorTopBar)
  }
}
