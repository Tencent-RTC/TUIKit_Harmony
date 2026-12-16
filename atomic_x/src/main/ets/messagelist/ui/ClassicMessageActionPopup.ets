import { MessageInfo, MessageListStore, MessageType, MessageStatus, TextMessagePayload, AudioMessagePayload } from '@tencentcloud/atomicxcore';
import { LoginStore } from '@tencentcloud/atomicxcore';
import { ConversationType } from '@tencentcloud/atomicxcore';
import { ThemeState, AppBuilderConfig, MessageAction } from '../../basecomponent/Index';
import { MessageListStyleProtocol, ChatMessageListConfig } from '../config/MessageListConfig';
import { ReactionEmojiPicker } from './ReactionEmojiPicker';
import { EmojiItem } from '../../emojipicker/data/EmojiData';
import { AsrDisplayManager } from '../utils/AsrDisplayManager';
import { TranslationDisplayManager } from '../utils/TranslationDisplayManager';
import { ChatbotMessageActionPolicy } from '../../chatbot/ChatbotMessageActionPolicy';
import { display } from '@kit.ArkUI';

export const CLASSIC_MESSAGE_ACTION_POPUP_WIDTH: number = 336;
const CLASSIC_POPUP_CELL_WIDTH: number = 64;
const POPUP_CONTENT_PADDING: number = 8;
const CLASSIC_POPUP_SCREEN_MARGIN: number = 8;

/**
 * Popup width actually used: 336 (5 x 64 cells + 2 x 8 padding), shrunk to the screen width minus
 * margins on narrow screens so every cell is min(64, available / 5) and the popup stays on screen.
 */
export function getClassicMessageActionPopupWidth(columns: number = 5): number {
  const cellColumns = Math.min(5, Math.max(1, columns));
  const wanted = POPUP_CONTENT_PADDING * 2 + cellColumns * CLASSIC_POPUP_CELL_WIDTH;
  let screenWidth = CLASSIC_MESSAGE_ACTION_POPUP_WIDTH + CLASSIC_POPUP_SCREEN_MARGIN * 2;
  try {
    screenWidth = px2vp(display.getDefaultDisplaySync().width);
  } catch (error) {
  }
  const available = screenWidth - CLASSIC_POPUP_SCREEN_MARGIN * 2;
  if (!(available > 0)) {
    return wanted;
  }
  return Math.min(wanted, available);
}
export const CLASSIC_POPUP_BACKGROUND: string = '#4C4C4C';
const ACTION_ICON_SIZE: number = 22;
const ACTION_LABEL_SIZE: number = 12;
const ACTION_ITEM_VERTICAL_PADDING: number = 10;
const ACTION_LABEL_MARGIN_TOP: number = 6;
const ACTION_GRID_HORIZONTAL_PADDING: number = 0;
const ACTION_GRID_BOTTOM_PADDING: number = 0;
const ACTION_DIVIDER_WIDTH: string = '100%';

/**
 * Message action item interface for classic popup menu
 */
export interface ClassicMessageActionItem {
  text: string | Resource;
  icon: Resource;
  action: string;
  color?: string | ResourceColor;
  iconColor?: string | ResourceColor;
  useIntrinsicIconColor?: boolean;
  strokeIcon?: boolean;
}

/**
 * Custom action item interface for classic popup menu
 */
export interface ClassicCustomActionItem {
  title: string | Resource;
  iconName?: string | Resource;
  action: (message: MessageInfo) => void;
}

/**
 * Classic Message Action Popup Component
 * A floating popup menu for message actions (classic style using bindPopup)
 * Features:
 * - Reaction emoji picker at the top (inside popup)
 * - 5-column grid layout for action buttons
 * - Icon + text style for each action
 */
@Component
export struct ClassicMessageActionPopup {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @ObjectLink message: MessageInfo;
  @ObjectLink messageListStore: MessageListStore;
  config?: MessageListStyleProtocol = undefined;
  asrDisplayManager?: AsrDisplayManager;
  translationDisplayManager?: TranslationDisplayManager;
  // Action callbacks
  onCopy?: () => void;
  onRecall?: () => void;
  onDelete?: () => void;
  onForward?: () => void;
  onMultiSelect?: () => void;
  onDetail?: () => void;
  onConvertToText?: () => void;
  onTranslate?: () => void;
  onQuote?: () => void;
  onListenFromHere?: () => void;
  onEmojiReaction?: (emoji: EmojiItem) => void;
  onExpandEmojiPicker?: () => void;
  onClose?: () => void;
  customActions?: ClassicCustomActionItem[] = [];
  @State private effectiveConfig: MessageListStyleProtocol = new ChatMessageListConfig();
  @State private actionItems: ClassicMessageActionItem[] = [];
  @State private isReactionPickerVisible: boolean = false;

