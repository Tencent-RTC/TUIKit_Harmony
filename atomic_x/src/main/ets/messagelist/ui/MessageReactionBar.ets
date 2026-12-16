import { LengthMetrics, MeasureUtils, UIContext } from '@kit.ArkUI';
import { MessageActionStore, MessageInfo, MessageReaction, UserProfile } from '@tencentcloud/atomicxcore';
import { ThemeState } from '../../basecomponent/Index';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { EmojiDataManager, EmojiItem } from '../../emojipicker/data/EmojiData';

const CHIP_HORIZONTAL_SPACING = 6;
const CHIP_VERTICAL_SPACING = 6;
const REACTION_TOP_MARGIN = 4;
const CHIP_CORNER_RADIUS = 6;
const CHIP_HORIZONTAL_PADDING = 9;
const CHIP_VERTICAL_PADDING = 5;
const CHIP_INNER_SPACING = 6;
const CHIP_EMOJI_SIZE = 20;
const CHIP_DIVIDER_WIDTH = 1;
const CHIP_DIVIDER_HEIGHT = 12;
const CHIP_EMOJI_BOX_WIDTH = CHIP_HORIZONTAL_PADDING + CHIP_EMOJI_SIZE + CHIP_INNER_SPACING;
const CHIP_HEADER_INSET_WIDTH = CHIP_EMOJI_SIZE + CHIP_INNER_SPACING + CHIP_DIVIDER_WIDTH + CHIP_INNER_SPACING;
const EMOJI_CLICK_THROTTLE_MS = 500;
const ERR_SVR_MSG_REACTION_COUNT_LIMIT = 23005;
const ERR_SVR_MSG_REACTION_USER_COUNT_LIMIT = 23006;
const NAME_SEPARATOR = ', ';
const WORD_JOINER = '\u2060';
const REACTION_USERS_PAGE_SIZE = 100;
const MAX_REACTION_USER_PAGES = 5;

export function resolveAddReactionFailureMessage(code: number): Resource {
  switch (code) {
    case ERR_SVR_MSG_REACTION_COUNT_LIMIT:
      return $r('app.string.messagelist_reaction_count_limit');
    case ERR_SVR_MSG_REACTION_USER_COUNT_LIMIT:
      return $r('app.string.messagelist_reaction_user_count_limit');
    default:
      return $r('app.string.messagelist_reaction_failed');
  }
}

interface ReactionRenderItem {
  reaction: MessageReaction;
  emoji?: EmojiItem;
  label: string;
  key: string;
  width: number;
  isMultiLine: boolean;
}

class ReactionUsersCache {
  private static instance?: ReactionUsersCache;
  private usersBySnapshotKey: Map<string, UserProfile[]> = new Map();
  private loadingSnapshotKeys: Set<string> = new Set();
  private listenersByMsgID: Map<string, Set<() => void>> = new Map();

  static getInstance(): ReactionUsersCache {
    if (!ReactionUsersCache.instance) {
      ReactionUsersCache.instance = new ReactionUsersCache();
    }
    return ReactionUsersCache.instance;
  }

  needsFullUserFetch(reaction: MessageReaction): boolean {
    const reactionID = (reaction.reactionID ?? '').trim();
    const totalCount = Math.floor(reaction.totalUserCount ?? 0);
    const partialCount = reaction.partialUserList?.length ?? 0;
    return reactionID.length > 0 && totalCount > partialCount;
  }

  reactionSnapshotKey(msgID: string, reaction: MessageReaction): string {
    const partialIDs = (reaction.partialUserList ?? [])
      .map((user: UserProfile) => user.userID ?? '')
      .join(',');
    return `${msgID}|${reaction.reactionID}|${reaction.totalUserCount ?? 0}|${reaction.reactedByMyself ? 1 : 0}|${partialIDs}`;
  }

  private reactionKeyPrefix(msgID: string, reactionID: string): string {
    return `${msgID}|${reactionID}|`;
  }

  resolveUsers(message: MessageInfo | undefined, reaction: MessageReaction): UserProfile[] {
    const fallback = reaction.partialUserList ?? [];
    if (!this.needsFullUserFetch(reaction) || !message || !message.msgID) {
      return fallback;
    }
    const snapshotKey = this.reactionSnapshotKey(message.msgID, reaction);
    const cached = this.usersBySnapshotKey.get(snapshotKey);
    return cached && cached.length > 0 ? cached : fallback;
  }

