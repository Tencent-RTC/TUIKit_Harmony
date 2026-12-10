import { window } from '@kit.ArkUI';
import { Avatar, AvatarContentType, AvatarSize, PageNavBar, ThemeState } from '../../../basecomponent/Index';
import { ContactInfo, ContactStore } from '@tencentcloud/atomicxcore';
import { GroupStore, LoginStore } from '@tencentcloud/atomicxcore';
import { GroupInfo as CoreGroupInfo } from '@tencentcloud/atomicxcore';
import { GetContactInfoCompletionHandlerAdapter, GetGroupInfoCompletionHandlerAdapter } from '../../../basecomponent/utils/CompletionHandlers';
import { ContactDetailPage } from './ContactDetailPage';
import { GroupDetailPage } from './GroupDetailPage';
import { C2CChatSetting } from '../../../chatsetting/pages/C2CChatSetting';
import { GroupChatSetting } from '../../../chatsetting/pages/GroupChatSetting';

export enum SearchResultType {
  USER = 'user',
  GROUP = 'group'
}

interface SearchResultItem {
  id: string;
  name: string;
  avatar: string;
  subtitle: string;
  type: SearchResultType;
  rawData: ContactInfo;
}

@CustomDialog
export struct AddContactDialog {
  private static readonly USER_ID: string = '';
  // Theme management
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  controller: CustomDialogController;
  @State userIdInput: string = '';
  @State isSearching: boolean = false;
  @State hasSearched: boolean = false;
  @State searchResults: SearchResultItem[] = [];
  @State searchType: SearchResultType = SearchResultType.USER;
  initialSearchType?: SearchResultType;
  @State showDetailPage: boolean = false;
  @State private topInset: number = 0;
  private detailSendForm: boolean = false;
  private myUserID: string = LoginStore.shared().state.loginUserInfo?.userID || '';
  private myUserIdLabel: string = '';
  @State selectedUserInfo: ContactInfo | null = null;
  @State selectedGroupInfo: ContactInfo | null = null;
  @State isAddingFriend: boolean = false;
  @State isJoiningGroup: boolean = false;
  // Callback function
  onCancel?: () => void;
  onSearchUser?: (keyword: string) => void;
  private contactStore: ContactStore = ContactStore.shared;
  private groupStore: GroupStore = GroupStore.shared;

  setSearchType(type: SearchResultType) {
    this.searchType = type;
  }

  aboutToAppear() {
    console.info('[AddContactDialog] Dialog about to appear');
    window.getLastWindow(getContext(this)).then((win: window.Window) => {
      this.topInset = px2vp(win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height);
    });
    this.myUserIdLabel = getContext(this).resourceManager.getStringSync($r('app.string.my_user_id_label'));
    if (this.initialSearchType) {
      this.searchType = this.initialSearchType;
    }
  }

  aboutToDisappear() {
    console.info('[AddContactDialog] Dialog about to disappear');
  }