  aboutToAppear() {
    if (this.config) {
      this.effectiveConfig = this.config;
    }
    this.initializeActions();
  }

  /** Keep the 5-column layout when reactions are shown; otherwise shrink to the real action count. */
  private actionColumns(): number {
    if (this.effectiveConfig.isSupportReaction || this.isReactionPickerVisible) {
      return 5;
    }
    return Math.min(5, Math.max(1, this.actionItems.length));
  }

  private initializeActions() {
    const items: ClassicMessageActionItem[] = [];

    if (ChatbotMessageActionPolicy.isChatbotVisualMessage(this.message)) {
      this.actionItems = this.buildChatbotActions();
      return;
    }

    if (this.effectiveConfig.isSupportCopy && this.shouldShowCopy()) {
      items.push({
        text: $r('app.string.action_copy'),
        icon: $rawfile('messagelist/icon_action_menu_copy.svg'),
        action: 'copy'
      });
    }

    if (this.effectiveConfig.isSupportForward &&
        this.message.status !== MessageStatus.VIOLATION &&
        this.message.status !== MessageStatus.SEND_FAIL) {
      items.push({
        text: $r('app.string.action_forward'),
        icon: $rawfile('messagelist/icon_action_menu_forward.svg'),
        action: 'forward'
      });
    }

    if (this.shouldShowQuote()) {
      items.push({
        text: $r('app.string.action_quote'),
        icon: $rawfile('messagelist/icon_action_menu_quote.svg'),
        action: 'quote'
      });
    }

    if (this.effectiveConfig.isSupportMultiSelect) {
      items.push({
        text: $r('app.string.action_multiselect'),
        icon: $rawfile('messagelist/icon_action_menu_multi.svg'),
        action: 'multiselect'
      });
    }

    if (this.shouldShowConvertToText()) {
      items.push({
        text: $r('app.string.action_convert_to_text'),
        icon: $rawfile('messagelist/menu_convert_to_text.svg'),
        action: 'convertToText'
      });
    }

    if (this.shouldShowTranslate()) {
      items.push({
        text: $r('app.string.action_translate'),
        icon: $rawfile('messagelist/icon_action_menu_translate.svg'),
        action: 'translate'
      });
    }

    if (this.shouldShowListenFromHere()) {
      items.push({
        text: $r('app.string.action_listen_from_here'),
        icon: $rawfile('messagelist/icon_action_menu_listen.svg'),
        action: 'listenFromHere'
      });
    }

    if (this.shouldShowRecall()) {
      items.push({
        text: $r('app.string.action_recall'),
        icon: $rawfile('messagelist/icon_action_menu_recall.svg'),
        action: 'recall'
      });
    }

    if (this.effectiveConfig.isSupportDelete) {
      items.push({
        text: $r('app.string.action_delete'),
        icon: $rawfile('messagelist/icon_action_menu_delete.svg'),
        action: 'delete'
      });
    }

    if (this.customActions && this.customActions.length > 0) {
      this.customActions.forEach((customAction: ClassicCustomActionItem, index: number) => {
        items.push({
          text: customAction.title,
          icon: customAction.iconName as Resource,
          action: `custom_${index}`
        });
      });
    }

    this.actionItems = items;
  }

  /**
   * Chatbot streaming answers only expose forward / delete, and only once
   * the answer has completed (aligned with Android/iOS and the dialog-style menu).
   */
  private buildChatbotActions(): ClassicMessageActionItem[] {
    const items: ClassicMessageActionItem[] = [];
    if (!ChatbotMessageActionPolicy.isComplete(this.message)) {
      return items;
    }
    // Aligned with Android/iOS and the dialog-style menu: AI conversation messages
    // only offer Forward and Delete (the popup style is the default on the AI page).
    if (this.effectiveConfig.isSupportForward && this.message.status === MessageStatus.SEND_SUCCESS) {
      items.push({
        text: $r('app.string.action_forward'),
        icon: $rawfile('messagelist/icon_action_menu_forward.svg'),
        action: 'forward'
      });
    }
    if (this.effectiveConfig.isSupportDelete) {
      items.push({
        text: $r('app.string.action_delete'),
        icon: $rawfile('messagelist/icon_action_menu_delete.svg'),
        action: 'delete'
      });
    }
    return items;
  }

  private shouldShowCopy(): boolean {
    if (this.message.messageType !== MessageType.TEXT) {
      return false;
    }
    const textPayload = this.message.messagePayload as TextMessagePayload | undefined;
    const hasTextContent = !!(textPayload?.text && textPayload.text.length > 0);
    return hasTextContent;
  }