  ensureLoaded(message: MessageInfo | undefined, reactions: MessageReaction[]): void {
    if (!message || !message.msgID || !message.rawMessage) {
      return;
    }
    const msgID = message.msgID;
    for (let i = 0; i < reactions.length; i++) {
      const reaction = reactions[i];
      if (!this.needsFullUserFetch(reaction)) {
        continue;
      }
      const snapshotKey = this.reactionSnapshotKey(msgID, reaction);
      if (this.usersBySnapshotKey.has(snapshotKey) || this.loadingSnapshotKeys.has(snapshotKey)) {
        continue;
      }
      this.requestAllReactionUsers(message, msgID, reaction.reactionID, snapshotKey);
    }
  }

  subscribe(msgID: string, listener: () => void): void {
    if (!msgID) {
      return;
    }
    let listeners = this.listenersByMsgID.get(msgID);
    if (!listeners) {
      listeners = new Set();
      this.listenersByMsgID.set(msgID, listeners);
    }
    listeners.add(listener);
  }

  unsubscribe(msgID: string, listener: () => void): void {
    if (!msgID) {
      return;
    }
    const listeners = this.listenersByMsgID.get(msgID);
    if (!listeners) {
      return;
    }
    listeners.delete(listener);
    if (listeners.size === 0) {
      this.listenersByMsgID.delete(msgID);
    }
  }

  private requestAllReactionUsers(
    message: MessageInfo,
    msgID: string,
    reactionID: string,
    snapshotKey: string
  ): void {
    this.loadingSnapshotKeys.add(snapshotKey);
    const actionStore = MessageActionStore.create(message);
    actionStore.loadReactionUsers(
      reactionID,
      REACTION_USERS_PAGE_SIZE,
      new CompletionHandlerAdapter(() => {
        this.loadRemainingReactionUsers(actionStore, msgID, reactionID, snapshotKey, 1);
      }, () => {
        this.loadingSnapshotKeys.delete(snapshotKey);
      })
    );
  }

  private loadRemainingReactionUsers(
    actionStore: MessageActionStore,
    msgID: string,
    reactionID: string,
    snapshotKey: string,
    page: number
  ): void {
    if (actionStore.state.hasMoreReactionUsers && page < MAX_REACTION_USER_PAGES) {
      actionStore.loadMoreReactionUsers(
        new CompletionHandlerAdapter(() => {
          this.loadRemainingReactionUsers(actionStore, msgID, reactionID, snapshotKey, page + 1);
        }, () => {
          this.finishLoad(msgID, reactionID, snapshotKey, actionStore.state.reactionUserList);
        })
      );
    } else {
      this.finishLoad(msgID, reactionID, snapshotKey, actionStore.state.reactionUserList);
    }
  }

  private finishLoad(
    msgID: string,
    reactionID: string,
    snapshotKey: string,
    users: UserProfile[]
  ): void {
    this.loadingSnapshotKeys.delete(snapshotKey);
    if (!users || users.length === 0) {
      return;
    }
    const prefix = this.reactionKeyPrefix(msgID, reactionID);
    const staleKeys: string[] = [];
    this.usersBySnapshotKey.forEach((_value: UserProfile[], key: string) => {
      if (key.startsWith(prefix)) {
        staleKeys.push(key);
      }
    });
    for (let i = 0; i < staleKeys.length; i++) {
      this.usersBySnapshotKey.delete(staleKeys[i]);
    }
    this.usersBySnapshotKey.set(snapshotKey, users.slice());
    this.notifyListeners(msgID);
  }

  private notifyListeners(msgID: string): void {
    const listeners = this.listenersByMsgID.get(msgID);
    if (!listeners) {
      return;
    }
    listeners.forEach((listener: () => void) => {
      listener();
    });
  }
}

@Component
export struct MessageReactionBar {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Watch('onReactionListChanged')
  @Prop message: MessageInfo | undefined = undefined;
  @Watch('onReactionListChanged')
  @Prop reactionList: MessageReaction[] = [];
  @Prop isSentBySelf: boolean = false;
  @Prop isMediaBubble: boolean = false;
  @Prop maxBarWidth: number = 0;
  @Prop isClickable: boolean = true;
  onEmojiClick?: (reaction: MessageReaction) => void;
  @State private reactionUsersVersion: number = 0;
  private subscribedMsgID: string = '';
  private isDestroyed: boolean = false;
  private lastEmojiClickTime: number = 0;
  private readonly onReactionUsersUpdated: () => void = () => {
    if (!this.isDestroyed) {
      this.reactionUsersVersion += 1;
    }
  };

  aboutToAppear(): void {
    this.isDestroyed = false;
    this.syncSubscription();
    this.ensureReactionUsersLoaded();
  }