  @Builder
  SearchBarBuilder() {
    Row() {
      Column() {
        Row() {
          Image($rawfile('search/search_icon.svg'))
            .width(18)
            .height(18)
            .fillColor(this.themeState.colors.textColorTertiary)

          TextInput({
            placeholder: this.searchType === SearchResultType.USER ?
            $r('app.string.user_id_placeholder') :
            $r('app.string.group_id_placeholder'),
            text: this.userIdInput
          })
            .backgroundColor(Color.Transparent)
            .border({ width: 0 })
            .padding({ left: 6, right: 0 })
            .height(36)
            .fontSize(16)
            .fontColor(this.themeState.colors.textColorPrimary)
            .placeholderColor(this.themeState.colors.textColorTertiary)
            .caretColor(this.themeState.colors.buttonColorPrimaryDefault)
            .enterKeyType(EnterKeyType.Search)
            .layoutWeight(1)
            .defaultFocus(true)
            .onChange((value: string) => {
              this.userIdInput = value;
              if (value.trim() === '') {
                this.hasSearched = false;
                this.searchResults = [];
              }
            })
            .onSubmit(() => {
              this.handleSearch();
            })

          if (this.userIdInput.length > 0) {
            Text('×')
              .fontSize(14)
              .fontColor(Color.White)
              .textAlign(TextAlign.Center)
              .width(16)
              .height(16)
              .borderRadius(8)
              .backgroundColor(this.themeState.colors.textColorTertiary)
              .onClick(() => {
                this.userIdInput = '';
                this.hasSearched = false;
                this.searchResults = [];
              })
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 8, right: 8 })
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .height(52)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .borderRadius(6)
    }
    .width('100%')
    .padding({ left: 8, right: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  SearchResultsBuilder() {
    if (this.hasSearched) {
      if (this.isSearching) {
        Column() {
          LoadingProgress()
            .width(30)
            .height(30)
            .color(this.themeState.colors.buttonColorPrimaryDefault)

          Text($r('app.string.searching'))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .margin({ top: 8 })
        }
        .width('100%')
        .height(100)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else if (this.searchResults.length === 0) {
        Column() {
          Image($rawfile('contactlist/contact_searchempty.svg'))
            .width(42)
            .height(42)
            .fillColor(this.themeState.colors.textColorSecondary)

          Text($r('app.string.no_users_found'))
            .fontSize(16)
            .fontColor(this.themeState.colors.textColorSecondary)
            .textAlign(TextAlign.Center)
            .margin({ top: 19 })
        }
        .width('100%')
        .height(140)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16 })
      } else {
        ForEach(this.searchResults, (item: SearchResultItem) => {
          this.SearchResultItemBuilder(item)
        })
      }
    }
  }

  @Builder
  SearchResultItemBuilder(item: SearchResultItem) {
    Column() {
      Row() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: item.avatar,
            name: item.name || item.id,
          },
          avatarSize: AvatarSize.XL,
        })

        Column() {
          Text(item.name || item.id)
            .fontSize(18)
            .fontWeight(600)
            .fontColor(this.themeState.colors.textColorPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(item.type === SearchResultType.USER ?
          $r('app.string.user_id_detail', item.id) : $r('app.string.group_id_detail', item.id))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 4 })

          if (item.type === SearchResultType.USER && item.rawData.aboutMe) {
            Text($r('app.string.personal_signature_detail', item.rawData.aboutMe))
              .fontSize(14)
              .fontColor(this.themeState.colors.textColorSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 4 })
          }
        }
        .layoutWeight(1)
        .margin({ left: 8 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .height(104)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.handleItemClick(item, false);
      })

      Divider()
        .strokeWidth(0.5)
        .color(this.themeState.colors.strokeColorSecondary)
        .margin({ left: 16, right: 0 })