  private shouldShowRecall(): boolean {
    if (!this.effectiveConfig.isSupportRecall) {
      return false;
    }
    if (!this.message.isSentBySelf) {
      return false;
    }
    if (this.message.status === MessageStatus.VIOLATION) {
      return false;
    }
    if (this.message.status !== MessageStatus.SEND_SUCCESS) {
      return false;
    }
    const currentTime = Math.floor(Date.now() / 1000);
    const messageTime = this.message.timestamp || 0;
    const timeLimit = 120;
    return (currentTime - messageTime) < timeLimit;
  }

  private shouldShowReadReceiptDetail(): boolean {
    return this.effectiveConfig.enableReadReceipt === true &&
      this.message.isSentBySelf === true &&
      this.message.conversationType === ConversationType.GROUP &&
      !!this.message.needReadReceipt;
  }

  private shouldShowConvertToText(): boolean {
    if (!this.effectiveConfig.isSupportConvertToText) {
      return false;
    }
    if (this.message.messageType !== MessageType.AUDIO) {
      return false;
    }
    if (this.message.status === MessageStatus.VIOLATION) {
      return false;
    }
    if (this.message.status !== MessageStatus.SEND_SUCCESS) {
      return false;
    }
    const audioPayload = this.message.messagePayload as AudioMessagePayload | undefined;
    const hasAsrText = (audioPayload?.asrText ?? '').length > 0;
    const isExpanded = this.asrDisplayManager?.isExpanded(this.message.msgID) ?? false;
    return !hasAsrText || !isExpanded;
  }

  private shouldShowTranslate(): boolean {
    if (!this.effectiveConfig.isSupportTranslate) {
      return false;
    }
    if (this.message.messageType !== MessageType.TEXT) {
      return false;
    }
    if (this.message.status === MessageStatus.VIOLATION) {
      return false;
    }
    if (this.message.status !== MessageStatus.SEND_SUCCESS) {
      return false;
    }
    if (this.translationDisplayManager?.isTranslating(this.message.msgID) ?? false) {
      return false;
    }
    const hasTranslation = this.hasTranslationResult();
    const isExpanded = this.translationDisplayManager?.isExpanded(this.message.msgID) ?? true;
    return !hasTranslation || !isExpanded;
  }

  private hasTranslationResult(): boolean {
    const textPayload = this.message.messagePayload as TextMessagePayload | undefined;
    const translatedTextMap = textPayload?.translatedText;
    if (!translatedTextMap) {
      return false;
    }

    let hasTranslation = false;
    translatedTextMap.forEach((value: string) => {
      if (value && value.length > 0) {
        hasTranslation = true;
      }
    });
    return hasTranslation;
  }

  private shouldShowQuote(): boolean {
    if (!this.effectiveConfig.isSupportQuote) {
      return false;
    }
    if (this.message.status !== MessageStatus.SEND_SUCCESS) {
      return false;
    }
    return true;
  }

  private shouldShowListenFromHere(): boolean {
    if (!this.effectiveConfig.isSupportListenFromHere) {
      return false;
    }
    if (this.message.messageType !== MessageType.TEXT) {
      return false;
    }
    if (this.message.status === MessageStatus.VIOLATION) {
      return false;
    }
    if (this.message.status !== MessageStatus.SEND_SUCCESS) {
      return false;
    }
    return true;
  }

  private handleAction(action: string) {
    if (action === 'reaction') {
      this.isReactionPickerVisible = true;
      return;
    }

    if (this.onClose) {
      this.onClose();
    }

    if (action === 'copy' && this.onCopy) {
      this.onCopy();
    } else if (action === 'recall' && this.onRecall) {
      this.onRecall();
    } else if (action === 'delete' && this.onDelete) {
      this.onDelete();
    } else if (action === 'forward' && this.onForward) {
      this.onForward();
    } else if (action === 'multiselect' && this.onMultiSelect) {
      this.onMultiSelect();
    } else if (action === 'detail' && this.onDetail) {
      this.onDetail();
    } else if (action === 'convertToText' && this.onConvertToText) {
      this.onConvertToText();
    } else if (action === 'listenFromHere' && this.onListenFromHere) {
      this.onListenFromHere();
    } else if (action === 'translate' && this.onTranslate) {
      this.onTranslate();
    } else if (action === 'quote' && this.onQuote) {
      this.onQuote();
    } else if (action.startsWith('custom_')) {
      this.handleCustomAction(action);
    }
  }

  private handleCustomAction(action: string) {
    const indexStr = action.replace('custom_', '');
    const index = parseInt(indexStr, 10);
    if (isNaN(index) || !this.customActions || index < 0 || index >= this.customActions.length) {
      return;
    }
    const customAction = this.customActions[index];
    if (customAction && customAction.action) {
      customAction.action(this.message);
    }
  }

