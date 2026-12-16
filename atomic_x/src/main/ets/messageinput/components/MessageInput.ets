import { window, LengthMetrics } from '@kit.ArkUI';
import { ThemeState, Toast ,IMErrorCode } from '../../basecomponent/Index';
import { EventBus } from '../../basecomponent/utils/EventBus';
import { MessageQuoteEvent } from '../../messagelist/ui/MessageQuoteEvent';
import { MessageUtils } from '../../messagelist/utils/MessageUtils';
import emitter from '@ohos.events.emitter';
import {
  AudioMessagePayload,
  CustomMessagePayload,
  FaceMessagePayload,
  FileMessagePayload,
  ImageMessagePayload,
  MergedMessagePayload,
  MessageInfo,
  MessageStatus,
  MessageType,
  OfflinePushInfo,
  TextMessagePayload,
  VideoMessagePayload
} from '@tencentcloud/atomicxcore';
import { MessageInputStore, SendMessagePayload, SendMessageOption, TextSendMessagePayload, ImageSendMessagePayload, VideoSendMessagePayload, AudioSendMessagePayload, FileSendMessagePayload, CustomSendMessagePayload, FaceSendMessagePayload } from '@tencentcloud/atomicxcore';
import { ConversationListStore, ConversationInfo, ConversationType } from '@tencentcloud/atomicxcore';
import { LoginStore } from '@tencentcloud/atomicxcore';
import { MessageInputMoreDialog, MenuItem } from './MessageInputMoreDialog';
import { EmojiDataManager, EmojiItem, EmojiPicker, EmojiTextSegment, EmojiManager, EmojiGroup, Emoji } from '../../emojipicker/Index';
import { AudioRecorder } from '../../audiorecorder/Index';
import { AudioRecorderView, VoiceRecordReleaseAction } from './AudioRecorderView';
import { FilePicker } from '../../filepicker/Index';
import { VideoRecorder, RecordMode, VideoRecorderErrorCode, RecordListener } from '../../videorecorder/Index';
import { AlbumPicker, AlbumPickerResult, PickMode } from '../../albumpicker/Index';
import fs from '@ohos.file.fs';
import common from '@ohos.app.ability.common';
import { BusinessError } from '@kit.BasicServicesKit';
import photoAccessHelper from '@ohos.file.photoAccessHelper';
import { dataSharePredicates } from '@kit.ArkData';
import image from '@ohos.multimedia.image';
import { MessageInputConfigProtocol, ChatMessageInputConfig, InputStyle, MessageInputActionIDs, MessageInputCustomAction } from '../config/MessageInputConfig';
import { MentionInfo } from './MentionInfo';
import { MentionMemberDialog } from './MentionMemberDialog';
import { ClassicInputBar, ClassicInputBarCallbacks } from './ClassicInputBar';
import { MinimalistInputBar, MinimalistInputBarCallbacks } from './MinimalistInputBar';
import { VoiceTranscriptionDraftView } from './VoiceTranscriptionDraftView';
import { AudioTranscriber } from './AudioTranscriber';
import { AsrSession, AsrSessionListener, AsrSessionTranscript } from '../../aiassistant/audio/AsrSession';
import { RealtimeAsrAudioCapture } from '../asr/RealtimeAsrAudioCapture';
import {
  CompletionHandlerAdapter,
  GetConversationInfoCompletionHandlerAdapter
} from '../../basecomponent/utils/CompletionHandlers';
import { AtomicCallEventPublisher } from '../../common/AtomicCallEventPublisher';
import { GroupMemberPickerDialog } from '../../chatsetting/pages/GroupMemberPickerDialog';
import { GroupMember } from '@tencentcloud/atomicxcore';
import { CallMediaType } from '../../call/common/CallStore';
import { UserPickerData } from '../../userpicker/Index';
import { ChatbotConversationPolicy } from '../../chatbot/ChatbotConversationPolicy';
import { ChatbotConversationControllers } from '../../chatbot/ChatbotConversationControllerRegistry';
import { ChatbotConversationController, ChatbotStateListener } from '../../chatbot/ChatbotConversationController';
import { createChatbotMessageInputConfig } from '../../chatbot/ChatbotMessageInputConfig';
import { TypingIndicatorController, TypingStateListener } from '../../messagelist/typing/TypingIndicatorController';
import { V2TIMGroupListener, V2TIMManager, V2TIMSDKListener } from '@tencentcloud/imsdk';

interface VoiceActionTargetArea {
  x: number;
  y: number;
  width: number;
  height: number;
}

@Component
export struct MessageInput {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  // File size limits in bytes
  private static readonly IMAGE_AUDIO_MAX_SIZE = 28 * 1024 * 1024; // 28MB
  private static readonly VIDEO_FILE_MAX_SIZE = 100 * 1024 * 1024; // 100MB
  private static readonly GROUP_CALL_ATTRIBUTE_KEY: string = 'inner_attr_kit_info';
  conversationID: string = '';
  config?: MessageInputConfigProtocol = undefined;
  keyboardPlaceholderBottomInset: number = -1;
  recordingOverlayExtendToBottom: boolean = false;
  useUIContextFocus: boolean = false;
  onVoiceCallClick?: () => void;
  onVideoCallClick?: () => void;
  onTextMessageSent?: () => void;
  private effectiveConfig: MessageInputConfigProtocol = new ChatMessageInputConfig();
  private typingController?: TypingIndicatorController;
  private typingStateListener?: TypingStateListener;
  private typingNotifyTimer?: number;
  dialogController?: CustomDialogController = undefined;
  private richEditorController: RichEditorController = new RichEditorController();
  @State private inputState: MessageInputStore | null = null;
  @State private showEmojiPicker: boolean = false;
  private context = getContext(this) as common.UIAbilityContext;
  private audioTranscriber: AudioTranscriber = new AudioTranscriber();
  @State private realtimeTranscript: string = '';
  @State private realtimeAsrActive: boolean = false;
  private realtimeAsrSession?: AsrSession;
  private realtimeCapture?: RealtimeAsrAudioCapture;
  private realtimeSdkListener?: V2TIMSDKListener;
  private realtimeSentences: Map<number, string> = new Map();
  private realtimePackets: ArrayBuffer[] = [];
  private static readonly ASR_PREROLL_CAPACITY: number = 200;
  @State private inputFocused: boolean = false;
  private hiddenButtonId: string = 'hiddenFocusButton';
  @State private isVoiceRecording: boolean = false;
  @State private isTextInputVoiceRecording: boolean = false;
  @State private recordingDuration: number = 0;
  @State private showKeyboardPlaceholder: boolean = false;
  @State private keyboardPlaceholderHeight: number = 0;
  private keyboardWindow?: window.Window;
  private keyboardHeightChangeListener?: (height: number) => void;
  private keyboardObserverGeneration: number = 0;
  private userLongPressListener?: (eventData: emitter.EventData) => void;
  private quoteMessageListener?: (eventData: emitter.EventData) => void;
  @State private shouldCancelRecording: boolean = false;
  @State private shouldTranscribeRecording: boolean = false;
  @State private dragOffset: number = 0;
  private cancelActionTarget?: VoiceActionTargetArea;
  private transcribeActionTarget?: VoiceActionTargetArea;
  private voiceReleaseInProgress: boolean = false;
  @State private showVoiceTranscriptionDraft: boolean = false;
  @State private voiceTranscriptionAudioPath: string = '';
  @State private voiceTranscriptionAudioDuration: number = 0;
  @State private voiceTranscriptionText: string = '';
  @State private voiceTranscriptionLoading: boolean = false;
  private voiceRecordReleaseAction: VoiceRecordReleaseAction = 'send';
  // Draft related properties
  private conversationStore: ConversationListStore = ConversationListStore.create();
  private draftSaveTimer?: number;
  private isLoadingDraft: boolean = false;
  private static readonly DRAFT_SAVE_DELAY: number = 800; // 800ms debounce
  private static readonly TYPING_NOTIFY_DELAY: number = 300;
  // @ mention related properties
  @State private mentionList: MentionInfo[] = [];
  private mentionDialogController?: CustomDialogController;
  private atPosition: number = 0; // Position where "@" was typed
  private isRemovingMention: boolean = false;
  // Parsed from conversationID for @ mention feature
  private parsedGroupID: string = '';
  private parsedUserID: string = '';
  private parsedConversationType: ConversationType = ConversationType.UNKNOWN;
  // Dialog controller for the group call member picker (kept as field to avoid GC issues)
  private groupCallMemberPickerController?: CustomDialogController;
  private hasOngoingGroupCall: boolean = false;
  private isCheckingGroupCall: boolean = false;
  private groupCallAttributeListener?: V2TIMGroupListener;
  // Quote message related properties
  @State private quotedMessage?: MessageInfo = undefined;
  @State private quotedSenderPrefix: string = '';
  @State private quotedContentText: string = '';
  @State private isChatbotActive: boolean = false;
  private chatbotController?: ChatbotConversationController;
  private chatbotStateListener?: ChatbotStateListener;
  // More menu entries whose red dot the user already consumed during this
  // session, so the dot stays gone even before the host persists it.
  @State private dismissedMoreActionRedDotIds: string[] = [];
  @State private overlayBottomInset: number = 0;

  aboutToAppear() {
    this.observeKeyboardHeight();
    window.getLastWindow(getContext(this)).then((win: window.Window) => {
      const inset = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height;
      this.overlayBottomInset = inset > 0 ? px2vp(inset) : 0;
    }).catch(() => {
      this.overlayBottomInset = 0;
    });
    if (this.conversationID) {
      this.inputState = MessageInputStore.create(this.conversationID);
      // Parse conversationType and groupID from conversationID
      this.parseConversationID();
    } else {
      console.error('[MessageInputBar] No conversationID provided, input state will not be created');
    }

    // Initialize style
    if (this.config) {
      this.effectiveConfig = this.config;
    }

    // Must run after effectiveConfig is assigned, since it downgrades the config.
    if (this.conversationID) {
      this.attachChatbotControllerIfNeeded();
    }

    this.attachTypingControllerIfNeeded();

    AudioRecorder.getInstance().setContext(this.context);
    
    // Initialize dialog controller with dynamic menu items
    this.initializeDialogController();
    
    // Load draft when component appears
    this.loadDraft();
    
    // Subscribe to EventBus for @ mention events
    this.userLongPressListener = (eventData: emitter.EventData): void => {
      this.handleMentionEvent(eventData);
    };
    EventBus.getInstance().on('onUserLongPress', this.userLongPressListener);

    // Subscribe to EventBus for quote message events
    this.quoteMessageListener = (eventData: emitter.EventData): void => {
      this.handleQuoteMessageEvent(eventData);
    };
    EventBus.getInstance().on(MessageQuoteEvent.QUOTE_MESSAGE, this.quoteMessageListener);

    this.observeGroupCallStatus();
  }

  /**
   * Parse conversationID to extract conversationType and groupID
   * Format: "group_xxx" for group, "c2c_xxx" for C2C
   */
  private parseConversationID(): void {
    if (this.conversationID.startsWith('group_')) {
      this.parsedConversationType = ConversationType.GROUP;
      this.parsedGroupID = this.conversationID.substring(6); // Remove "group_" prefix
      this.parsedUserID = '';
    } else if (this.conversationID.startsWith('c2c_')) {
      this.parsedConversationType = ConversationType.C2C;
      this.parsedGroupID = '';
      this.parsedUserID = this.conversationID.substring(4); // Remove "c2c_" prefix
    } else {
      this.parsedConversationType = ConversationType.UNKNOWN;
      this.parsedGroupID = '';
      this.parsedUserID = '';
    }
  }

  /**
   * Start an audio call from the input more-menu.
   *
   * Aligned with Android `MessageInputViewModel.startAudioCall`:
   *   - C2C conversation: publish start-call directly to the peer user
   *   - Group conversation: pop up group member picker; after members are
   *     selected, publish start-call with the group id + selected participants
   *
   * Callers can override the default behavior by supplying
   * `onVoiceCallClick`; when provided, we defer to the host and skip the
   * built-in publisher.
   */
  private startAudioCall(): void {
    if (this.onVoiceCallClick) {
      this.onVoiceCallClick();
      return;
    }
    this.handleStartCall(AtomicCallEventPublisher.MEDIA_TYPE_AUDIO);
  }

