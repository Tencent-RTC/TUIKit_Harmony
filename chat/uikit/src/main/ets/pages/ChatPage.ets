import { MessageInfo } from '@tencentcloud/atomicxcore';
import { LanguageState, NotifyParams, ThemeState, TUIEventBus, TUIObserver } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import { MessageList, MultiSelectBottomBar, MultiSelectActions, MessageListStyleProtocol } from '@tencentcloud/atomicx/src/main/ets/messagelist/Index';
import { MessageInput, ChatMessageInputConfig, MessageInputConfigProtocol } from '@tencentcloud/atomicx/src/main/ets/messageinput/Index';
import { UIContext } from '@ohos.arkui.UIContext';
import { ChatRoomIntegration } from '../components/room/ChatRoomIntegration';
import { ChatRoomModule } from '../components/room/ChatRoomModule';

// NOTE: Call-related event publishing (AtomicCallEventPublisher, TUICallKit
// invocation reporting) has been moved into the atomic_x MessageInput /
// chat setting components, aligned with the Android blueprint. ChatPage no
// longer needs to know about it: host apps that only integrate the atomic_x
// components still emit correct call events.

@CustomDialog
export struct ChatDialog {
  controller: CustomDialogController;
  conversationID: string = '';
  title: string = 'chat';
  status: string = '';
  avatarUrl: string = '';
  locateMessage?: MessageInfo = undefined;
  onBack?: () => void;
  onUserClick?: (userID: string) => void;
  onChatHeaderClick?: (conversationID: string, uiContext: UIContext) => void;
  onSecurityReportClick?: () => void;
  @Prop enableCalls: boolean = true;
  headerActionIcon?: Resource;
  moreActionRedDotIDs?: string[];
  onMoreActionRedDotTap?: (actionID: string) => void;
  messageListConfig?: MessageListStyleProtocol;
  messageInputConfig?: MessageInputConfigProtocol;

  build() {
    Column() {
      ChatPage({
        conversationID: this.conversationID,
        enableCalls: this.enableCalls,
      title: this.title,
      status: this.status,
      avatarUrl: this.avatarUrl,
      locateMessage: this.locateMessage,
      moreActionRedDotIDs: this.moreActionRedDotIDs,
      onMoreActionRedDotTap: this.onMoreActionRedDotTap,
      messageListConfig: this.messageListConfig,
      messageInputConfig: this.messageInputConfig,
      onBack: () => {
        if (this.onBack) {
          this.onBack();
        }
        this.controller.close();
      },
      onUserClick: (userID: string) => {
        if (this.onUserClick) {
          this.onUserClick(userID);
        }
      },
      onChatHeaderClick: (conversationID: string, uiContext: UIContext) => {
        if (this.onChatHeaderClick) {
          this.onChatHeaderClick(conversationID, uiContext);
        }
      },
      onSecurityReportClick: () => {
        if (this.onSecurityReportClick) {
          this.onSecurityReportClick();
        }
      },
      headerActionIcon: this.headerActionIcon,
      dialogController: this.controller
      })
    }
    .width('100%')
    .height('100%')
    .padding({ top: 39 })
  }
}



@Component
export struct ChatPage {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @StorageProp('ChatRoomHostAvailable') private roomHostAvailable: boolean = false;
  @State conversationID: string = '';
  @State title: string = '';
  @State status: string = '';
  @State avatarUrl: string = '';
  @State locateMessage?: MessageInfo = undefined;
  @State isMultiSelectMode: boolean = false;
  @State isPeerTyping: boolean = false;
  @State selectedCount: number = 0;
  @State showSecurityBar: boolean = false;
  private multiSelectActions?: MultiSelectActions = undefined;

  onBack?: () => void;
  onRegisterBackHandler?: (handler: () => boolean) => void;
  onUserClick?: (userID: string) => void;
  onChatHeaderClick?: (conversationID: string, uiContext: UIContext) => void;
  onSecurityReportClick?: () => void;
  headerActionIcon?: Resource;
  // Which more-panel entries deserve a dot, and where to report a tap. The host
  // owns both, because only it knows what counts as "already seen".
  @Prop enableCalls: boolean = true;
  moreActionRedDotIDs?: string[];
  onMoreActionRedDotTap?: (actionID: string) => void;
  messageListConfig?: MessageListStyleProtocol;
  messageInputConfig?: MessageInputConfigProtocol;
  useUIContextFocus: boolean = false;
  dialogController?: CustomDialogController;
  private chatProfileObserver?: TUIObserver;

