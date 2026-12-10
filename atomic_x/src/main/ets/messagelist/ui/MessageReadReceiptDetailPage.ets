import { MessageActionStore } from '@tencentcloud/atomicxcore';
import { MessageInfo, MessageListStore, TextMessagePayload, FileMessagePayload } from '@tencentcloud/atomicxcore';
import { formatMessageFileSize } from '../cells/FileMessageView';
import { MessageUtils } from '../utils/MessageUtils';
import { GroupMember } from '@tencentcloud/atomicxcore';
import {
  AtomicxNavigator,
  Avatar,
  AvatarContentType,
  AvatarSize,
  BackButton,
  TextUtils,
  ThemeState,
  Toast
} from '../../basecomponent/Index';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';

interface MessageReadReceiptDetailArgs {
  message: MessageInfo;
  messageListStore: MessageListStore;
}

@Builder
function MessageReadReceiptDetailPageBuilder(args: Object) {
  MessageReadReceiptDetailContent({
    message: (args as MessageReadReceiptDetailArgs).message,
    messageListStore: (args as MessageReadReceiptDetailArgs).messageListStore,
    onClose: () => {
      AtomicxNavigator.pop();
    }
  })
}

export function pushMessageReadReceiptDetailPage(message: MessageInfo, messageListStore: MessageListStore): boolean {
  const args: MessageReadReceiptDetailArgs = { message: message, messageListStore: messageListStore };
  return AtomicxNavigator.push(wrapBuilder(MessageReadReceiptDetailPageBuilder), args);
}

@CustomDialog
export struct MessageReadReceiptDetailPage {
  controller: CustomDialogController;
  message!: MessageInfo;
  messageListStore!: MessageListStore;

  build() {
    MessageReadReceiptDetailContent({
      message: this.message,
      messageListStore: this.messageListStore,
      onClose: () => {
        this.controller.close();
      }
    })
  }
}

@Component
struct MessageReadReceiptDetailContent {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();

  message!: MessageInfo;
  messageListStore!: MessageListStore;
  onClose?: () => void;

  private messageActionStore?: MessageActionStore = undefined;
  @State private selectedReadTab: boolean = true;

  @State private readMemberList: GroupMember[] = [];
  @State private unReadMemberList: GroupMember[] = [];
  @State private hasMoreReadMembers: boolean = true;
  @State private hasMoreUnReadMembers: boolean = true;

  private readonly HEADER_HEIGHT: number = 44;
  private readonly MEMBER_CELL_HEIGHT: number = 56;
  private statusBarOverlayId: number = -1;

  aboutToAppear() {
    // Header is bgColorOperate (same as MergedMessageDetailPage); keep the status bar area the same color.
    this.statusBarOverlayId = this.themeState.pushStatusBarOverlay(
      () => this.themeState.colors.bgColorOperate,
      () => this.themeState.colors.bgColorOperate);
    this.messageActionStore = MessageActionStore.create(this.message);
    this.selectedReadTab = (this.message.readReceiptInfo?.readCount ?? 0) > 0;
    this.loadInitialData();
  }

