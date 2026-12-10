import { ThemeState } from '../../basecomponent/Index';
import { EmojiDataManager, EmojiItem } from '../../emojipicker/data/EmojiData';
import { RecentEmojiManager } from './ReactionEmojiPicker';

@CustomDialog
export struct ReactionEmojiPickerSheet {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  controller: CustomDialogController;
  onEmojiSelect?: (emoji: EmojiItem) => void;
  @State private allEmojis: EmojiItem[] = [];
  @State private recentEmojis: EmojiItem[] = [];

  aboutToAppear() {
    this.allEmojis = EmojiDataManager.getAllEmojis();
    const recent: EmojiItem[] = [];
    RecentEmojiManager.getInstance().getRecentEmojis().forEach((id: string) => {
      const emoji = EmojiDataManager.getEmojiById(id);
      if (emoji && recent.length < 7) {
        recent.push(emoji);
      }
    });
    this.recentEmojis = recent;
  }

  build() {
    Column() {
      // Drag indicator (handle bar)
      Row() {
        Row()
          .width(36)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.themeState.colors.strokeColorPrimary)
      }
      .width('100%')
      .height(28)
      .justifyContent(FlexAlign.Center)

      Scroll() {
        Column() {
          if (this.recentEmojis.length > 0) {
            Text($r('app.string.emoji_category_recent'))
              .fontSize(13)
              .fontColor(this.themeState.colors.textColorSecondary)
              .margin({ left: 4, bottom: 8 })
            this.EmojiGrid(this.recentEmojis)
          }
          Text($r('app.string.reaction_all_emojis'))
            .fontSize(13)
            .fontColor(this.themeState.colors.textColorSecondary)
            .margin({ left: 4, top: 16, bottom: 8 })
          this.EmojiGrid(this.allEmojis)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 16, right: 16, bottom: 24 })
      }
      .scrollBar(BarState.Off)
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('58%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .borderRadius({ topLeft: 12, topRight: 12 })
  }

  @Builder
  EmojiGrid(list: EmojiItem[]) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(list, (emoji: EmojiItem) => {
        this.EmojiGridItem(emoji)
      }, (emoji: EmojiItem, index: number) => `${emoji.id}_${index}`)
    }
    .width('100%')
  }

  @Builder
  EmojiGridItem(emoji: EmojiItem) {
    Row() {
      Image(EmojiDataManager.getEmojiImageResource(emoji.imageFile))
        .width(32)
        .height(32)
        .objectFit(ImageFit.Contain)
    }
    .width('14.28%')
    .height(48)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      console.log(`[ReactionEmoji] 👆 User clicked emoji in FullPage - ID: ${emoji.id}, Name: ${emoji.name}, Image: ${emoji.imageFile}`);
      // Add to recent emojis
      RecentEmojiManager.getInstance().addRecentEmoji(emoji.id);
      
      if (this.onEmojiSelect) {
        console.log(`[ReactionEmoji] 📤 Triggering onEmojiSelect callback from FullPage`);
        this.onEmojiSelect(emoji);
      }
      this.controller.close();
    })
  }
}
