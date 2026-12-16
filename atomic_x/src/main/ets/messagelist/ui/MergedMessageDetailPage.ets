import { LoginStore, MessageListStore, MessageInfo } from '@tencentcloud/atomicxcore';
import { MessageActionStore } from '@tencentcloud/atomicxcore';
import { AtomicxNavigator, BackButton, ThemeState } from '../../basecomponent/Index';
import { MergedMessageListCompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { MessageItem, MessageDisplayMode } from './MessageItem';
import { MergedMessageListConfig } from '../config/MessageListConfig';
import { MergedMessageEnrichment } from '../adapter/MergedMessageEnrichment';
import { MessageUtils } from '../utils/MessageUtils';
import { AsrDisplayManager } from '../utils/AsrDisplayManager';
import { TranslationDisplayManager } from '../utils/TranslationDisplayManager';

interface MergedMessageDetailArgs {
  mergedMessage?: MessageInfo;
}

@Builder
export function MergedMessageDetailPageBuilder(args: Object) {
  MergedMessageDetailContent({
    mergedMessage: (args as MergedMessageDetailArgs).mergedMessage,
    onClose: () => {
      AtomicxNavigator.pop();
    }
  })
}

export function pushMergedMessageDetailPage(mergedMessage?: MessageInfo): boolean {
  const args: MergedMessageDetailArgs = { mergedMessage: mergedMessage };
  return AtomicxNavigator.push(wrapBuilder(MergedMessageDetailPageBuilder), args);
}

@CustomDialog
export struct MergedMessageDetailPage {
  controller: CustomDialogController;
  mergedMessage: MessageInfo | undefined = undefined;
  depth: number = 0;

  build() {
    MergedMessageDetailContent({
      mergedMessage: this.mergedMessage,
      depth: this.depth,
      onClose: () => {
        this.controller.close();
      }
    })
  }
}

@Component
export struct MergedMessageDetailContent {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State private isLoading: boolean = true;
  @State private subMessages: MessageInfo[] = [];
  @State private title: string = '';
  @State private asrDisplayManager: AsrDisplayManager = new AsrDisplayManager();
  @State private translationDisplayManager: TranslationDisplayManager = new TranslationDisplayManager();
  @State private placeholderStore: MessageListStore = MessageListStore.create('');

  mergedMessage: MessageInfo | undefined = undefined;
  depth: number = 0;
  onClose?: () => void;

  private readonly HEADER_HEIGHT: number = 44;
  private readonly ENRICHMENT_TIMEOUT_MS: number = 5000;
  private readonly config: MergedMessageListConfig = new MergedMessageListConfig();
  private loadVersion: number = 0;
  private enrichmentTimeoutID?: number;
  private statusBarOverlayId: number = -1;

  aboutToAppear() {
    this.statusBarOverlayId = this.themeState.pushStatusBarOverlay(
      () => this.themeState.colors.bgColorOperate,
      () => this.themeState.colors.bgColorOperate);
    this.loadVersion++;
    if (this.enrichmentTimeoutID !== undefined) {
      clearTimeout(this.enrichmentTimeoutID);
      this.enrichmentTimeoutID = undefined;
    }
    this.isLoading = true;
    this.subMessages = [];
    this.title = this.mergedMessage?.rawMessage?.mergerElem?.title ?? '';
    this.loadSubMessages();
  }

  aboutToDisappear() {
    if (this.statusBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.statusBarOverlayId);
      this.statusBarOverlayId = -1;
    }
    this.loadVersion++;
    if (this.enrichmentTimeoutID !== undefined) {
      clearTimeout(this.enrichmentTimeoutID);
      this.enrichmentTimeoutID = undefined;
    }
  }

  private loadSubMessages() {
    if (!this.mergedMessage) {
      this.isLoading = false;
      return;
    }

    const loadVersion = this.loadVersion;
    const actionStore = MessageActionStore.create(this.mergedMessage);
    actionStore.downloadMergedMessageList(new MergedMessageListCompletionHandlerAdapter((messageList: MessageInfo[]) => {
      if (this.loadVersion !== loadVersion) {
        return;
      }
      const sortedMessages = Array.from(messageList);
      sortedMessages.sort((a: MessageInfo, b: MessageInfo) => (a.timestamp ?? 0) - (b.timestamp ?? 0));
      const selfUserID = LoginStore.shared().state.loginUserInfo?.userID ?? '';
      for (const message of sortedMessages) {
        message.isSentBySelf = selfUserID.length > 0 && message.from?.userID === selfUserID;
      }
      const showMessages = (): void => {
        if (this.loadVersion !== loadVersion) {
          return;
        }
        this.subMessages = Array.from(sortedMessages);
        this.isLoading = false;
      };
      this.enrichmentTimeoutID = setTimeout(() => {
        if (this.loadVersion !== loadVersion) {
          return;
        }
        this.enrichmentTimeoutID = undefined;
        showMessages();
      }, this.ENRICHMENT_TIMEOUT_MS);
      MergedMessageEnrichment.fill(sortedMessages).then(() => {
        if (this.loadVersion !== loadVersion) {
          return;
        }
        if (this.enrichmentTimeoutID !== undefined) {
          clearTimeout(this.enrichmentTimeoutID);
          this.enrichmentTimeoutID = undefined;
        }
        showMessages();
      });
    }, (code: number, desc: string) => {
      if (this.loadVersion !== loadVersion) {
        return;
      }
      console.error('[MergedMessageDetailPage] downloadMergedMessageList failed:', code, desc);
      this.subMessages = [];
      this.isLoading = false;
    }));
  }

  build() {
    Column() {
      this.buildHeader()

      if (this.isLoading) {
        this.buildLoadingView()
      } else if (this.subMessages.length === 0) {
        this.buildEmptyView()
      } else {
        this.buildMessageList()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  private buildHeader() {
    Row() {
      BackButton({
        leadingInset: 0,
        onBack: () => {
          this.onClose?.();
        }
      })

      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Row()
        .width(44)
        .height(44)
    }
    .width('100%')
    .height(this.HEADER_HEIGHT)
    .padding({ left: 12, right: 8 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  private buildLoadingView() {
    Column() {
      LoadingProgress()
        .width(40)
        .height(40)
        .color(this.themeState.colors.textColorSecondary)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private buildEmptyView() {
    Column() {
      Text($r('app.string.search_no_messages'))
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorSecondary)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private buildMessageList() {
    Scroll() {
      Column() {
        ForEach(this.subMessages, (message: MessageInfo) => {
          Column() {
            this.buildMessageItem(message)
            Divider()
              .height(0.5)
              .color(this.themeState.colors.strokeColorSecondary)
              .margin({ left: this.config.horizontalPadding + 40 + this.config.avatarSpacing,
                right: this.config.horizontalPadding })
          }
          .width('100%')
        }, (message: MessageInfo, index: number) =>
          `${message.msgID}_${MessageUtils.getMessageStateHash(message)}_${index}`)
      }
      .width('100%')
      .padding({ top: 8, bottom: 8 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
    .align(Alignment.Top)
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  private buildMessageItem(message: MessageInfo) {
    MessageItem({
      message: message,
      messageListStore: this.placeholderStore,
      config: this.config,
      initialShowAvatar: true,
      displayMode: MessageDisplayMode.Merged,
      asrDisplayManager: this.asrDisplayManager,
      translationDisplayManager: this.translationDisplayManager,
      onTranslationBubbleLongPress: (message: MessageInfo) => {
      }
    })
      .padding({ left: this.config.horizontalPadding, right: this.config.horizontalPadding, top: 12, bottom: 12 })
  }
}