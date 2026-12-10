import { AppBuilderConfig, Avatar, AvatarContentType, AvatarSize, BackButton, ThemeState, LanguageState } from '../../basecomponent/Index';
import { FriendSearchInfo, GroupSearchInfo, MessageSearchResultItem, SearchOption, SearchStore, SearchType } from '@tencentcloud/atomicxcore';
import { MessageInfo } from '@tencentcloud/atomicxcore';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { router } from '@kit.ArkUI';
import { SearchContactPage } from './SearchContactPage';
import { SearchGroupPage } from './SearchGroupPage';
import { SearchMessageInAllConversationsPage } from './SearchMessageInAllConversationsPage';
import { SearchMessageInOneConversationPage } from './SearchMessageInOneConversationPage';
import { HighlightText } from '../components/HighlightText';
import { SearchInputBar } from '../components/SearchInputBar';
import { MessageUtils } from '../../messagelist/utils/MessageUtils';

// Re-export SDK types for convenience
export { FriendSearchInfo, GroupSearchInfo, MessageSearchResultItem } from '@tencentcloud/atomicxcore';
export { MessageInfo } from '@tencentcloud/atomicxcore';

interface SearchCategoryInfo {
  type: SearchType
  title: string
  hasMore: boolean
  totalCount: number
}

@Component
export struct SearchListPage {
  private static readonly AVATAR_SIZE: number = 40;
  private static readonly ITEM_HEIGHT: number = 56;
  private static readonly SEARCH_BAR_HEIGHT: number = 56;
  private static readonly DIVIDER_HEIGHT: number = 0;
  private static readonly MAX_RESULTS_PER_CATEGORY: number = 3;
  private static readonly SEARCH_DEBOUNCE_DELAY: number = 300;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State searchKeyword: string = '';
  @State showSearchResults: boolean = false;
  @State showDetailView: boolean = false;
  @State detailViewType: SearchType = SearchType.FRIEND;
  @State showConversationDetail: boolean = false;
  @State selectedConversation: MessageSearchResultItem | null = null;
  @State friendCategoryInfo: SearchCategoryInfo | null = null;
  @State groupCategoryInfo: SearchCategoryInfo | null = null;
  @State messageCategoryInfo: SearchCategoryInfo | null = null;
  onContactSelect?: (contact: FriendSearchInfo) => void;
  onGroupSelect?: (group: GroupSearchInfo) => void;
  onMessageSelect?: (message: MessageSearchResultItem) => void;
  onConversationSelect?: (message: MessageSearchResultItem) => void;
  onBack?: () => void;
  onShowMore?: (type: SearchType) => void;
  onRegisterBackHandler?: (handler: () => boolean) => void;
  topInset: number = 25 + 26;
  @State private searchStore: SearchStore = SearchStore.create();
  private searchTimer?: number;
  private searchSequence: number = 0;

  private systemBarOverlayId: number = -1;

  aboutToAppear() {
    console.info('SearchListPage aboutToAppear');
    this.systemBarOverlayId = this.themeState.pushStatusBarOverlay(
      () => this.themeState.colors.bgColorOperate, () => this.themeState.colors.bgColorDefault);
    this.onRegisterBackHandler?.((): boolean => {
      if (this.showConversationDetail) {
        this.showConversationDetail = false;
        return true;
      }
      if (this.showDetailView) {
        this.showDetailView = false;
        return true;
      }
      return false;
    });
  }