  aboutToDisappear(): void {
    this.isDestroyed = true;
    if (this.subscribedMsgID.length > 0) {
      ReactionUsersCache.getInstance().unsubscribe(this.subscribedMsgID, this.onReactionUsersUpdated);
      this.subscribedMsgID = '';
    }
  }

  private onReactionListChanged(): void {
    this.syncSubscription();
    this.ensureReactionUsersLoaded();
  }

  private syncSubscription(): void {
    const nextMsgID = this.message?.msgID ?? '';
    if (nextMsgID === this.subscribedMsgID) {
      return;
    }
    if (this.subscribedMsgID.length > 0) {
      ReactionUsersCache.getInstance().unsubscribe(this.subscribedMsgID, this.onReactionUsersUpdated);
    }
    this.subscribedMsgID = nextMsgID;
    if (nextMsgID.length > 0) {
      ReactionUsersCache.getInstance().subscribe(nextMsgID, this.onReactionUsersUpdated);
    }
  }

  private ensureReactionUsersLoaded(): void {
    ReactionUsersCache.getInstance().ensureLoaded(this.message, this.getDisplayReactions());
  }

  build() {
    if (this.getDisplayReactions().length === 0) {
      Row()
        .width(0)
        .height(0)
    } else {
      Column({ space: CHIP_VERTICAL_SPACING }) {
        ForEach(this.getReactionRows(this.reactionUsersVersion), (row: ReactionRenderItem[]) => {
          Row({ space: CHIP_HORIZONTAL_SPACING }) {
            ForEach(row, (item: ReactionRenderItem) => {
              this.ReactionItem(item)
            }, (item: ReactionRenderItem) => item.key)
          }
          .width('auto')
          .alignItems(VerticalAlign.Top)
          .justifyContent(this.isSentBySelf ? FlexAlign.End : FlexAlign.Start)
        }, (row: ReactionRenderItem[], rowIndex: number) => `${rowIndex}_${row.map((item: ReactionRenderItem) => item.key).join('|')}`)
      }
      .width('auto')
      .alignItems(this.isSentBySelf ? HorizontalAlign.End : HorizontalAlign.Start)
      .alignSelf(this.isSentBySelf ? ItemAlign.End : ItemAlign.Start)
      .margin({ top: REACTION_TOP_MARGIN })
    }
  }

  private canClickEmoji(): boolean {
    return this.isClickable && this.onEmojiClick !== undefined;
  }

  private handleEmojiClick(reaction: MessageReaction): void {
    if (!this.canClickEmoji() || !this.onEmojiClick) {
      return;
    }
    const now = Date.now();
    if (now - this.lastEmojiClickTime < EMOJI_CLICK_THROTTLE_MS) {
      return;
    }
    this.lastEmojiClickTime = now;
    this.onEmojiClick(reaction);
  }

  private getEmojiPressedColor(): ResourceColor {
    const color = this.themeState.colors.textColorPrimary;
    if (color.length === 9 && color.startsWith('#')) {
      return `#1F${color.substring(3)}`;
    }
    if (color.length === 7 && color.startsWith('#')) {
      return `#1F${color.substring(1)}`;
    }
    return 'rgba(0, 0, 0, 0.12)';
  }

