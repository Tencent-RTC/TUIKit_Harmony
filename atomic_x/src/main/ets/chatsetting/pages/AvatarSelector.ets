import { ThemeState, Toast, LanguageState } from '../../basecomponent/Index';
@Component
export struct AvatarSelector {
  
  private static readonly IMAGE_SIZE: number = 56;
  private static readonly IMAGE_SPACING: number = 8;
  private static readonly BORDER_RADIUS: number = 8;
  private static readonly SELECTED_BORDER_WIDTH: number = 2;
  private static readonly HEADER_HEIGHT: number = 56;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  
  title?: string | Resource = $r('app.string.chatsetting_select_avatar');
  urlList: string[] = [];
  onBack?: () => void;
  onConfirm?: (selectedUrl: string, selectedIndex: number) => void;

  @State selectedIndex: number = -1;

  build() {
    Column() {
      this.HeaderBuilder()

      if (this.urlList.length === 0) {
        this.EmptyStateBuilder()
      } else {
        this.ImageGridBuilder()
      }
    }
    .width('100%')
    .height(56 + 150 + 34)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .borderRadius({ topLeft: 12, topRight: 12 })
    .clip(true)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  HeaderBuilder() {
    Stack() {
      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Row() {
        Text($r('app.string.chatsetting_cancel_button'))
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .height(56)
          .onClick(() => {
            this.closeDialog();
          })

        Blank()

        Text($r('app.string.chatsetting_confirm'))
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeState.colors.buttonColorPrimaryDefault)
          .height(56)
          .onClick(() => {
            this.handleConfirm();
          })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(56)
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  EmptyStateBuilder() {
    Column() {
      Text($r('app.string.chatsetting_no_avatar_available'))
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ImageGridBuilder() {
    Scroll() {
      Grid() {
        ForEach(this.urlList, (url: string, index: number) => {
          GridItem() {
            this.ImageItemBuilder(url, index)
          }
        })
      }
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr')
      .rowsGap(14)
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  ImageItemBuilder(url: string, index: number) {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(url)
        .width(AvatarSelector.IMAGE_SIZE)
        .height(AvatarSelector.IMAGE_SIZE)
        .borderRadius(AvatarSelector.BORDER_RADIUS)
        .objectFit(ImageFit.Cover)

      if (this.selectedIndex === index) {
        Text('✓')
          .fontSize(12)
          .fontColor(Color.White)
          .fontWeight(FontWeight.Bold)
          .textAlign(TextAlign.Center)
          .width(20)
          .height(20)
          .borderRadius(10)
          .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
          .margin({ left: 40, top: 40 })
      }
    }
    .width(AvatarSelector.IMAGE_SIZE)
    .height(AvatarSelector.IMAGE_SIZE)
    .onClick(() => {
      this.selectedIndex = index;
    })
  }

  private closeDialog(): void {
    if (this.onBack) {
      this.onBack();
    }
  }

  private handleConfirm(): void {
    if (this.selectedIndex >= 0 && this.selectedIndex < this.urlList.length) {
      const selectedUrl = this.urlList[this.selectedIndex];
      if (this.onConfirm) {
        this.onConfirm(selectedUrl, this.selectedIndex);
      }
      this.closeDialog();
    } else {
      Toast.info($r('app.string.chatsetting_please_select_image_first'), this.getUIContext());
    }
  }
} 