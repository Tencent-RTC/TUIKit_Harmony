import { AnimatorResult, ImmersiveMode, LevelMode } from '@kit.ArkUI';
import { MessageInfo, MessageType, MessageListStore, MessageStatus, MessageReaction, TextMessagePayload, AudioMessagePayload, CustomMessagePayload } from '@tencentcloud/atomicxcore';
import { MessageInputStore, SendMessagePayload, SendMessageOption } from '@tencentcloud/atomicxcore';
import { MessageActionStore, MediaQuality } from '@tencentcloud/atomicxcore';
import { ConversationType } from '@tencentcloud/atomicxcore';
import { LoginStore } from '@tencentcloud/atomicxcore';

import { TextMessageView } from '../cells/TextMessageView';
import { StreamMessageView } from '../cells/StreamMessageView';
import { ImageMessageView } from '../cells/ImageMessageView';
import { FaceMessageView } from '../cells/FaceMessageView';
import { FileMessageView } from '../cells/FileMessageView';
import { SoundMessageView } from '../cells/SoundMessageView';
import { VideoMessageView } from '../cells/VideoMessageView';
import { MergedMessageView } from '../cells/MergedMessageView';
import { Avatar, AvatarSize, AvatarContentType, TextUtils, ThemeState, ActionSheet, ActionItem,
  Toast } from '../../basecomponent/Index';
import { AppBuilderConfig, MessageAlignment } from '../../basecomponent/utils/AppBuilderHelper';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { SystemMessageView } from '../cells/SystemMessageView';
import { CreateGroupMessageView } from '../cells/CreateGroupMessageView';
import { CustomMessageView, parseCustomMessage } from '../cells/CustomMessageView';
import { CustomMessageRendererRegistry } from '../config/CustomMessageRendererRegistry';
import clipboard from '@ohos.pasteboard';
import { MessageListStyleProtocol, ChatMessageListConfig } from '../config/MessageListConfig';
import { MessageReactionBar, resolveAddReactionFailureMessage } from './MessageReactionBar';
import { AsrDisplayManager } from '../utils/AsrDisplayManager';
import { TranslationDisplayManager } from '../utils/TranslationDisplayManager';
import { AuxiliaryTextPopupMenu, AuxiliaryTextMenuItemConfig } from './AuxiliaryTextPopupMenu';
import { ClassicMessageActionPopup, ClassicCustomActionItem, CLASSIC_POPUP_BACKGROUND, getClassicMessageActionPopupWidth } from './ClassicMessageActionPopup';
import { MessageQuoteBubbleView } from '../cells/MessageQuoteBubbleView';
import { EventBus } from '../../basecomponent/utils/EventBus';
import { MessageQuoteEvent } from './MessageQuoteEvent';
import { EmojiItem } from '../../emojipicker/data/EmojiData';
import { EmojiDataManager, EmojiTextSegment } from '../../emojipicker/Index';
import { MessageRenderContext } from '../context/MessageRenderContext';
import { MessageUtils, ReadReceiptLabelInfo } from '../utils/MessageUtils';
import { TranslationTextParser } from '../utils/TranslationTextParser';
import { CallMessageView, CallMessageBubbleView } from '../cells/CallMessageView';
import { CallingMessageDataProvider, CallMessageDirection } from '../utils/CallingMessageDataProvider';
import { ChatbotMessageView } from '../../chatbot/ChatbotMessageView';
import { ChatbotMessageActionPolicy } from '../../chatbot/ChatbotMessageActionPolicy';
import { MessageItemDisplayPolicy } from '../adapter/MessageItemDisplayPolicy';
import { MessageBubbleBackgroundFactory } from '../adapter/MessageBubbleBackgroundFactory';
import { MessageResendPayloadFactory } from '../adapter/MessageResendPayloadFactory';
import { MessageListTimeGroupingPolicy } from '../viewmodel/MessageListTimeGroupingPolicy';
import {
  HIGHLIGHT_CUSTOM_CARD_CORNER_RADIUS_VP,
  HIGHLIGHT_MEDIA_CORNER_RADIUS_VP,
  HIGHLIGHT_TOTAL_DURATION_MS,
  HIGHLIGHT_TOTAL_SEGMENTS,
  MessageHighlightListener,
  MessageHighlightManager,
  computeHighlightFlashOpacity,
  resolveBubbleHighlightSpec
} from './MessageHighlightController';

class MessageItemHighlightListener implements MessageHighlightListener {
  private readonly onRequested: (messageID: string, token: number) => void;
  private readonly onCleared: () => void;

  constructor(onRequested: (messageID: string, token: number) => void, onCleared: () => void) {
    this.onRequested = onRequested;
    this.onCleared = onCleared;
  }

  onHighlightRequested(messageID: string, token: number): void {
    this.onRequested(messageID, token);
  }

  onHighlightCleared(): void {
    this.onCleared();
  }
}

/**
 * Display mode for MessageItem
 */
export enum MessageDisplayMode {
  Normal = 'normal',   // Normal chat list mode
  Merged = 'merged'    // Merged message detail mode (all messages left-aligned with same bubble color)
}

const BUBBLE_TAIL_WIDTH: number = 5.7;
const BUBBLE_TAIL_HEIGHT: number = 11;
const BUBBLE_TAIL_OFFSET_Y: number = 12.5;
const BUBBLE_TAIL_INSET: number = 1;
const COMPACT_ACTION_POPUP_TOP_CLEARANCE: number = 84;
const COMPACT_ACTION_POPUP_GAP: number = 4;
const HIGHLIGHT_WAIT_AREA_TIMEOUT_MS: number = 500;

@Component
struct BusinessCustomMessageView {
  context?: MessageRenderContext = undefined;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State private builder: WrappedBuilder<[MessageRenderContext]> | undefined = undefined;
  @State private systemTip: string | Resource | undefined = undefined;

  aboutToAppear(): void {
    if (this.context === undefined) {
      return;
    }
    const payload = this.context.message.messagePayload as CustomMessagePayload | undefined;
    const customData = payload?.customData ?? '';
    const businessID = parseCustomMessage(customData).businessID;
    const tip = CustomMessageRendererRegistry.getSystemTip(businessID);
    if (tip !== undefined) {
      this.systemTip = tip(customData);
      return;
    }
    this.builder = CustomMessageRendererRegistry.get(businessID);
  }

  build() {
    if (this.systemTip !== undefined) {
      Text(this.systemTip)
        .fontSize(13)
        .fontColor(this.themeState.colors.textColorTertiary)
        .textAlign(TextAlign.Center)
        .padding({ left: 16, right: 16, top: 4, bottom: 4 })
    } else if (this.context !== undefined && this.builder !== undefined) {
      this.builder.builder(this.context);
    } else if (this.context !== undefined) {
      CustomMessageView(this.context);
    }
  }
}

@Builder
export function GetMessageView(context: MessageRenderContext) {
  if (context.message.messageType == MessageType.TEXT) {
    TextMessageView(context);
  } else if (context.message.messageType == MessageType.IMAGE) {
    ImageMessageView(context);
  } else if (context.message.messageType == MessageType.FILE) {
    FileMessageView(context);
  } else if (context.message.messageType == MessageType.AUDIO) {
    SoundMessageView(context);
  } else if (context.message.messageType == MessageType.VIDEO) {
    VideoMessageView(context);
  } else if (context.message.messageType == MessageType.FACE) {
    FaceMessageView(context);
  } else if (context.message.messageType == MessageType.STREAM) {
    StreamMessageView(context);
  } else if (context.message.messageType == MessageType.MERGED) {
    MergedMessageView(context);
  } else if (context.message.messageType == MessageType.TIPS) {
    SystemMessageView(context);
  } else if (context.message.messageType == MessageType.CUSTOM) {
    if (isGroupCreatedMessage(context.message)) {
      CreateGroupMessageView(context);
    } else if (isChatbotVisualMessage(context.message)) {
      ChatbotMessageView(context);
    } else if (isChatbotInterruptMessage(context.message)) {
    } else if (isCallingC2C(context.message)) {
      CallMessageBubbleView(context);
    } else if (isCallingGroup(context.message)) {
      CallMessageView(context);
    } else if (isCallingSignal(context.message)) {
    } else {
      BusinessCustomMessageView({ context: context });
    }
  } else {
    if ((context.config ?? new ChatMessageListConfig()).isShowUnsupportMessage) {
      TextMessageView(context);
    }
  }
}