      if (item.type === SearchResultType.USER && item.rawData.isFriend) {
        Text($r('app.string.already_is_friend'))
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorSecondary)
          .width('100%')
          .height(56)
          .textAlign(TextAlign.Center)
      } else {
        Text(item.type === SearchResultType.USER ? $r('app.string.add_contacts_title') : $r('app.string.join_group_chat'))
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorLink)
          .width('100%')
          .height(56)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.handleItemClick(item, true);
          })
      }
    }
    .width('100%')
    .margin({ top: 4 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  build() {
    Column() {
      if (this.showDetailPage) {
        if (this.selectedUserInfo) {
          ContactDetailPage({
            userInfo: this.selectedUserInfo,
            initialSendForm: this.detailSendForm,
            onClose: () => {
              this.handleBackToSearch();
            }
          })
        } else if (this.selectedGroupInfo) {
          GroupDetailPage({
            groupInfo: this.selectedGroupInfo,
            onClose: () => {
              this.handleBackToSearch();
            }
          })
        }
      } else {
        PageNavBar({
          title: this.searchType === SearchResultType.USER ?
          $r('app.string.add_contacts_title') : $r('app.string.join_group_chat'),
          navBackground: this.themeState.colors.bgColorTopBar,
          onBack: () => {
            this.handleCancel();
          }
        })

        this.SearchBarBuilder()

        if (this.searchType === SearchResultType.USER && this.userIdInput.trim().length === 0) {
          Text(`${this.myUserIdLabel}${this.myUserID}`)
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 48 })
        }

        this.SearchResultsBuilder()
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: this.topInset })
    .backgroundColor(this.showDetailPage && this.selectedGroupInfo ? this.themeState.colors.bgColorOperate : this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  private handleCancel() {
    console.info('[AddContactDialog] Cancel button clicked');
    if (this.onCancel) {
      this.onCancel();
    }
    this.controller.close();
  }

  private handleSearch() {
    if (this.userIdInput.trim().length === 0) {
      return;
    }

    console.info(`[AddContactDialog] Search for: ${this.userIdInput}`);


    this.isSearching = true;
    this.hasSearched = true;
    this.searchResults = [];

    if (this.onSearchUser) {
      this.onSearchUser(this.userIdInput);
    }


    this.performSearch(this.userIdInput);
  }

  private performSearch(keyword: string) {
    if (this.searchType === SearchResultType.USER) {
      this.searchUsers(keyword);
    } else {
      this.searchGroups(keyword);
    }
  }

  private searchUsers(keyword: string) {
    this.contactStore.getContactInfo([keyword], new GetContactInfoCompletionHandlerAdapter((contactInfoList: ContactInfo[]) => {
      const result: ContactInfo | undefined = contactInfoList && contactInfoList.length > 0 ? contactInfoList[0] : undefined;
      const resultItems: SearchResultItem[] = result ? [
        {
          id: result.userID || '',
          name: result.nickname || '',
          avatar: result.avatarURL || '',
          subtitle: '',
          type: SearchResultType.USER,
          rawData: result
        } as SearchResultItem
      ] : [];

      this.isSearching = false;
      this.searchResults = resultItems;
    }, () => {
      this.isSearching = false;
      this.searchResults = [];
    }));
  }

  private searchGroups(keyword: string) {
    const self = this;
    const completion = new GetGroupInfoCompletionHandlerAdapter((groupInfo: CoreGroupInfo) => {
      const wrapped = new ContactInfo(groupInfo.groupID);
      wrapped.nickname = groupInfo.groupName;
      wrapped.avatarURL = groupInfo.avatarURL;
      const resultItems: SearchResultItem[] = [
        {
          id: groupInfo.groupID || '',
          name: groupInfo.groupName || '',
          avatar: groupInfo.avatarURL || '',
          subtitle: '',
          type: SearchResultType.GROUP,
          rawData: wrapped
        } as SearchResultItem
      ];

      self.isSearching = false;
      self.searchResults = resultItems;
    }, () => {
      self.isSearching = false;
      self.searchResults = [];
    });
    this.groupStore.getGroupInfo(keyword, completion);
  }

  private handleItemClick(item: SearchResultItem, sendForm: boolean) {
    console.info(`[AddContactDialog] Item clicked: ${item.name} (${item.type})`);

    if (item.type === SearchResultType.USER && item.rawData.isFriend) {
      return;
    }

    if (item.type === SearchResultType.USER) {

      this.selectedUserInfo = item.rawData as ContactInfo;
      this.selectedGroupInfo = null;
      this.detailSendForm = sendForm;
      this.showDetailPage = true;
    } else {

      this.selectedGroupInfo = item.rawData as ContactInfo;
      this.selectedUserInfo = null;
      this.showDetailPage = true;
    }
  }

  private handleBackToSearch() {
    console.info('[AddContactDialog] Back to search page');
    this.showDetailPage = false;
    this.selectedUserInfo = null;
    this.selectedGroupInfo = null;
    this.isAddingFriend = false;
    this.isJoiningGroup = false;
  }
}