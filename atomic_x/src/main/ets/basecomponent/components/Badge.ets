import { ThemeState } from '../theme/ThemeState'
export enum BadgeType {
  Text = 'Text',
  Dot = 'Dot'
}
@Component
export struct BadgeControl {
  @Prop text?: string | Resource
  @Prop type: BadgeType = BadgeType.Text
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()

  build() {
    if (!this.text || this.type === BadgeType.Dot) {
      
      Row() {
      }
      .width(10)
      .height(10)
      .backgroundColor(this.themeState.colors.textColorError)
      .borderRadius(5)
    } else {
      
      Text(this.text)
        .height(18)
        .backgroundColor(this.themeState.colors.textColorError)
        .borderRadius(9)
        .padding({
          left: 5,
          right: 5
        })
        .fontColor(this.themeState.colors.textColorButton)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .fontSize(12)
        .constraintSize({
          minWidth: 18
        })
    }
  }
}
export default BadgeControl