  aboutToAppear(): void {
    ChatRoomModule.ensureRegistered();
    this.onRegisterBackHandler?.(() => this.onBackPress());
    this.chatProfileObserver = new ChatProfileUpdatedObserver(this);
    TUIEventBus.getInstance().subscribe('chat.conversation.profileUpdated', null, this.chatProfileObserver);
    console.info(`[ChatPage] subscribe profileUpdated. conversationID=${this.conversationID}`);
  }

  aboutToDisappear(): void {
    if (this.chatProfileObserver) {
      TUIEventBus.getInstance().unsubscribe('chat.conversation.profileUpdated', null, this.chatProfileObserver);
      this.chatProfileObserver = undefined;
      console.info(`[ChatPage] unsubscribe profileUpdated. conversationID=${this.conversationID}`);
    }
  }

  applyProfileUpdate(conversationID: string, title?: string, avatarURL?: string): void {
    console.info(`[ChatPage] applyProfileUpdate. self=${this.conversationID}, incoming=${conversationID}, title=${title}, avatar=${avatarURL}`);
    if (conversationID !== this.conversationID) {
      return;
    }
    if (title !== undefined) {
      this.title = title;
      console.info(`[ChatPage] title updated to: ${title}`);
    }
    if (avatarURL !== undefined) {
      this.avatarUrl = avatarURL;
    }
  }

  onBackPress(): boolean {
    if (ChatRoomModule.onBackPress()) {
      return true;
    }
    if (this.isMultiSelectMode) {
      this.multiSelectActions?.cancel();
      return true;
    }
    return false;
  }

