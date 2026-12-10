import { BackButton, ThemeState } from '../../basecomponent/Index';
import { display } from '@kit.ArkUI';

interface ChatBackgroundPreset {
  id: string;
  imageUri: string | null;
  thumbnailUri: string | null;
}

const BACKGROUND_URL_TEMPLATE: string =
  'https://im.sdk.qcloud.com/download/tuikit-resource/conversation-backgroundImage/backgroundImage_%s_full.png';
const THUMBNAIL_URL_TEMPLATE: string =
  'https://im.sdk.qcloud.com/download/tuikit-resource/conversation-backgroundImage/backgroundImage_%s.png';

function getChatBackgroundPresets(): ChatBackgroundPreset[] {
  const presets: ChatBackgroundPreset[] = [{ id: 'default', imageUri: null, thumbnailUri: null }];
  for (let index = 1; index <= 7; index++) {
    presets.push({
      id: `${index}`,
      imageUri: BACKGROUND_URL_TEMPLATE.replace('%s', `${index}`),
      thumbnailUri: THUMBNAIL_URL_TEMPLATE.replace('%s', `${index}`)
    });
  }
  return presets;
}

@CustomDialog
export struct ChatBackgroundPickerDialog {
  controller: CustomDialogController;
  selectedImageUri: string | null = null;
  onBackgroundSelected?: (imageUri: string | null) => void;

  build() {
    ChatBackgroundPicker({
      selectedImageUri: this.selectedImageUri,
      onBackgroundSelected: (imageUri: string | null) => {
        this.onBackgroundSelected?.(imageUri);
        this.controller.close();
      },
      onClose: () => {
        this.controller.close();
      }
    });
  }
}

@Component
export struct ChatBackgroundPicker {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  selectedImageUri: string | null = null;
  onBackgroundSelected?: (imageUri: string | null) => void;
  onClose?: () => void;
  private presets: ChatBackgroundPreset[] = getChatBackgroundPresets();
  @State private cardWidth: number = 107;
  @State private cardHeight: number = 180;

  aboutToAppear(): void {
    try {
      const screenWidth = px2vp(display.getDefaultDisplaySync().width);
      this.cardWidth = Math.floor((screenWidth - 60) / 3);
      this.cardHeight = Math.floor(this.cardWidth * 180 / 107);
    } catch (error) {
      this.cardWidth = 107;
      this.cardHeight = 180;
    }
  }

  build() {
    Column() {
      Stack() {
        Row() {
          BackButton({
            leadingInset: 12,
            buttonHeight: 44,
            onBack: () => {
              this.onClose?.();
            }
          })
        }
        .width('100%')
        .height(44)
        .justifyContent(FlexAlign.Start)

        Text($r('app.string.chatsetting_select_chat_background'))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeState.colors.textColorPrimary)
      }
      .width('100%')
      .height(44)
      .backgroundColor(this.themeState.colors.bgColorDefault)

      Scroll() {
        Column() {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.presets, (item: ChatBackgroundPreset) => {
              this.BackgroundItemBuilder(item)
            }, (item: ChatBackgroundPreset) => item.id)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 16, bottom: 0 })
          .backgroundColor(this.themeState.colors.bgColorOperate)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorDefault)
  }

  @Builder
  private BackgroundItemBuilder(item: ChatBackgroundPreset) {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (item.imageUri) {
          Image(item.thumbnailUri || item.imageUri)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
        }

        Row()
          .width('47%')
          .height(14)
          .borderRadius(3)
          .backgroundColor(this.themeState.colors.bgColorBubbleReciprocal)
          .position({ x: '10%', y: '12%' })

        Row()
          .width('37%')
          .height(14)
          .borderRadius(3)
          .backgroundColor(this.themeState.colors.bgColorBubbleOwn)
          .position({ x: '52%', y: '25%' })

        if (this.isSelected(item)) {
          Text('✓')
            .fontSize(13)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .width(22)
            .height(22)
            .borderRadius(11)
            .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
            .position({ x: '71%', y: '83%' })
        }
      }
      .width(this.cardWidth)
      .height(this.cardHeight)
      .borderRadius(6)
      .clip(true)
      .backgroundColor(this.themeState.colors.bgColorDefault)
      .border({ width: 0.5, color: this.themeState.colors.strokeColorPrimary, radius: 6 })

      Text(item.imageUri ? $r('app.string.chatsetting_background_name', item.id) : $r('app.string.chatsetting_default_background'))
        .fontSize(12)
        .fontColor(this.themeState.colors.textColorSecondary)
        .margin({ top: 8 })
    }
    .width(this.cardWidth)
    .margin({ right: 12, bottom: 18 })
    .onClick(() => {
      this.onBackgroundSelected?.(item.imageUri);
    })
  }

  private isSelected(item: ChatBackgroundPreset): boolean {
    return item.imageUri === this.selectedImageUri || (!item.imageUri && !this.selectedImageUri);
  }
}