function isGroupCreatedMessage(message: MessageInfo): boolean {
  return MessageItemDisplayPolicy.isGroupCreatedMessage(message);
}

function isChatbotVisualMessage(message: MessageInfo): boolean {
  return MessageItemDisplayPolicy.isChatbotVisualMessage(message);
}

function isChatbotInterruptMessage(message: MessageInfo): boolean {
  return MessageItemDisplayPolicy.isChatbotInterruptMessage(message);
}

function shouldHideMessageEntirely(message: MessageInfo): boolean {
  return MessageItemDisplayPolicy.shouldHideMessageEntirely(message);
}

function isBusinessCustomMessage(message: MessageInfo): boolean {
  return MessageItemDisplayPolicy.isBusinessCustomMessage(message);
}

function isCallingSignal(message: MessageInfo): boolean {
  return MessageItemDisplayPolicy.isCallingSignal(message);
}

function isCallingC2C(message: MessageInfo): boolean {
  return MessageItemDisplayPolicy.isCallingC2C(message);
}

function isCallingGroup(message: MessageInfo): boolean {
  return MessageItemDisplayPolicy.isCallingGroup(message);
}

@Component
export struct MessageItem {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @ObjectLink message: MessageInfo;
  @Watch('onInitialShowAvatarChanged')
  @Prop initialShowAvatar: boolean = true;
  @State showAvatar: boolean = true;
  @Watch('onLegacyIsHighlightedChanged')
  @Prop isHighlighted: boolean = false;
  highlightManager?: MessageHighlightManager = undefined;
  @Prop config?: MessageListStyleProtocol = undefined;
  @Prop isMultiSelectMode: boolean = false;
  @Prop displayMode: MessageDisplayMode = MessageDisplayMode.Normal;
  @Prop messageListTop: number = 0;
  private messageBubbleTop: number = 0;
  onLongPress?: (message: MessageInfo) => void;
  onUserClick?: (userID: string) => void;
  onUserLongPress?: (userID: string, nickname: string) => void;
  // ASR related properties
  @ObjectLink asrDisplayManager: AsrDisplayManager;
  onAsrBubbleLongPress?: (message: MessageInfo) => void;
  // Translation related properties
  @ObjectLink translationDisplayManager: TranslationDisplayManager;
  onTranslationBubbleLongPress?: (message: MessageInfo) => void;
  @ObjectLink messageListStore: MessageListStore;
  @State private shouldShowAvatarValue: boolean = true;
  @State private messageBubbleWidth: number = 0;
  @State private messageBubbleHeight: number = 0;
  @State private highlightOverlayColor: string = '#00000000';
  @State private highlightOverlayOpacity: number = 0;
  private highlightAnimator?: AnimatorResult = undefined;
  private highlightStartTimer?: number = undefined;
  private highlightPendingAreaTimer?: number = undefined;
  private highlightGeneration: number = 0;
  private pendingHighlightGeneration: number = 0;
  private pendingHighlightMsgID: string = '';
  private pendingHighlightToken?: number = undefined;
  private registeredHighlightMessageID: string = '';
  private highlightListener?: MessageHighlightListener = undefined;
  private isDisposed: boolean = false;
  @State private inputStore?: MessageInputStore = undefined;
  @State private messageActionStore?: MessageActionStore = undefined;
  private resendDialogController?: CustomDialogController;
  @State private effectiveConfig: MessageListStyleProtocol = new ChatMessageListConfig();
  // ASR menu popup state
  @State private showAsrMenu: boolean = false;
  @State private asrMenuMessage?: MessageInfo = undefined;
  // Translation menu popup state
  @State private showTranslationMenu: boolean = false;
  @State private translationMenuMessage?: MessageInfo = undefined;
  // Classic action popup state (for popup style)
  @State private showClassicActionPopup: boolean = false;
  @State private compactActionPopupPlacement: Placement = Placement.Bottom;
  // Custom actions for classic popup
  customActions?: ClassicCustomActionItem[] = [];
  // Classic popup action callbacks
  onCopy?: (message: MessageInfo) => void;
  onRecall?: (message: MessageInfo) => void;
  onDelete?: (message: MessageInfo) => void;
  onForward?: (message: MessageInfo) => void;
  onMultiSelect?: (message: MessageInfo) => void;
  onDetail?: (message: MessageInfo) => void;
  onConvertToText?: (message: MessageInfo) => void;
  onTranslate?: (message: MessageInfo) => void;
  onQuote?: (message: MessageInfo) => void;
  onListenFromHere?: (message: MessageInfo) => void;
  onEmojiReaction?: (emoji: EmojiItem, message: MessageInfo) => void;
  onReactionEmojiClick?: (reaction: MessageReaction, message: MessageInfo) => void;
  onExpandEmojiPicker?: (message: MessageInfo) => void;

  aboutToAppear() {
    this.isDisposed = false;
    if (this.config) {
      this.effectiveConfig = this.config;
    }
    this.showAvatar = this.initialShowAvatar;
    this.updateAvatarVisibility();
    this.downloadMessageViewSource(this.message);

    if ((this.message.status === MessageStatus.REVOKED || this.message.status === MessageStatus.VIOLATION)
      && this.showClassicActionPopup) {
      this.showClassicActionPopup = false;
    }
    // Initialize MessageInputStore for resending messages
    const conversationID = this.getConversationID();
    if (conversationID.length > 0) {
      this.inputStore = MessageInputStore.create(conversationID);
      this.messageActionStore = MessageActionStore.create(this.message);
    }
    this.registerHighlightListener();
    if (this.isHighlighted) {
      this.scheduleHighlightAnimation(undefined, true);
    }
  }

  aboutToDisappear() {
    this.isDisposed = true;
    this.unregisterHighlightListener();
    this.stopHighlightAnimation();
  }

  public refreshConfig(): void {
    this.updateAvatarVisibility();
  }

  private onInitialShowAvatarChanged(): void {
    this.showAvatar = this.initialShowAvatar;
    this.updateAvatarVisibility();
  }

  private onLegacyIsHighlightedChanged(): void {
    if (this.isHighlighted) {
      this.scheduleHighlightAnimation(undefined, false);
    } else {
      this.stopHighlightAnimation();
    }
  }

  private registerHighlightListener(): void {
    if (!this.highlightManager || !this.message?.msgID) {
      return;
    }
    this.unregisterHighlightListener();
    const msgID = this.message.msgID;
    let isDuringRegistration = true;
    const listener = new MessageItemHighlightListener(
      (targetID: string, token: number): void => {
        if (targetID !== this.message?.msgID) {
          return;
        }
        this.scheduleHighlightAnimation(token, isDuringRegistration);
      },
      (): void => {
        this.stopHighlightAnimation();
      }
    );
    this.registeredHighlightMessageID = msgID;
    this.highlightListener = listener;
    this.highlightManager.register(msgID, listener);
    isDuringRegistration = false;
  }

  private unregisterHighlightListener(): void {
    if (this.highlightManager && this.highlightListener && this.registeredHighlightMessageID.length > 0) {
      this.highlightManager.unregister(this.registeredHighlightMessageID, this.highlightListener);
    }
    this.registeredHighlightMessageID = '';
    this.highlightListener = undefined;
  }

  private supportsHighlight(): boolean {
    return !this.isCenteredStandaloneMessage();
  }

  private scheduleHighlightAnimation(token?: number, deferFrame: boolean = false): void {
    if (this.isDisposed || !this.message?.msgID) {
      return;
    }
    const msgID = this.message.msgID;
    if (!this.supportsHighlight()) {
      if (token !== undefined) {
        this.highlightManager?.markConsumed(msgID, token);
        this.highlightManager?.completeHighlight(msgID, token);
      }
      return;
    }

    this.stopHighlightAnimation();
    if (token !== undefined) {
      this.highlightManager?.markConsumed(msgID, token);
    }
    const generation = this.highlightGeneration;

    if (deferFrame) {
      this.highlightStartTimer = setTimeout(() => {
        this.highlightStartTimer = undefined;
        if (!this.isDisposed && this.highlightGeneration === generation) {
          this.playHighlightFlash(generation, msgID, token);
        }
      }, 16);
      return;
    }
    this.playHighlightFlash(generation, msgID, token);
  }