  build() {
    Column() {
      this.LargeTitleBuilder();
      if (this.showSecurityBar) {
        this.SecurityWarningBuilder();
      }
      MessageList({
        conversationID: this.conversationID,
        locateMessage: this.locateMessage,
        config: this.messageListConfig,
        onUserClick: (userID: string) => {
          if (this.onUserClick) {
            this.onUserClick(userID);
          }
        },
        onMultiSelectModeChange: (isMultiSelectMode: boolean, selectedCount: number, actions?: MultiSelectActions) => {
          this.isMultiSelectMode = isMultiSelectMode;
          this.selectedCount = selectedCount;
          this.multiSelectActions = actions;
        }
      })
        .width('100%')
        .layoutWeight(1)

      if (this.isMultiSelectMode) {
        MultiSelectBottomBar({
          selectedCount: this.selectedCount,
          onDelete: () => {
            this.multiSelectActions?.deleteMessages();
          },
          onSeparateForward: () => {
            this.multiSelectActions?.forwardSeparately();
          },
          onMergedForward: () => {
            this.multiSelectActions?.forwardMerged();
          }
        })
      } else {
        MessageInput({
          conversationID: this.conversationID,
          keyboardPlaceholderBottomInset: 24,
          recordingOverlayExtendToBottom: true,
          useUIContextFocus: this.useUIContextFocus,
          config: ChatRoomIntegration.inputConfig(this.messageInputConfig ?? new ChatMessageInputConfig({
            enableTyping: true,
            isShowAudioCall: this.enableCalls,
            isShowVideoCall: this.enableCalls,
            onTypingStatusChanged: (isTyping: boolean): void => {
              this.isPeerTyping = isTyping;
            },
            moreActionRedDotIDs: this.moreActionRedDotIDs,
            onMoreActionRedDotTap: this.onMoreActionRedDotTap
          }), this.conversationID, this.roomHostAvailable)
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorDefault)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  LargeTitleBuilder() {
    Column() {
      Row() {
        Row() {
          if (this.isMultiSelectMode) {
            Text($r('app.string.cancel'))
              .fontSize(17)
              .fontColor(this.themeState.colors.textColorPrimary)
              .onClick(() => {
                this.multiSelectActions?.cancel();
              })
          } else {
            Row() {
              Image($rawfile("basecomponent/common_back_icon.svg"))
                .scale({
                  x: this.languageState.getLayoutDirection() === LayoutDirection.RTL ? -1 : 1,
                  y: 1
                })
                .width(10)
                .height(19)
                .fillColor(this.themeState.colors.textColorPrimary)
            }
            .height(44)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .padding({ left: 0, right: 4 })
            .onClick(() => {
              this.onBack?.();
            })
          }
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
        .justifyContent(FlexAlign.Start)

        Text(this.isPeerTyping ? $r('app.string.chat_typing_indicator') : this.title)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .fontWeight(FontWeight.Medium)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(2)

        Row() {
          Image(this.headerActionIcon ?? $rawfile('conversationlist/ic_public_more.svg'))
            .width(24)
            .height(24)
            .fillColor(this.themeState.colors.textColorPrimary)
            .visibility(this.isMultiSelectMode ? Visibility.Hidden : Visibility.Visible)
            .onClick(() => {
              if (!this.isMultiSelectMode) {
                this.onChatHeaderClick?.(this.conversationID, this.getUIContext());
              }
            })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .height(44)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .width('100%')
        .height(0.5)
        .color(this.themeState.colors.strokeColorPrimary)
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
  }

  @Builder
  SecurityWarningBuilder() {
    Row() {
      Image($rawfile('messagelist/ic_security_warning.svg'))
        .width(16)
        .height(16)
        .fillColor(this.themeState.colors.textColorWarning)
        .margin({ top: 3 })

      Column() {
        Text() {
          Span('请勿轻信汇款、中奖等信息，谨慎对待陌生电话，避免上当受骗。遇到可疑情况请及时反馈。 ')
            .fontColor(this.themeState.colors.textColorWarning)
            .fontSize(14)
          Span('点此举报')
            .fontColor(this.themeState.colors.textColorLink)
            .fontSize(14)
            .onClick(() => {
              if (this.onSecurityReportClick) {
                this.onSecurityReportClick();
              }
            })
        }
        .textAlign(TextAlign.Start)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 10, right: 7 })

      Image($rawfile('messagelist/ic_security_close.svg'))
        .width(22)
        .height(22)
        .padding(3)
        .fillColor(this.themeState.colors.textColorWarning)
        .onClick(() => {
          this.showSecurityBar = false;
        })
    }
    .width('100%')
    .padding({ left: 20, right: 17, top: 16, bottom: 16 })
    .backgroundColor(blendSecurityBarColor(this.themeState.colors.bgColorOperate,
      this.themeState.colors.textColorWarning, SECURITY_BAR_TINT_RATIO))
    .alignItems(VerticalAlign.Top)
  }
}

// Light tint of the warning color over the page background. The WeChat theme's toastColorWarning is
// a solid orange that would swallow the warning text, so it must not be used here.
const SECURITY_BAR_TINT_RATIO: number = 0.12;

function parseArgbChannels(color: string): number[] {
  let hex = color.startsWith('#') ? color.substring(1) : color;
  if (hex.length === 6) {
    hex = 'FF' + hex;
  }
  if (hex.length !== 8) {
    return [255, 255, 255];
  }
  return [
    parseInt(hex.substring(2, 4), 16),
    parseInt(hex.substring(4, 6), 16),
    parseInt(hex.substring(6, 8), 16)
  ];
}

function blendSecurityBarColor(base: string, overlay: string, ratio: number): string {
  const from = parseArgbChannels(base);
  const to = parseArgbChannels(overlay);
  let result = '#';
  for (let i = 0; i < 3; i++) {
    const value = Math.round(from[i] + (to[i] - from[i]) * ratio);
    const channel = Math.min(255, Math.max(0, Number.isNaN(value) ? 255 : value));
    result += channel.toString(16).padStart(2, '0').toUpperCase();
  }
  return result;
}

class ChatProfileUpdatedObserver implements TUIObserver {
  private readonly host: ChatPage;

  constructor(host: ChatPage) {
    this.host = host;
  }

  onNotify(event: string, key: string | null, params: NotifyParams | null): void {
    console.info(`[ChatProfileUpdatedObserver] onNotify. event=${event}, key=${key}, hasData=${params?.data != null}`);
    const data: Record<string, Object> | null | undefined = params?.data;
    if (!data) {
      return;
    }
    const conversationIDValue: Object | undefined = data['conversationID'];
    if (!conversationIDValue) {
      return;
    }
    const conversationID: string = conversationIDValue as string;
    const titleValue: Object | undefined = data['title'];
    const avatarURLValue: Object | undefined = data['avatarURL'];
    const title: string | undefined = titleValue === undefined ? undefined : (titleValue as string);
    const avatarURL: string | undefined = avatarURLValue === undefined ? undefined : (avatarURLValue as string);
    this.host.applyProfileUpdate(conversationID, title, avatarURL);
  }
}