  aboutToDisappear() {
    if (this.statusBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.statusBarOverlayId);
      this.statusBarOverlayId = -1;
    }
  }

  build() {
    Column() {
      this.buildHeader();

      Divider()
        .width('100%')
        .strokeWidth(0.5)
        .color(this.themeState.colors.strokeColorPrimary)

      Column({ space: 4 }) {
        Text(this.getPreviewTime())
          .fontSize(12)
          .fontColor(this.themeState.colors.textColorSummary)
        if (this.message.messagePayload instanceof FileMessagePayload) {
          this.buildFilePreview(this.message.messagePayload as FileMessagePayload);
        } else {
          Text(this.getPreviewText())
            .fontSize(16)
            .fontColor(this.themeState.colors.textColorPrimary)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 16, right: 16, top: 12, bottom: 16 })

      Divider()
        .width('100%')
        .height(8)
        .color(this.themeState.colors.bgColorDefault)
        .strokeWidth(8)

      Column() {
        Row() {
          this.buildReceiptTab(true);
          this.buildReceiptTab(false);
        }
        .width('100%')
        .height(48)
        .padding({ left: 16, right: 16 })

        Divider()
          .width('100%')
          .strokeWidth(0.5)
          .color(this.themeState.colors.strokeColorSecondary)

        Scroll() {
          Column() {
            ForEach(this.getMembers(this.selectedReadTab), (member: GroupMember) => {
              this.buildMemberRow(member);
            }, (member: GroupMember) => member.userID)

            if (this.hasMoreMembers(this.selectedReadTab)) {
              this.buildLoadMoreButton(this.selectedReadTab);
            }
          }
          .width('100%')
          .justifyContent(FlexAlign.Start)
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        .align(Alignment.Top)
      }
      .layoutWeight(1)
      .width('100%')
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
        onBack: () => {
          this.onClose?.();
        }
      })

      Text($r('app.string.read_receipt_detail_title'))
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
    .padding({ left: 0, right: 0 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  // File message preview: 40 type icon + file name (single line, middle ellipsis) over its size.
  // Row height is fixed to the icon so the member list below always keeps the remaining space.
  @Builder
  private buildFilePreview(payload: FileMessagePayload) {
    Row() {
      Image($rawfile('messagelist/icon_message_file.svg'))
        .width(40)
        .height(40)

      Column({ space: 2 }) {
        Text(payload.fileName || $r('app.string.messagelist_unknown_file'))
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(formatMessageFileSize(payload.fileSize))
          .fontSize(13)
          .fontColor(this.themeState.colors.textColorSecondary)
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
    }
    .width('100%')
    .height(40)
  }

  private getPreviewText(): string {
    const payload = this.message.messagePayload as TextMessagePayload | undefined;
    if (payload && payload.text !== undefined) {
      return payload.text;
    }
    // Non-text types (voice / merged / custom ...) fall back to the shared abstract, e.g. "[Voice]".
    return MessageUtils.getMessageAbstractString(this.message);
  }

  private getPreviewTime(): string {
    const time = new Date((this.message.timestamp ?? 0) * 1000);
    const hours = time.getHours().toString().padStart(2, '0');
    const minutes = time.getMinutes().toString().padStart(2, '0');
    return `${hours}:${minutes}`;
  }

  private getMembers(isRead: boolean): Array<GroupMember> {
    return isRead ? this.readMemberList : this.unReadMemberList;
  }

  private hasMoreMembers(isRead: boolean): boolean {
    return isRead ? this.hasMoreReadMembers : this.hasMoreUnReadMembers;
  }

  private getSectionTitle(isRead: boolean): Resource {
    return isRead ? $r('app.string.read_receipt_read_by') : $r('app.string.read_receipt_delivered_to');
  }

  @Builder
  private buildReceiptTab(isRead: boolean) {
    Column() {
      Row() {
        Text(this.getSectionTitle(isRead))
          .fontSize(15)
          .fontColor(this.selectedReadTab === isRead
            ? this.themeState.colors.buttonColorPrimaryDefault
            : this.themeState.colors.textColorSecondary)

        Text(` (${this.getMembers(isRead).length})`)
          .fontSize(15)
          .fontColor(this.selectedReadTab === isRead
            ? this.themeState.colors.buttonColorPrimaryDefault
            : this.themeState.colors.textColorSecondary)
      }
      .layoutWeight(1)

      Row()
        .width(32)
        .height(3)
        .borderRadius(1.5)
        .backgroundColor(this.selectedReadTab === isRead
          ? this.themeState.colors.buttonColorPrimaryDefault
          : Color.Transparent)
    }
    .layoutWeight(1)
    .height(48)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.selectedReadTab = isRead;
    })
  }

  @Builder
  private buildMemberRow(member: GroupMember) {
    Stack({ alignContent: Alignment.BottomStart }) {
      Row() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: member.avatarURL,
            name: TextUtils.getAvatarLetter(member.nameCard || member.nickname || member.userID) || '',
          },
          avatarSize: AvatarSize.M,
        })

        Text((member.nameCard || member.nickname || member.userID).toString())
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 12 })

        Blank();
      }
      .width('100%')
      .height(this.MEMBER_CELL_HEIGHT)
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Row() {
        Divider()
          .layoutWeight(1)
          .strokeWidth(0.5)
          .color(this.themeState.colors.strokeColorSecondary)
      }
      .width('100%')
      .height(0.5)
      .padding({ left: 68 })
    }
    .width('100%')
    .height(this.MEMBER_CELL_HEIGHT)
  }

  @Builder
  private buildLoadMoreButton(isRead: boolean) {
    Row() {
      Row() {
        Blank();
        Text($r('app.string.messagelist_loading_more'))
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorLink)
        Blank();
      }
      .width('100%')
      .padding({ top: 12, bottom: 12 })
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .borderRadius(8)
      .onClick(() => {
        this.loadMoreMembers(isRead);
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .margin({ top: 8 })
  }

  private loadInitialData() {
    if (!this.messageActionStore) {
      return;
    }

    this.messageActionStore.loadReadMembers(20, new CompletionHandlerAdapter(() => {
      this.syncStateFromStore();
    }, () => {
      Toast.info($r('app.string.read_receipt_load_failed'), this.getUIContext());
    }));

    this.messageActionStore.loadUnreadMembers(20, new CompletionHandlerAdapter(() => {
      this.syncStateFromStore();
    }, () => {
      Toast.info($r('app.string.read_receipt_load_failed'), this.getUIContext());
    }));
  }

  private loadMoreMembers(isRead: boolean) {
    if (!this.messageActionStore) {
      return;
    }

    this.messageActionStore.loadMoreMembers(isRead, new CompletionHandlerAdapter(() => {
      this.syncStateFromStore();
    }, () => {
      Toast.info($r('app.string.read_receipt_load_failed'), this.getUIContext());
    }));
  }

  private syncStateFromStore() {
    if (!this.messageActionStore) {
      return;
    }
    const state = this.messageActionStore.state;
    this.readMemberList = Array.from(state.readMemberList);
    this.unReadMemberList = Array.from(state.unreadMemberList);
    this.hasMoreReadMembers = state.hasMoreReadMembers;
    this.hasMoreUnReadMembers = state.hasMoreUnreadMembers;
  }

}
