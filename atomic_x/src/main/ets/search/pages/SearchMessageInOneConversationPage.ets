import { AppBuilderConfig, Avatar, AvatarContentType, AvatarSize, BackButton, ThemeState, LanguageState } from '../../basecomponent/Index';
import { MessageSearchResultItem, SearchOption, SearchStore, SearchType, MessageSearchFilter } from '@tencentcloud/atomicxcore';
import { MessageInfo } from '@tencentcloud/atomicxcore';
import { BasicDataSource } from '@tencentcloud/atomicxcore';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { HighlightText } from '../components/HighlightText';
import { MessageUtils } from '../../messagelist/utils/MessageUtils';

@Component
export struct SearchMessageInOneConversationPage {
  private static readonly AVATAR_SIZE: number = 40;
  private static readonly ITEM_HEIGHT: number = 70;
  private static readonly SEARCH_BAR_HEIGHT: number = 56;
  private static readonly DIVIDER_HEIGHT: number = 0;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State searchKeyword: string = '';
  @Prop initialSearchKeyword?: string;
  @Prop conversationInfo: MessageSearchResultItem | null = null;
  @State isLoading: boolean = false;
  @State isLoadingMore: boolean = false;
  private messageDataSource: BasicDataSource<MessageInfo> = new BasicDataSource<MessageInfo>();
  onSelectMessage?: (message: MessageSearchResultItem) => void;
  onSelectConversation?: (message: MessageSearchResultItem) => void;
  onBack?: () => void;
  topInset: number = 25 + 26;
  @State private searchStore: SearchStore = SearchStore.create();

  aboutToAppear() {
    console.info('SearchMessageInOneConversationPage aboutToAppear');

    if (this.initialSearchKeyword && this.initialSearchKeyword.trim().length > 0) {
      this.searchKeyword = this.initialSearchKeyword;
      this.performSearch();
    }
  }

  aboutToDisappear() {
    console.info('SearchMessageInOneConversationPage aboutToDisappear');
  }

