import { ChatRoomModule } from '../components/room/ChatRoomModule';
import { AppBuilderConfig, ThemeState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import { SearchBar } from '@tencentcloud/atomicx/src/main/ets/search/Index';
import { FriendSearchInfo, GroupSearchInfo, MessageSearchResultItem } from '@tencentcloud/atomicxcore';
import { ConversationList } from '@tencentcloud/atomicx/src/main/ets/conversationlist/Index';
import { ConversationInfo } from '@tencentcloud/atomicxcore';
import { ContactInfo } from '@tencentcloud/atomicxcore';
import { MessageInfo } from '@tencentcloud/atomicxcore';
import { StartConversationDialog, DialogType, GroupInfo, pushStartConversationPage } from '@tencentcloud/atomicx/src/main/ets/contactlist/Index';
import { ImmersiveMode, LevelMode } from '@kit.ArkUI';

@Component
export struct ConversationsPage {
  private static readonly LARGE_TITLE_HEIGHT: number = 44;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State showAddMenu: boolean = false;
  private startConversationDialogController: CustomDialogController | null = null;
  private createGroupDialogController: CustomDialogController | null = null;
  onConversationClick?: (item: ConversationInfo) => void;
  onConversationClickWithMessage?: (item: ConversationInfo, locateMessage?: MessageInfo) => void;

  @Builder
  LargeTitleBuilder() {
    Stack() {
      Text($r('app.string.chat_title'))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .textAlign(TextAlign.Center)
        .width('100%')

      Row() {
        Image($r('app.media.conversation_nav_add'))
          .width(24)
          .height(24)
          .fillColor(this.themeState.colors.textColorPrimary)
          .onClick(() => {
            this.showAddMenu = true;
          })
      }
      .width('100%')
      .height('100%')
      .padding({ right: 16 })
      .justifyContent(FlexAlign.End)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(ConversationsPage.LARGE_TITLE_HEIGHT)
    .backgroundColor(this.themeState.colors.bgColorTopBar)
  }

  @Builder
  AddMenuItem(icon: Resource, text: Resource, onTap: () => void) {
    Row() {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor(this.themeState.colors.textColorFloating)
        .margin({ right: 14 })

      Text(text)
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorFloating)
    }
    .width('100%')
    .height(56)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 18, right: 18 })
    .onClick(onTap)
  }

  @Builder
  AddMenuDialog() {
    Column() {
      Polygon({ width: 16, height: 8 })
        .points([[8, 0], [0, 8], [16, 8]])
        .fill(this.themeState.colors.floatingColorDefault)
        .alignSelf(ItemAlign.End)
        .margin({ right: 14 })

      Column() {
        this.AddMenuItem($r('app.media.conversation_add_menu_chat'), $r('app.string.start_conversation'), () => {
          this.showAddMenu = false;
          this.handleStartConversation();
        })

        if (AppBuilderConfig.getInstance().enableCreateConversation) {
          Divider()
            .color(this.themeState.colors.textColorFloating)
            .opacity(0.12)
            .strokeWidth(1)

          this.AddMenuItem($r('app.media.conversation_add_menu_group'), $r('app.string.create_group_chat'), () => {
            this.showAddMenu = false;
            this.handleCreateGroup();
          })
        }
      }
      .backgroundColor(this.themeState.colors.floatingColorDefault)
      .borderRadius(8)
      .clip(true)
      .width(156)
    }
    .position({ x: '100%', y: ConversationsPage.LARGE_TITLE_HEIGHT - 8 })
    .markAnchor({ x: 156 + 8, y: 0 })
  }

  aboutToAppear(): void {
    ChatRoomModule.ensureRegistered();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.LargeTitleBuilder()
        if (!AppBuilderConfig.getInstance().hideSearch) {
          SearchBar({
            onContactSelect: (contact: FriendSearchInfo) => {
              if (contact.userID) {
                this.showChatDialog(
                  `c2c_${contact.userID}`,
                  contact.friendRemark || contact.userInfo.nickname || contact.userID,
                  contact.userInfo.avatarURL || ''
                );
              }
            },
            onGroupSelect: (group: GroupSearchInfo) => {
              if (group.groupID) {
                this.showChatDialog(
                  `group_${group.groupID}`,
                  group.groupName || group.groupID,
                  group.groupAvatarURL
                );
              }
            },
            onMessageSelect: (result: MessageSearchResultItem) => {
              if (result.conversationID && result.messageList.length > 0) {
                this.showChatDialog(
                  result.conversationID,
                  result.conversationShowName || 'Chat',
                  result.conversationAvatarURL,
                  result.messageList[0]
                );
              }
            },
            onConversationSelect: (result: MessageSearchResultItem) => {
              if (result.conversationID) {
                this.showChatDialog(
                  result.conversationID,
                  result.conversationShowName || 'Chat',
                  result.conversationAvatarURL
                );
              }
            }
          })
        }
        ConversationList({
          onConversationClick: (item: ConversationInfo) => {
            console.info(`Navigate to conversation detail with ID: ${item.conversationID}`);
            if (this.onConversationClick) {
              this.onConversationClick(item);
            }
          }
        })
          .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.themeState.colors.bgColorTopBar)
      .onClick(() => {

        if (this.showAddMenu) {
          this.showAddMenu = false;
        }
      })


      if (this.showAddMenu) {
        Row()
          .width('100%')
          .height('100%')
          .backgroundColor('rgba(0, 0, 0, 0)')
          .onClick(() => {
            this.showAddMenu = false;
          })
      }


      if (this.showAddMenu) {
        this.AddMenuDialog()
      }
    }
    .width('100%')
    .height('100%')
  }


  private handleStartConversation(): void {
    console.info('[ConversationPage] handleStartConversation')
    if (pushStartConversationPage(DialogType.START_CONVERSATION, (contact: ContactInfo) => {
      this.openConversationWithContact(contact);
    })) {
      return;
    }


    if (this.startConversationDialogController) {
      this.startConversationDialogController.close();
      this.startConversationDialogController = null;
    }


    this.startConversationDialogController = new CustomDialogController({
      builder: StartConversationDialog({
        dialogType: DialogType.START_CONVERSATION,
        onCancel: () => {

          this.startConversationDialogController = null;
        },
        onSelectUser: (contact: ContactInfo) => {

          if (contact.userID && this.onConversationClick) {
            const conversationInfo = new ConversationInfo();
            conversationInfo.conversationID = `c2c_${contact.userID}`;
            conversationInfo.title = contact.friendRemark || contact.nickname || contact.userID;
            conversationInfo.avatarURL = contact.avatarURL;
            this.onConversationClick(conversationInfo);
          }
          this.startConversationDialogController?.close();
          this.startConversationDialogController = null;
        }
      }),
      autoCancel: false,
      alignment: DialogAlignment.Default,
      customStyle: true,
      keyboardAvoidMode: KeyboardAvoidMode.NONE,
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND,
      maskColor: Color.Transparent,
      cancel: () => {
        this.startConversationDialogController = null;
      }
    });


    this.startConversationDialogController.open();
  }

  private handleCreateGroup(): void {
    console.info('[ConversationPage] handleCreateGroup')
    if (pushStartConversationPage(DialogType.CREATE_GROUP, undefined, (groupInfo: GroupInfo) => {
      this.openConversationWithGroup(groupInfo);
    })) {
      return;
    }


    if (this.createGroupDialogController) {
      this.createGroupDialogController.close();
      this.createGroupDialogController = null;
    }


    this.createGroupDialogController = new CustomDialogController({
      builder: StartConversationDialog({
        dialogType: DialogType.CREATE_GROUP,
        onCancel: () => {

          this.createGroupDialogController = null;
        },
        onCreateGroup: (groupInfo: GroupInfo) => {
          if (groupInfo.groupID && this.onConversationClick) {
            const conversationInfo = new ConversationInfo();
            conversationInfo.conversationID = `group_${groupInfo.groupID}`;
            conversationInfo.title = groupInfo.groupName || groupInfo.groupID;
            conversationInfo.avatarURL = groupInfo.avatarUrl;
            this.onConversationClick(conversationInfo);
          }
          this.createGroupDialogController = null;
        }
      }),
      autoCancel: false,
      alignment: DialogAlignment.Default,
      customStyle: true,
      keyboardAvoidMode: KeyboardAvoidMode.NONE,
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND,
      maskColor: Color.Transparent,
      cancel: () => {
        this.createGroupDialogController = null;
      }
    });


    this.createGroupDialogController.open();
  }

  private openConversationWithContact(contact: ContactInfo): void {
    if (contact.userID && this.onConversationClick) {
      const conversationInfo = new ConversationInfo();
      conversationInfo.conversationID = `c2c_${contact.userID}`;
      conversationInfo.title = contact.friendRemark || contact.nickname || contact.userID;
      conversationInfo.avatarURL = contact.avatarURL;
      this.onConversationClick(conversationInfo);
    }
  }

  private openConversationWithGroup(groupInfo: GroupInfo): void {
    if (groupInfo.groupID && this.onConversationClick) {
      const conversationInfo = new ConversationInfo();
      conversationInfo.conversationID = `group_${groupInfo.groupID}`;
      conversationInfo.title = groupInfo.groupName || groupInfo.groupID;
      conversationInfo.avatarURL = groupInfo.avatarUrl;
      this.onConversationClick(conversationInfo);
    }
  }

  private showChatDialog(conversationID: string, title: string, avatarURL?: string, message?: MessageInfo): void {
    const conversationInfo = new ConversationInfo();
    conversationInfo.conversationID = conversationID;
    conversationInfo.title = title;
    conversationInfo.avatarURL = avatarURL ?? '';
    
    if (message && this.onConversationClickWithMessage) {
      this.onConversationClickWithMessage(conversationInfo, message);
    } else if (this.onConversationClick) {
      this.onConversationClick(conversationInfo);
    }
  }

}