  private clearPendingHighlight(): void {
    this.pendingHighlightGeneration = 0;
    this.pendingHighlightMsgID = '';
    this.pendingHighlightToken = undefined;
    if (this.highlightPendingAreaTimer !== undefined) {
      clearTimeout(this.highlightPendingAreaTimer);
      this.highlightPendingAreaTimer = undefined;
    }
  }

  private playHighlightFlash(generation: number, msgID: string, token?: number): void {
    if (this.isDisposed || this.highlightGeneration !== generation) {
      return;
    }
    if (this.messageBubbleWidth <= 0 || this.messageBubbleHeight <= 0) {
      this.clearPendingHighlight();
      this.pendingHighlightGeneration = generation;
      this.pendingHighlightMsgID = msgID;
      this.pendingHighlightToken = token;
      this.highlightPendingAreaTimer = setTimeout(() => {
        this.highlightPendingAreaTimer = undefined;
        if (this.pendingHighlightGeneration !== generation) {
          return;
        }
        this.pendingHighlightGeneration = 0;
        this.pendingHighlightMsgID = '';
        this.pendingHighlightToken = undefined;
        if (!this.isDisposed && this.highlightGeneration === generation &&
          this.messageBubbleWidth > 0 && this.messageBubbleHeight > 0) {
          this.playHighlightFlash(generation, msgID, token);
        } else if (token !== undefined) {
          this.highlightManager?.completeHighlight(msgID, token);
        }
      }, HIGHLIGHT_WAIT_AREA_TIMEOUT_MS);
      return;
    }
    const bubbleColor: ResourceColor = this.isMergedDisplay()
      ? Color.Transparent
      : this.getBubbleBackgroundColor();
    const spec = resolveBubbleHighlightSpec(bubbleColor, this.themeState.colors.textColorWarning);
    this.highlightOverlayColor = spec.color;
    this.highlightOverlayOpacity = 0;

    try {
      const uiContext = this.getUIContext();
      const animator = uiContext.createAnimator({
        duration: HIGHLIGHT_TOTAL_DURATION_MS,
        easing: 'linear',
        delay: 0,
        fill: 'none',
        direction: 'normal',
        iterations: 1,
        begin: 0,
        end: HIGHLIGHT_TOTAL_SEGMENTS
      });
      this.highlightAnimator = animator;
      animator.onFrame = (phase: number): void => {
        uiContext.runScopedTask(() => {
          if (this.isDisposed || this.highlightGeneration !== generation || this.highlightAnimator !== animator) {
            return;
          }
          this.highlightOverlayOpacity = computeHighlightFlashOpacity(phase, spec.maxAlpha);
        });
      };
      animator.onFinish = (): void => {
        uiContext.runScopedTask(() => {
          if (this.highlightGeneration !== generation || this.highlightAnimator !== animator) {
            return;
          }
          this.highlightAnimator = undefined;
          this.highlightOverlayOpacity = 0;
          if (token !== undefined) {
            this.highlightManager?.completeHighlight(msgID, token);
          }
        });
      };
      animator.onCancel = (): void => {
        uiContext.runScopedTask(() => {
          if (this.highlightAnimator === animator) {
            this.highlightAnimator = undefined;
          }
          if (this.highlightGeneration === generation) {
            this.highlightOverlayOpacity = 0;
          }
        });
      };
      animator.play();
    } catch (_error) {
      this.highlightAnimator = undefined;
      this.highlightOverlayOpacity = 0;
      if (token !== undefined) {
        this.highlightManager?.completeHighlight(msgID, token);
      }
    }
  }

  private stopHighlightAnimation(): void {
    this.highlightGeneration++;
    this.clearPendingHighlight();
    if (this.highlightStartTimer !== undefined) {
      clearTimeout(this.highlightStartTimer);
      this.highlightStartTimer = undefined;
    }
    const animator = this.highlightAnimator;
    this.highlightAnimator = undefined;
    if (animator) {
      try {
        animator.cancel();
      } catch (_error) {
      }
    }
    this.highlightOverlayOpacity = 0;
  }

  private getConversationID(): string {
    if (this.message.conversationType === ConversationType.GROUP) {
      return `group_${this.message.to}`;
    }
    const currentUserID = LoginStore.shared().state.loginUserInfo?.userID ?? '';
    const peerID = this.message.isSentBySelf ? this.message.to : this.message.from.userID;
    if (peerID.length === 0 || peerID === currentUserID) {
      return '';
    }
    return `c2c_${peerID}`;
  }

  /**
   * Create MessageRenderContext for the current message
   */
  private createRenderContext(msg?: MessageInfo, isInMergedDetailView?: boolean): MessageRenderContext {
    return {
      message: msg ?? this.message,
      messageListStore: this.messageListStore,
      config: this.effectiveConfig,
      isInMergedDetailView: isInMergedDetailView ?? (this.displayMode === MessageDisplayMode.Merged),
      asrDisplayManager: this.asrDisplayManager,
      onAsrBubbleLongPress: this.onAsrBubbleLongPress
    };
  }

  downloadMessageViewSource(message: MessageInfo) {
    if (!message) {
      return;
    }

    try {
      if (message.messageType === MessageType.IMAGE) {
        MessageActionStore.create(message).downloadMedia(MediaQuality.THUMBNAIL, new CompletionHandlerAdapter(() => {
          console.info('[MessageItem] Successfully downloaded thumb image');
        }, (code: number, desc: string) => {
          console.error('[MessageItem] Failed to download thumb image:', code, desc);
        }));
      } else if (message.messageType === MessageType.VIDEO) {
        MessageActionStore.create(message).downloadMedia(MediaQuality.THUMBNAIL, new CompletionHandlerAdapter(() => {
          console.info('[MessageItem] Successfully downloaded video snapshot');
        }, (code: number, desc: string) => {
          console.error('[MessageItem] Failed to download video snapshot:', code, desc);
        }));
      } else if (message.messageType === MessageType.AUDIO) {
        MessageActionStore.create(message).downloadMedia(MediaQuality.ORIGINAL, new CompletionHandlerAdapter(() => {
          console.info('[MessageItem] Successfully downloaded sound');
        }, (code: number, desc: string) => {
          console.error('[MessageItem] Failed to download sound:', code, desc);
        }));
      } else if (message.messageType === MessageType.FILE) {
        console.info('[MessageItem] File message, not downloading automatically');
      }
    } catch (error) {
      console.error('[MessageItem] Error in downloadMessageViewSource:', error);
    }
  }