  private getStrokeColorMatrix(color: string): number[] {
    const rgb = this.parseHexColor(color);
    const r = Number.isNaN(rgb[0]) ? 255 : rgb[0];
    const g = Number.isNaN(rgb[1]) ? 255 : rgb[1];
    const b = Number.isNaN(rgb[2]) ? 255 : rgb[2];
    return [
      0, 0, 0, 0, r,
      0, 0, 0, 0, g,
      0, 0, 0, 0, b,
      0, 0, 0, 1, 0
    ];
  }

  private parseHexColor(color: string): number[] {
    let hex = color;
    if (hex.startsWith('#')) {
      hex = hex.substring(1);
    }
    if (hex.length === 8) {
      hex = hex.substring(2);
    }
    return [
      parseInt(hex.substring(0, 2), 16),
      parseInt(hex.substring(2, 4), 16),
      parseInt(hex.substring(4, 6), 16)
    ];
  }

  @Builder
  private ActionItem(item: ClassicMessageActionItem, columns: number) {
    Column() {
      if (item.strokeIcon) {
        Image(item.icon)
          .width(ACTION_ICON_SIZE)
          .height(ACTION_ICON_SIZE)
          .objectFit(ImageFit.Contain)
          .colorFilter(this.getStrokeColorMatrix(item.iconColor?.toString() ?? '#FFFFFF'))
      } else if (item.useIntrinsicIconColor) {
        Image(item.icon)
          .width(ACTION_ICON_SIZE)
          .height(ACTION_ICON_SIZE)
          .objectFit(ImageFit.Contain)
      } else {
        Image(item.icon)
          .width(ACTION_ICON_SIZE)
          .height(ACTION_ICON_SIZE)
          .objectFit(ImageFit.Contain)
          .fillColor(item.iconColor ?? '#FFFFFF')
      }

      Text(item.text)
        .fontSize(ACTION_LABEL_SIZE)
        .lineHeight(16)
        .fontColor(item.color ?? '#FFFFFF')
        .margin({ top: ACTION_LABEL_MARGIN_TOP })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width(`${100 / columns}%`)
    .padding({ top: ACTION_ITEM_VERTICAL_PADDING, bottom: ACTION_ITEM_VERTICAL_PADDING })
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.handleAction(item.action);
    })
  }

  build() {
    Column() {
      if (this.isReactionPickerVisible) {
        ReactionEmojiPicker({
          onEmojiClick: (emoji: EmojiItem) => {
            if (this.onClose) {
              this.onClose();
            }
            if (this.onEmojiReaction) {
              this.onEmojiReaction(emoji);
            }
          },
          onExpandClick: () => {
            if (this.onClose) {
              this.onClose();
            }
            if (this.onExpandEmojiPicker) {
              this.onExpandEmojiPicker();
            }
          },
          onCollapseClick: () => {
            this.isReactionPickerVisible = false;
          }
        })
      } else {
        if (this.effectiveConfig.isSupportReaction && this.message.status !== MessageStatus.VIOLATION) {
          ReactionEmojiPicker({
            compact: true,
            onEmojiClick: (emoji: EmojiItem) => {
              if (this.onClose) {
                this.onClose();
              }
              if (this.onEmojiReaction) {
                this.onEmojiReaction(emoji);
              }
            },
            onExpandClick: () => {
              if (this.onClose) {
                this.onClose();
              }
              if (this.onExpandEmojiPicker) {
                this.onExpandEmojiPicker();
              }
            }
          })

          Divider()
            .width(ACTION_DIVIDER_WIDTH)
            .height(0.5)
            .color('#14FFFFFF')
        }
        if (this.actionItems.length > 0) {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(this.actionItems.slice(0, 10), (item: ClassicMessageActionItem, index: number) => {
              this.ActionItem(item, this.actionColumns())
            }, (item: ClassicMessageActionItem, index: number) => `${item.action}_${index}`)
          }
          .width('100%')
          .padding({ left: ACTION_GRID_HORIZONTAL_PADDING, right: ACTION_GRID_HORIZONTAL_PADDING,
            bottom: ACTION_GRID_BOTTOM_PADDING })
        }
      }
    }
    .width(Math.max(0, getClassicMessageActionPopupWidth(this.actionColumns()) - POPUP_CONTENT_PADDING * 2))
    .padding({ left: POPUP_CONTENT_PADDING, right: POPUP_CONTENT_PADDING, top: 4, bottom: 4 })
    .backgroundColor(CLASSIC_POPUP_BACKGROUND)
    .borderRadius(8)
    .shadow({
      radius: 26,
      color: 'rgba(0, 0, 0, 0.06)',
      offsetX: 0,
      offsetY: 12
    })
  }
}
