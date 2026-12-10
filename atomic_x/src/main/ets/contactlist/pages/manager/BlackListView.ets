import { ImmersiveMode } from '@kit.ArkUI';
import { ContactInfo, ContactState, ContactStore } from '@tencentcloud/atomicxcore';
import { Avatar, AvatarContentType, AvatarSize, FilterSearchBar, PageNavBar, ThemeState } from '../../../basecomponent/Index';
import { CompletionHandlerAdapter } from '../../../basecomponent/utils/CompletionHandlers';

@Component
export struct BlackListView {
  onBack?: () => void;
  // Theme management
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  onShowProfile?: (item: ContactInfo) => void;
  @ObjectLink contactStore: ContactStore;
  @State private contactState: ContactState = this.contactStore.state as ContactState;
  @State private isLoading: boolean = true;
  @State private searchKeyword: string = '';

  aboutToAppear() {
    console.info('BlackListPage aboutToAppear');
    this.contactState = this.contactStore.state as ContactState;
    this.loadBlackList();
  }

  aboutToDisappear() {
    console.info('BlackListPage aboutToDisappear');
  }

  onBackPress(): boolean {
    this.handleBack();
    return true;
  }

  build() {
    Column() {
      PageNavBar({
        title: $r('app.string.the_blacklist'),
        onBack: () => {
          this.handleBack();
        }
      })
      FilterSearchBar({ text: $searchKeyword })

      if (this.isLoading) {
        this.buildLoadingState()
      } else if (this.contactState.blackList.length === 0) {
        this.buildEmptyState()
      } else {
        this.buildBlackList()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  private filteredBlackList(): ContactInfo[] {
    const keyword = this.searchKeyword.trim().toLowerCase();
    if (!keyword) {
      return this.contactState.blackList;
    }
    return this.contactState.blackList.filter((info: ContactInfo): boolean =>
    (info.nickname ?? '').toLowerCase().includes(keyword) || (info.userID ?? '').toLowerCase().includes(keyword));
  }

  @Builder
  buildBlackList() {
    List() {
      ForEach(this.filteredBlackList(), (blackListInfo: ContactInfo) => {
        ListItem() {
          this.buildBlackListItem(blackListInfo)
        }
      }, (blackListInfo: ContactInfo) => blackListInfo.userID || '')
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  buildBlackListItem(blackListInfo: ContactInfo) {
    Column() {
      Row() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: blackListInfo.avatarURL,
            name: blackListInfo.nickname || blackListInfo.userID || '',
          },
          avatarSize: AvatarSize.M,
        })
        Text(blackListInfo.nickname || blackListInfo.userID || '')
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
      if (this.onShowProfile) {
        this.onShowProfile(blackListInfo);
      }
    })
  }

  // Empty state
  @Builder
  buildEmptyState() {
    Column() {
      Text($r('app.string.no_blacklist_users_title'))
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
        .fontWeight(FontWeight.Medium)
        .margin({ bottom: 8 })

      Text($r('app.string.no_blacklist_users_desc'))
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorTertiary)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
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
      Text($r('app.string.loading_blacklist'))
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorSecondary)
        .margin({ top: 10 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  private handleBack() {
    if (this.onBack) {
      this.onBack();
    }
  }

  private loadBlackList() {
    this.isLoading = true;
    this.contactStore.loadBlackList(new CompletionHandlerAdapter(() => {
      this.isLoading = false;
    }, (code: number, desc: string) => {
      console.error('Failed to load black list:', code, desc);
      this.isLoading = false;
    }));
  }

  private showUnblockDialog(blackListInfo: ContactInfo) {
    const userName = blackListInfo.nickname || blackListInfo.userID || '';
    AlertDialog.show({
      immersiveMode: ImmersiveMode.EXTEND,
      title: $r('app.string.unblock_user_title'),
      message: `确定要解除黑名单 ${userName}？`,
      primaryButton: {
        value: $r('app.string.cancel_button'),
        action: () => {

        }
      },
      secondaryButton: {
        value: $r('app.string.unblock_button'),
        action: () => {
          this.unblockUser(blackListInfo);
        }
      }
    });
  }

  private unblockUser(blackListInfo: ContactInfo) {
    this.contactStore.removeFromBlacklist(blackListInfo.userID, new CompletionHandlerAdapter(() => {
      this.loadBlackList();
    }, (code: number, desc: string) => {
      console.error('Failed to unblock user:', code, desc);
    }));
  }
}