  build() {
    Column() {
      if (!AppBuilderConfig.getInstance().hideSearch) {
        this.SearchBarBuilder()
      }

      if (this.isLoading) {
        this.LoadingStateBuilder()
      } else if (this.messageDataSource.totalCount() > 0) {
        this.MessageListBuilder()
      } else {
        this.EmptyStateBuilder()
      }    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  SearchBarBuilder() {
    Stack() {
      Text(this.conversationInfo?.conversationShowName ?? '')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '60%' })
        .onClick(() => {
          this.handleConversationHeaderClick();
        })

      Row() {
        BackButton({
          leadingInset: 12,
          buttonHeight: 44,
          onBack: () => {
            this.onBack?.();
          }
        })
      }
      .width('100%')
      .justifyContent(FlexAlign.Start)
    }
    .width('100%')
    .height(44)
    .margin({ top: this.topInset })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  MessageListBuilder() {
    List() {
      ListItem() {
        this.ConversationHeaderBuilder()
      }

      LazyForEach(this.messageDataSource, (message: MessageInfo) => {
        ListItem() {
          this.MessageItemBuilder(message)
        }
        .onClick(() => {
          this.handleMessageClick(message);
        })
      }, (message: MessageInfo) => message.getKey())

      if (this.isLoadingMore) {
        ListItem() {
          Row() {
            LoadingProgress()
              .width(20)
              .height(20)
              .color(this.themeState.colors.textColorPrimary)

            Text($r('app.string.search_loading_more'))
              .fontSize(12)
              .fontColor(this.themeState.colors.textColorSecondary)
              .margin({ left: 8 })
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ top: 16, bottom: 16 })
        }
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .scrollBar(BarState.Off)
    .onReachEnd(() => {
      if (this.searchStore.state.hasMoreMessageResults && !this.isLoadingMore && !this.isLoading) {
        this.loadMoreMessages();
      }
    })
  }

  @Builder
  ConversationHeaderBuilder() {
    Column() {
      Row() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: this.conversationInfo?.conversationAvatarURL || '',
            name: this.conversationInfo?.conversationShowName ?? '',
          },
          avatarSize: AvatarSize.M,
        })

        Text(this.conversationInfo?.conversationShowName ?? '')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 12 })

        Image($rawfile('search/right_arrow_icon.svg'))
          .width(16)
          .height(16)
          .fillColor(this.themeState.colors.textColorTertiary)
      }
      .width('100%')
      .height(64)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.handleConversationHeaderClick();
      })

      Text(getContext().resourceManager.getStringByNameSync('search_keyword_related_records',
        this.searchKeyword, this.messageDataSource.totalCount().toString()))
        .width('100%')
        .height(34)
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorSecondary)
        .padding({ left: 16, right: 16, top: 4 })
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  MessageItemBuilder(message: MessageInfo) {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: message.from.avatarURL || '',
          name: this.getSenderDisplayName(message),
        },
        avatarSize: AvatarSize.M,
      })
        .width(SearchMessageInOneConversationPage.AVATAR_SIZE)
        .height(SearchMessageInOneConversationPage.AVATAR_SIZE)
        .margin({ right: 12 })

      Column() {
        Row() {
          Text(this.getSenderDisplayName(message))
            .fontSize(15)
            .fontColor(this.themeState.colors.textColorSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Text(this.formatTime(message.timestamp ?? 0))
            .fontSize(12)
            .fontColor(this.themeState.colors.textColorTertiary)
            .margin({ left: 8 })
        }
        .width('100%')

        HighlightText({
          text: MessageUtils.getMessageAbstractString(message),
          keyword: this.searchKeyword,
          fontSize: 16,
          fontWeight: FontWeight.Normal,
          textColor: this.themeState.colors.textColorPrimary,
          maxLines: 1
        })
          .margin({ top: 3 })
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Start)
      .padding({ right: 16 })
      .border({ width: { bottom: 0.5 }, color: this.themeState.colors.strokeColorSecondary })
    }
    .width('100%')
    .height(SearchMessageInOneConversationPage.ITEM_HEIGHT)
    .padding({ left: 16 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  LoadingStateBuilder() {
    Column() {
      LoadingProgress()
        .width(40)
        .height(40)
        .color(this.themeState.colors.textColorLink)

      Text($r('app.string.search_loading'))
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
        .margin({ top: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  EmptyStateBuilder() {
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

  private performSearch(): void {
    if (this.searchKeyword.trim().length === 0) {
      this.clearSearch();
      return;
    }

    if (!this.conversationInfo?.conversationID) {
      console.warn('[SearchMessageInOneConversationPage] Missing conversation ID');
      return;
    }

    this.isLoading = true;

    const option = new SearchOption()
    option.searchScope = [SearchType.MESSAGE]
    option.messageFilter = new MessageSearchFilter()
    option.messageFilter.conversationID = this.conversationInfo.conversationID

    this.searchStore.search([this.searchKeyword], option, new CompletionHandlerAdapter(() => {
      this.isLoading = false;
      this.updateMessageList();
    }, (code: number, desc: string) => {
      this.isLoading = false;
      console.error('Search messages in conversation failed:', code, desc)
    }))
  }

  private loadMoreMessages(): void {
    if (this.isLoadingMore || !this.searchStore.state.hasMoreMessageResults) {
      return;
    }

    this.isLoadingMore = true;

    this.searchStore.searchMore(SearchType.MESSAGE, new CompletionHandlerAdapter(() => {
      this.isLoadingMore = false;
      this.updateMessageList();
    }, (code: number, desc: string) => {
      this.isLoadingMore = false;
      console.error('Load more messages failed:', code, desc)
    }))
  }

  private updateMessageList(): void {
    const resultItem = this.searchStore.state.messageResults.getData(0);
    if (resultItem) {
      this.messageDataSource.setData(resultItem.messageList);
    } else {
      this.messageDataSource.clear();
      this.messageDataSource.notifyDataReload();
    }
  }

  private handleMessageClick(message: MessageInfo): void {
    if (this.onSelectMessage && this.conversationInfo) {
      // Create a MessageSearchResultItem with the selected message
      const result = new MessageSearchResultItem(
        this.conversationInfo.conversationID,
        this.conversationInfo.conversationShowName,
        this.conversationInfo.conversationAvatarURL,
        1,
        [message]
      );
      this.onSelectMessage(result);
    }
  }

  private handleConversationHeaderClick(): void {
    if (this.onSelectConversation && this.conversationInfo) {
      this.onSelectConversation(this.conversationInfo);
    }
  }

  private handleSearchInputChange(value: string): void {
    if (value.trim().length === 0) {
      this.clearSearch();
    } else {
      this.debounceSearch(value);
    }
  }

  private debounceSearch(keyword: string): void {
    if (keyword.trim().length > 0) {
      this.performSearch();
    }
  }

  private clearSearch(): void {
    this.messageDataSource.clear();
    this.messageDataSource.notifyDataReload();
    this.searchStore.state.messageResults.clear()
    this.searchStore.state.messageResults.notifyDataReload()
    this.isLoadingMore = false;
  }

  private formatTime(timestamp: number): string {
    if (timestamp === 0) {
      return '';
    }

    const date = new Date(timestamp * 1000);
    const now = new Date();
    const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const messageDate = new Date(date.getFullYear(), date.getMonth(), date.getDate());

    if (messageDate.getTime() === today.getTime()) {
      return `${date.getHours().toString().padStart(2, '0')}:${date.getMinutes().toString().padStart(2, '0')}`;
    } else {
      return `${(date.getMonth() + 1).toString().padStart(2, '0')}/${date.getDate().toString().padStart(2, '0')}`;
    }
  }

  private getSenderDisplayName(message: MessageInfo): string {
    const senderInfo = message.from;
    if (!senderInfo) {
      return '';
    }
    return senderInfo.nameCard || senderInfo.friendRemark || senderInfo.nickname || senderInfo.userID || '';
  }
}