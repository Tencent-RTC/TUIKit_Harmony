import { AtomicxNavigator, Avatar, AvatarContentType, AvatarSize, ThemeState } from '../../basecomponent/Index';
import { MessageCheckBox } from './MessageCheckBox';
import {
  ContactInfo,
  ContactState,
  ContactStore,
  ConversationInfo,
  ConversationListState,
  ConversationListStore,
  ConversationLoadOption
} from '@tencentcloud/atomicxcore';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { UserPicker, UserPickerData } from '../../userpicker/components/UserPicker';

enum ForwardTargetSelectorPage {
  CONVERSATIONS = 'conversations',
  CONTACTS = 'contacts'
}

interface ForwardTarget {
  conversationID: string;
  title: string;
  avatarURL: string;
}

interface ForwardTargetSelectorArgs {
  currentConversationID?: string;
  previewText?: string;
  onConfirm?: (conversationIDs: string[]) => void;
  onCancel?: () => void;
}

@Builder
function ForwardTargetSelectorPageBuilder(args: Object) {
  ForwardTargetSelectorContent({
    currentConversationID: (args as ForwardTargetSelectorArgs).currentConversationID,
    previewText: (args as ForwardTargetSelectorArgs).previewText,
    onConfirm: (args as ForwardTargetSelectorArgs).onConfirm,
    onCancel: (args as ForwardTargetSelectorArgs).onCancel,
    headerTopMargin: 0,
    onClose: () => {
      AtomicxNavigator.pop();
    }
  })
}

export function pushForwardTargetSelectorPage(currentConversationID: string | undefined,
  onConfirm: (conversationIDs: string[]) => void, onCancel?: () => void, previewText?: string): boolean {
  const args: ForwardTargetSelectorArgs = {
    currentConversationID: currentConversationID,
    previewText: previewText,
    onConfirm: onConfirm,
    onCancel: onCancel
  };
  return AtomicxNavigator.push(wrapBuilder(ForwardTargetSelectorPageBuilder), args, (): boolean => {
    onCancel?.();
    return false;
  });
}

@CustomDialog
export struct ForwardTargetSelector {
  controller: CustomDialogController;
  currentConversationID?: string;
  onConfirm?: (conversationIDs: string[]) => void;
  onCancel?: () => void;

  build() {
    ForwardTargetSelectorContent({
      currentConversationID: this.currentConversationID,
      onConfirm: this.onConfirm,
      onCancel: this.onCancel,
      onClose: () => {
        this.controller.close();
      }
    })
  }
}

@Component
struct ForwardTargetSelectorContent {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State private conversationListStore: ConversationListStore = ConversationListStore.create();
  @State private conversationListState: ConversationListState = this.conversationListStore.state;
  @State private contactListStore: ContactStore = ContactStore.shared;
  @State private contactListState: ContactState = this.contactListStore.state as ContactState;
  @State private selectedConversationIDs: Set<string> = new Set();
  @State private selectedConversations: ForwardTarget[] = [];
  @State private friendList: UserPickerData<ContactInfo>[] = [];
  @State private page: ForwardTargetSelectorPage = ForwardTargetSelectorPage.CONVERSATIONS;
  @State private isLoading: boolean = false;
  @State private isContactLoading: boolean = false;

  currentConversationID?: string;
  previewText?: string;
  onConfirm?: (conversationIDs: string[]) => void;
  onCancel?: () => void;
  onClose?: () => void;
  headerTopMargin: number = 24;

  private readonly HEADER_HEIGHT: number = 44;
  private readonly ITEM_HEIGHT: number = 64;
  private readonly AVATAR_SIZE: number = 40;
  private readonly HORIZONTAL_PADDING: number = 16;

  private statusBarOverlayId: number = -1;

  aboutToAppear(): void {
    if (this.headerTopMargin === 0) {
      this.statusBarOverlayId = this.themeState.pushStatusBarOverlay(
        () => this.themeState.colors.bgColorBottomBar,
        () => this.themeState.colors.bgColorBottomBar);
    }
    this.loadConversations();
  }