  aboutToDisappear() {
    console.info('SearchListPage aboutToDisappear');
    if (this.systemBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.systemBarOverlayId);
      this.systemBarOverlayId = -1;
    }
    this.cancelDebounceSearch();
    this.searchSequence++;
  }

  build() {
    Column() {
      if (this.showConversationDetail) {
        this.ConversationDetailBuilder()
      } else if (this.showDetailView) {
        this.DetailViewBuilder()
      } else {
        if (!AppBuilderConfig.getInstance().hideSearch) {
          this.SearchBarBuilder()
        }

        if (this.showSearchResults) {
          this.SearchResultsBuilder()
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorDefault)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  SearchBarBuilder() {
    SearchInputBar({
      text: this.searchKeyword,
      placeholder: $r('app.string.search_search_placeholder'),
      topInset: this.topInset,
      onTextChange: (value: string) => {
        this.handleSearchInputChange(value);
      },
      onSubmit: () => {
        this.cancelDebounceSearch();
        this.performSearch();
      },
      onClear: () => {
        this.cancelDebounceSearch();
        this.searchSequence++;
        this.searchKeyword = '';
        this.clearSearch();
      },
      onCancel: () => {
        if (this.onBack) {
          this.onBack();
        } else {
          router.back();
        }
      }
    })
  }

  @Builder
  SearchResultsBuilder() {
    Column() {
      if (this.hasAnyResults()) {
        List() {
          // Friends section
          if (this.friendCategoryInfo) {
            ListItem() {
              this.CategoryHeaderBuilder(this.friendCategoryInfo)
            }

            ListItem() {
              this.FriendListBuilder()
            }

            if (this.friendCategoryInfo.hasMore) {
              ListItem() {
                this.CategoryMoreBuilder(this.friendCategoryInfo)
              }
            }
          }

          // Groups section
          if (this.groupCategoryInfo) {
            ListItem() {
              this.CategoryHeaderBuilder(this.groupCategoryInfo)
            }
            .margin({ top: this.friendCategoryInfo ? 8 : 0 })

            ListItem() {
              this.GroupListBuilder()
            }

            if (this.groupCategoryInfo.hasMore) {
              ListItem() {
                this.CategoryMoreBuilder(this.groupCategoryInfo)
              }
            }
          }

          // Messages section
          if (this.messageCategoryInfo) {
            ListItem() {
              this.CategoryHeaderBuilder(this.messageCategoryInfo)
            }
            .margin({ top: (this.friendCategoryInfo || this.groupCategoryInfo) ? 8 : 0 })

            ListItem() {
              this.MessageListBuilder()
            }

            if (this.messageCategoryInfo.hasMore) {
              ListItem() {
                this.CategoryMoreBuilder(this.messageCategoryInfo)
              }
            }
          }
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ top: 4 })
        .backgroundColor(this.themeState.colors.bgColorDefault)
        .scrollBar(BarState.Off)
      } else {
        Column() {
          Image($rawfile('search/search_icon.svg'))
            .width(56)
            .height(56)
            .fillColor(this.themeState.colors.textColorTertiary)
            .margin({ bottom: 12 })

          Text($r('app.string.search_no_results'))
            .fontSize(15)
            .fontColor(this.themeState.colors.textColorTertiary)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ top: 160 })
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.themeState.colors.bgColorOperate)
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  CategoryHeaderBuilder(info: SearchCategoryInfo) {
    Text(info.title)
      .width('100%')
      .height(40)
      .fontSize(13)
      .fontColor(this.themeState.colors.textColorSecondary)
      .padding({ left: 16, right: 16, top: 6 })
      .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  CategoryMoreBuilder(info: SearchCategoryInfo) {
    Row() {
      Image($rawfile('search/search_icon.svg'))
        .width(16)
        .height(16)
        .fillColor(this.themeState.colors.textColorLink)
        .margin({ right: 8 })

      if (info.type === SearchType.FRIEND) {
        Text($r('app.string.search_view_more_contacts'))
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorLink)
          .layoutWeight(1)
      } else if (info.type === SearchType.GROUP) {
        Text($r('app.string.search_view_more_groups'))
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorLink)
          .layoutWeight(1)
      } else {
        Text($r('app.string.search_view_more_messages'))
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorLink)
          .layoutWeight(1)
      }

      Image($rawfile('search/right_arrow_icon.svg'))
        .width(14)
        .height(14)
        .fillColor(this.themeState.colors.textColorTertiary)
    }
    .width('100%')
    .height(48)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .border({ width: { top: 0.5 }, color: this.themeState.colors.strokeColorSecondary })
    .onClick(() => {
      this.showMoreResults(info.type);
    })
  }

  @Builder
  ResultRowBuilder(avatarUrl: string, avatarName: string, title: string, subtitle: string, onTap: () => void) {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: avatarUrl,
          name: avatarName,
        },
        avatarSize: AvatarSize.M,
      })
        .width(SearchListPage.AVATAR_SIZE)
        .height(SearchListPage.AVATAR_SIZE)
        .margin({ right: 12 })

      Column() {
        HighlightText({
          text: title,
          keyword: this.searchKeyword,
          fontSize: 17,
          fontWeight: FontWeight.Normal,
          textColor: this.themeState.colors.textColorPrimary,
          maxLines: 1
        })

        HighlightText({
          text: subtitle,
          keyword: this.searchKeyword,
          fontSize: 14,
          fontWeight: FontWeight.Normal,
          textColor: this.themeState.colors.textColorSecondary,
          maxLines: 1
        })
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Start)
      .padding({ right: 16 })
      .border({ width: { bottom: 0.5 }, color: this.themeState.colors.strokeColorSecondary })
    }
    .width('100%')
    .height(SearchListPage.ITEM_HEIGHT)
    .padding({ left: 16 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .onClick(onTap)
  }

  @Builder
  FriendListBuilder() {
    Column() {
      LazyForEach(this.searchStore.state.friendList, (item: FriendSearchInfo, index: number) => {
        if (index < SearchListPage.MAX_RESULTS_PER_CATEGORY) {
          this.ResultRowBuilder(
            item.userInfo.avatarURL || '',
            item.friendRemark || item.userInfo.nickname || item.userID,
            item.friendRemark || item.userInfo.nickname || item.userID,
            `${getContext().resourceManager.getStringByNameSync('search_user_id_label')}${item.userID}`,
            () => {
              if (this.onContactSelect) {
                this.onContactSelect(item);
              }
            })
        }
      }, (item: FriendSearchInfo) => item.getKey())
    }
    .width('100%')
  }

  @Builder
  GroupListBuilder() {
    Column() {
      LazyForEach(this.searchStore.state.groupList, (item: GroupSearchInfo, index: number) => {
        if (index < SearchListPage.MAX_RESULTS_PER_CATEGORY) {
          this.ResultRowBuilder(
            item.groupAvatarURL || '',
            item.groupName || item.groupID,
            item.groupName || item.groupID,
            `ID: ${item.groupID}`,
            () => {
              if (this.onGroupSelect) {
                this.onGroupSelect(item);
              }
            })
        }
      }, (item: GroupSearchInfo) => item.getKey())
    }
    .width('100%')
  }

  @Builder
  MessageListBuilder() {
    Column() {
      LazyForEach(this.searchStore.state.messageResults, (item: MessageSearchResultItem, index: number) => {
        if (index < SearchListPage.MAX_RESULTS_PER_CATEGORY) {
          this.ResultRowBuilder(
            item.conversationAvatarURL || '',
            item.conversationShowName || item.conversationID,
            item.conversationShowName || item.conversationID,
            this.getMessageSubtitle(item),
            () => {
              this.selectedConversation = item;
              this.showConversationDetail = true;
            })
        }
      }, (item: MessageSearchResultItem) => item.getKey())
    }
    .width('100%')
  }

  @Builder
  DetailViewBuilder() {
    if (this.detailViewType === SearchType.FRIEND) {
      SearchContactPage({
        topInset: this.topInset,
        initialSearchKeyword: this.searchKeyword,
        onSelectContact: (contact: FriendSearchInfo) => {
          if (this.onContactSelect) {
            this.onContactSelect(contact);
          }
        },
        onBack: () => {
          this.showDetailView = false;
        }
      })
    } else if (this.detailViewType === SearchType.GROUP) {
      SearchGroupPage({
        topInset: this.topInset,
        initialSearchKeyword: this.searchKeyword,
        onSelectGroup: (group: GroupSearchInfo) => {
          if (this.onGroupSelect) {
            this.onGroupSelect(group);
          }
        },
        onBack: () => {
          this.showDetailView = false;
        }
      })
    } else if (this.detailViewType === SearchType.MESSAGE) {
      SearchMessageInAllConversationsPage({
        topInset: this.topInset,
        initialSearchKeyword: this.searchKeyword,
        onSelectMessage: (message: MessageSearchResultItem) => {
          this.selectedConversation = message;
          this.showConversationDetail = true;
          this.showDetailView = false;
        },
        onBack: () => {
          this.showDetailView = false;
        }
      })
    }
  }

  @Builder
  ConversationDetailBuilder() {
    if (this.selectedConversation) {
      SearchMessageInOneConversationPage({
        topInset: this.topInset,
        initialSearchKeyword: this.searchKeyword,
        conversationInfo: this.selectedConversation,
        onSelectMessage: (message: MessageSearchResultItem) => {
          if (this.onMessageSelect) {
            this.onMessageSelect(message);
          }
        },
        onSelectConversation: (message: MessageSearchResultItem) => {
          if (this.onConversationSelect) {
            this.onConversationSelect(message);
          }
        },
        onBack: () => {
          this.showConversationDetail = false;
        }
      })
    }
  }

  private handleSearchInputChange(value: string): void {
    if (value.trim().length === 0) {
      this.cancelDebounceSearch();
      this.searchSequence++;
      this.clearSearch();
    } else {
      this.debounceSearch(value);
    }
  }

  private debounceSearch(keyword: string): void {
    this.cancelDebounceSearch();
    this.searchTimer = setTimeout(() => {
      this.searchTimer = undefined;
      if (keyword === this.searchKeyword) {
        this.performSearch(keyword);
      }
    }, SearchListPage.SEARCH_DEBOUNCE_DELAY);
  }

  private cancelDebounceSearch(): void {
    if (this.searchTimer !== undefined) {
      clearTimeout(this.searchTimer);
      this.searchTimer = undefined;
    }
  }

  private performSearch(keyword: string = this.searchKeyword): void {
    if (keyword.trim().length === 0) {
      return;
    }

    const currentSequence = ++this.searchSequence;
    const option = new SearchOption()
    option.searchScope = [SearchType.FRIEND, SearchType.GROUP, SearchType.MESSAGE]

    this.searchStore.search([keyword], option, new CompletionHandlerAdapter(() => {
      if (currentSequence !== this.searchSequence || keyword !== this.searchKeyword) {
        return;
      }
      this.updateCategoryInfo();
      this.showSearchResults = true;
    }, (code: number, desc: string) => {
      if (currentSequence !== this.searchSequence || keyword !== this.searchKeyword) {
        return;
      }
      console.error('Search failed:', code, desc)
    }))
  }

  private updateCategoryInfo(): void {
    const state = this.searchStore.state

    // Friends
    const friendCount = state.friendList.totalCount()
    if (friendCount > 0) {
      this.friendCategoryInfo = {
        type: SearchType.FRIEND,
        title: getContext().resourceManager.getStringSync($r('app.string.search_contacts_title').id),
        hasMore: state.hasMoreFriends || friendCount > SearchListPage.MAX_RESULTS_PER_CATEGORY,
        totalCount: friendCount
      }
    } else {
      this.friendCategoryInfo = null
    }

    // Groups
    const groupCount = state.groupList.totalCount()
    if (groupCount > 0) {
      this.groupCategoryInfo = {
        type: SearchType.GROUP,
        title: getContext().resourceManager.getStringSync($r('app.string.search_groups_title').id),
        hasMore: state.hasMoreGroups || groupCount > SearchListPage.MAX_RESULTS_PER_CATEGORY,
        totalCount: groupCount
      }
    } else {
      this.groupCategoryInfo = null
    }

    // Messages
    const messageCount = state.messageResults.totalCount()
    if (messageCount > 0) {
      this.messageCategoryInfo = {
        type: SearchType.MESSAGE,
        title: getContext().resourceManager.getStringSync($r('app.string.search_messages_title').id),
        hasMore: state.hasMoreMessageResults || messageCount > SearchListPage.MAX_RESULTS_PER_CATEGORY,
        totalCount: messageCount
      }
    } else {
      this.messageCategoryInfo = null
    }
  }

  private hasAnyResults(): boolean {
    return this.friendCategoryInfo !== null ||
      this.groupCategoryInfo !== null ||
      this.messageCategoryInfo !== null
  }

  private showMoreResults(type: SearchType): void {
    this.detailViewType = type;
    this.showDetailView = true;
  }

  private clearSearch(): void {
    this.showSearchResults = false;
    this.friendCategoryInfo = null;
    this.groupCategoryInfo = null;
    this.messageCategoryInfo = null;
  }

  private getMessageSubtitle(item: MessageSearchResultItem): string {
    if (item.messageList.length > 0) {
      return MessageUtils.getMessageAbstractString(item.messageList[0]);
    }
    return getContext().resourceManager.getStringByNameSync('search_related_messages_count', item.messageCount.toString());
  }
}