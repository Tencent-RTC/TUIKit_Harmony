import { AppBuilderConfig, Avatar, AvatarContentType, AvatarSize, BackButton, ThemeState, LanguageState } from '../../basecomponent/Index';
import { GroupSearchInfo, SearchOption, SearchStore, SearchType } from '@tencentcloud/atomicxcore';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { SearchInputBar } from '../components/SearchInputBar';
import { HighlightText } from '../components/HighlightText';

@Component
export struct SearchGroupPage {
  private static readonly AVATAR_SIZE: number = 40;
  private static readonly ITEM_HEIGHT: number = 56;
  private static readonly SEARCH_BAR_HEIGHT: number = 56;
  private static readonly DIVIDER_HEIGHT: number = 0;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State searchKeyword: string = '';
  @Prop initialSearchKeyword?: string;
  @State isLoading: boolean = false;
  onSelectGroup?: (group: GroupSearchInfo) => void;
  onBack?: () => void;
  topInset: number = 25 + 26;
  @State private searchStore: SearchStore = SearchStore.create();

  aboutToAppear() {
    console.info('SearchGroupPage aboutToAppear');

    if (this.initialSearchKeyword && this.initialSearchKeyword.trim().length > 0) {
      this.searchKeyword = this.initialSearchKeyword;
      this.performSearch();
    }
  }

  aboutToDisappear() {
    console.info('SearchGroupPage aboutToDisappear');
  }

  build() {
    Column() {
      if (!AppBuilderConfig.getInstance().hideSearch) {
        this.SearchBarBuilder()
      }

      if (this.isLoading) {
        this.LoadingStateBuilder()
      } else if (this.searchStore.state.groupList.totalCount() > 0) {
        this.GroupListWithTitleBuilder()
      } else {
        this.EmptyStateBuilder()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  SearchBarBuilder() {
    SearchInputBar({
      text: this.searchKeyword,
      placeholder: $r('app.string.search_search_groups_placeholder'),
      topInset: this.topInset,
      onTextChange: (value: string) => {
        this.handleSearchInputChange(value);
      },
      onSubmit: () => {
        this.performSearch();
      },
      onClear: () => {
        this.searchKeyword = '';
        this.clearSearch();
      },
      onBack: () => {
        this.onBack?.();
      },
      onCancel: () => {
        this.onBack?.();
      }
    })
  }

  @Builder
  GroupListWithTitleBuilder() {
    List() {
      ListItem() {
        Text($r('app.string.search_groups_title'))
          .width('100%')
          .height(40)
          .fontSize(13)
          .fontColor(this.themeState.colors.textColorSecondary)
          .padding({ left: 16, right: 16, top: 6 })
          .backgroundColor(this.themeState.colors.bgColorOperate)
      }

      LazyForEach(this.searchStore.state.groupList, (item: GroupSearchInfo) => {
        ListItem() {
          this.GroupItemBuilder(item)
        }
        .onClick(() => {
          this.handleGroupClick(item);
        })
      }, (item: GroupSearchInfo) => item.getKey())
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .scrollBar(BarState.Off)
  }

  @Builder
  GroupItemBuilder(item: GroupSearchInfo) {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: item.groupAvatarURL,
          name: item.groupName || item.groupID,
        },
        avatarSize: AvatarSize.M,
      }).margin({ right: 12 })

      Column() {
        HighlightText({
          text: item.groupName || item.groupID,
          keyword: this.searchKeyword,
          fontSize: 17,
          fontWeight: FontWeight.Normal,
          textColor: this.themeState.colors.textColorPrimary,
          maxLines: 1
        })

        HighlightText({
          text: `ID: ${item.groupID}`,
          keyword: this.searchKeyword,
          fontSize: 14,
          fontWeight: FontWeight.Normal,
          textColor: this.themeState.colors.textColorSecondary,
          maxLines: 1
        })
          .margin({ top: 2 })
          .width('100%')
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Start)
      .padding({ right: 16 })
      .border({ width: { bottom: 0.5 }, color: this.themeState.colors.strokeColorSecondary })
    }
    .width('100%')
    .height(SearchGroupPage.ITEM_HEIGHT)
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
      return;
    }

    this.isLoading = true;

    const option = new SearchOption()
    option.searchScope = [SearchType.GROUP]

    this.searchStore.search([this.searchKeyword], option, new CompletionHandlerAdapter(() => {
      this.isLoading = false;
    }, (code: number, desc: string) => {
      this.isLoading = false;
      console.error('Search groups failed:', code, desc)
    }))
  }

  private handleGroupClick(item: GroupSearchInfo): void {
    if (this.onSelectGroup) {
      this.onSelectGroup(item);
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
    this.searchStore.state.groupList.clear()
    this.searchStore.state.groupList.notifyDataReload()
  }
}