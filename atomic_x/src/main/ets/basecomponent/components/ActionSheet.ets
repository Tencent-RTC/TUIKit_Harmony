import { ThemeState } from '../theme/ThemeState';
export interface ActionItem {
  text: string | Resource;
  isDestructive?: boolean; 
  isEnabled?: boolean; 
  value?: string | number | boolean | object; 
  isSelected?: boolean; 
}
@CustomDialog
export struct ActionSheet {
  
  private static readonly BUTTON_HEIGHT: number = 56;
  
  private static readonly BORDER_RADIUS: number = 12;
  
  private static readonly SPACING: number = 8;

  private static readonly HOME_INDICATOR: number = 34;
  
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  
  controller?: CustomDialogController;
  
  @Prop title?: string | Resource = '';
  
  @Prop options: ActionItem[] = [];
  
  @Prop showCancel: boolean = true;
  
  @Prop cancelText: string | Resource = '取消';
  // Callback function
  onActionSelected?: (item: ActionItem) => void;
  onDismiss?: () => void;

  build() {
    Column() {
      Column() {
        if (this.title && this.title.toString().length > 0) {
          Column() {
            Text(this.title)
              .fontSize(14)
              .lineHeight(20)
              .fontColor(this.themeState.colors.textColorSecondary)
              .textAlign(TextAlign.Center)
              .padding({ left: 16, right: 16, top: 16, bottom: 16 })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor(this.themeState.colors.bgColorDialog)
        }

        if (this.options.length > 0) {
          Scroll() {
          Column() {
            ForEach(this.options, (option: ActionItem, index: number) => {
              Column() {
                if (index > 0 || (this.title && this.title.toString().length > 0)) {
                  Divider()
                    .height(0.5)
                    .color(this.themeState.colors.strokeColorPrimary)
                    .width('100%')
                }
                this.ActionButton(option)
              }
              .width('100%')
            })
          }
          .width('100%')
          .backgroundColor(this.themeState.colors.bgColorDialog)
          }
          .scrollable(ScrollDirection.Vertical)
          .scrollBar(BarState.Auto)
          .constraintSize({ maxHeight: 420 })
          .width('100%')
        }
      }
      .width('100%')

      if (this.showCancel) {
        Button() {
          Text(this.cancelText)
            .fontSize(17)
            .fontColor(this.themeState.colors.textColorPrimary)
            .textAlign(TextAlign.Center)
        }
        .type(ButtonType.Normal)
        .backgroundColor(this.themeState.colors.bgColorDialog)
        .height(ActionSheet.BUTTON_HEIGHT)
        .width('100%')
        .borderRadius(0)
        .margin({ top: ActionSheet.SPACING })
        .onClick(() => this.handleCancel())
      }

      // Bottom safe area uses the same color as the sheet rows (01-05 #240:248 bgColorDialog).
      Column()
        .width('100%')
        .height(ActionSheet.HOME_INDICATOR)
        .backgroundColor(this.themeState.colors.bgColorDialog)
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorBottomBar)
    .borderRadius({ topLeft: ActionSheet.BORDER_RADIUS, topRight: ActionSheet.BORDER_RADIUS })
    .clip(true)
  }

  @Builder
  ActionButton(option: ActionItem) {
    Button() {
      Text(option.text)
        .fontSize(17)
        .fontColor(this.getTextColor(option))
        .textAlign(TextAlign.Center)
    }
    .type(ButtonType.Normal)
    .backgroundColor(Color.Transparent)
    .height(ActionSheet.BUTTON_HEIGHT)
    .width('100%')
    .borderRadius(0)
    .enabled(option.isEnabled !== false)
    .opacity(option.isEnabled === false ? 0.5 : 1.0)
    .onClick(() => this.handleAction(option))
  }

  private getTextColor(option: ActionItem): string {
    if (option.isEnabled === false) {
      return this.themeState.colors.textColorDisable;
    }
    if (option.isSelected === true) {
      return this.themeState.colors.buttonColorPrimaryDefault;
    }
    if (option.isDestructive === true) {
      return this.themeState.colors.textColorError;
    }
    return this.themeState.colors.textColorPrimary;
  }

  private handleAction(option: ActionItem) {
    if (option.isEnabled === false) {
      return;
    }

    

    // Close dialog
    this.controller?.close();

    
    if (this.onActionSelected) {
      this.onActionSelected(option);
    }
  }

  
  private handleCancel() {
    

    // Close dialog
    this.controller?.close();

    
    if (this.onDismiss) {
      this.onDismiss();
    }
  }
}