  @Builder
  AvatarView(url?: string, sideName?: string) {
    if (this.shouldShowAvatarValue) {
      Stack() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            name: sideName ?? (this.message.from?.userID || ''),
            url: url || '',
          },
          avatarSize: AvatarSize.M
        })
      }
      .width(40)
      .height(40)
      .gesture(
        GestureGroup(GestureMode.Exclusive,
          LongPressGesture({ repeat: false, duration: 300 })
            .onAction(() => {
              if (!this.getEffectiveIsSelf() && this.onUserLongPress && this.message.from?.userID) {
                const userID = this.message.from.userID;
                const nickname = this.message.from.nickname || userID;
                this.onUserLongPress(userID, nickname);
              }
            }),
          TapGesture({ count: 1 })
            .onAction(() => {
              if (!this.getEffectiveIsSelf() && this.onUserClick && this.message.from?.userID) {
                this.onUserClick(this.message.from.userID);
              }
            })
        )
      )
    }
  }

  @Builder
  NicknameView() {
    Text(this.message.from?.nickname || this.message.from?.userID || '')
      .fontSize(12)
      .fontColor(this.themeState.colors.textColorSecondary)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .margin({ bottom: 4 })
  }

  private shouldShowNickname(isLeftSide: boolean): boolean {
    const configAllows: boolean = (isLeftSide
      ? this.effectiveConfig.isShowLeftNickname
      : this.effectiveConfig.isShowRightNickname) ?? false;
    return MessageItemDisplayPolicy.shouldShowNickname(configAllows, this.getEffectiveIsSelf(),
      this.message.conversationType === ConversationType.GROUP);
  }

  @Builder
  TimeInBubbleView() {
    if (this.shouldShowTimeInBubble(this.message) && this.message.timestamp) {
      Text(this.formatTimeInBubble(this.message.timestamp))
        .fontSize(10)
        .fontColor(this.message.isSentBySelf ?
        this.themeState.colors.textColorTertiary:
          this.themeState.colors.textColorTertiary)
        .margin({ top: 4 })
        .padding({right:4})
        .alignSelf(ItemAlign.End)
    }
  }

  private formatTimeInBubble(timestamp: number): string {
    const date = new Date(timestamp * 1000);
    const hours = date.getHours().toString().padStart(2, '0');
    const minutes = date.getMinutes().toString().padStart(2, '0');
    return `${hours}:${minutes}`;
  }

  private shouldShowTimeInBubble(message: MessageInfo): boolean {
    return (this.effectiveConfig.isShowTimeInBubble ?? false) && message.messageType === MessageType.TEXT;
  }

  private shouldShowInlineTime(): boolean {
    return this.displayMode === MessageDisplayMode.Merged && !!this.message.timestamp;
  }

  private resolveInlineTimeText(): string {
    return MessageListTimeGroupingPolicy.formatTimestamp(this.message.timestamp) ?? '';
  }

  private isMergedDisplay(): boolean {
    return this.displayMode === MessageDisplayMode.Merged;
  }

  private shouldHideBubbleBackground(): boolean {
    return MessageBubbleBackgroundFactory.shouldHideBubbleBackground(this.message, this.isMergedDisplay());
  }

  /**
   * Get bubble background color based on message type and display mode
   */
  private getBubbleBackgroundColor(): ResourceColor {
    return MessageBubbleBackgroundFactory.resolveBackgroundColor(this.message, this.getEffectiveIsSelf(),
      this.themeState.colors, this.isMergedDisplay());
  }

  /**
   * Get bubble border color (same as background color)
   */
  private getBubbleBorderColor(): ResourceColor {
    return MessageBubbleBackgroundFactory.resolveBorderColor(this.message, this.getEffectiveIsSelf(),
      this.themeState.colors, this.isMergedDisplay());
  }

  /**
   * Get bubble border width
   */
  private getBubbleBorderWidth(): number {
    return MessageBubbleBackgroundFactory.resolveBorderWidth(this.message);
  }

  /**
   * Get bubble corner radiuses based on the side where the avatar is shown.
   */
  private getBubbleBorderRadiuses(isRightSide: boolean): LocalizedBorderRadiuses {
    return MessageBubbleBackgroundFactory.resolveBorderRadiuses(this.message, isRightSide);
  }

  /**
   * Handle long press based on message action style
   * For 'popup' style: show classic popup
   * For 'dialog' style: call onLongPress callback (default behavior)
   */
  private handleMessageLongPress() {
    // Streaming chatbot answers and interrupt signals are not interactive until finished.
    if (!ChatbotMessageActionPolicy.isInteractionEnabled(this.message)) {
      return;
    }
    if (this.effectiveConfig.messageActionStyle === 'popup') {
      if (this.usesBubbleActionPopup()) {
        this.compactActionPopupPlacement = this.messageBubbleTop - this.messageListTop >=
          COMPACT_ACTION_POPUP_TOP_CLEARANCE ? Placement.Top : Placement.Bottom;
      }
      this.showClassicActionPopup = true;
    } else {
      // Default: call onLongPress callback
      if (this.onLongPress) {
        this.onLongPress(this.message);
      }
    }
  }

  private handleItemTapForDismiss() {
    const eventData: Record<string, Object> = {};
    eventData['source'] = 'MessageItem';
    eventData['event'] = 'onBlankAreaClick';
    eventData['reason'] = 'tapMessageRow';
    EventBus.getInstance().post('onBlankAreaClick', eventData);
  }

  /**
   * Classic Action Popup Builder for bindPopup
   */
  @Builder
  ClassicActionPopupBuilder() {
    ClassicMessageActionPopup({
      message: this.message,
      messageListStore: this.messageListStore,
      config: this.effectiveConfig,
      asrDisplayManager: this.asrDisplayManager,
      translationDisplayManager: this.translationDisplayManager,
      customActions: this.customActions,
      onCopy: () => {
        if (this.onCopy) {
          this.onCopy(this.message);
        }
      },
      onRecall: () => {
        if (this.onRecall) {
          this.onRecall(this.message);
        }
      },
      onDelete: () => {
        if (this.onDelete) {
          this.onDelete(this.message);
        }
      },
      onForward: () => {
        if (this.onForward) {
          this.onForward(this.message);
        }
      },
      onMultiSelect: () => {
        if (this.onMultiSelect) {
          this.onMultiSelect(this.message);
        }
      },
      onDetail: () => {
        if (this.onDetail) {
          this.onDetail(this.message);
        }
      },
      onConvertToText: () => {
        if (this.onConvertToText) {
          this.onConvertToText(this.message);
        }
      },
      onListenFromHere: () => {
        if (this.onListenFromHere) {
          this.onListenFromHere(this.message);
        }
      },
      onTranslate: () => {
        if (this.onTranslate) {
          this.onTranslate(this.message);
        }
      },
      onQuote: () => {
        if (this.onQuote) {
          this.onQuote(this.message);
        }
      },
      onEmojiReaction: (emoji: EmojiItem) => {
        if (this.onEmojiReaction) {
          this.onEmojiReaction(emoji, this.message);
        }
      },
      onExpandEmojiPicker: () => {
        if (this.onExpandEmojiPicker) {
          this.onExpandEmojiPicker(this.message);
        }
      },
      onClose: () => {
        this.showClassicActionPopup = false;
      }
    })
  }

  private shouldShowOutsideReadReceipt(): boolean {
    const isMerged = this.displayMode === MessageDisplayMode.Merged;
    if (isMerged) return false;
    return MessageUtils.shouldShowReadReceipt(
      this.message,
      this.effectiveConfig.enableReadReceipt ?? AppBuilderConfig.getInstance().enableReadReceipt,
      isMerged
    );
  }

  @Builder
  ReadReceiptLabel() {
    if (this.shouldShowOutsideReadReceipt()) {
      Text(this.getReadReceiptText())
        .fontSize(12)
        .fontColor(this.getReadReceiptColor())
        .fontWeight(FontWeight.Regular)
        .margin({ left: 4, right: 4 })
        .onClick(() => {
          const isGroup = this.message.conversationType === ConversationType.GROUP;
          if (isGroup && this.onDetail) {
            this.onDetail(this.message);
          }
        })
    }
  }

  private shouldShowSendingIndicator(): boolean {
    return this.getEffectiveIsSelf() &&
      this.message.status === MessageStatus.SENDING;
  }

  private getReadReceiptText(): string {
    const labelInfo: ReadReceiptLabelInfo | null = MessageUtils.getReadReceiptLabelInfo(this.message);
    return labelInfo?.text ?? '';
  }

  private getReadReceiptColor(): ResourceColor {
    const labelInfo: ReadReceiptLabelInfo | null = MessageUtils.getReadReceiptLabelInfo(this.message);
    if (labelInfo?.isHighlight) {
      return this.themeState.colors.textColorLink;
    }
    return this.themeState.colors.textColorTertiary;
  }

  private getMessageEffectiveIsSelf(message: MessageInfo): boolean {
    if (isCallingC2C(message)) {
      const callingProvider = new CallingMessageDataProvider(message);
      return callingProvider.direction === CallMessageDirection.outcoming;
    }
    return message.isSentBySelf ?? false;
  }

  private parseAreaDimension(value: Length): number {
    if (typeof value === 'number') {
      return value;
    }
    if (typeof value === 'string') {
      return Number.parseFloat(value);
    }
    return Number.NaN;
  }

  private updateMessageBubbleArea(area: Area): void {
    const width = this.parseAreaDimension(area.width);
    const height = this.parseAreaDimension(area.height);
    const top = this.parseAreaDimension(area.globalPosition.y ?? Number.NaN);
    if (Number.isFinite(top)) {
      this.messageBubbleTop = top;
    }
    if (!Number.isNaN(width) && width > 0 && width !== this.messageBubbleWidth) {
      this.messageBubbleWidth = width;
    }
    if (!Number.isNaN(height) && height > 0 && height !== this.messageBubbleHeight) {
      this.messageBubbleHeight = height;
    }
    if (this.pendingHighlightGeneration > 0 &&
      this.pendingHighlightGeneration === this.highlightGeneration &&
      this.messageBubbleWidth > 0 && this.messageBubbleHeight > 0) {
      const generation = this.pendingHighlightGeneration;
      const msgID = this.pendingHighlightMsgID;
      const token = this.pendingHighlightToken;
      this.clearPendingHighlight();
      this.playHighlightFlash(generation, msgID, token);
    }
  }

  private getHiddenBubbleHighlightRadius(message: MessageInfo): number {
    if (message.messageType === MessageType.CUSTOM) {
      return HIGHLIGHT_CUSTOM_CARD_CORNER_RADIUS_VP;
    }
    return HIGHLIGHT_MEDIA_CORNER_RADIUS_VP;
  }

  private usesBubbleActionPopup(): boolean {
    return this.effectiveConfig.isSupportReaction === false;
  }

  private isClassicActionPopupVisible(): boolean {
    return this.showClassicActionPopup &&
      this.effectiveConfig.messageActionStyle === 'popup' &&
      this.message.status !== MessageStatus.REVOKED && this.message.status !== MessageStatus.VIOLATION;
  }

  private getActionPopupArrowOffset(): number {
    const avatarPlaceholder = this.shouldShowAvatarValue
      ? 40 + (this.effectiveConfig.avatarSpacing ?? 8)
      : 0;
    const bubbleHalfWidth = this.messageBubbleWidth / 2;
    const popupWidth = getClassicMessageActionPopupWidth();
    const offset = this.getEffectiveIsSelf()
      ? popupWidth - avatarPlaceholder - bubbleHalfWidth
      : avatarPlaceholder + bubbleHalfWidth;
    // Keep the arrow inside the popup even when the popup is narrowed on small screens.
    return Math.min(Math.max(0, offset), popupWidth);
  }

  @Builder
  MessageBubble(message: MessageInfo) {

    if (message.messageType === MessageType.TIPS ||
      (message.messageType === MessageType.CUSTOM && !isCallingC2C(message) &&
        !isBusinessCustomMessage(message) && !isChatbotVisualMessage(message))) {

      Text("")
        .width(0)
        .height(0)
    } else if (MessageBubbleBackgroundFactory.shouldHideBubbleBackground(message, this.isMergedDisplay())) {
      Column() {
        GetMessageView(this.createRenderContext(message));
        this.TimeInBubbleView();
      }
      .padding({ bottom: this.shouldShowTimeInBubble(message) ? 4 : 0 })
      .alignItems(this.getMessageEffectiveIsSelf(message) ? HorizontalAlign.End : HorizontalAlign.Start)
      .clip(true)
      .overlay(this.BubbleHighlightOverlay(this.getHiddenBubbleHighlightRadius(message)), { align: Alignment.TopStart })
      .onAreaChange((_old: Area, area: Area): void => {
        this.updateMessageBubbleArea(area);
      })
    } else if (this.getMessageEffectiveIsSelf(message)) {
      Column() {
        Column() {
          Column() {
            GetMessageView(this.createRenderContext(message));
            this.TimeInBubbleView();
          }
          .borderRadius(this.getBubbleBorderRadiuses(true))
          .backgroundColor(this.getBubbleBackgroundColor())
          .borderColor(this.getBubbleBorderColor())
          .padding({ bottom: this.shouldShowTimeInBubble(message) ? 4 : 0 })
          .alignItems(HorizontalAlign.End)
          .clip(true)
          .overlay(this.BubbleHighlightOverlay(this.getBubbleBorderRadiuses(true)), { align: Alignment.TopStart })
          .onAreaChange((_old: Area, area: Area): void => {
            this.updateMessageBubbleArea(area);
          })
        }
        .overlay(this.isMergedDisplay() ? undefined : this.BubbleTail(true),
          { align: Alignment.TopEnd, offset: { x: BUBBLE_TAIL_WIDTH - BUBBLE_TAIL_INSET, y: BUBBLE_TAIL_OFFSET_Y } })
      }
      .flexShrink(1)
      .alignItems(HorizontalAlign.End)
    } else {
      Column() {
        Column() {
          Column() {
            GetMessageView(this.createRenderContext(message));
            this.TimeInBubbleView();
          }
          .backgroundColor(this.getBubbleBackgroundColor())
          .borderRadius(this.getBubbleBorderRadiuses(false))
          .padding({ bottom: this.shouldShowTimeInBubble(message) ? 4 : 0 })
          .alignItems(HorizontalAlign.Start)
          .clip(true)
          .overlay(this.BubbleHighlightOverlay(this.getBubbleBorderRadiuses(false)), { align: Alignment.TopStart })
          .onAreaChange((_old: Area, area: Area): void => {
            this.updateMessageBubbleArea(area);
          })
        }
        .overlay(this.isMergedDisplay() ? undefined : this.BubbleTail(false),
          { align: Alignment.TopStart, offset: { x: -(BUBBLE_TAIL_WIDTH - BUBBLE_TAIL_INSET), y: BUBBLE_TAIL_OFFSET_Y } })
      }
      .flexShrink(1)
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  private BubbleWithActionPopup() {
    // Anchor to the message, not its full-width row. ArkUI centers the arrow by default.
    Column() {
      this.MessageBubble(this.message)
    }
    .flexShrink(1)
    .bindPopup(this.isClassicActionPopupVisible(), {
      builder: this.ClassicActionPopupBuilder,
      placement: this.compactActionPopupPlacement,
      targetSpace: COMPACT_ACTION_POPUP_GAP,
      enableArrow: true,
      mask: false,
      radius: 8,
      popupColor: CLASSIC_POPUP_BACKGROUND,
      backgroundBlurStyle: BlurStyle.NONE,
      shadow: { radius: 8, color: '#33000000', offsetX: 0, offsetY: 2 },
      onStateChange: (event) => {
        if (!event.isVisible) {
          this.showClassicActionPopup = false;
        }
      }
    })
  }

  @Builder
  BubbleHighlightOverlay(borderRadius: Length | BorderRadiuses | LocalizedBorderRadiuses) {
    Column()
      .width(this.messageBubbleWidth)
      .height(this.messageBubbleHeight)
      .borderRadius(borderRadius)
      .backgroundColor(this.highlightOverlayColor)
      .opacity(this.highlightOverlayOpacity)
      .visibility(this.highlightOverlayOpacity > 0 && this.messageBubbleWidth > 0 && this.messageBubbleHeight > 0
        ? Visibility.Visible : Visibility.Hidden)
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  BubbleTail(isSelf: boolean) {
    Path()
      .width(BUBBLE_TAIL_WIDTH)
      .height(BUBBLE_TAIL_HEIGHT)
      .commands(this.bubbleTailCommands(isSelf))
      .fill(MessageBubbleBackgroundFactory.resolveBackgroundColor(this.message, isSelf, this.themeState.colors,
        this.isMergedDisplay()))
      .stroke(Color.Transparent)
  }

  private bubbleTailCommands(isSelf: boolean): string {
    const width = vp2px(BUBBLE_TAIL_WIDTH);
    const height = vp2px(BUBBLE_TAIL_HEIGHT);
    const halfHeight = height / 2;
    return isSelf ? `M0 0 L${width} ${halfHeight} L0 ${height} Z` :
      `M${width} 0 L0 ${halfHeight} L${width} ${height} Z`;
  }

  @Builder
  QuoteBubble(message: MessageInfo, isLeftSide: boolean) {
    if (message.quoteInfo) {
      Column() {
        MessageQuoteBubbleView({
          quoteInfo: message.quoteInfo,
          onQuoteClick: () => {
            EventBus.getInstance().post(MessageQuoteEvent.LOCATE_QUOTED_MESSAGE, {
              'msgID': message.quoteInfo!.msgID,
              'sequence': message.quoteInfo!.sequence,
              'timestamp': message.quoteInfo!.timestamp,
              'quoteStatus': message.quoteInfo!.status,
              'returnMsgID': message.msgID
            });
          }
        })
      }
      .margin({ top: 4 })
      .alignItems(isLeftSide ? HorizontalAlign.Start : HorizontalAlign.End)
    }
  }

  /**
   * Check if ASR text bubble should be shown
   * Returns true if converting or if has asrText and is expanded
   */
  private shouldShowAsrBubble(message: MessageInfo): boolean {
    if (message.messageType !== MessageType.AUDIO) {
      return false;
    }
    
    const _ = this.asrDisplayManager.version;
    
    const isConverting = this.asrDisplayManager.isConverting(message.msgID);
    if (isConverting) {
      return true;
    }
    
    const isExpanded = this.asrDisplayManager.isExpanded(message.msgID);
    if (!isExpanded) {
      return false;
    }
    
    const audioPayload = message.messagePayload as AudioMessagePayload | undefined;
    const asrText = audioPayload?.asrText ?? '';
    return asrText.length > 0;
  }

  /**
   * Check if translation text bubble should be shown
   * Returns true if translating or if has translatedText and is expanded
   */
  private shouldShowTranslationBubble(message: MessageInfo): boolean {
    if (message.messageType !== MessageType.TEXT) {
      return false;
    }
    
    const _ = this.translationDisplayManager.version;
    
    const isTranslating = this.translationDisplayManager.isTranslating(message.msgID);
    if (isTranslating) {
      return true;
    }
    
    const isExpanded = this.translationDisplayManager.isExpanded(message.msgID);
    if (!isExpanded) {
      return false;
    }
    
    const translatedText = this.getTranslatedText(message);
    return translatedText.length > 0;
  }

  private getTranslatedText(message: MessageInfo): string {
    const textPayload = message.messagePayload as TextMessagePayload | undefined;
    const translatedTextMapRaw = textPayload?.translatedText;
    const translatedTextMap: Record<string, string> = {};
    if (translatedTextMapRaw) {
      translatedTextMapRaw.forEach((value: string, key: string) => {
        translatedTextMap[key] = value;
      });
    }
    const originalText = textPayload?.text ?? '';
    if (originalText.length === 0) {
      return '';
    }
    const translated = translatedTextMap[originalText];
    if (translated && translated.length > 0) {
      return translated;
    }
    const splitResult = TranslationTextParser.splitTextByEmojiAndAtUsers(originalText, undefined);
    if (!splitResult) {
      return '';
    }
    const hasTranslatedFragment = splitResult.text.some((text: string) => translatedTextMap[text] !== undefined);
    if (!hasTranslatedFragment) {
      return '';
    }
    const replacedText = TranslationTextParser.replacedStringWithArray(
      splitResult.result,
      splitResult.textIndex,
      translatedTextMap
    );
    return replacedText ?? '';
  }

  /**
   * ASR Text Bubble - Separate bubble below voice message
   */
  @Builder
  AsrTextBubble(message: MessageInfo) {
    Column() {
      if (this.asrDisplayManager?.isConverting(message.msgID) ?? false) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(this.themeState.colors.textColorPrimary)
      } else {
        Text((message.messagePayload as AudioMessagePayload | undefined)?.asrText ?? '')
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorPrimary)
      }
    }
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(this.themeState.colors.bgColorBubbleReciprocal)
    .borderRadius(12)
    .margin({ top: 10 })
    .bindPopup(this.showAsrMenu && this.asrMenuMessage?.msgID === message.msgID, {
      builder: this.AsrTextMenuBuilder,
      placement: message.isSentBySelf ? Placement.TopRight : Placement.TopLeft,
      enableArrow: false,
      radius: 5,
      popupColor: Color.Transparent,
      backgroundBlurStyle: BlurStyle.NONE,
      shadow: { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 },
      onStateChange: (e) => {
        if (!e.isVisible) {
          this.showAsrMenu = false;
          this.asrMenuMessage = undefined;
        }
      }
    })
    .gesture(
      LongPressGesture()
        .onAction(() => {
          if (!this.asrDisplayManager.isConverting(message.msgID)) {
            this.asrMenuMessage = message;
            this.showAsrMenu = true;
          }
        })
    )
  }

  /**
   * Translation Text Bubble - Separate bubble below text message
   * Mirrors SwiftUI implementation with translation tips at bottom
   */
  @Builder
  TranslationTextBubble(message: MessageInfo) {
    Column() {
      if (this.translationDisplayManager?.isTranslating(message.msgID) ?? false) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(this.themeState.colors.textColorPrimary)
      } else {
        Column({ space: 6 }) {
          Text() {
            ForEach(EmojiDataManager.parseEmojiText(this.getTranslatedText(message)), 
              (segment: EmojiTextSegment, index: number) => {
              if (segment.type === 'text') {
                Span(segment.content)
              } else if (segment.type === 'emoji' && segment.imageFile) {
                ImageSpan(EmojiDataManager.getEmojiImageResource(segment.imageFile))
                  .width(20)
                  .height(20)
                  .objectFit(ImageFit.Contain)
                  .verticalAlign(ImageSpanAlignment.CENTER)
              }
            }, (segment: EmojiTextSegment, index: number) => `${segment.type}_${index}_${segment.content}`)
          }
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorPrimary)
          .textOverflow({ overflow: TextOverflow.None })
          .maxLines(999)
          .wordBreak(WordBreak.BREAK_ALL)
          
          Row({ space: 4 }) {
            Image($rawfile('basecomponent/check_circle_filled.svg'))
              .width(10)
              .height(10)
              .fillColor(this.themeState.colors.textColorTertiary)
            
            Text($r('app.string.messagelist_translation_tips'))
              .fontSize(10)
              .fontColor(this.themeState.colors.textColorTertiary)
          }
          .alignSelf(ItemAlign.Start)
        }
        .alignItems(HorizontalAlign.Start)
      }
    }
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(this.themeState.colors.bgColorBubbleReciprocal)
    .borderRadius(12)
    .margin({ top: 10 })
    .bindPopup(this.showTranslationMenu && this.translationMenuMessage?.msgID === message.msgID, {
      builder: this.TranslationTextMenuBuilder,
      placement: message.isSentBySelf ? Placement.TopRight : Placement.TopLeft,
      enableArrow: false,
      radius: 5,
      popupColor: Color.Transparent,
      backgroundBlurStyle: BlurStyle.NONE,
      shadow: { radius: 0, color: Color.Transparent, offsetX: 0, offsetY: 0 },
      onStateChange: (e) => {
        if (!e.isVisible) {
          this.showTranslationMenu = false;
          this.translationMenuMessage = undefined;
        }
      }
    })
    .gesture(
      LongPressGesture()
        .onAction(() => {
          if (!this.translationDisplayManager.isTranslating(message.msgID)) {
            this.translationMenuMessage = message;
            this.showTranslationMenu = true;
          }
        })
    )
  }

  /**
   * ASR Text Menu Builder - Floating menu for ASR text bubble
   */
  @Builder
  AsrTextMenuBuilder() {
    AuxiliaryTextPopupMenu({
      menuItems: [
        // Hide button - temporarily hidden, will be re-enabled in future version
        {
          text: $r('app.string.action_hide'),
          icon: $rawfile('messagelist/icon_extion_delete.svg'),
          hidden: true,
          onClick: () => {
            if (this.asrMenuMessage) {
              this.asrDisplayManager.collapse(this.asrMenuMessage.msgID);
            }
            this.showAsrMenu = false;
            this.asrMenuMessage = undefined;
          }
        },
        // Forward button
        {
          text: $r('app.string.action_forward'),
          icon: $rawfile('messagelist/icon_extion_forward.svg'),
          useIntrinsicIconColor: true,
          onClick: () => {
            if (this.asrMenuMessage && this.onAsrBubbleLongPress) {
              this.onAsrBubbleLongPress(this.asrMenuMessage);
            }
            this.showAsrMenu = false;
            this.asrMenuMessage = undefined;
          }
        },
        // Copy button
        {
          text: $r('app.string.action_copy'),
          icon: $rawfile('messagelist/icon_extion_copy.svg'),
          onClick: () => {
            if (this.asrMenuMessage) {
              const audioPayload = this.asrMenuMessage.messagePayload as AudioMessagePayload | undefined;
              const asrText = audioPayload?.asrText ?? '';
              if (asrText.length > 0) {
                this.copyAsrText(asrText);
              }
            }
            this.showAsrMenu = false;
            this.asrMenuMessage = undefined;
          }
        }
      ]
    })
  }

  /**
   * Copy ASR text to clipboard
   */
  private copyAsrText(asrText: string) {
    if (!asrText || asrText.length === 0) {
      return;
    }

    let pasteData = clipboard.createData(clipboard.MIMETYPE_TEXT_PLAIN, asrText);
    let systemPasteboard = clipboard.getSystemPasteboard();
    systemPasteboard.setData(pasteData, (err) => {
      if (err) {
        console.error('[MessageItem] Copy ASR text failed:', err);
        Toast.info($r('app.string.messagelist_copy_failed'), this.getUIContext());
      } else {
        Toast.info($r('app.string.messagelist_copied'), this.getUIContext());
      }
    });
  }

  /**
   * Translation Text Menu Builder - Floating menu for translation text bubble
   */
  @Builder
  TranslationTextMenuBuilder() {
    AuxiliaryTextPopupMenu({
      menuItems: [
        // Hide button - temporarily hidden, will be re-enabled in future version
        {
          text: $r('app.string.action_hide'),
          icon: $rawfile('messagelist/icon_extion_delete.svg'),
          hidden: true,
          onClick: () => {
            if (this.translationMenuMessage) {
              // Collapse translation display
              this.translationDisplayManager.collapse(this.translationMenuMessage.msgID);
            }
            this.showTranslationMenu = false;
            this.translationMenuMessage = undefined;
          }
        },
        // Forward button
        {
          text: $r('app.string.action_forward'),
          icon: $rawfile('messagelist/icon_extion_forward.svg'),
          useIntrinsicIconColor: true,
          onClick: () => {
            if (this.translationMenuMessage && this.onTranslationBubbleLongPress) {
              // Forward translated text - need to call MessageList method
              this.onTranslationBubbleLongPress(this.translationMenuMessage);
            }
            this.showTranslationMenu = false;
            this.translationMenuMessage = undefined;
          }
        },
        // Copy button
        {
          text: $r('app.string.action_copy'),
          icon: $rawfile('messagelist/icon_extion_copy.svg'),
          onClick: () => {
            if (this.translationMenuMessage) {
              const translatedText = this.getTranslatedText(this.translationMenuMessage);
              if (translatedText.length > 0) {
                this.copyTranslatedText(translatedText);
              }
            }
            this.showTranslationMenu = false;
            this.translationMenuMessage = undefined;
          }
        }
      ]
    })
  }

  /**
   * Copy translated text to clipboard
   */
  private copyTranslatedText(translatedText: string) {
    if (!translatedText || translatedText.length === 0) {
      return;
    }

    let pasteData = clipboard.createData(clipboard.MIMETYPE_TEXT_PLAIN, translatedText);
    let systemPasteboard = clipboard.getSystemPasteboard();
    systemPasteboard.setData(pasteData, (err) => {
      if (err) {
        console.error('[MessageItem] Copy translated text failed:', err);
        Toast.info($r('app.string.messagelist_copy_failed'), this.getUIContext());
      } else {
        Toast.info($r('app.string.messagelist_copied'), this.getUIContext());
      }
    });
  }

  private getEffectiveIsSelf(): boolean {
    if (isCallingC2C(this.message)) {
      const callingProvider = new CallingMessageDataProvider(this.message);
      return callingProvider.direction === CallMessageDirection.outcoming;
    }
    return this.message?.isSentBySelf ?? false;
  }

  private getSideFaceURL(isSelfSide: boolean): string {
    const rawFaceURL = this.message?.rawMessage?.faceURL ?? '';
    if (!isCallingC2C(this.message)) {
      return rawFaceURL;
    }
    const loginUserID = LoginStore.shared().state.loginUserInfo?.userID ?? '';
    const loginAvatar = LoginStore.shared().state.loginUserInfo?.avatarURL ?? '';
    if (isSelfSide) {
      return loginAvatar;
    }
    const list: MessageInfo[] = this.messageListStore?.state?.messageList ?? [];
    for (let i = list.length - 1; i >= 0; i--) {
      const m: MessageInfo = list[i];
      if (!m) {
        continue;
      }
      const fromID = m.from?.userID ?? '';
      if (fromID.length > 0 && fromID !== loginUserID) {
        const url: string | undefined = m.rawMessage?.faceURL;
        if (url && url.length > 0) {
          return url;
        }
      }
    }
    if (this.message?.from?.userID && this.message.from.userID !== loginUserID && rawFaceURL.length > 0) {
      return rawFaceURL;
    }
    return rawFaceURL;
  }

  private getSideAvatarName(isSelfSide: boolean): string {
    const sideUserID = this.getSideUserID(isSelfSide);
    const fromUserID = this.message?.from?.userID ?? '';
    if (sideUserID === fromUserID) {
      return this.message?.from?.nickname?.trim() || sideUserID;
    }
    return sideUserID;
  }

  private getSideUserID(isSelfSide: boolean): string {
    const fromUserID = this.message?.from?.userID ?? '';
    if (!isCallingC2C(this.message)) {
      return fromUserID;
    }
    const loginUserID = LoginStore.shared().state.loginUserInfo?.userID ?? '';
    if (isSelfSide) {
      return loginUserID;
    }
    if (fromUserID.length > 0 && fromUserID !== loginUserID) {
      return fromUserID;
    }
    const list: MessageInfo[] = this.messageListStore?.state?.messageList ?? [];
    for (let i = list.length - 1; i >= 0; i--) {
      const m: MessageInfo = list[i];
      if (!m) {
        continue;
      }
      const id = m.from?.userID ?? '';
      if (id.length > 0 && id !== loginUserID) {
        return id;
      }
    }
    return fromUserID;
  }

  build() {
    Column() {
      if (this.effectiveConfig.alignment === MessageAlignment.LEFT) {
        this.MessageItemRow(true);
      } else if (this.effectiveConfig.alignment === MessageAlignment.RIGHT) {
        this.MessageItemRow(false);
      } else {
        this.MessageItemRow(!this.getEffectiveIsSelf());
      }
    }
    .enabled(!this.isMultiSelectMode)
  }

  private isRegisteredCustomMessage(): boolean {
    return MessageItemDisplayPolicy.isRegisteredCustomCard(this.message);
  }

  private isCenteredStandaloneMessage(): boolean {
    if (this.message.messageType === MessageType.TIPS) {
      return true;
    }
    return this.message.messageType === MessageType.CUSTOM && !isCallingC2C(this.message) &&
      !isBusinessCustomMessage(this.message);
  }

  private shouldRenderCenteredStandaloneMessage(): boolean {
    if (this.message.messageType === MessageType.TIPS) {
      return this.effectiveConfig.isShowSystemMessage === true;
    }
    return !shouldHideMessageEntirely(this.message);
  }

  @Builder
  CenteredStandaloneMessage() {
    if (this.shouldRenderCenteredStandaloneMessage()) {
      Row() {
        GetMessageView(this.createRenderContext());
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .margin({ bottom: 8 })
      .onClick(() => {
        this.handleItemTapForDismiss();
      })
    }
  }

  @Builder
  MessageItemRow(isLeftSide: boolean) {
    Column() {
      if (this.isCenteredStandaloneMessage()) {
        this.CenteredStandaloneMessage()
      } else {
        Row() {
          if (isLeftSide) {
            this.LeftAvatarSlot()
          }

          Column() {
            if (this.shouldShowNickname(isLeftSide)) {
              this.NicknameView()
            }

            Row() {
              if (!isLeftSide) {
                this.RightSideStatusCluster()
              }
              if (this.usesBubbleActionPopup()) {
                this.BubbleWithActionPopup()
              } else {
                this.MessageBubble(this.message)
              }
            }
            .alignItems(VerticalAlign.Bottom)
            .alignSelf(isLeftSide ? ItemAlign.Start : ItemAlign.End)

            if (this.shouldShowReactionBar(this.message)) {
              MessageReactionBar({
                message: this.message,
                reactionList: this.message.reactionList ?? [],
                isSentBySelf: !isLeftSide,
                isMediaBubble: MessageBubbleBackgroundFactory.shouldHideBubbleBackground(this.message, this.isMergedDisplay()),
                isClickable: !this.isMultiSelectMode && !this.isMergedDisplay(),
                onEmojiClick: (reaction: MessageReaction) => {
                  this.handleReactionChipClick(reaction);
                }
              })
            }

            this.QuoteBubble(this.message, isLeftSide)

            if (this.shouldShowAsrBubble(this.message)) {
              this.AsrTextBubble(this.message)
            }

            if (this.shouldShowTranslationBubble(this.message)) {
              this.TranslationTextBubble(this.message)
            }

            if (this.message.status === MessageStatus.VIOLATION && !this.isRegisteredCustomMessage()) {
              Text($r('app.string.messagelist_violation_warning'))
                .fontSize(12)
                .fontColor(this.themeState.colors.textColorError)
                .margin({ top: 4 })
            }
          }
          .flexShrink(1)
          .layoutWeight(this.shouldShowInlineTime() ? 1 : 0)
          .alignItems(isLeftSide ? HorizontalAlign.Start : HorizontalAlign.End)

          if (this.shouldShowInlineTime()) {
            Text(this.resolveInlineTimeText())
              .fontSize(12)
              .fontColor(this.themeState.colors.textColorSecondary)
              .maxLines(1)
              .margin({ left: 8 })
          }

          if (!isLeftSide) {
            this.RightAvatarSlot()
          }
        }
        .alignItems(VerticalAlign.Top)
        .width('100%')
        .justifyContent(isLeftSide ? FlexAlign.Start : FlexAlign.End)
        .onClick(() => {
          this.handleItemTapForDismiss();
        })
        .gesture(
          LongPressGesture({ repeat: false })
            .onAction((event: GestureEvent) => {
              console.log('[MessageItem] LongPress detected');
              this.handleMessageLongPress();
            })
        )
        .bindPopup(
          !this.usesBubbleActionPopup() && this.isClassicActionPopupVisible(),
          {
            builder: this.ClassicActionPopupBuilder,
            placement: this.getEffectiveIsSelf() ? Placement.TopRight : Placement.TopLeft,
            arrowOffset: this.getActionPopupArrowOffset(),
            offset: { x: 0, y: 0 },
            enableArrow: true,
            mask: false,
            radius: 8,
            popupColor: CLASSIC_POPUP_BACKGROUND,
            backgroundBlurStyle: BlurStyle.NONE,
            shadow: { radius: 8, color: '#33000000', offsetX: 0, offsetY: 2 },
            onStateChange: (e) => {
              if (!e.isVisible) {
                this.showClassicActionPopup = false;
              }
            }
          })
      }
    }
  }

  @Builder
  LeftAvatarSlot() {
    if (this.shouldShowAvatarValue && (this.effectiveConfig.isShowLeftAvatar ?? true)) {
      Stack() {
        this.AvatarView(this.getSideFaceURL(false), this.getSideAvatarName(false))
      }
      .margin({ right: this.effectiveConfig.avatarSpacing ?? 8 })
    } else if (this.effectiveConfig.isShowLeftAvatar ?? true) {
      Stack() {}
        .width(40)
        .height(40)
        .margin({ right: this.effectiveConfig.avatarSpacing ?? 8 })
    }
  }

  @Builder
  RightAvatarSlot() {
    if (this.shouldShowAvatarValue && (this.effectiveConfig.isShowRightAvatar ?? true)) {
      Stack() {
        this.AvatarView(this.getSideFaceURL(true), this.getSideAvatarName(true))
      }
      .margin({ left: this.effectiveConfig.avatarSpacing ?? 8, top: -1 })
    }
  }

  @Builder
  RightSideStatusCluster() {
    if (this.shouldShowSendingIndicator()) {
      LoadingProgress()
        .width(12)
        .height(12)
        .margin({ right: 4 })
    }

    if ((this.message.status === MessageStatus.SEND_FAIL || this.message.status === MessageStatus.VIOLATION) &&
      !this.isRegisteredCustomMessage()) {
      Image($rawfile('messagelist/icon_message_send_error.svg'))
        .width(16)
        .height(16)
        .margin({ right: 4 })
        .onClick(() => {
          if (this.message.status === MessageStatus.SEND_FAIL) {
            this.showResendConfirmDialog();
          }
        })
    }

    this.ReadReceiptLabel()
  }

  private updateAvatarVisibility(): void {
    const newValue = this.shouldShowAvatar(this.effectiveConfig.alignment ?? MessageAlignment.LEFT);
    this.shouldShowAvatarValue = newValue;
  }

  private shouldShowAvatar(alignment: MessageAlignment): boolean {
    return true;
  }

  private showResendConfirmDialog(): void {
    const actionItems: ActionItem[] = [
      {
        text: $r('app.string.action_resend'),
        value: 'resend'
      }
    ];

    this.resendDialogController = new CustomDialogController({
      builder: ActionSheet({
        title: $r('app.string.resend_confirm_title'),
        options: actionItems,
        controller: this.resendDialogController,
        showCancel: true,
        cancelText: $r('app.string.cancel'),
        onActionSelected: (item: ActionItem) => {
          if (item.value === 'resend') {
            this.handleResendMessage();
          }
        },
        onDismiss: () => {
          console.log('[MessageItem] Resend dialog dismissed');
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.5)',
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND
    });

    this.resendDialogController.open();
  }

  private handleResendMessage(): void {
    if (!this.inputStore || !this.message) {
      console.error('[MessageItem] Cannot resend message: inputStore or message is null');
      Toast.info($r('app.string.messagelist_resend_failed'), this.getUIContext());
      return;
    }

    console.info('[MessageItem] Resending original message:', this.message.msgID);

    const payload = this.buildSendMessagePayload(this.message);
    if (!payload) {
      Toast.info($r('app.string.messagelist_resend_failed'), this.getUIContext());
      return;
    }
    const option = this.buildSendMessageOption(this.message);

    const sendNewMessage = (): void => {
      this.inputStore!.sendMessage(payload, option, new CompletionHandlerAdapter(() => {
        console.info('[MessageItem] Message resent successfully');
        Toast.info($r('app.string.messagelist_resend_success'), this.getUIContext());
      }, (code: number, desc: string) => {
        console.error(`[MessageItem] Resend failed: code=${code}, message=${desc}`);
        Toast.error($r('app.string.message_input_send_failed'), this.getUIContext());
      }));
    };

    if (this.message.rawMessage) {
      MessageActionStore.create(this.message).delete(new CompletionHandlerAdapter(() => {
        sendNewMessage();
      }, (code: number, desc: string) => {
        console.warn('[MessageItem] Delete failed message before resend failed:', code, desc);
        sendNewMessage();
      }));
    } else {
      sendNewMessage();
    }
  }

  private buildSendMessagePayload(message: MessageInfo): SendMessagePayload | undefined {
    return MessageResendPayloadFactory.buildPayload(message);
  }

  private buildSendMessageOption(message: MessageInfo): SendMessageOption {
    return MessageResendPayloadFactory.buildOption(message);
  }

  private shouldShowReactionBar(message: MessageInfo): boolean {
    if (!this.effectiveConfig.isSupportReaction || !message.reactionList || message.reactionList.length === 0) {
      return false;
    }
    if (!this.isMergedDisplay() && message.status !== MessageStatus.SEND_SUCCESS) {
      return false;
    }
    if (message.messageType === MessageType.TIPS ||
      (message.messageType === MessageType.CUSTOM && !isCallingC2C(message) &&
        !isBusinessCustomMessage(message) && !isChatbotVisualMessage(message))) {
      return false;
    }
    return message.reactionList.some((reaction) =>
      (reaction.reactionID ?? '').trim().length > 0 && Math.floor(reaction.totalUserCount ?? 0) > 0
    );
  }

  private handleReactionChipClick(reaction: MessageReaction): void {
    if (this.isMultiSelectMode || this.isMergedDisplay()) {
      return;
    }
    if (this.onReactionEmojiClick) {
      this.onReactionEmojiClick(reaction, this.message);
      return;
    }
    const emoji = EmojiDataManager.getEmojiByName(reaction.reactionID);
    if (emoji && this.onEmojiReaction) {
      this.onEmojiReaction(emoji, this.message);
      return;
    }
    if (!this.messageActionStore) {
      this.messageActionStore = MessageActionStore.create(this.message);
    }
    if (reaction.reactedByMyself ?? false) {
      this.messageActionStore.removeReaction(reaction.reactionID);
    } else {
      const addCompletion = new CompletionHandlerAdapter(() => {
      }, (code: number, desc: string) => {
        console.error('[MessageItem] Failed to add reaction:', code, desc);
        Toast.warning(resolveAddReactionFailureMessage(code), this.getUIContext());
      });
      this.messageActionStore.addReaction(reaction.reactionID, addCompletion);
    }
  }
}