  @Builder
  ReactionItem(item: ReactionRenderItem) {
    if (item.emoji && item.label.length > 0) {
      Stack({ alignContent: Alignment.TopStart }) {
        Text() {
          ImageSpan(EmojiDataManager.getEmojiImageResource(item.emoji.imageFile))
            .width(CHIP_EMOJI_SIZE)
            .height(CHIP_EMOJI_SIZE)
            .objectFit(ImageFit.Contain)
            .verticalAlign(ImageSpanAlignment.CENTER)
            .margin({ end: LengthMetrics.vp(CHIP_INNER_SPACING * 2 + CHIP_DIVIDER_WIDTH) })
          Span(`${WORD_JOINER}${item.label}`)
            .fontSize(this.themeState.fonts.fontCaption.size)
            .fontWeight(this.themeState.fonts.fontCaption.weight)
            .fontColor(this.themeState.colors.textColorSecondary)
        }
        .lineHeight(CHIP_EMOJI_SIZE)
        .textAlign(TextAlign.Start)
        .padding({
          left: CHIP_HORIZONTAL_PADDING,
          right: CHIP_HORIZONTAL_PADDING,
          top: CHIP_VERTICAL_PADDING,
          bottom: CHIP_VERTICAL_PADDING
        })
        .constraintSize({ maxWidth: this.getMaxRowWidth() })

        Row()
          .width(CHIP_DIVIDER_WIDTH)
          .height(CHIP_DIVIDER_HEIGHT)
          .backgroundColor(this.themeState.colors.strokeColorModule)
          .borderRadius(CHIP_DIVIDER_WIDTH / 2)
          .hitTestBehavior(HitTestMode.None)
          .margin({
            start: LengthMetrics.vp(CHIP_EMOJI_BOX_WIDTH),
            top: LengthMetrics.vp(CHIP_VERTICAL_PADDING + (CHIP_EMOJI_SIZE - CHIP_DIVIDER_HEIGHT) / 2)
          })

        if (this.canClickEmoji()) {
          Row()
            .width(CHIP_EMOJI_BOX_WIDTH)
            .height(item.isMultiLine
              ? CHIP_VERTICAL_PADDING + CHIP_EMOJI_SIZE
              : CHIP_VERTICAL_PADDING * 2 + CHIP_EMOJI_SIZE)
            .borderRadius({
              topStart: LengthMetrics.vp(CHIP_CORNER_RADIUS),
              bottomStart: LengthMetrics.vp(item.isMultiLine ? 0 : CHIP_CORNER_RADIUS)
            })
            .stateStyles({
              normal: {
                .backgroundColor(Color.Transparent)
              },
              pressed: {
                .backgroundColor(this.getEmojiPressedColor())
              }
            })
            .onClick(() => {
              this.handleEmojiClick(item.reaction);
            })
        }
      }
      .backgroundColor(this.themeState.colors.bgColorTagMask)
      .borderRadius(CHIP_CORNER_RADIUS)
      .clip(true)
    } else if (item.emoji) {
      Stack({ alignContent: Alignment.Center }) {
        Image(EmojiDataManager.getEmojiImageResource(item.emoji.imageFile))
          .width(CHIP_EMOJI_SIZE)
          .height(CHIP_EMOJI_SIZE)
          .objectFit(ImageFit.Contain)
          .margin({
            left: CHIP_HORIZONTAL_PADDING,
            right: CHIP_HORIZONTAL_PADDING,
            top: CHIP_VERTICAL_PADDING,
            bottom: CHIP_VERTICAL_PADDING
          })

        if (this.canClickEmoji()) {
          Row()
            .width(CHIP_EMOJI_SIZE + CHIP_HORIZONTAL_PADDING * 2)
            .height(CHIP_EMOJI_SIZE + CHIP_VERTICAL_PADDING * 2)
            .borderRadius(CHIP_CORNER_RADIUS)
            .stateStyles({
              normal: {
                .backgroundColor(Color.Transparent)
              },
              pressed: {
                .backgroundColor(this.getEmojiPressedColor())
              }
            })
            .onClick(() => {
              this.handleEmojiClick(item.reaction);
            })
        }
      }
      .backgroundColor(this.themeState.colors.bgColorTagMask)
      .borderRadius(CHIP_CORNER_RADIUS)
      .clip(true)
    } else if (item.label.length > 0) {
      Row() {
        Text(item.label)
          .fontSize(this.themeState.fonts.fontCaption.size)
          .fontWeight(this.themeState.fonts.fontCaption.weight)
          .fontColor(this.themeState.colors.textColorSecondary)
          .lineHeight(CHIP_EMOJI_SIZE)
          .textAlign(TextAlign.Start)
          .constraintSize({ maxWidth: this.getChipMaxTextWidth() })
      }
      .alignItems(VerticalAlign.Center)
      .padding({
        left: CHIP_HORIZONTAL_PADDING,
        right: CHIP_HORIZONTAL_PADDING,
        top: CHIP_VERTICAL_PADDING,
        bottom: CHIP_VERTICAL_PADDING
      })
      .backgroundColor(this.themeState.colors.bgColorTagMask)
      .borderRadius(CHIP_CORNER_RADIUS)
    }
  }

  private getMaxRowWidth(): number {
    return this.maxBarWidth > 0 ? this.maxBarWidth : this.themeState.metrics.chatBubbleMaxW;
  }

  private getChipMaxTextWidth(): number {
    return Math.max(0, this.getMaxRowWidth() - CHIP_HORIZONTAL_PADDING * 2);
  }

  private getDisplayReactions(): MessageReaction[] {
    return this.reactionList.filter((reaction: MessageReaction) =>
      (reaction.reactionID ?? '').trim().length > 0 && Math.floor(reaction.totalUserCount ?? 0) > 0
    );
  }