  aboutToDisappear(): void {
    if (this.statusBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.statusBarOverlayId);
      this.statusBarOverlayId = -1;
    }
  }

  build() {
    Column() {
      if (this.page === ForwardTargetSelectorPage.CONTACTS) {
        this.ContactPickerView();
      } else {
        this.ConversationSelectorView();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorBottomBar)
  }

  @Builder
  private ConversationSelectorView() {
    Column() {
      this.HeaderBar();
      this.ConversationListView();
      this.SelectedConversationBar();
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private ContactPickerView() {
    if (this.isContactLoading) {
      Column() {
        LoadingProgress()
          .width(40)
          .height(40)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      UserPicker({
        dataSource: this.friendList,
        defaultSelectedItems: this.getSelectedContactUserIDs(),
        showNavigationBar: true,
        showBackButton: true,
        showSearchBar: false,
        title: $r('app.string.forward_select_from_contacts'),
        confirmButtonText: $r('app.string.confirm'),
        showHeaderConfirm: true,
        showBottomConfirm: false,
        allowEmptyConfirm: this.getSelectedContactUserIDs().length > 0,
        titleTopMargin: this.headerTopMargin,
        onCancel: (): void => {
          this.page = ForwardTargetSelectorPage.CONVERSATIONS;
        },
        onSelectedChanged: (selectedUsers: UserPickerData<ContactInfo>[]): void => {
          this.selectContacts(selectedUsers);
          this.page = ForwardTargetSelectorPage.CONVERSATIONS;
        }
      })
    }
  }

  @Builder
  private HeaderBar() {
    Stack() {
      Row() {
        Text($r('app.string.cancel'))
          .fontSize(this.themeState.fonts.fontBody.size)
          .fontColor(this.themeState.colors.textColorPrimary)
          .onClick((): void => {
            this.onCancel?.();
            this.onClose?.();
          })

        Blank()
      }
      .width('100%')
      .height(this.HEADER_HEIGHT)
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.forward_select_conversation'))
        .fontSize(this.themeState.fonts.fontNavTitle.size)
        .fontWeight(this.themeState.fonts.fontNavTitle.weight)
        .fontColor(this.themeState.colors.textColorPrimary)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height(this.HEADER_HEIGHT)
    .margin({ top: this.headerTopMargin })
    .padding({ left: this.HORIZONTAL_PADDING, right: this.HORIZONTAL_PADDING })
    .backgroundColor(this.themeState.colors.bgColorBottomBar)
  }

  @Builder
  private ConversationListView() {
    Column() {
      Row() {
        Text($r('app.string.forward_select_from_contacts'))
          .fontSize(this.themeState.fonts.fontBody.size)
          .fontColor(this.themeState.colors.textColorPrimary)
          .layoutWeight(1)

        Image($rawfile('basecomponent/common_forward_icon.svg'))
          .width(16)
          .height(16)
          .fillColor(this.themeState.colors.textColorTertiary)
          .matchTextDirection(true)
      }
      .width('100%')
      .height(this.themeState.metrics.contactItemH)
      .padding({ left: this.HORIZONTAL_PADDING, right: this.HORIZONTAL_PADDING })
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.themeState.colors.listColorDefault)
      .onClick((): void => {
        this.openContactPicker();
      })

      Text($r('app.string.forward_recent_chats'))
        .fontSize(this.themeState.fonts.fontSummary.size)
        .fontColor(this.themeState.colors.textColorSecondary)
        .width('100%')
        .padding({ left: this.HORIZONTAL_PADDING, right: this.HORIZONTAL_PADDING, top: 8, bottom: 8 })
        .backgroundColor(this.themeState.colors.bgColorBottomBar)

      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .margin({ top: 100 })
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.themeState.colors.listColorDefault)
      } else {
        List() {
          LazyForEach(this.conversationListState.conversationList, (conversation: ConversationInfo) => {
            ListItem() {
              this.ConversationRow(conversation);
            }
          }, (conversation: ConversationInfo) => conversation.conversationID)
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.themeState.colors.listColorDefault)
        .divider({
          strokeWidth: 0.5,
          color: this.themeState.colors.strokeColorSecondary,
          startMargin: this.HORIZONTAL_PADDING + 22 + 12 + this.AVATAR_SIZE + 12,
          endMargin: 0
        })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  private ConversationRow(conversation: ConversationInfo) {
    Row() {
      MessageCheckBox({
        isSelected: this.selectedConversationIDs.has(conversation.conversationID),
        isEnabled: true,
        onTap: (): void => {
          this.toggleConversation(conversation);
        }
      })
        .margin({ right: 12 })

      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: conversation.avatarURL ?? '',
          name: conversation.title ?? ''
        },
        avatarSize: AvatarSize.M
      })
        .width(this.AVATAR_SIZE)
        .height(this.AVATAR_SIZE)

      Text(conversation.title ?? $r('app.string.forward_unnamed_conversation'))
        .fontSize(this.themeState.fonts.fontBody.size)
        .fontColor(this.themeState.colors.textColorPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .margin({ left: 12 })
    }
    .width('100%')
    .height(this.ITEM_HEIGHT)
    .padding({ left: this.HORIZONTAL_PADDING, right: this.HORIZONTAL_PADDING })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.themeState.colors.listColorDefault)
    .onClick((): void => {
      this.toggleConversation(conversation);
    })
  }

  @Builder
  private SelectedConversationBar() {
    Row() {
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.selectedConversations, (conversation: ForwardTarget) => {
            this.ConversationChip(conversation);
          }, (conversation: ForwardTarget) => conversation.conversationID)
        }
        .justifyContent(FlexAlign.Start)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .height(32)
      .layoutWeight(1)

      Row() {
        Text() {
          Span($r('app.string.forward_send'))
          Span(`(${this.selectedConversationIDs.size})`)
        }
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.selectedConversationIDs.size > 0
          ? this.themeState.colors.textColorButton
          : this.themeState.colors.textColorButtonDisabled)
      }
      .backgroundColor(this.selectedConversationIDs.size > 0
        ? this.themeState.colors.buttonColorPrimaryDefault
        : this.themeState.colors.buttonColorPrimaryDisabled)
      .borderRadius(this.themeState.metrics.smallButtonRadius)
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })
      .margin({ left: 12 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        if (this.selectedConversationIDs.size === 0) {
          return;
        }
        this.onConfirm?.(Array.from(this.selectedConversationIDs));
        this.onClose?.();
      })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.themeState.colors.bgColorBottomBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  private ConversationChip(conversation: ForwardTarget) {
    Avatar({
      content: {
        type: AvatarContentType.Image,
        url: conversation.avatarURL,
        name: conversation.title
      },
      avatarSize: AvatarSize.S
    })
      .width(32)
      .height(32)
      .onClick((): void => {
        this.removeConversation(conversation.conversationID);
      })
  }

  private openContactPicker(): void {
    this.isContactLoading = true;
    this.contactListStore.loadFriends(new CompletionHandlerAdapter((): void => {
      const friends: UserPickerData<ContactInfo>[] = [];
      this.contactListState.friendList.forEach((contact: ContactInfo): void => {
        if (contact.userID) {
          friends.push({
            key: contact.userID,
            label: contact.friendRemark || contact.nickname || contact.userID,
            avatarUrl: contact.avatarURL || '',
            extraData: contact
          });
        }
      });
      this.friendList = friends;
      this.isContactLoading = false;
      this.page = ForwardTargetSelectorPage.CONTACTS;
    }, (_code: number, desc: string): void => {
      console.error('[ForwardTargetSelector] Failed to load friends:', desc);
      this.isContactLoading = false;
    }));
  }

  private selectContacts(contacts: UserPickerData<ContactInfo>[]): void {
    const contactIDs: Set<string> = new Set();
    contacts.forEach((item: UserPickerData<ContactInfo>): void => {
      const contact: ContactInfo = item.extraData;
      const conversationID: string = `c2c_${contact.userID}`;
      contactIDs.add(conversationID);
      this.addTarget({
        conversationID,
        title: contact.friendRemark || contact.nickname || contact.userID || '',
        avatarURL: contact.avatarURL || ''
      });
    });

    const friendConversationIDs: Set<string> = new Set(
      this.friendList.map((item: UserPickerData<ContactInfo>): string => `c2c_${item.key}`)
    );
    this.selectedConversations
      .filter((target: ForwardTarget): boolean =>
        friendConversationIDs.has(target.conversationID) && !contactIDs.has(target.conversationID)
      )
      .forEach((target: ForwardTarget): void => {
        this.removeConversation(target.conversationID);
      });
  }

  private getSelectedContactUserIDs(): string[] {
    return Array.from(this.selectedConversationIDs)
      .filter((conversationID: string): boolean => conversationID.startsWith('c2c_'))
      .map((conversationID: string): string => conversationID.substring(4));
  }

  private toggleConversation(conversation: ConversationInfo): void {
    if (this.selectedConversationIDs.has(conversation.conversationID)) {
      this.removeConversation(conversation.conversationID);
      return;
    }
    this.addTarget({
      conversationID: conversation.conversationID,
      title: conversation.title ?? '',
      avatarURL: conversation.avatarURL ?? ''
    });
  }

  private addTarget(target: ForwardTarget): void {
    if (this.selectedConversationIDs.has(target.conversationID)) {
      return;
    }
    this.selectedConversationIDs.add(target.conversationID);
    this.selectedConversationIDs = new Set(this.selectedConversationIDs);
    this.selectedConversations = [...this.selectedConversations, target];
  }

  private removeConversation(conversationID: string): void {
    this.selectedConversationIDs.delete(conversationID);
    this.selectedConversationIDs = new Set(this.selectedConversationIDs);
    this.selectedConversations = this.selectedConversations.filter((target: ForwardTarget): boolean => target.conversationID !== conversationID);
  }

  private loadConversations(): void {
    this.isLoading = true;
    const option = new ConversationLoadOption();
    this.conversationListStore.loadConversations(option, new CompletionHandlerAdapter((): void => {
      this.isLoading = false;
    }, (_code: number, desc: string): void => {
      this.isLoading = false;
      console.error('[ForwardTargetSelector] Failed to load conversations:', desc);
    }));
  }
}