  /** Same as `startAudioCall` but for video. */
  private startVideoCall(): void {
    if (this.onVideoCallClick) {
      this.onVideoCallClick();
      return;
    }
    this.handleStartCall(AtomicCallEventPublisher.MEDIA_TYPE_VIDEO);
  }

  private handleStartCall(mediaType: CallMediaType): void {
    if (this.parsedConversationType === ConversationType.C2C) {
      if (this.parsedUserID.length === 0) {
        return;
      }
      AtomicCallEventPublisher.publishStartCall([this.parsedUserID], mediaType);
      return;
    }
    if (this.parsedConversationType === ConversationType.GROUP) {
      if (this.parsedGroupID.length === 0) {
        return;
      }
      if (this.hasOngoingGroupCall) {
        this.showGroupCallInProgressToast();
        return;
      }
      const targetGroupID = this.parsedGroupID;
      this.checkGroupCallAvailability(targetGroupID, () => {
        this.showGroupCallMemberPicker(targetGroupID, mediaType);
      });
    }
  }

  private showGroupCallMemberPicker(chatGroupId: string, mediaType: CallMediaType): void {
    this.groupCallMemberPickerController = new CustomDialogController({
      builder: GroupMemberPickerDialog({
        groupID: chatGroupId,
        onConfirm: (selectedItems: UserPickerData<GroupMember>[]) => {
          if (selectedItems.length > 0) {
            if (this.hasOngoingGroupCall) {
              this.showGroupCallInProgressToast();
              return;
            }
            const participantIds: string[] =
              selectedItems.map((item: UserPickerData<GroupMember>): string => item.key);
            this.checkGroupCallAvailability(chatGroupId, () => {
              AtomicCallEventPublisher.publishStartCall(participantIds, mediaType, chatGroupId);
            });
          }
        },
      }),
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      customStyle: true,
    });
    this.groupCallMemberPickerController.open();
  }

  private observeGroupCallStatus(): void {
    if (this.parsedConversationType !== ConversationType.GROUP || this.parsedGroupID.length === 0) {
      return;
    }
    const targetGroupID = this.parsedGroupID;
    const listener: V2TIMGroupListener = {
      onGroupAttributeChanged: (groupID: string, groupAttributeMap: Map<string, string>): void => {
        if (groupID !== this.parsedGroupID) {
          return;
        }
        this.hasOngoingGroupCall = MessageInput.parseHasOngoingGroupCall(
          groupAttributeMap?.get(MessageInput.GROUP_CALL_ATTRIBUTE_KEY)
        );
      }
    };
    this.groupCallAttributeListener = listener;
    try {
      V2TIMManager.getInstance().addGroupListener(listener);
    } catch (_e) {
    }
    this.refreshGroupCallStatus(targetGroupID);
  }

  private removeGroupCallObserver(): void {
    if (this.groupCallAttributeListener) {
      try {
        V2TIMManager.getInstance().removeGroupListener(this.groupCallAttributeListener);
      } catch (_e) {
      }
      this.groupCallAttributeListener = undefined;
    }
  }

  private refreshGroupCallStatus(groupId: string = this.parsedGroupID): void {
    if (this.parsedConversationType !== ConversationType.GROUP || groupId.length === 0) {
      return;
    }
    try {
      V2TIMManager.getGroupManager()
        .getGroupAttributes(groupId, [MessageInput.GROUP_CALL_ATTRIBUTE_KEY])
        .then((attributes: Map<string, string>) => {
          if (groupId !== this.parsedGroupID) {
            return;
          }
          this.hasOngoingGroupCall = MessageInput.parseHasOngoingGroupCall(
            attributes?.get(MessageInput.GROUP_CALL_ATTRIBUTE_KEY)
          );
        })
        .catch(() => {
        });
    } catch (_e) {
    }
  }

  private checkGroupCallAvailability(groupId: string, onAvailable: () => void): void {
    if (groupId.length === 0 || this.isCheckingGroupCall) {
      return;
    }
    this.isCheckingGroupCall = true;
    try {
      V2TIMManager.getGroupManager()
        .getGroupAttributes(groupId, [MessageInput.GROUP_CALL_ATTRIBUTE_KEY])
        .then((attributes: Map<string, string>) => {
          this.isCheckingGroupCall = false;
          if (groupId !== this.parsedGroupID) {
            return;
          }
          this.hasOngoingGroupCall = MessageInput.parseHasOngoingGroupCall(
            attributes?.get(MessageInput.GROUP_CALL_ATTRIBUTE_KEY)
          );
          if (this.hasOngoingGroupCall) {
            this.showGroupCallInProgressToast();
            return;
          }
          onAvailable();
        })
        .catch(() => {
          this.isCheckingGroupCall = false;
          if (groupId !== this.parsedGroupID) {
            return;
          }
          if (this.hasOngoingGroupCall) {
            this.showGroupCallInProgressToast();
            return;
          }
          onAvailable();
        });
    } catch (_e) {
      this.isCheckingGroupCall = false;
      onAvailable();
    }
  }

  private showGroupCallInProgressToast(): void {
    Toast.warning($r('app.string.message_input_group_call_in_progress'), this.getUIContext());
  }

  private static parseHasOngoingGroupCall(rawAttribute?: string): boolean {
    if (!rawAttribute || rawAttribute.length === 0) {
      return false;
    }
    try {
      const parsed = JSON.parse(rawAttribute) as Record<string, Object>;
      if (!parsed) {
        return false;
      }
      const businessType = parsed['business_type'];
      const callId = parsed['call_id'];
      const mediaType = parsed['call_media_type'];
      if (businessType !== 'callkit' ||
        typeof callId !== 'string' || callId.length === 0 ||
        typeof mediaType !== 'string' || mediaType.length === 0) {
        return false;
      }
      const userListObj = parsed['user_list'];
      if (!Array.isArray(userListObj)) {
        return false;
      }
      const userList = userListObj as Object[];
      let validUserCount = 0;
      for (let i = 0; i < userList.length; i++) {
        const item = userList[i] as Record<string, Object>;
        if (!item) {
          continue;
        }
        const rawId = item['userid'] ?? item['userID'];
        if (typeof rawId === 'string' && rawId.length > 0) {
          validUserCount++;
        }
      }
      return validUserCount > 1;
    } catch (_e) {
      return false;
    }
  }

  /**
   * Handle @ mention event from EventBus
   * Called when user long presses avatar in message list
   */
  private handleMentionEvent(eventData: emitter.EventData): void {
    const data = eventData.data as Record<string, Object>;
    const source = data['source'] as string;
    const event = data['event'] as string;
    const userID = data['userID'] as string;
    const nickname = data['nickname'] as string;
    
    console.log(`[MessageInput] 📨 Received mention event: source=${source}, event=${event}, userID=${userID}, nickname=${nickname}`);
    
    if (source !== 'MessageList' || event !== 'onUserLongPress') {
      console.log(`[MessageInput] ⚠️ Ignored event - wrong source or type`);
      return;
    }
    
    // Only works in group chat
    if (this.parsedConversationType !== ConversationType.GROUP) {
      console.log('[MessageInput] ⚠️ Not a group chat, ignoring mention event');
      return;
    }
    
    if (!userID || !nickname) {
      console.log('[MessageInput] ⚠️ Empty userID or nickname, ignoring');
      return;
    }
    
    console.log(`[MessageInput]  Inserting mention: userID=${userID}, nickname=${nickname}`);
    this.insertMentionInternal(userID, nickname);
  }

  /**
   * Internal method to insert a mention into the input field
   * @param userID The user ID to mention
   * @param displayName The display name to show (nickname or userID)
   */
  private insertMentionInternal(userID: string, displayName: string): void {
    // Only works in group chat
    if (this.parsedConversationType !== ConversationType.GROUP) {
      console.log('[MessageInput] insertMention: Not a group chat, ignoring');
      return;
    }

    if (!userID || userID.length === 0) {
      console.log('[MessageInput] insertMention: Empty userID, ignoring');
      return;
    }

    console.log(`[MessageInput] 📝 Inserting mention: userID=${userID}, displayName=${displayName}`);

    // Get current cursor position
    const currentOffset = this.richEditorController.getCaretOffset();

    // Create MentionInfo with constructor parameters
    const mention = new MentionInfo(userID, displayName, currentOffset);

    const fullMentionText = mention.mentionText;
    console.log(`[MessageInput]   Insert mention at ${currentOffset}: "${fullMentionText}"`);

    // Insert BuilderSpan (atomic, non-editable block)
    this.richEditorController.addBuilderSpan(
      () => {
        this.MentionSpanBuilder(fullMentionText);
      },
      { offset: currentOffset }
    );

    // Add to mention list
    this.mentionList.push(mention);

    // Move cursor to end of inserted mention (BuilderSpan = 1 position)
    setTimeout(() => {
      this.richEditorController.setCaretOffset(currentOffset + 1);
    }, 50);

    console.log(`[MessageInput] ✅ mentionList now has ${this.mentionList.length} items`);
  }

  aboutToDisappear() {
    this.removeKeyboardHeightObserver();
    // Save draft immediately when component disappears (fallback mechanism)
    this.saveDraftImmediately();
    // Cancel any pending draft save timer
    if (this.draftSaveTimer) {
      clearTimeout(this.draftSaveTimer);
      this.draftSaveTimer = undefined;
    }

    this.detachChatbotController();
    this.detachTypingController();

    // Unsubscribe from EventBus
    if (this.userLongPressListener) {
      EventBus.getInstance().off('onUserLongPress', this.userLongPressListener);
      this.userLongPressListener = undefined;
    }
    if (this.quoteMessageListener) {
      EventBus.getInstance().off(MessageQuoteEvent.QUOTE_MESSAGE, this.quoteMessageListener);
      this.quoteMessageListener = undefined;
    }
    this.removeGroupCallObserver();
  }