  private getReactionRows(_version: number): ReactionRenderItem[][] {
    const maxRowWidth = this.getMaxRowWidth();
    const rows: ReactionRenderItem[][] = [];
    let currentRow: ReactionRenderItem[] = [];
    let currentRowWidth = 0;

    const displayReactions = this.getDisplayReactions();
    for (let i = 0; i < displayReactions.length; i++) {
      const reaction = displayReactions[i];
      const emoji = this.getEmoji(reaction);
      const label = this.getReactionLabel(reaction);
      if (!emoji && label.length === 0) {
        continue;
      }
      const singleLineTextWidth = label.length > 0 ? this.measureSingleLineTextWidth(label) : 0;
      const headerInset = emoji && label.length > 0 ? CHIP_HEADER_INSET_WIDTH : 0;
      const maxTextWidth = Math.max(0, maxRowWidth - CHIP_HORIZONTAL_PADDING * 2);
      const isMultiLine = label.length > 0 && (headerInset + singleLineTextWidth > maxTextWidth);
      const itemWidth = this.resolveReactionItemWidth(emoji, label, singleLineTextWidth, maxRowWidth);
      const clickableFlag = this.canClickEmoji() ? 1 : 0;
      const item: ReactionRenderItem = {
        reaction: reaction,
        emoji: emoji,
        label: label,
        key: `${reaction.reactionID}_${reaction.totalUserCount ?? 0}_${reaction.reactedByMyself ? 1 : 0}_${clickableFlag}_${label}`,
        width: itemWidth,
        isMultiLine: isMultiLine
      };

      const nextRowWidth = currentRow.length === 0
        ? itemWidth
        : currentRowWidth + CHIP_HORIZONTAL_SPACING + itemWidth;
      if (currentRow.length > 0 && nextRowWidth > maxRowWidth) {
        rows.push(currentRow);
        currentRow = [];
        currentRowWidth = 0;
      }

      currentRow.push(item);
      currentRowWidth = currentRow.length === 1
        ? itemWidth
        : currentRowWidth + CHIP_HORIZONTAL_SPACING + itemWidth;
    }

    if (currentRow.length > 0) {
      rows.push(currentRow);
    }
    return rows;
  }

  private resolveReactionItemWidth(
    emoji: EmojiItem | undefined,
    label: string,
    singleLineTextWidth: number,
    maxRowWidth: number
  ): number {
    if (!label || label.length === 0) {
      return emoji ? CHIP_EMOJI_SIZE + CHIP_HORIZONTAL_PADDING * 2 : 0;
    }
    const headerInset = emoji ? CHIP_HEADER_INSET_WIDTH : 0;
    const measuredWidth = headerInset + singleLineTextWidth + CHIP_HORIZONTAL_PADDING * 2;
    return Math.min(maxRowWidth, measuredWidth);
  }

  private measureSingleLineTextWidth(label: string): number {
    try {
      const uiContext: UIContext = this.getUIContext();
      const measureUtils: MeasureUtils = uiContext.getMeasureUtils();
      const widthPx = measureUtils.measureText({
        textContent: label,
        fontSize: this.themeState.fonts.fontCaption.size,
        fontWeight: this.themeState.fonts.fontCaption.weight
      });
      if (widthPx > 0) {
        return Math.ceil(uiContext.px2vp(widthPx)) + 1;
      }
    } catch (_error) {
    }
    let fallbackWidth = 0;
    for (let index = 0; index < label.length; index++) {
      const code = label.charCodeAt(index);
      fallbackWidth += code >= 0x3000 ? 12 : (code === 0x20 ? 4 : 7);
    }
    return fallbackWidth;
  }

  private getEmoji(reaction: MessageReaction): EmojiItem | undefined {
    return EmojiDataManager.getEmojiByName(reaction.reactionID);
  }

  private getReactionLabel(reaction: MessageReaction): string {
    const count = Math.max(0, Math.floor(reaction.totalUserCount ?? 0));
    if (count <= 0) {
      return '';
    }

    const resolvedUsers = ReactionUsersCache.getInstance().resolveUsers(this.message, reaction);
    const sourceUsers: UserProfile[] = resolvedUsers.length > 0 ? resolvedUsers : (reaction.partialUserList ?? []);
    const seenUserIDs: Set<string> = new Set();
    const names: string[] = [];

    for (let i = 0; i < sourceUsers.length; i++) {
      const user = sourceUsers[i];
      const userID = (user.userID ?? '').trim();
      if (userID.length === 0 || !seenUserIDs.has(userID)) {
        if (userID.length > 0) {
          seenUserIDs.add(userID);
        }
        const nickname = (user.nickname ?? '').trim();
        const displayName = nickname.length > 0 ? nickname : userID;
        if (displayName.length > 0) {
          names.push(displayName);
        }
      }
    }

    if (names.length === 0) {
      return count.toString();
    }
    return names.join(NAME_SEPARATOR);
  }
}