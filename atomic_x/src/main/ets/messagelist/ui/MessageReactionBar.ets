import { MessageReaction, UserProfile } from '@tencentcloud/atomicxcore';
import { ThemeState } from '../../basecomponent/Index';
import { EmojiDataManager } from '../../emojipicker/data/EmojiData';

const MAX_DISPLAY_REACTIONS = 5;
const CHIP_MAX_WIDTH = 180;
const CHIP_TEXT_MAX_WIDTH = 120;
const MAX_REACTION_ROW_WIDTH = 220;
const CHIP_HORIZONTAL_SPACING = 6;
const REACTION_TOP_MARGIN = 4;
// 02-04 (WeCom style): every chip shares one look — bgColorTagMask, height 26, radius 6, pad 9, gap 6,
// 20 emoji, 1x12 strokeColorModule divider, 12 textColorSecondary label. No "reacted by me" highlight.
const CHIP_HEIGHT = 26;
const CHIP_CORNER_RADIUS = 6;
const CHIP_HORIZONTAL_PADDING = 9;
const CHIP_EMOJI_SIZE = 20;
const CHIP_DIVIDER_HEIGHT = 12;

@Component
export struct MessageReactionBar {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Prop reactionList: MessageReaction[] = [];
  @Prop isSentBySelf: boolean = false;
  @Prop isMediaBubble: boolean = false;
  onClickCallback?: () => void;

  build() {
    if (this.reactionList.length === 0) {
      Row()
        .width(0)
        .height(0)
    } else {
      Column({ space: 6 }) {
        ForEach(this.getReactionRows(), (row: MessageReaction[]) => {
          Row({ space: CHIP_HORIZONTAL_SPACING }) {
            ForEach(row, (reaction: MessageReaction) => {
              this.ReactionItem(reaction)
            }, (reaction: MessageReaction) => reaction.reactionID)
          }
          .width('auto')
          .justifyContent(this.isSentBySelf ? FlexAlign.End : FlexAlign.Start)
        }, (row: MessageReaction[], rowIndex: number) => `${rowIndex}`)
      }
      .width('auto')
      .alignItems(this.isSentBySelf ? HorizontalAlign.End : HorizontalAlign.Start)
      .alignSelf(this.isSentBySelf ? ItemAlign.End : ItemAlign.Start)
      .margin({ top: REACTION_TOP_MARGIN })
      .onClick(() => {
        if (this.onClickCallback) {
          this.onClickCallback();
        }
      })
    }
  }

  @Builder
  ReactionItem(reaction: MessageReaction) {
    Row() {
      if (this.getEmoji(reaction)) {
        Image(EmojiDataManager.getEmojiImageResource(this.getEmoji(reaction)!.imageFile))
          .width(CHIP_EMOJI_SIZE)
          .height(CHIP_EMOJI_SIZE)
          .objectFit(ImageFit.Contain)
      }

      if (this.getEmoji(reaction) && this.getReactionLabel(reaction).length > 0) {
        Row()
          .width(1)
          .height(CHIP_DIVIDER_HEIGHT)
          .backgroundColor(this.themeState.colors.strokeColorModule)
          .margin({ left: CHIP_HORIZONTAL_SPACING, right: CHIP_HORIZONTAL_SPACING })
      }

      if (this.getReactionLabel(reaction).length > 0) {
        Text(this.getReactionLabel(reaction))
          .fontSize(this.themeState.fonts.fontCaption.size)
          .fontWeight(this.themeState.fonts.fontCaption.weight)
          .fontColor(this.themeState.colors.textColorSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: CHIP_TEXT_MAX_WIDTH })
      }
    }
    .alignItems(VerticalAlign.Center)
    .constraintSize({ maxWidth: CHIP_MAX_WIDTH })
    .height(CHIP_HEIGHT)
    .padding({ left: CHIP_HORIZONTAL_PADDING, right: CHIP_HORIZONTAL_PADDING })
    .backgroundColor(this.themeState.colors.bgColorTagMask)
    .borderRadius(CHIP_CORNER_RADIUS)
  }

  private getDisplayReactions(): MessageReaction[] {
    return this.reactionList.slice(0, MAX_DISPLAY_REACTIONS);
  }

  private getReactionRows(): MessageReaction[][] {
    const rows: MessageReaction[][] = [];
    let currentRow: MessageReaction[] = [];
    let currentRowWidth = 0;

    this.getDisplayReactions().forEach((reaction: MessageReaction) => {
      const itemWidth = this.getReactionItemWidth(reaction);
      const nextRowWidth = currentRow.length === 0 ? itemWidth :
        currentRowWidth + CHIP_HORIZONTAL_SPACING + itemWidth;
      if (currentRow.length > 0 && nextRowWidth > MAX_REACTION_ROW_WIDTH) {
        rows.push(currentRow);
        currentRow = [];
        currentRowWidth = 0;
      }

      currentRow.push(reaction);
      currentRowWidth = currentRow.length === 1 ? itemWidth :
        currentRowWidth + CHIP_HORIZONTAL_SPACING + itemWidth;
    });

    if (currentRow.length > 0) {
      rows.push(currentRow);
    }
    return rows;
  }

  private getReactionItemWidth(reaction: MessageReaction): number {
    const label = this.getReactionLabel(reaction);
    const dividerWidth = this.getEmoji(reaction) && label.length > 0 ? 1 + CHIP_HORIZONTAL_SPACING * 2 : 0;
    const measuredTextWidth = this.measureLabelWidth(label);
    const measuredWidth = CHIP_EMOJI_SIZE + dividerWidth + measuredTextWidth + CHIP_HORIZONTAL_PADDING * 2;
    return Math.min(CHIP_MAX_WIDTH, measuredWidth);
  }

  private measureLabelWidth(label: string): number {
    let width = 0;
    for (let index = 0; index < label.length; index++) {
      const code = label.charCodeAt(index);
      width += code >= 0x3000 ? 12 : (code === 0x20 ? 4 : 6);
    }
    return Math.min(CHIP_TEXT_MAX_WIDTH, width);
  }

  private getEmoji(reaction: MessageReaction) {
    return EmojiDataManager.getEmojiByName(reaction.reactionID);
  }

  private getReactionLabel(reaction: MessageReaction): string {
    const count = Math.max(0, Math.floor(reaction.totalUserCount ?? 0));
    if (count <= 0) {
      return '';
    }

    const firstUser: UserProfile | undefined = reaction.partialUserList?.[0];
    const displayName = firstUser?.nickname?.trim() || firstUser?.userID?.trim();
    if (!displayName) {
      return count.toString();
    }
    return count === 1 ? displayName : `${displayName}等${count}人`;
  }
}