  private observeKeyboardHeight(): void {
    const generation = ++this.keyboardObserverGeneration;
    window.getLastWindow(this.context).then((target: window.Window) => {
      if (generation !== this.keyboardObserverGeneration) {
        return;
      }
      this.keyboardWindow = target;
      this.keyboardHeightChangeListener = (height: number): void => {
        const nextHeight = height > 0 ? px2vp(height) : 0;
        if (nextHeight > 0) {
          this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
            this.keyboardPlaceholderHeight = nextHeight;
          });
        } else {
          this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
            this.keyboardPlaceholderHeight = 0;
          });
        }
      };
      target.on('keyboardHeightChange', this.keyboardHeightChangeListener);
    }).catch(() => {
      if (generation === this.keyboardObserverGeneration) {
        this.keyboardPlaceholderHeight = 0;
      }
    });
  }

  private removeKeyboardHeightObserver(): void {
    this.keyboardObserverGeneration++;
    if (this.keyboardWindow && this.keyboardHeightChangeListener) {
      this.keyboardWindow.off('keyboardHeightChange', this.keyboardHeightChangeListener);
    }
    this.keyboardWindow = undefined;
    this.keyboardHeightChangeListener = undefined;
    this.keyboardPlaceholderHeight = 0;
  }

  private attachChatbotControllerIfNeeded(): void {
    if (!ChatbotConversationPolicy.isChatbotConversation(this.conversationID)) {
      return;
    }
    this.effectiveConfig = createChatbotMessageInputConfig(this.effectiveConfig);
    const controller = ChatbotConversationControllers.acquire(this.conversationID);
    this.chatbotController = controller;
    this.isChatbotActive = controller.canInterrupt;
    const listener: ChatbotStateListener = () => {
      this.isChatbotActive = controller.canInterrupt;
    };
    this.chatbotStateListener = listener;
    controller.addStateListener(listener);
  }

  private attachTypingControllerIfNeeded(): void {
    if (!this.effectiveConfig.enableTyping) {
      return;
    }
    if (!TypingIndicatorController.isTypingConversation(this.conversationID)) {
      return;
    }
    const controller = TypingIndicatorController.obtain(this.conversationID);
    this.typingController = controller;
    const listener: TypingStateListener = (isTyping: boolean) => {
      this.effectiveConfig.onTypingStatusChanged?.(isTyping);
    };
    this.typingStateListener = listener;
    controller.addStateListener(listener);
  }

  private detachTypingController(): void {
    const controller = this.typingController;
    if (!controller) {
      return;
    }
    if (this.typingStateListener) {
      controller.removeStateListener(this.typingStateListener);
      this.typingStateListener = undefined;
    }
    TypingIndicatorController.release(controller);
    this.typingController = undefined;
    if (this.typingNotifyTimer) {
      clearTimeout(this.typingNotifyTimer);
      this.typingNotifyTimer = undefined;
    }
  }

  private notifyTypingStatus(): void {
    if (!this.typingController) {
      return;
    }
    if (this.typingNotifyTimer) {
      clearTimeout(this.typingNotifyTimer);
    }
    this.typingNotifyTimer = setTimeout(() => {
      this.typingNotifyTimer = undefined;
      this.getMessageText().then((text: string) => {
        this.typingController?.sendTypingStatus(text.trim().length > 0);
      });
    }, MessageInput.TYPING_NOTIFY_DELAY);
  }

  private detachChatbotController(): void {
    const controller = this.chatbotController;
    if (!controller) {
      return;
    }
    if (this.chatbotStateListener) {
      controller.removeStateListener(this.chatbotStateListener);
      this.chatbotStateListener = undefined;
    }
    ChatbotConversationControllers.release(this.conversationID, controller);
    this.chatbotController = undefined;
  }

  private handleChatbotStop(): void {
    this.chatbotController?.sendInterrupt(new CompletionHandlerAdapter(undefined, (code: number, desc: string) => {
      const localizedMessage = IMErrorCode.getErrorMessage(code, desc);
      Toast.error(localizedMessage, this.getUIContext());
    }));
  }

  private isRedDotRequested(actionID: string): boolean {
    return this.effectiveConfig.moreActionRedDotIDs?.includes(actionID) === true &&
      !this.dismissedMoreActionRedDotIds.includes(actionID);
  }

  // Clears the dot locally and lets the host persist that it was consumed.
  private consumeRedDot(actionID: string): void {
    if (!this.isRedDotRequested(actionID)) {
      return;
    }
    this.dismissedMoreActionRedDotIds = this.dismissedMoreActionRedDotIds.concat([actionID]);
    const onRedDotTap = this.effectiveConfig.onMoreActionRedDotTap;
    if (onRedDotTap !== undefined) {
      onRedDotTap(actionID);
    }
  }

  // Whether the plus button should carry a dot, i.e. whether any more menu entry
  // still has an unconsumed one.
  private hasPendingMoreActionRedDot(): boolean {
    const requested = this.effectiveConfig.moreActionRedDotIDs;
    if (requested === undefined || requested.length === 0) {
      return false;
    }
    return this.getActionMenuItems().some((item: MenuItem) => item.showRedDot === true);
  }

  // Initialize dialog controller with menu items based on style
  private initializeDialogController(): void {
    const menuItems: MenuItem[] = [];

    // Add default menu items based on style
      menuItems.push({
        id: MessageInputActionIDs.ALBUM,
        text: $r('app.string.menu_image'),
        icon: $rawfile('messageinput/image_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.ALBUM),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.ALBUM);
          this.selectImage();
        }
      });

    if (this.effectiveConfig.isShowPhotoTaker) {
      menuItems.push({
        id: MessageInputActionIDs.TAKE_PHOTO,
        text: $r('app.string.menu_photo'),
        icon: $rawfile('messageinput/camera_action_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.TAKE_PHOTO),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.TAKE_PHOTO);
          this.takePhoto();
        }
      });
    }

    if (this.effectiveConfig.isShowPhotoTaker) {
      menuItems.push({
        id: MessageInputActionIDs.RECORD_VIDEO,
        text: $r('app.string.menu_video'),
        icon: $rawfile('messageinput/video_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.RECORD_VIDEO),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.RECORD_VIDEO);
          this.recordVideo();
        }
      });
    }

      menuItems.push({
        id: MessageInputActionIDs.FILE,
        text: $r('app.string.menu_file'),
        icon: $rawfile('messageinput/document_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.FILE),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.FILE);
          this.selectFile();
        }
      });

    if (this.effectiveConfig.isShowVideoCall) {
      menuItems.push({
        id: MessageInputActionIDs.VIDEO_CALL,
        text: $r('app.string.menu_video_call'),
        icon: $rawfile('messageinput/video_call_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.VIDEO_CALL),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.VIDEO_CALL);
          this.startVideoCall();
        }
      });
    }

    if (this.effectiveConfig.isShowAudioCall) {
      menuItems.push({
        id: MessageInputActionIDs.AUDIO_CALL,
        text: $r('app.string.menu_voice_call'),
        icon: $rawfile('messageinput/voice_call_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.AUDIO_CALL),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.AUDIO_CALL);
          this.startAudioCall();
        }
      });
    }

    (this.effectiveConfig.customActions ?? []).forEach((action: MessageInputCustomAction) => {
      menuItems.push({
        id: action.id,
        text: action.text,
        icon: action.icon,
        showRedDot: this.isRedDotRequested(action.id),
        action: () => {
          this.consumeRedDot(action.id);
          action.onClick();
        }
      });
    });

    menuItems.push({
      id: MessageInputActionIDs.CUSTOM_MESSAGE,
      text: $r('app.string.menu_custom'),
      icon: $rawfile('messageinput/custom_icon.svg'),
      showRedDot: this.isRedDotRequested(MessageInputActionIDs.CUSTOM_MESSAGE),
      action: () => {
        this.consumeRedDot(MessageInputActionIDs.CUSTOM_MESSAGE);
        this.sendTextLinkCustomMessage();
      }
    });

    // Create dialog controller with menu items
    this.dialogController = new CustomDialogController({
      builder: MessageInputMoreDialog({
        menuItems: menuItems,
        onCancel: () => {
          console.log('[MessageInput] More dialog cancelled');
        }
      }),
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -16 },
      customStyle: true,
      autoCancel: true
    });
  }


  build() {
    Column() {
      Divider()
        .width('100%')
        .height(0.5)
        .color(this.themeState.colors.strokeColorPrimary)

      Column() {
        if (this.effectiveConfig.inputStyle === 'classic') {
          this.buildClassicStyle()
        } else {
          this.buildMinimalistStyle()
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.themeState.colors.bgColorBottomBar)
      .border({ width: { top: 0.5 }, color: this.themeState.colors.strokeColorSecondary })
      .bindContentCover(this.isVoiceRecording, this.VoiceRecordingOverlay, {
        backgroundColor: Color.Transparent,
        modalTransition: ModalTransition.NONE
      })
    }
    .width('100%')
    .bindContentCover(this.showVoiceTranscriptionDraft, this.VoiceTranscriptionOverlay, {
      backgroundColor: Color.Transparent,
      modalTransition: ModalTransition.NONE
    })
  }

  @Builder
  private VoiceRecordingOverlay() {
    AudioRecorderView({
      recordingDuration: this.recordingDuration,
      shouldCancelRecording: $shouldCancelRecording,
      shouldTranscribeRecording: $shouldTranscribeRecording,
      realtimeText: this.realtimeTranscript,
      realtimeAsrActive: this.realtimeAsrActive,
      primaryColor: this.themeState.colors.textColorLink || '#4A90E2',
      fullScreen: true,
      extendToBottom: this.recordingOverlayExtendToBottom,
      bottomInset: this.overlayBottomInset,
      allowReleaseToSendVoice: this.effectiveConfig.enableSendRecordedVoice ?? true,
      onTimeLimitReached: () => {
        this.finishVoiceRecording();
      },
      onActionTargetAreaChange: (action: VoiceRecordReleaseAction, x: number, y: number, width: number, height: number) => {
        this.updateVoiceActionTargetArea(action, x, y, width, height);
      },
      onPointerUpdate: (x: number, y: number) => {
        this.updateVoiceRecordActionAt(x, y);
      },
      onPointerEnd: (x: number, y: number, forceCancel?: boolean) => {
        this.finishVoiceRecordingAt(x, y, forceCancel ?? false);
      }
    })
      .width('100%')
      .height('100%')
  }

  @Builder
  private VoiceTranscriptionOverlay() {
    VoiceTranscriptionDraftView({
      extendToBottom: this.recordingOverlayExtendToBottom,
      bottomInset: this.overlayBottomInset,
      audioDuration: this.voiceTranscriptionAudioDuration,
      allowSendOriginalVoice: this.effectiveConfig.enableSendRecordedVoice ?? true,
      text: $voiceTranscriptionText,
      isLoading: $voiceTranscriptionLoading,
      onCancel: () => {
        this.hideVoiceTranscriptionDraft();
      },
      onSendAudio: () => {
        this.sendVoiceMessage(this.voiceTranscriptionAudioDuration, this.voiceTranscriptionAudioPath);
        this.hideVoiceTranscriptionDraft();
      },
      onSendText: (text: string) => {
        this.sendVoiceTranscriptionText(text);
      }
    })
      .width('100%')
      .height('100%')
  }

  @Builder
  private QuotePreviewBar() {
    if (this.quotedMessage) {
      Row() {
        Row() {
          Text() {
            if (this.quotedSenderPrefix.length > 0) {
              Span(this.quotedSenderPrefix)
            }
            ForEach(EmojiDataManager.parseEmojiText(this.quotedContentText),
              (segment: EmojiTextSegment, index: number) => {
                if (segment.type === 'text') {
                  Span(segment.content)
                } else if (segment.type === 'emoji' && segment.imageFile) {
                  ImageSpan(EmojiDataManager.getEmojiImageResource(segment.imageFile))
                    .width(16)
                    .height(16)
                    .objectFit(ImageFit.Contain)
                    .verticalAlign(ImageSpanAlignment.CENTER)
                }
              },
              (segment: EmojiTextSegment, index: number) => `quote_preview_${segment.type}_${index}_${segment.content}`)
          }
          .fontSize(this.themeState.fonts.fontTip.size)
          .fontColor(this.themeState.colors.textColorSecondary)
          .layoutWeight(1)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ top: 6, bottom: 6 })

          Stack() {
            Image($rawfile('messageinput/quote_close_icon.svg'))
              .width(16)
              .height(16)
              .fillColor(this.themeState.colors.textColorButton)
          }
          .width(16)
          .height(16)
          .borderRadius(8)
          .backgroundColor(this.themeState.colors.textColorTertiary)
          .alignContent(Alignment.Center)
          .margin({ start: LengthMetrics.vp(8) })
          .responseRegion({ x: -8, y: -8, width: 32, height: 32 })
          .onClick(() => {
            this.clearQuotedMessage();
          })
        }
        .width('100%')
        .constraintSize({ minHeight: 32 })
        .alignItems(VerticalAlign.Center)
        .padding({ left: 8, right: 8 })
        .borderRadius(this.themeState.metrics.chatBubbleRadius)
        .backgroundColor(this.themeState.colors.bgColorTagMask)
      }
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 8 })
      .backgroundColor(this.themeState.colors.bgColorBottomBar)
    }
  }

  private handleQuoteMessageEvent(eventData: emitter.EventData): void {
    const data = eventData.data as Record<string, Object> | undefined;
    if (!data) {
      return;
    }
    const conversationID = data['conversationID'] as string | undefined;
    if (!conversationID || conversationID !== this.conversationID) {
      return;
    }
    const message = data['message'] as MessageInfo | undefined;
    if (!message) {
      return;
    }
    this.quotedMessage = message;
    this.updateQuotedSummaryParts(message);
  }

  private clearQuotedMessage(): void {
    this.quotedMessage = undefined;
    this.quotedSenderPrefix = '';
    this.quotedContentText = '';
  }

  private updateQuotedSummaryParts(message: MessageInfo): void {
    const senderName = MessageUtils.senderDisplayName(message);
    const contentText = this.resolveQuotedSummaryContent(message);
    this.quotedSenderPrefix = senderName.length > 0
      ? (contentText.length > 0 ? `${senderName}：` : senderName)
      : '';
    this.quotedContentText = contentText;
  }

  private resolveQuotedSummaryContent(message: MessageInfo): string {
    if (message.status === MessageStatus.DELETED) {
      return this.getString($r('app.string.message_list_quote_deleted'));
    }
    if (message.status === MessageStatus.REVOKED) {
      return this.getString($r('app.string.message_list_quote_revoked'));
    }
    const payload = message.messagePayload;
    if (!payload) {
      return '';
    }
    if (payload instanceof TextMessagePayload) {
      return payload.text ?? '';
    }
    if (payload instanceof ImageMessagePayload) {
      return this.getString($r('app.string.message_list_message_type_image'));
    }
    if (payload instanceof VideoMessagePayload) {
      return this.getString($r('app.string.message_list_message_type_video'));
    }
    if (payload instanceof AudioMessagePayload) {
      const voiceLabel = this.getString($r('app.string.message_list_message_type_voice'));
      const duration = payload.audioDuration ?? 0;
      return duration > 0 ? `${voiceLabel} ${duration}"` : voiceLabel;
    }
    if (payload instanceof FileMessagePayload) {
      const filePrefix = this.getString($r('app.string.message_list_message_type_file'));
      const fileName = payload.fileName ?? '';
      return fileName.length > 0 ? `${filePrefix} ${fileName}` : filePrefix;
    }
    if (payload instanceof FaceMessagePayload) {
      return this.getString($r('app.string.message_list_message_type_animate_emoji'));
    }
    if (payload instanceof MergedMessagePayload) {
      return this.getString($r('app.string.message_list_message_type_merged'));
    }
    if (payload instanceof CustomMessagePayload) {
      const abstractText = MessageUtils.getMessageAbstractString(message);
      if (abstractText.length > 0) {
        return abstractText;
      }
      if (payload.description && payload.description.length > 0) {
        return payload.description;
      }
      return this.getString($r('app.string.message_list_message_type_custom'));
    }
    return this.getString($r('app.string.message_list_unsupported_message'));
  }

  private getString(resource: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(resource);
    } catch (_e) {
      return '';
    }
  }

  /**
   * Build the classic (WeChat-style) input bar
   * Layout: [voice] [input/press-to-speak] [emoji] [+/send]
   * Features: voice mode toggle, expand panels, press-to-speak
   */
  @Builder
  private buildClassicStyle() {
    Column() {
      if (!this.isVoiceRecording || this.isTextInputVoiceRecording) {
        ClassicInputBar({
        inputFocused: $inputFocused,
        isVoiceRecording: $isVoiceRecording,
        showKeyboardPlaceholder: $showKeyboardPlaceholder,
        keyboardPlaceholderHeight: this.keyboardPlaceholderHeight,
        keyboardPlaceholderBottomInset: this.keyboardPlaceholderBottomInset,
        useUIContextFocus: this.useUIContextFocus,
        effectiveConfig: this.effectiveConfig,
        richEditorController: this.richEditorController,
        actionMenuItems: this.getActionMenuItems(),
        isChatbotActive: this.isChatbotActive,
        hasQuotedMessage: this.quotedMessage !== undefined,
        quotedSenderPrefix: this.quotedSenderPrefix,
        quotedContentText: this.quotedContentText,
        callbacks: {
          onSend: () => {
            this.sendTextMessage();
          },
          onChatbotStop: () => {
            this.handleChatbotStop();
          },
          onClearQuote: () => {
            this.clearQuotedMessage();
          },
          onVoiceRecordStart: (fromTextInput?: boolean) => {
            this.isTextInputVoiceRecording = fromTextInput ?? false;
            this.startVoiceRecording(fromTextInput ?? false);
          },
          onVoiceRecordEnd: (x: number, y: number, forceCancel?: boolean) => {
            this.finishVoiceRecordingAt(x, y, forceCancel ?? false);
          },
          onVoiceRecordPointerUpdate: (x: number, y: number) => {
            this.updateVoiceRecordActionAt(x, y);
          },
          onEmojiSelected: (emoji: EmojiItem) => {
            this.handleEmojiSelected(emoji);
          },
          onCustomEmojiSelected: (group: EmojiGroup, emoji: Emoji) => {
            this.handleCustomEmojiSelected(group, emoji);
          },
          onDeleteClick: () => {
            this.handleDeleteLastCharacter();
          },
          onInputFocusChange: (focused: boolean) => {
            if (!focused) {
              this.showKeyboardPlaceholder = false;
            }
          },
          onInputChange: () => {
            if (!this.isLoadingDraft) {
              this.saveDraftWithDebounce();
            }
            this.notifyTypingStatus();
          },
          onAtTrigger: (cursorPosition: number) => {
            if (this.shouldEnableMention()) {
              this.handleAtInput(cursorPosition);
            }
          },
          onActionItemClick: (menuItem: MenuItem) => {
            menuItem.action();
          },
          onMorePanelExpand: () => {
            this.refreshGroupCallStatus();
          },
          onDidChange: (rangeBefore: TextRange, rangeAfter: TextRange) => {
            // Save draft with debounce when content changes
            if (!this.isLoadingDraft) {
              this.saveDraftWithDebounce();
            }
            
            const beforeStart = rangeBefore.start ?? 0;
            const beforeEnd = rangeBefore.end ?? beforeStart;
            const afterStart = rangeAfter.start ?? 0;
            const afterEnd = rangeAfter.end ?? afterStart;
            
            const beforeLen = beforeEnd - beforeStart;
            const afterLen = afterEnd - afterStart;
            
            if (afterLen > beforeLen) {
              // Text was inserted
              const insertPos = beforeStart;
              const insertLen = afterLen - beforeLen;
              console.log(`[MessageInput] onDidChange: INSERT at ${insertPos}, len=${insertLen}`);
              
              // Update mention positions - mentions at or after insertion point shift right
              this.mentionList.forEach((mention: MentionInfo) => {
                if (mention.startIndex >= insertPos) {
                  mention.startIndex += insertLen;
                  console.log(`[MessageInput]   mention shifted to ${mention.startIndex}`);
                }
              });
            } else if (beforeLen > afterLen) {
              // Text was deleted
              const deleteStart = afterStart;
              const deleteLen = beforeLen - afterLen;
              const deleteEnd = deleteStart + deleteLen;
              console.log(`[MessageInput] onDidChange: DELETE from ${deleteStart} to ${deleteEnd}`);
              this.handleMentionDeletion(deleteStart, deleteEnd);
            }

            return true;
          }
        } as ClassicInputBarCallbacks
      })
        .opacity(this.isTextInputVoiceRecording ? 0 : 1)
      }
    }
    .width('100%')
  }

  /**
   * Build the minimalist (default) input bar
   * Layout: [+] [input + emoji] [microphone] [camera]
   */
  @Builder
  private buildMinimalistStyle() {
    MinimalistInputBar({
        showEmojiPicker: $showEmojiPicker,
        inputFocused: $inputFocused,
        isVoiceRecording: $isVoiceRecording,
        effectiveConfig: this.effectiveConfig,
        richEditorController: this.richEditorController,
        hasMoreActionRedDot: this.hasPendingMoreActionRedDot(),
        callbacks: {
          onMoreClick: () => {
            this.refreshGroupCallStatus();
            if (this.dialogController) {
              this.dialogController.open();
            }
          },
          onEmojiToggle: (showEmoji: boolean) => {
            // Emoji toggle handled by MinimalistInputBar
          },
          onVoiceRecordStart: (fromTextInput?: boolean) => {
            this.isTextInputVoiceRecording = fromTextInput ?? false;
            this.startVoiceRecording(fromTextInput ?? false);
          },
          onVoiceRecordEnd: (x: number, y: number, forceCancel?: boolean) => {
            this.finishVoiceRecordingAt(x, y, forceCancel ?? false);
          },
          onVoiceRecordPointerUpdate: (x: number, y: number) => {
            this.updateVoiceRecordActionAt(x, y);
          },
          onCameraClick: () => {
            this.takePhoto();
          },
          onInputFocusChange: (focused: boolean) => {
            if (!focused) {
              this.showKeyboardPlaceholder = false;
            }
          },
          onSubmit: () => {
            this.sendTextMessage();
          },
          onInputChange: () => {
            if (!this.isLoadingDraft) {
              this.saveDraftWithDebounce();
            }
            this.notifyTypingStatus();
          },
          onAtTrigger: (cursorPosition: number) => {
            if (this.shouldEnableMention()) {
              this.handleAtInput(cursorPosition);
            }
          },
          onDidChange: (rangeBefore: TextRange, rangeAfter: TextRange) => {
            // Save draft with debounce when content changes
            if (!this.isLoadingDraft) {
              this.saveDraftWithDebounce();
            }
            
            const beforeStart = rangeBefore.start ?? 0;
            const beforeEnd = rangeBefore.end ?? beforeStart;
            const afterStart = rangeAfter.start ?? 0;
            const afterEnd = rangeAfter.end ?? afterStart;
            
            const beforeLen = beforeEnd - beforeStart;
            const afterLen = afterEnd - afterStart;
            
            if (afterLen > beforeLen) {
              // Text was inserted
              const insertPos = beforeStart;
              const insertLen = afterLen - beforeLen;
              console.log(`[MessageInput] onDidChange: INSERT at ${insertPos}, len=${insertLen}`);
              
              // Update mention positions - mentions at or after insertion point shift right
              this.mentionList.forEach((mention: MentionInfo) => {
                if (mention.startIndex >= insertPos) {
                  mention.startIndex += insertLen;
                  console.log(`[MessageInput]   mention shifted to ${mention.startIndex}`);
                }
              });
            } else if (beforeLen > afterLen) {
              // Text was deleted
              const deleteStart = afterStart;
              const deleteLen = beforeLen - afterLen;
              const deleteEnd = deleteStart + deleteLen;
              console.log(`[MessageInput] onDidChange: DELETE from ${deleteStart} to ${deleteEnd}`);
              this.handleMentionDeletion(deleteStart, deleteEnd);
            }

            return true;
          },
          onEmojiSelected: (emoji: EmojiItem) => {
            this.handleEmojiSelected(emoji);
          },
          onDeleteClick: () => {
            this.handleDeleteLastCharacter();
          }
        } as MinimalistInputBarCallbacks
      })

    this.QuotePreviewBar()

    Button()
      .width(0)
      .height(0)
      .opacity(0)
      .focusable(true)
      .id(this.hiddenButtonId)


    if (this.showEmojiPicker) {
      EmojiPicker({
        onEmojiClick: (emoji: EmojiItem) => {
          this.handleEmojiSelected(emoji);
        },
        onCustomEmojiClick: (group: EmojiGroup, emoji: Emoji) => {
          this.handleCustomEmojiSelected(group, emoji);
        },
        onDeleteClick: () => {
          this.handleDeleteLastCharacter();
        },
        onSendClick: () => {
          this.sendTextMessage();
        }
      })
        .transition({
          type: TransitionType.Insert,
          opacity: 1,
          translate: { y: 0 }
        })
        .transition({
          type: TransitionType.Delete,
          opacity: 0,
          translate: { y: 280 }
        })
    }

    // Keyboard placeholder to push input bar up
    if (this.showKeyboardPlaceholder && !this.showEmojiPicker) {
      Column()
        .width('100%')
        .height(280) // Same height as emoji picker
        .backgroundColor('transparent')
        .transition({
          type: TransitionType.Insert,
          opacity: 1,
          translate: { y: 0 }
        })
        .transition({
          type: TransitionType.Delete,
          opacity: 0,
          translate: { y: 280 }
        })
    }
  }

  /**
   * Get action menu items for classic input bar
   */
  private getActionMenuItems(): MenuItem[] {
    const menuItems: MenuItem[] = [];
    
    menuItems.push({
      id: MessageInputActionIDs.ALBUM,
      text: $r('app.string.menu_image'),
      icon: $rawfile('messageinput/classic/image_icon.svg'),
      showRedDot: this.isRedDotRequested(MessageInputActionIDs.ALBUM),
      action: () => {
        this.consumeRedDot(MessageInputActionIDs.ALBUM);
        this.selectImage();
      }
    });

    if (this.effectiveConfig.isShowPhotoTaker) {
      menuItems.push({
        id: MessageInputActionIDs.TAKE_PHOTO,
        text: $r('app.string.menu_photo'),
        icon: $rawfile('messageinput/classic/camera_action_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.TAKE_PHOTO),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.TAKE_PHOTO);
          this.takePhoto();
        }
      });
    }

    if (this.effectiveConfig.isShowPhotoTaker) {
      menuItems.push({
        id: MessageInputActionIDs.RECORD_VIDEO,
        text: $r('app.string.menu_video'),
        icon: $rawfile('messageinput/classic/video_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.RECORD_VIDEO),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.RECORD_VIDEO);
          this.recordVideo();
        }
      });
    }

    menuItems.push({
      id: MessageInputActionIDs.FILE,
      text: $r('app.string.menu_file'),
      icon: $rawfile('messageinput/classic/document_icon.svg'),
      showRedDot: this.isRedDotRequested(MessageInputActionIDs.FILE),
      action: () => {
        this.consumeRedDot(MessageInputActionIDs.FILE);
        this.selectFile();
      }
    });

    if (this.effectiveConfig.isShowVideoCall) {
      menuItems.push({
        id: MessageInputActionIDs.VIDEO_CALL,
        text: $r('app.string.menu_video_call'),
        icon: $rawfile('messageinput/classic/video_call_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.VIDEO_CALL),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.VIDEO_CALL);
          this.startVideoCall();
        }
      });
    }

    if (this.effectiveConfig.isShowAudioCall) {
      menuItems.push({
        id: MessageInputActionIDs.AUDIO_CALL,
        text: $r('app.string.menu_voice_call'),
        icon: $rawfile('messageinput/classic/voice_call_icon.svg'),
        showRedDot: this.isRedDotRequested(MessageInputActionIDs.AUDIO_CALL),
        action: () => {
          this.consumeRedDot(MessageInputActionIDs.AUDIO_CALL);
          this.startAudioCall();
        }
      });
    }

    (this.effectiveConfig.customActions ?? []).forEach((action: MessageInputCustomAction) => {
      menuItems.push({
        id: action.id,
        text: action.text,
        icon: action.icon,
        showRedDot: this.isRedDotRequested(action.id),
        action: () => {
          this.consumeRedDot(action.id);
          action.onClick();
        }
      });
    });

    menuItems.push({
      id: MessageInputActionIDs.CUSTOM_MESSAGE,
      text: $r('app.string.menu_custom'),
      icon: $rawfile('messageinput/classic/custom_icon.svg'),
      showRedDot: this.isRedDotRequested(MessageInputActionIDs.CUSTOM_MESSAGE),
      action: () => {
        this.consumeRedDot(MessageInputActionIDs.CUSTOM_MESSAGE);
        this.sendTextLinkCustomMessage();
      }
    });

    return menuItems;
  }

  private sendTextLinkCustomMessage(): void {
    if (!this.inputState) {
      console.warn('[MessageInput] sendTextLinkCustomMessage: inputState is not ready');
      return;
    }
    try {
      const contentText = '欢迎加入腾讯云 IM 大家庭！';
      const customData = JSON.stringify({
        'businessID': 'text_link',
        'text': contentText,
        'link': 'https://cloud.tencent.com/document/product/269/3794'
      } as Record<string, string>);
      const payload = new CustomSendMessagePayload(customData, contentText, '');
      const option = new SendMessageOption();
      option.needReadReceipt = this.effectiveConfig.enableReadReceipt ?? false;
      option.offlinePushInfo = this.createOfflinePushInfoForDescription(contentText);

      this.inputState.sendMessage(payload, option, new CompletionHandlerAdapter(() => {
        console.log('[MessageInput] sendTextLinkCustomMessage: sent successfully');
      }, (code: number, desc: string) => {
        console.error(`[MessageInput] sendTextLinkCustomMessage failed: code=${code}, message=${desc}`);
        this.showSendFailedToast();
      }));
    } catch (error) {
      console.error(`[MessageInput] sendTextLinkCustomMessage exception: ${error}`);
    }
  }

  private showSendFailedToast(): void {
    Toast.error($r('app.string.message_input_send_failed'), this.getUIContext());
  }

  private async sendTextMessage() {
    console.log(`[MessageInput] === sendTextMessage START ===`);
    const messageText = await this.getMessageText();
    console.log(`[MessageInput] Message text received: "${messageText}"`);
    
    if (!messageText.trim() || !this.inputState) {
      console.warn(`[MessageInput] Message is empty or inputState not ready, aborting send`);
      return;
    }

    if (this.chatbotController?.canInterrupt === true) {
      Toast.info($r('app.string.message_input_chatbot_waiting_tips'), this.getUIContext());
      return;
    }

    // Build atUserList from mentionList
    const atUserList: string[] = this.mentionList.map((mention: MentionInfo): string => mention.userID);
    console.log(`[MessageInput] atUserList: [${atUserList.join(', ')}]`);

    // Clear draft BEFORE sending message (not dependent on send result)
    this.clearDraft();

    // Clear mention list
    this.mentionList = [];

    this.clearEditor();

    try {
      const payload = new TextSendMessagePayload(messageText.trim());
      const option = new SendMessageOption();
      option.needReadReceipt = this.effectiveConfig.enableReadReceipt ?? false;
      if (atUserList.length > 0) {
        option.atUserList = atUserList;
        console.log(`[MessageInput] Message has ${atUserList.length} mentions`);
      }
      option.offlinePushInfo = this.createOfflinePushInfoForText(messageText.trim());
      option.quotedMessage = this.quotedMessage;
      this.clearQuotedMessage();

      console.log(`[MessageInput] Sending message: "${messageText.trim()}", mentions: ${atUserList.length}`);

      this.inputState.sendMessage(payload, option, new CompletionHandlerAdapter(() => {
        console.log(`[MessageInput] Message sent successfully`);
        this.chatbotController?.onTextMessageSent();
        this.onTextMessageSent?.();
      }, (code: number, desc: string) => {
        console.error(`[MessageInput] Send failed: code=${code}, message=${desc}`);
        this.showSendFailedToast();
      }));
    } catch (error) {
      console.error(`[MessageInput] sendTextMessage exception: ${error}`);
    }
    console.log(`[MessageInput] === sendTextMessage END ===`);
  }

  private async selectImage(): Promise<void> {
    try {
      const results: AlbumPickerResult[] = await AlbumPicker.pickMedia();
      if (results.length > 0) {
        const result = results[0];
        if (result.filePath) {
          if (result.type === PickMode.IMAGE) {
            this.handleSelectedMedia(result.filePath, MessageType.IMAGE, result.sourceUri);
          } else if (result.type === PickMode.VIDEO) {
            this.handleSelectedMedia(result.filePath, MessageType.VIDEO, result.sourceUri);
          }
        }
      } else {
      }
    } catch (error) {
    }
  }

  private async takePhoto(): Promise<void> {
    try {
      const videoRecorder = VideoRecorder.getInstance();
      
      await videoRecorder.takePhoto(
        { defaultFrontCamera: false },
        {
          onPhotoCaptured: (filePath: string) => {
            console.log(`[MessageInput] Photo captured successfully: ${filePath}`);
            this.handleSelectedMedia(filePath, MessageType.IMAGE);
          },
          onError: (errorCode: VideoRecorderErrorCode) => {
            console.error(`[MessageInput] Photo capture failed: ${errorCode}`);
          }
        } as RecordListener,
        this.context
      );
    } catch (error) {
      console.error('[MessageInput] Photo capture error:', error);
    }
  }

  private async recordVideo(): Promise<void> {
    try {
      const videoRecorder = VideoRecorder.getInstance();
      
      await videoRecorder.takeVideo(
        { recordMode: RecordMode.VIDEO_ONLY },
        {
          onVideoCaptured: (filePath: string, duration: number) => {
            console.log(`[MessageInput] Video recorded successfully: ${filePath}, duration: ${duration}s`);
            this.handleSelectedMedia(filePath, MessageType.VIDEO);
          },
          onError: (errorCode: VideoRecorderErrorCode) => {
            console.error(`[MessageInput] Video recording failed: ${errorCode}`);
          }
        } as RecordListener,
        this.context
      );
    } catch (error) {
      console.error('[MessageInput] Video recording error:', error);
    }
  }

  private async handleSelectedMedia(mediaPath: string, messageType: MessageType, sourceUri?: string) {
    if (!this.inputState) {

      return;
    }
    const user_file_uri = mediaPath;
    const tempDir = this.context.cacheDir + "/media/";
    const fileName = user_file_uri.split("/").pop() || `temp_${Date.now()}`;
    const app_file_path = tempDir + fileName;

    // Ensure temp directory exists
    try {
      await fs.mkdir(tempDir, true);
    } catch (error) {
      // Directory might already exist, ignore error
    }

    try {
      const srcStat = await fs.stat(user_file_uri);
      if (srcStat.size <= 0) {
        console.error(`[MessageInput] Source media is empty, abort: ${user_file_uri}`);
        const emptyTip = getContext().resourceManager.getStringSync($r('app.string.cloud_media_download_failed').id);
        Toast.error(emptyTip, this.getUIContext());
        return;
      }
    } catch (statErr) {
      console.error(`[MessageInput] Stat source media failed: ${JSON.stringify(statErr)}`);
      const failTip = getContext().resourceManager.getStringSync($r('app.string.cloud_media_download_failed').id);
      Toast.error(failTip, this.getUIContext());
      return;
    }

    let userFileOpened: fs.File | undefined;
    let appFileOpened: fs.File | undefined;
    try {
      userFileOpened = await fs.open(user_file_uri, fs.OpenMode.READ_ONLY);
      appFileOpened = await fs.open(app_file_path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      await fs.copyFile(userFileOpened.fd, appFileOpened.fd, 0);
    } catch (copyErr) {
      console.error(`[MessageInput] copyFile failed: ${JSON.stringify(copyErr)}`);
      const failTip = getContext().resourceManager.getStringSync($r('app.string.cloud_media_download_failed').id);
      Toast.error(failTip, this.getUIContext());
      try { await fs.unlink(app_file_path); } catch (_) { /* ignore */ }
      return;
    } finally {
      if (userFileOpened) {
        try { await fs.close(userFileOpened); } catch (_) { /* ignore */ }
      }
      if (appFileOpened) {
        try { await fs.close(appFileOpened); } catch (_) { /* ignore */ }
      }
    }

    try {
      const dstStat = await fs.stat(app_file_path);
      if (dstStat.size <= 0) {
        console.error(`[MessageInput] Copied media is empty, abort: ${app_file_path}`);
        try { await fs.unlink(app_file_path); } catch (_) { /* ignore */ }
        const emptyTip = getContext().resourceManager.getStringSync($r('app.string.cloud_media_download_failed').id);
        Toast.error(emptyTip, this.getUIContext());
        return;
      }
    } catch (statErr) {
      console.error(`[MessageInput] Stat copied media failed: ${JSON.stringify(statErr)}`);
    }

    try {
      let payload: SendMessagePayload | undefined = undefined;
      let pushDescription = '';

      if (messageType === MessageType.IMAGE) {
        let imageWidth = 0;
        let imageHeight = 0;
        try {
          const imageSourceApi = image.createImageSource(app_file_path);
          const imageInfo = await imageSourceApi.getImageInfo();
          imageWidth = imageInfo.size.width;
          imageHeight = imageInfo.size.height;
          console.log(`[MessageInput] Image dimensions: ${imageWidth}x${imageHeight}`);
        } catch (error) {
          console.error('[MessageInput] Failed to get image dimensions:', error);
        }
        payload = new ImageSendMessagePayload(app_file_path, imageWidth, imageHeight);
        pushDescription = getContext().resourceManager.getStringSync($r('app.string.message_type_image').id);
      } else if (messageType === MessageType.VIDEO) {
        const fileExtension = app_file_path.split('.').pop()?.toLowerCase() || 'mp4';
        console.log(`[MessageInput] Video type: ${fileExtension}`);

        const videoFileName = app_file_path.split('/').pop()?.split('.')[0] || 'video_cover';
        const thumbnail_file_path = tempDir + videoFileName + '_cover.jpg';

        let videoDurationSec = 1;
        let snapshotWidth = 0;
        let snapshotHeight = 0;
        let snapshotPath = '';

        try {
          // 优先使用相册的原始 uri 查 asset（本地拷贝路径查不到）
          const queryUri = sourceUri && sourceUri.length > 0 ? sourceUri : user_file_uri;
          let predicates = new dataSharePredicates.DataSharePredicates();
          predicates.equalTo('uri', queryUri);
          let fetchResult = await photoAccessHelper.getPhotoAccessHelper(getContext()).getAssets({
            fetchColumns: [photoAccessHelper.PhotoKeys.DURATION],
            predicates: predicates,
          });
          const asset: photoAccessHelper.PhotoAsset = await fetchResult.getFirstObject();

          const videoDuration = asset.get(photoAccessHelper.PhotoKeys.DURATION) as number;
          videoDurationSec = (videoDuration / 1000);
          console.log(`[MessageInput] Video duration: ${videoDurationSec} seconds`);

          const thumbnail: image.PixelMap = await asset.getThumbnail();
          const thumbnailInfo = await thumbnail.getImageInfo();
          snapshotWidth = thumbnailInfo.size.width;
          snapshotHeight = thumbnailInfo.size.height;
          console.log(`[MessageInput] Video thumbnail dimensions: ${snapshotWidth}x${snapshotHeight}`);

          const imagePackerApi = image.createImagePacker();
          let thumbnail_file: fs.File | undefined;
          try {
            thumbnail_file = await fs.open(thumbnail_file_path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
            await imagePackerApi.packToFile(thumbnail, thumbnail_file.fd, {
              format: 'image/jpeg',
              quality: 100,
            });
            snapshotPath = thumbnail_file_path;
          } finally {
            if (thumbnail_file) {
              try { await fs.close(thumbnail_file); } catch (_) { /* ignore */ }
            }
          }
        } catch (error) {
          console.error('[MessageInput] Failed to get video info or generate thumbnail:', error);
        }

        payload = new VideoSendMessagePayload(app_file_path, fileExtension, videoDurationSec,
          snapshotPath, snapshotWidth, snapshotHeight);
        pushDescription = getContext().resourceManager.getStringSync($r('app.string.message_type_video').id);
      }

      if (!payload) {
        return;
      }

      const option = new SendMessageOption();
      option.needReadReceipt = this.effectiveConfig.enableReadReceipt ?? false;
      option.offlinePushInfo = this.createOfflinePushInfoForDescription(pushDescription);
      option.quotedMessage = this.quotedMessage;
      this.clearQuotedMessage();

      if (this.inputState) {
        this.inputState.sendMessage(payload, option, new CompletionHandlerAdapter(undefined, (code: number, desc: string) => {
          console.error(`[MessageInput] Send media failed: code=${code}, message=${desc}`);
          this.showSendFailedToast();
        }));
      }
    } catch (error) {

    }
  }

  private handleEmojiSelected(emoji: EmojiItem) {
    this.insertEmojiToEditor(emoji);
    this.inputFocused = false;
  }

  private handleCustomEmojiSelected(group: EmojiGroup, emoji: Emoji) {
    const groupIndex = EmojiManager.getInstance().emojiGroupList
      .findIndex((item: EmojiGroup) => item.id === group.id);
    if (groupIndex < 0 || !emoji.key) {
      return;
    }
    this.sendFaceMessage(groupIndex, emoji.key);
  }

  private sendFaceMessage(faceIndex: number, faceData: string) {
    if (!this.inputState || !faceData) {
      return;
    }
    const payload = new FaceSendMessagePayload(faceIndex, faceData);
    const option = new SendMessageOption();
    option.needReadReceipt = this.effectiveConfig.enableReadReceipt ?? false;
    option.offlinePushInfo = this.createOfflinePushInfoForDescription(
      getContext().resourceManager.getStringSync($r('app.string.message_type_animate_emoji').id));
    option.quotedMessage = this.quotedMessage;
    this.clearQuotedMessage();
    this.inputState.sendMessage(payload, option, new CompletionHandlerAdapter(undefined, (code: number, desc: string) => {
      console.error(`[MessageInput] Send face failed: code=${code}, message=${desc}`);
      this.showSendFailedToast();
    }));
  }

  private handleDeleteLastCharacter() {
    try {
      const spans = this.richEditorController.getSpans({
        start: 0,
        end: -1
      });

      if (!spans || spans.length === 0) {
        return;
      }
      let totalLength = 0;
      spans.forEach((span) => {
        const textSpan = span as RichEditorTextSpanResult;
        if (textSpan.value !== undefined && textSpan.value !== null) {
          totalLength += textSpan.value.length;
        } else {
          totalLength += 1;
        }
      });
      if (totalLength > 0) {
        this.richEditorController.deleteSpans({
          start: totalLength - 1,
          end: totalLength
        });
      } else {
      }

    } catch (error) {
    }
  }

  /**
   * Get message text from RichEditor spans
   * Key insight: BuilderSpan occupies 1 position in editor, but represents full mentionText
   * We track spans sequentially and match mentions by their startIndex
   */
  private async getMessageText(): Promise<string> {
    try {
      const spans = await this.richEditorController.getSpans({
        start: 0,
        end: -1
      });

      console.log(`[MessageInput] === getMessageText ===`);
      console.log(`[MessageInput] spans.length=${spans.length}, mentionList.length=${this.mentionList.length}`);

      let messageText = '';
      let currentPosition = 0;
      
      // Create a map of mention positions for O(1) lookup
      const mentionMap = new Map<number, MentionInfo>();
      this.mentionList.forEach((m: MentionInfo) => {
        mentionMap.set(m.startIndex, m);
        console.log(`[MessageInput]   mention: startIndex=${m.startIndex}, text="${m.mentionText}"`);
      });
      
      for (let i = 0; i < spans.length; i++) {
        const span = spans[i];
        
        // Check if this position has a mention
        const mention = mentionMap.get(currentPosition);
        if (mention) {
          console.log(`[MessageInput] [${i}] pos=${currentPosition} -> Mention: "${mention.mentionText}"`);
          messageText += mention.mentionText;
          currentPosition += 1; // BuilderSpan = 1 position
          continue;
        }
        
        // Check TextSpan
        const textSpan = span as RichEditorTextSpanResult;
        if (textSpan.value !== undefined && textSpan.value !== null) {
          console.log(`[MessageInput] [${i}] pos=${currentPosition} -> Text: "${textSpan.value}"`);
          messageText += textSpan.value;
          currentPosition += textSpan.value.length;
          continue;
        }
        
        // Check ImageSpan (emoji)
        const imageSpan = span as RichEditorImageSpanResult;
        if (imageSpan.valueResourceStr !== undefined || imageSpan.valuePixelMap !== undefined) {
          let imageResource: string | Resource | undefined = imageSpan.valueResourceStr;
          if (imageResource) {
            let resourceStr = '';
            if (typeof imageResource === 'string') {
              resourceStr = imageResource;
            } else {
              resourceStr = JSON.stringify(imageResource);
            }
            const emojiName = EmojiDataManager.getEmojiNameByResourceString(resourceStr);
            if (emojiName) {
              console.log(`[MessageInput] [${i}] pos=${currentPosition} -> Emoji: "${emojiName}"`);
              messageText += emojiName;
            }
          }
          currentPosition += 1;
          continue;
        }
        
        // Unknown span - likely a BuilderSpan without matching mention (shouldn't happen)
        console.warn(`[MessageInput] [${i}] pos=${currentPosition} -> Unknown span, skipping`);
        currentPosition += 1;
      }

      console.log(`[MessageInput] Final text: "${messageText}"`);
      return messageText;

    } catch (error) {
      console.error(`[MessageInput] getMessageText error: ${error}`);
      return '';
    }
  }

  private insertEmojiToEditor(emoji: EmojiItem) {
    try {
      const emojiResource = EmojiDataManager.getEmojiImageResource(emoji.imageFile);
      const selection = this.richEditorController.getSelection();
      const cursorPosition = selection.selection[1];
      this.richEditorController.addImageSpan(emojiResource, {
        imageStyle: {
          size: [20, 20],
          verticalAlign: ImageSpanAlignment.CENTER,
          objectFit: ImageFit.Contain
        },
        offset: cursorPosition
      });
    } catch (error) {
    }
  }

  private clearEditor() {
    try {
      this.richEditorController.deleteSpans();
    } catch (error) {
    }
  }

  private hideKeyboard() {
    this.inputFocused = false;
    this.showKeyboardPlaceholder = false;
    try {
      focusControl.requestFocus(this.hiddenButtonId);
    } catch (error) {
      console.warn('[MessageInputBar] hideKeyboard error:', error);
    }
  }

  /**
   * Aligned with Android primeRealtimeRecognizer(): bring up the ASR session and the Opus capture
   * as soon as recording starts, so sliding onto "文" does not wait for a network round trip.
   */
  private primeRealtimeAsr(): void {
    this.stopRealtimeAsr();
    if (!RealtimeAsrAudioCapture.isSupported()) {
      return;
    }
    this.realtimeSdkListener = {
      onExperimentalNotify: (key: string, param: string | Object): void => {
        const response = AsrSession.parseNotify(key, param);
        if (response) {
          this.onRealtimeTranscript(response);
        }
      }
    };
    V2TIMManager.getInstance().addSDKListener(this.realtimeSdkListener);
    const listener: AsrSessionListener = {
      onStarted: () => {
        this.realtimeAsrActive = true;
        // Upload from press: the pre-roll only covers the startRealtimeTranscriber round trip.
        this.flushRealtimePackets();
      },
      onStartFailed: (_code: number, _desc: string) => {
        this.realtimeAsrActive = false;
      }
    };
    this.realtimeAsrSession = new AsrSession(listener);
    this.realtimeAsrSession.start();
    const capture = new RealtimeAsrAudioCapture((packet: ArrayBuffer) => this.onRealtimePacket(packet));
    capture.start().then((started: boolean) => {
      if (!started || !this.isVoiceRecording) {
        capture.stop();
        return;
      }
      this.realtimeCapture = capture;
    });
  }

  private onRealtimePacket(packet: ArrayBuffer): void {
    const session = this.realtimeAsrSession;
    if (session && session.sessionId !== undefined) {
      // Aligned with Android UPLOAD_FROM_PRESS: feed the ASR session from the first frame,
      // not from the moment the finger reaches "文". Burst-feeding buffered audio later cannot
      // produce text, because the backend emits results at realtime speaking pace.
      session.pushPacket(packet);
      return;
    }
    this.realtimePackets.push(packet);
    if (this.realtimePackets.length > MessageInput.ASR_PREROLL_CAPACITY) {
      this.realtimePackets.shift();
    }
  }

  private flushRealtimePackets(): void {
    const session = this.realtimeAsrSession;
    if (!session || session.sessionId === undefined) {
      return;
    }
    for (const packet of this.realtimePackets) {
      session.pushPacket(packet);
    }
    this.realtimePackets = [];
  }

  private onRealtimeTranscript(response: AsrSessionTranscript): void {
    const session = this.realtimeAsrSession;
    if (!session) {
      return;
    }
    const id = response.sessionID;
    if (!id || (id !== session.sessionId && id !== session.drainSessionId)) {
      return;
    }
    if (response.isFinished && id === session.sessionId) {
      session.noteRemoteFinished(id);
    }
    if (response.text.length === 0) {
      return;
    }
    this.realtimeSentences.set(response.chunkIndex, response.text);
    const keys = Array.from(this.realtimeSentences.keys()).sort((a: number, b: number) => a - b);
    let joined = '';
    for (const key of keys) {
      joined += this.realtimeSentences.get(key) ?? '';
    }
    this.realtimeTranscript = joined;
  }

  private stopRealtimeAsr(): void {
    this.realtimePackets = [];
    this.realtimeAsrSession?.stop();
    this.realtimeAsrSession = undefined;
    this.realtimeCapture?.stop();
    this.realtimeCapture = undefined;
    if (this.realtimeSdkListener) {
      V2TIMManager.getInstance().removeSDKListener(this.realtimeSdkListener);
      this.realtimeSdkListener = undefined;
    }
    this.realtimeAsrActive = false;
    this.realtimeSentences.clear();
    this.realtimeTranscript = '';
  }

  // Start voice recording with gesture control
  private startVoiceRecording(fromTextInput: boolean = false): void {
    this.stopRealtimeAsr();
    this.showEmojiPicker = false;
    if (!fromTextInput) {
      this.hideKeyboard();
    }
    
    // Reset recording state
    this.recordingDuration = 0;
    this.voiceReleaseInProgress = false;
    this.shouldCancelRecording = false;
    this.shouldTranscribeRecording = false;
    this.dragOffset = 0;
    
    AudioRecorder.getInstance().startRecord(null, false, {
      onDurationUpdate: (duration: number) => {
        this.recordingDuration = duration;
      },
      onRecordingStart: () => {
        this.recordingDuration = 0;
        this.isVoiceRecording = true;
        this.primeRealtimeAsr();
      },
      onRecordingStop: (filePath: string, duration: number) => {
        const releaseAction = this.voiceRecordReleaseAction;
        this.voiceRecordReleaseAction = 'send';
        const asrText = this.realtimeTranscript;
        this.stopRealtimeAsr();
        if (releaseAction === 'transcribe') {
          this.showVoiceTranscriptionDraftView(filePath, duration, asrText);
        }
        this.isVoiceRecording = false;
        this.isTextInputVoiceRecording = false;
        this.voiceReleaseInProgress = false;
        this.recordingDuration = 0;
        this.shouldCancelRecording = false;
        this.shouldTranscribeRecording = false;
        this.dragOffset = 0;
        if (releaseAction === 'send') {
          this.sendVoiceMessage(Math.max(1, Math.floor(duration)), filePath);
        }
      },
      onRecordingCancel: () => {
        this.stopRealtimeAsr();
        const releaseAction = this.voiceRecordReleaseAction;
        this.isVoiceRecording = false;
        this.isTextInputVoiceRecording = false;
        this.voiceReleaseInProgress = false;
        if (releaseAction === 'cancel') {
          this.voiceRecordReleaseAction = 'send';
        }
        this.recordingDuration = 0;
        this.shouldCancelRecording = false;
        this.shouldTranscribeRecording = false;
        this.dragOffset = 0;
      },
      onRecordingTooShort: () => {
        this.stopRealtimeAsr();
        const releaseAction = this.voiceRecordReleaseAction;
        this.isVoiceRecording = false;
        this.isTextInputVoiceRecording = false;
        this.voiceReleaseInProgress = false;
        this.voiceRecordReleaseAction = 'send';
        this.recordingDuration = 0;
        this.shouldCancelRecording = false;
        this.shouldTranscribeRecording = false;
        this.dragOffset = 0;
        if (releaseAction !== 'cancel') {
          Toast.error($r('app.string.audio_too_short_error'), this.getUIContext(), 2000);
        }
      }
    });
  }

  private updateVoiceActionTargetArea(action: VoiceRecordReleaseAction, x: number, y: number, width: number, height: number): void {
    const target: VoiceActionTargetArea = { x, y, width, height };
    if (action === 'cancel') {
      this.cancelActionTarget = target;
    } else if (action === 'transcribe') {
      this.transcribeActionTarget = target;
    }
  }

  private updateVoiceRecordActionAt(x: number, y: number): void {
    this.shouldCancelRecording = this.isPointInVoiceActionTarget(x, y, this.cancelActionTarget,
      this.shouldCancelRecording ? 8 : 0);
    this.shouldTranscribeRecording = !this.shouldCancelRecording &&
      this.isPointInVoiceActionTarget(x, y, this.transcribeActionTarget, this.shouldTranscribeRecording ? 8 : 0);
    if (this.shouldTranscribeRecording && !this.realtimeAsrActive && !this.realtimeAsrSession?.isStarting) {
      // Android beginRecognize(): retry the session if the one created on press failed.
      this.realtimeAsrSession?.start();
    }
  }

  private finishVoiceRecordingAt(x: number, y: number, forceCancel: boolean = false): void {
    if (forceCancel) {
      this.finishVoiceRecording('cancel');
      return;
    }
    this.updateVoiceRecordActionAt(x, y);
    this.finishVoiceRecording(this.shouldCancelRecording
      ? 'cancel'
      : (this.shouldTranscribeRecording ? 'transcribe' : 'send'));
  }

  private isPointInVoiceActionTarget(x: number, y: number, target?: VoiceActionTargetArea,
    extraRadius: number = 0): boolean {
    if (!target || target.width <= 0 || target.height <= 0) {
      return false;
    }
    const centerX = target.x + target.width / 2;
    const centerY = target.y + target.height / 2;
    const radius = Math.min(target.width, target.height) / 2 + extraRadius;
    const deltaX = x - centerX;
    const deltaY = y - centerY;
    return deltaX * deltaX + deltaY * deltaY <= radius * radius;
  }

  // Finish voice recording (send message)
  private finishVoiceRecording(action: VoiceRecordReleaseAction = 'send'): void {
    if (!this.isVoiceRecording || this.voiceReleaseInProgress) {
      return;
    }
    this.voiceReleaseInProgress = true;
    const releaseAction = action === 'send' && this.effectiveConfig.enableSendRecordedVoice === false ? 'cancel' : action;
    this.voiceRecordReleaseAction = releaseAction;
    if (releaseAction === 'cancel') {
      AudioRecorder.getInstance().cancelRecord();
    } else {
      AudioRecorder.getInstance().stopRecord();
    }
  }

  private showVoiceTranscriptionDraftView(filePath: string, duration: number, asrText: string = ''): void {
    if (!filePath) {
      return;
    }
    this.voiceTranscriptionAudioPath = filePath;
    this.voiceTranscriptionAudioDuration = Math.max(1, Math.floor(duration));
    this.voiceTranscriptionText = asrText.trim();
    this.voiceTranscriptionLoading = this.voiceTranscriptionText.length === 0;
    this.showVoiceTranscriptionDraft = true;
    if (this.voiceTranscriptionText.length === 0) {
      // Fallback when realtime ASR is unavailable or produced nothing: convert the whole file.
      this.convertLocalAudioToText(filePath);
    }
  }

  private hideVoiceTranscriptionDraft(): void {
    this.showVoiceTranscriptionDraft = false;
    this.voiceTranscriptionAudioPath = '';
    this.voiceTranscriptionAudioDuration = 0;
    this.voiceTranscriptionText = '';
    this.voiceTranscriptionLoading = false;
  }

  private convertLocalAudioToText(filePath: string): void {
    this.audioTranscriber.convert(filePath, '', (code: number, desc: string) => {
      console.error(`[MessageInput] convert local audio to text failed, code: ${code}, desc: ${desc}`);
    }, (text?: string) => {
      if (!this.showVoiceTranscriptionDraft) {
        return;
      }
      this.voiceTranscriptionLoading = false;
      this.voiceTranscriptionText = text?.trim() ?? '';
    });
  }

  private sendVoiceTranscriptionText(text: string): void {
    if (!text || text.trim().length === 0 || !this.inputState) {
      return;
    }
    if (this.chatbotController?.canInterrupt === true) {
      Toast.info($r('app.string.message_input_chatbot_waiting_tips'), this.getUIContext());
      return;
    }
    const option = new SendMessageOption();
    option.needReadReceipt = this.effectiveConfig.enableReadReceipt ?? false;
    option.offlinePushInfo = this.createOfflinePushInfoForText(text.trim());
    const payload = new TextSendMessagePayload(text.trim());
    this.inputState.sendMessage(payload, option, new CompletionHandlerAdapter(() => {
      this.hideVoiceTranscriptionDraft();
      this.chatbotController?.onTextMessageSent();
      this.onTextMessageSent?.();
    }, (code: number, desc: string) => {
      console.error(`[MessageInput] Send voice transcription text failed: code=${code}, message=${desc}`);
      this.showSendFailedToast();
    }));
  }

  private async sendVoiceMessage(duration: number, voiceFilePath?: string) {
    if (!this.inputState || this.effectiveConfig.enableSendRecordedVoice === false) {
      return;
    }
    try {
      const filePath = voiceFilePath || '';
      if (!filePath) {
        return;
      }
      const payload = new AudioSendMessagePayload(filePath, duration);
      const option = new SendMessageOption();
      option.needReadReceipt = this.effectiveConfig.enableReadReceipt ?? false;
      option.offlinePushInfo = this.createOfflinePushInfoForDescription(
        getContext().resourceManager.getStringSync($r('app.string.message_type_voice').id));
      option.quotedMessage = this.quotedMessage;
      this.clearQuotedMessage();

      this.inputState.sendMessage(payload, option, new CompletionHandlerAdapter(undefined, (code: number, desc: string) => {
        console.error(`[MessageInput] Send voice failed: code=${code}, message=${desc}`);
        this.showSendFailedToast();
      }));

    } catch (error) {
    }
  }

  private async selectFile() {
    try {
      const results = await FilePicker.pickFiles({ maxCount: 1 });
      if (results.length > 0) {
        const filePath: string = results[0].filePath;
        this.handleSelectedFile(filePath);
      } else {
      }
    } catch (error) {
    }
  }

  private async handleSelectedFile(filePath: string) {
    if (!this.inputState) {
      return;
    }

    const user_file_uri = filePath;
    const tempDir = this.context.cacheDir + "/media/";
    const fileName = user_file_uri.split("/").pop() || `temp_file_${Date.now()}`;
    const app_file_path = tempDir + fileName;

    // Ensure temp directory exists
    try {
      await fs.mkdir(tempDir, true);
    } catch (error) {
      // Directory might already exist, ignore error
    }

    try {

      let userFileOpened: fs.File | undefined;
      let appFileOpened: fs.File | undefined;
      try {
        userFileOpened = await fs.open(user_file_uri, fs.OpenMode.READ_ONLY);
        appFileOpened = await fs.open(app_file_path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
        await fs.copyFile(userFileOpened.fd, appFileOpened.fd, 0);
      } finally {
        if (userFileOpened) {
          try { await fs.close(userFileOpened); } catch (_) { /* ignore */ }
        }
        if (appFileOpened) {
          try { await fs.close(appFileOpened); } catch (_) { /* ignore */ }
        }
      }


      const stat = await fs.stat(app_file_path);
      try {
        const fileSize = stat.size;

        // Check for empty file
        if (fileSize === 0) {
          Toast.error($r('app.string.empty_file_error'), this.getUIContext());
          return;
        }

        // Check file size limit (100MB)
        if (fileSize > MessageInput.VIDEO_FILE_MAX_SIZE) {
          Toast.error($r('app.string.file_size_too_large_error'), this.getUIContext());
          return;
        }
      } catch (error) {
        console.error('[MessageInput] Failed to check file size:', error);
        return;
      }

      const fileName = app_file_path.substring(app_file_path.lastIndexOf('/') + 1);
      const payload = new FileSendMessagePayload(app_file_path, fileName, stat.size);

      const option = new SendMessageOption();
      option.needReadReceipt = this.effectiveConfig.enableReadReceipt ?? false;
      option.offlinePushInfo = this.createOfflinePushInfoForDescription(
        getContext().resourceManager.getStringSync($r('app.string.message_type_file').id));
      option.quotedMessage = this.quotedMessage;
      this.clearQuotedMessage();

      this.inputState.sendMessage(payload, option, new CompletionHandlerAdapter(undefined, (code: number, desc: string) => {
        console.error(`[MessageInput] Send file failed: code=${code}, message=${desc}`);
        this.showSendFailedToast();
      }));

    } catch (error) {

    }
  }

  // MARK: - Draft Management

  /**
   * Load draft from ConversationListStore when component appears
   */
  private loadDraft(): void {
    if (!this.conversationID) {
      return;
    }

    this.isLoadingDraft = true;
    this.conversationStore.getConversationInfo(this.conversationID, new GetConversationInfoCompletionHandlerAdapter((info: ConversationInfo) => {
      const draft = info.draft;
      if (draft && draft.length > 0) {
        this.setDraftToEditor(draft);
        console.log(`[MessageInput] Draft loaded: ${draft}`);
      }
      setTimeout(() => {
        this.isLoadingDraft = false;
      }, 200);
    }, (_code: number, desc: string) => {
      console.error(`[MessageInput] Failed to load draft: ${desc}`);
      this.isLoadingDraft = false;
    }));
  }

  /**
   * Set draft content to RichEditor
   * Parses emoji codes and inserts them as image spans
   */
  private setDraftToEditor(draft: string): void {
    // Clear current content first
    this.clearEditor();
    
    // Parse emoji text and insert content
    const segments = EmojiDataManager.parseEmojiText(draft);
    
    segments.forEach((segment) => {
      if (segment.type === 'text') {
        // Insert text span
        this.richEditorController.addTextSpan(segment.content, {
          style: {
            fontColor: this.themeState.colors.textColorPrimary,
            fontSize: 14
          }
        });
      } else if (segment.type === 'emoji' && segment.imageFile) {
        // Insert emoji image span
        const emojiResource = EmojiDataManager.getEmojiImageResource(segment.imageFile);
        this.richEditorController.addImageSpan(emojiResource, {
          imageStyle: {
            size: [20, 20],
            verticalAlign: ImageSpanAlignment.CENTER,
            objectFit: ImageFit.Contain
          }
        });
      }
    });
    
    // Auto focus and move cursor to end after draft is loaded
    setTimeout(() => {
      this.inputFocused = true;
    }, 150);
  }

  /**
   * Save draft with debounce (800ms delay)
   */
  private saveDraftWithDebounce(): void {
    // Cancel previous timer
    if (this.draftSaveTimer) {
      clearTimeout(this.draftSaveTimer);
    }
    
    // Create new timer with debounce delay
    this.draftSaveTimer = setTimeout(() => {
      this.saveDraftImmediately();
    }, MessageInput.DRAFT_SAVE_DELAY);
  }

  /**
   * Save draft immediately to ConversationListStore
   */
  private async saveDraftImmediately(): Promise<void> {
    if (!this.conversationID) {
      return;
    }

    const draftText = await this.getMessageText();

    const draftValue = draftText.trim().length === 0 ? '' : draftText;
    this.conversationStore.setConversationDraft(this.conversationID, draftValue, new CompletionHandlerAdapter(undefined, (_code: number, desc: string) => {
      console.error(`[MessageInput] Failed to save draft: ${desc}`);
    }));
  }

  /**
   * Clear draft from ConversationListStore
   */
  private clearDraft(): void {
    // Cancel any pending draft save timer
    if (this.draftSaveTimer) {
      clearTimeout(this.draftSaveTimer);
      this.draftSaveTimer = undefined;
    }

    if (!this.conversationID) {
      return;
    }

    this.conversationStore.setConversationDraft(this.conversationID, '', new CompletionHandlerAdapter(undefined, (_code: number, desc: string) => {
      console.error(`[MessageInput] Failed to clear draft: ${desc}`);
    }));
  }

  // MARK: - @ Mention Management

  /**
   * Check if @ mention feature should be enabled
   * Only enabled for group conversations with a valid groupID and enableMention config is true
   */
  private shouldEnableMention(): boolean {
    const configEnabled = this.effectiveConfig.enableMention ?? true;
    return configEnabled && this.parsedConversationType === ConversationType.GROUP && this.parsedGroupID.length > 0;
  }

  /**
   * Handle "@" character input - show mention member picker
   * @param cursorPosition Current cursor position after "@" was typed
   */
  private handleAtInput(cursorPosition: number): void {
    // Record the position where "@" was typed (cursor position - 1 because cursor is after "@")
    this.atPosition = cursorPosition - 1;
    
    // Show mention member dialog
    this.showMentionMemberDialog();
  }

  /**
   * Show the mention member picker dialog
   */
  private showMentionMemberDialog(): void {
    if (!this.parsedGroupID) {
      console.warn('[MessageInput] Cannot show mention dialog: groupID is empty');
      return;
    }

    this.mentionDialogController = new CustomDialogController({
      builder: MentionMemberDialog({
        groupID: this.parsedGroupID,
        atPosition: this.atPosition,
        onMembersSelected: (mentions: MentionInfo[]) => {
          this.handleMentionSelected(mentions);
        },
        onCancel: () => {
          // Keep the "@" character when user cancels
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)',
      autoCancel: false
    });

    this.mentionDialogController.open();
  }

  /**
   * Handle selected members from mention picker
   * @param mentions Array of selected MentionInfo
   */
  private handleMentionSelected(mentions: MentionInfo[]): void {
    console.log(`[MessageInput] handleMentionSelected: ${mentions.length} mentions`);
    
    if (mentions.length === 0) {
      return;
    }

    // Delete the "@" character first
    this.richEditorController.deleteSpans({
      start: this.atPosition,
      end: this.atPosition + 1
    });

    // Insert each mention as BuilderSpan
    let insertOffset = this.atPosition;
    mentions.forEach((mention: MentionInfo) => {
      // Set the startIndex for this mention
      mention.startIndex = insertOffset;
      
      const fullMentionText = mention.mentionText;
      console.log(`[MessageInput]   Insert mention at ${insertOffset}: "${fullMentionText}"`);
      
      // Insert BuilderSpan (atomic, non-editable block)
      this.richEditorController.addBuilderSpan(
        () => {
          this.MentionSpanBuilder(fullMentionText);
        },
        { offset: insertOffset }
      );
      
      // BuilderSpan = 1 position
      insertOffset += 1;
      
      // Add to mention list
      this.mentionList.push(mention);
    });

    // Move cursor to end of inserted mentions
    setTimeout(() => {
      this.richEditorController.setCaretOffset(insertOffset);
    }, 50);

    console.log(`[MessageInput] mentionList now has ${this.mentionList.length} items`);
  }

  /**
   * Builder for mention span - creates an atomic, non-editable mention block
   */
  @Builder
  MentionSpanBuilder(text: string) {
    Text(text)
      .fontSize(14)
      .fontColor(this.themeState.colors.textColorPrimary)
      .fontWeight(FontWeight.Medium)
  }

  /**
   * Handle mention deletion when text is deleted
   * BuilderSpan is atomic - when deleted, remove from mentionList and update positions
   */
  private handleMentionDeletion(deleteStart: number, deleteEnd: number): void {
    if (this.isRemovingMention) {
      return;
    }

    const deleteLength = deleteEnd - deleteStart;
    if (deleteLength <= 0 || this.mentionList.length === 0) {
      return;
    }

    // Find mentions that were deleted
    const deletedCount = this.mentionList.filter((mention: MentionInfo) => {
      return mention.startIndex >= deleteStart && mention.startIndex < deleteEnd;
    }).length;

    if (deletedCount > 0) {
      // Remove deleted mentions
      this.mentionList = this.mentionList.filter((mention: MentionInfo) => {
        return mention.startIndex < deleteStart || mention.startIndex >= deleteEnd;
      });
      console.log(`[MessageInput] Removed ${deletedCount} mentions, remaining: ${this.mentionList.length}`);
    }

    // Update positions of remaining mentions after deletion point
    this.mentionList.forEach((mention: MentionInfo) => {
      if (mention.startIndex >= deleteEnd) {
        mention.startIndex -= deleteLength;
      }
    });
  }

  // MARK: - Offline Push Info Creation

  /**
   * Create offline push info for a text message
   */
  private createOfflinePushInfoForText(text: string): OfflinePushInfo {
    return this.createOfflinePushInfoForDescription(text);
  }

  private createOfflinePushInfoForDescription(description: string): OfflinePushInfo {
    const loginUserInfo = LoginStore.shared().state.loginUserInfo;
    const selfUserId = loginUserInfo?.userID ?? '';
    const selfName = loginUserInfo?.nickname || selfUserId;

    const isGroup = this.conversationID.startsWith('group_');
    const groupId = isGroup ? this.conversationID.substring(6) : '';

    let chatName: string | undefined = undefined;
    const conversations = this.conversationStore.state.conversationList;
    const conversationCount = conversations.totalCount();
    for (let i = 0; i < conversationCount; i++) {
      const conversation = conversations.getData(i);
      if (conversation && conversation.conversationID === this.conversationID && conversation.title) {
        chatName = conversation.title;
        break;
      }
    }

    const title = isGroup ? (chatName || groupId) : selfName;

    const ext = this.createOfflinePushExtJson(
      isGroup,
      description,
      isGroup ? groupId : selfUserId,
      title,
      loginUserInfo?.avatarURL
    );

    const pushInfo = new OfflinePushInfo();
    pushInfo.title = title;
    pushInfo.description = this.trimPushDescription(description);
    pushInfo.extensionInfo = new Map<string, Object>();
    pushInfo.extensionInfo.set('ext', ext);
    pushInfo.extensionInfo.set('AndroidOPPOChannelID', 'tuikit');
    pushInfo.extensionInfo.set('AndroidHuaWeiCategory', 'IM');
    pushInfo.extensionInfo.set('AndroidVIVOCategory', 'IM');
    pushInfo.extensionInfo.set('AndroidHonorImportance', 'NORMAL');
    pushInfo.extensionInfo.set('AndroidMeizuNotifyType', 1);
    pushInfo.extensionInfo.set('iOSInterruptionLevel', 'time-sensitive');
    pushInfo.extensionInfo.set('enableIOSBackgroundNotification', false);
    return pushInfo;
  }

  /**
   * Trim push description to max length
   */
  private trimPushDescription(text: string, maxLength: number = 50): string {
    if (typeof text !== 'string') {
      return '';
    }
    const normalized = text.trim().replace(/\n/g, ' ').replace(/\r/g, ' ');
    if (normalized.length <= maxLength) {
      return normalized;
    }
    return normalized.substring(0, maxLength);
  }

  /**
   * Create offline push ext JSON
   */
  private createOfflinePushExtJson(
    isGroup: boolean,
    description: string,
    senderId: string,
    senderNickName: string,
    faceUrl?: string
  ): string {
    interface BusinessInfo {
      version: number;
      action: number;
      content: string;
      sender: string;
      nickname: string;
      chatType: number;
      faceUrl?: string;
    }

    const businessInfo: BusinessInfo = {
      version: 1,
      action: 1,
      content: description,
      sender: senderId,
      nickname: senderNickName,
      chatType: isGroup ? 2 : 1
    };

    if (faceUrl) {
      businessInfo.faceUrl = faceUrl;
    }

    interface ConfigInfo {
      fcmPushType: number;
      fcmNotificationType: number;
    }

    const configInfo: ConfigInfo = {
      fcmPushType: 0,
      fcmNotificationType: 0
    };

    interface ExtJson {
      entity: BusinessInfo;
      timPushFeatures: ConfigInfo;
    }

    const extJson: ExtJson = {
      entity: businessInfo,
      timPushFeatures: configInfo
    };

    return JSON.stringify(extJson);
  }
}
