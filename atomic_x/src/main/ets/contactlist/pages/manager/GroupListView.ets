import { ContactInfo } from '@tencentcloud/atomicxcore';
import { GroupInfo, GroupState, GroupStore } from '@tencentcloud/atomicxcore';
import { PinyinUtils } from '../../../basecomponent/utils/PinyinUtils';
import { CompletionHandlerAdapter } from '../../../basecomponent/utils/CompletionHandlers';
import {
  Avatar,
  AvatarContentType,
  AvatarSize,
  FilterSearchBar,
  PageNavBar,
  ThemeState
} from '../../../basecomponent/Index';
import { AZOrderedListItem } from '../../../basecomponent/components/AZOrderedList';

@Component
export struct GroupListView {
  onBack?: () => void;
  // Callback function
  onShowProfile?: (group: ContactInfo) => void;
  // Theme management
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @ObjectLink groupStore: GroupStore;
  @State private groupState: GroupState = this.groupStore.state as GroupState;
  @State private isLoading: boolean = true;
  @State private searchKeyword: string = '';
  @State private showSearchResults: boolean = false;
  @State private searchResults: AZOrderedListItem<ContactInfo>[] = [];
  @State private groupListItems: AZOrderedListItem<ContactInfo>[] = [];

  aboutToAppear() {
    console.info('MyGroupPage aboutToAppear');
    this.groupState = this.groupStore.state as GroupState;
    this.loadGroupList();
  }

  aboutToDisappear() {
    console.info('MyGroupPage aboutToDisappear');
  }

  onBackPress(): boolean {
    this.handleBack();
    return true;
  }

  build() {
    Column() {
      PageNavBar({
        title: $r('app.string.my_group'),
        onBack: () => {
          this.handleBack();
        }
      })
      FilterSearchBar({
        text: $searchKeyword,
        onTextChange: () => {
          this.performSearch();
        }
      })
      Stack() {
        if (this.isLoading) {
          this.buildLoadingState()
        } else if (this.showSearchResults || this.groupState.joinedGroupList.length > 0) {
          this.buildGroupContent()
        } else {
          this.buildEmptyState()
        }
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  buildGroupContent() {
    if (this.showSearchResults && this.searchResults.length === 0) {
      Column() {
        Text($r('app.string.no_results_found'))
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorSecondary)
          .margin({ top: 50 })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      List() {
        ForEach(this.showSearchResults ? this.searchResults : this.groupListItems,
          (item: AZOrderedListItem<ContactInfo>) => {
            ListItem() {
              this.GroupRowBuilder(item)
            }
          }, (item: AZOrderedListItem<ContactInfo>) => item.key)

        ListItem() {
          Text($r('app.string.group_count_footer', (this.showSearchResults ? this.searchResults : this.groupListItems).length))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorTertiary)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 16, bottom: 16 })
        }
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
  }

  @Builder
  GroupRowBuilder(item: AZOrderedListItem<ContactInfo>) {
    Column() {
      Row() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: item.avatarUrl,
            name: item.label,
          },
          avatarSize: AvatarSize.M
        })

        Text(item.label)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 12 })
      }
      .width('100%')
      .height(55.5)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .strokeWidth(0.5)
        .color(this.themeState.colors.strokeColorSecondary)
        .margin({ left: 68 })
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .onClick(() => {
      this.handleSelectGroup(item.extraData);
    })
  }

  // Empty state
  @Builder
  buildEmptyState() {
    Column() {
      Text($r('app.string.no_groups_title'))
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)// Figma: #999999
        .fontWeight(FontWeight.Medium)
        .margin({ bottom: 8 })

      Text($r('app.string.no_groups_desc'))
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorTertiary)// Figma: #CCCCCC
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 32, right: 32 })
  }

  // Loading state
  @Builder
  buildLoadingState() {
    Column() {
      LoadingProgress()
        .width(40)
        .height(40)
      Text($r('app.string.loading_groups'))
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorSecondary)// Figma: #999999
        .margin({ top: 10 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  private handleBack() {
    if (this.onBack) {
      this.onBack();
    }
  }

  private handleSelectGroup(group: ContactInfo): void {
    console.log('[MyGroupPage] handleSelectGroup - Returning with group:', group.nickname);


    if (this.onShowProfile) {
      this.onShowProfile(group);
    }
  }

  private loadGroupList() {
    this.isLoading = true;
    this.groupStore.loadJoinedGroups(new CompletionHandlerAdapter(() => {
      this.convertGroupsToAZOrderedListItems();
      this.isLoading = false;
    }, (code: number, desc: string) => {
      console.error('Failed to load group list:', code, desc);
      this.isLoading = false;
    }));
  }

  private convertGroupsToAZOrderedListItems(): void {
    const items: AZOrderedListItem<ContactInfo>[] = [];

    const groups = this.groupState.joinedGroupList;
    for (let i = 0; i < groups.length; i++) {
      const group: GroupInfo = groups[i];
      if (group) {
        const wrapped = new ContactInfo(group.groupID);
        wrapped.nickname = group.groupName;
        wrapped.avatarURL = group.avatarURL;
        items.push({
          key: group.groupID || `group_${i}`,
          label: group.groupName || group.groupID || '',
          avatarUrl: group.avatarURL,
          extraData: wrapped
        });
      }
    }

    this.groupListItems = items;
    console.log('[MyGroupPage] Converted groups to AZOrderedList items:', items.length);
  }

  private performSearch() {
    if (this.searchKeyword.trim().length === 0) {
      this.clearSearch();
      return;
    }

    this.searchResults = this.searchGroups(this.searchKeyword);
    this.showSearchResults = true;
  }

  private clearSearch() {
    this.searchResults = [];
    this.showSearchResults = false;
  }

  private searchGroups(keyword: string): AZOrderedListItem<ContactInfo>[] {
    if (!keyword.trim()) {
      return [];
    }

    const result: AZOrderedListItem<ContactInfo>[] = [];
    const lowerKeyword = keyword.toLowerCase();

    this.groupListItems.forEach(item => {
      const group = item.extraData;
      if ([group.nickname, group.userID]
        .some((value?: string) => value?.toLowerCase().includes(lowerKeyword) ?? false)) {
        result.push(item);
      }
    });

    return result;
  }

}