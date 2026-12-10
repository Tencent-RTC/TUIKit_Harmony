import { Avatar, AvatarContentType, AvatarSize, BackButton, ThemeState, Toast } from '../../basecomponent/Index';
import { PinyinUtils } from '../../basecomponent/utils/PinyinUtils';

export interface UserPickerData<T> {
  key: string;
  label: string;
  avatarUrl?: string;
  tag?: ResourceStr;
  extraData: T;
}

export interface UserPickerState<T> {
  selectedItems: UserPickerData<T>[];
}

// Internal interface for grouped data
interface UserPickerGroup {
  letter: string;
  items: UserPickerData<ESObject>[];
}

@Component
export struct UserPicker {
  dataSource: UserPickerData<ESObject>[] = [];
  state?: UserPickerState<ESObject> = undefined;
  defaultSelectedItems: string[] = [];
  lockedItems: string[] = [];
  maxCount?: number = undefined;
  onMaxCountExceed?: (selectedItems: UserPickerData<ESObject>[]) => void = undefined;
  onSelectedChanged?: (selectedItems: UserPickerData<ESObject>[]) => void = undefined;
  onReachEnd?: () => void = undefined;
  
  showNavigationBar?: boolean = false;
  showBackButton?: boolean = false;
  showSearchBar?: boolean = false;
  showSelectedTags?: boolean = false;
  title: string | Resource = '';
  confirmButtonText: string | Resource = 'Next';
  showHeaderConfirm?: boolean = true;
  groupByLetter: boolean = true;
  confirmAsButton: boolean = false;
  showBottomConfirm?: boolean = false;
  allowEmptyConfirm?: boolean = false;
  selectOnTap: boolean = false;
  titleTopMargin: number = 24;
  onCancel?: () => void = undefined;
  
  // Internal state
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State private selectedKeys: Set<string> = new Set();
  @State private selectedKeysOrder: string[] = [];
  @State private searchKeyword: string = '';
  @State private showCenterLetter: string = '';
  @State private currentLetter: string = '';
  @State private searchFocused: boolean = false;
  private static readonly INDEX_LETTERS: string[] = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ#'.split('');
  private static readonly INDEX_ITEM_HEIGHT: number = 15;
  private listScroller: Scroller = new Scroller();
  private reachEndTimer: number | null = null;
  private statusBarOverlayId: number = -1;

  aboutToDisappear(): void {
    if (this.statusBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.statusBarOverlayId);
      this.statusBarOverlayId = -1;
    }
  }

  aboutToAppear(): void {
    if (this.showNavigationBar && this.titleTopMargin === 0) {
      this.statusBarOverlayId = this.themeState.pushStatusBarOverlay(
        () => this.themeState.colors.bgColorBottomBar,
        () => this.themeState.colors.bgColorOperate);
    }
    console.log('[UserPicker] aboutToAppear - maxCount:', this.maxCount, 'dataSource length:', this.dataSource.length);
    
    // Initialize selected items from defaultSelectedItems
    this.selectedKeys = new Set(this.defaultSelectedItems);
    this.selectedKeysOrder = [...this.defaultSelectedItems];

    // Initialize state if provided
    if (this.state) {
      this.updateStateSelectedItems();
    }
  }
  
  private updateStateSelectedItems(): void {
    if (!this.state) return;
    
    const selectedItems: UserPickerData<ESObject>[] = [];
    this.selectedKeysOrder.forEach((key: string) => {
      const item: UserPickerData<ESObject> | undefined = this.dataSource.find((d: UserPickerData<ESObject>) => d.key === key);
      if (item) {
        selectedItems.push(item);
      }
    });
    
    this.state.selectedItems = selectedItems;
  }

  build() {
    Column() {
      if (this.showNavigationBar) {
        this.TitleBarBuilder()
      }

      if (this.showSearchBar) {
        this.SearchBarBuilder()
      }

      this.buildUserList()

      if (this.showBottomConfirm) {
        this.BottomConfirmBuilder()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorBottomBar)
  }

  private isSingleTap(): boolean {
    return this.maxCount === 1 && this.selectOnTap;
  }

  private isTagMode(): boolean {
    return this.showSelectedTags === true && this.maxCount !== 1 && this.selectedKeysOrder.length > 0;
  }
  
  @Builder
  BottomConfirmBuilder() {
    Row() {
      Blank()

      Button() {
        Row({ space: 2 }) {
          Text(this.confirmButtonText)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeState.colors.textColorButton)

          Text(`(${this.selectedKeysOrder.length})`)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeState.colors.textColorButton)
        }
      }
      .height(36)
      .padding({ left: 16, right: 16 })
      .backgroundColor(this.selectedKeysOrder.length > 0
        ? this.themeState.colors.buttonColorPrimaryDefault
        : this.themeState.colors.buttonColorPrimaryDisabled)
      .borderRadius(18)
      .enabled(this.selectedKeysOrder.length > 0 || this.allowEmptyConfirm)
      .onClick(() => {
        if ((this.selectedKeysOrder.length > 0 || this.allowEmptyConfirm) && this.onSelectedChanged) {
          this.onSelectedChanged(this.getSelectedItems());
        }
      })
    }
    .width('100%')
    .height(64)
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .border({ width: { top: 1 }, color: this.themeState.colors.strokeColorSecondary })
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  SearchBarBuilder() {
    Row() {
      if (this.isTagMode()) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.getSelectedItems(), (user: UserPickerData<ESObject>) => {
              Avatar({
                content: {
                  type: AvatarContentType.Image,
                  url: user.avatarUrl,
                  name: user.label,
                },
                avatarSize: 36 as AvatarSize,
              })
                .onClick(() => {
                  this.handleItemToggle(user, false);
                })
            }, (user: UserPickerData<ESObject>) => user.key)
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .constraintSize({ maxWidth: '60%' })
        .margin({ right: 8 })
      }

      Row() {
        Stack({ alignContent: Alignment.Start }) {
          Row() {
            Image($rawfile('search/search_icon.svg'))
              .width(18)
              .height(18)
              .fillColor(this.themeState.colors.textColorTertiary)

            if (this.searchKeyword.length === 0) {
              Text($r('app.string.search_placeholder'))
                .fontSize(16)
                .fontColor(this.themeState.colors.textColorTertiary)
                .margin({ left: 6 })
            }
          }
          .width('100%')
          .justifyContent(this.isTagMode() || this.searchFocused ? FlexAlign.Start : FlexAlign.Center)
          .padding({ left: this.isTagMode() ? 0 : 8 })
          .hitTestBehavior(HitTestMode.None)

          TextInput({ text: $$this.searchKeyword })
            .width('100%')
            .height(36)
            .fontSize(16)
            .fontColor(this.themeState.colors.textColorPrimary)
            .backgroundColor(Color.Transparent)
            .borderRadius(0)
            .padding({ left: this.isTagMode() ? 24 : 32, right: 0, top: 0, bottom: 0 })
            .onChange((value: string) => {
              this.updateSearchResults(value);
            })
            .onFocus(() => {
              this.searchFocused = true;
            })
            .onBlur(() => {
              this.searchFocused = false;
            })
        }
        .layoutWeight(1)

        if (this.searchKeyword.length > 0) {
          Image($rawfile('contactlist/contact_del.svg'))
            .width(16)
            .height(16)
            .fillColor(this.themeState.colors.textColorSecondary)
            .onClick(() => {
              this.updateSearchResults('');
            })
        }
      }
      .layoutWeight(1)
      .height(36)
      .padding({ right: 8 })
      .backgroundColor(this.isTagMode() ? Color.Transparent : this.themeState.colors.bgColorInput)
      .borderRadius(6)
    }
    .width('100%')
    .height(44)
    .padding({ left: this.isTagMode() ? 16 : 8, right: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  buildUserList() {
    if (this.searchKeyword.trim().length > 0 && this.getFilteredDataSource().length === 0) {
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
      if (this.groupByLetter) {
        this.GroupedUserListBuilder()
      } else {
        this.FlatUserListBuilder()
      }
    }
  }

  @Builder
  FlatUserListBuilder() {
    List() {
      ForEach(this.getFilteredDataSource(), (userData: UserPickerData<ESObject>, index: number) => {
        ListItem() {
          this.CustomUserItemBuilder(userData, index === this.getFilteredDataSource().length - 1)
        }
      }, (userData: UserPickerData<ESObject>) => userData.key)
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
  

  @Builder
  SectionHeaderBuilder(letter: string) {
    Row() {
      Text(letter)
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorSecondary)
    }
    .width('100%')
    .height(32)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.themeState.colors.bgColorBottomBar)
    .justifyContent(FlexAlign.Start)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  GroupedUserListBuilder() {
    Stack() {
      List({ scroller: this.listScroller }) {
        ForEach(this.getGroupedDataSource(), (group: UserPickerGroup) => {
          ListItemGroup({ header: this.SectionHeaderBuilder(group.letter) }) {
            ForEach(group.items, (userData: UserPickerData<ESObject>, index: number) => {
              ListItem() {
                this.CustomUserItemBuilder(userData, index === group.items.length - 1)
              }
            })
          }
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .sticky(StickyStyle.Header)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .onScrollIndex((first: number) => {
        const groups: UserPickerGroup[] = this.getGroupedDataSource();
        if (first >= 0 && first < groups.length) {
          this.currentLetter = groups[first].letter;
        }
      })
      .onReachEnd(() => {
        console.log('[UserPicker] Main list reached end');
        this.handleReachEnd();
      })

      if (this.getGroupedDataSource().length > 0) {
        this.IndexBarBuilder()
      }

      if (this.showCenterLetter.length > 0) {
        this.CenterLetterBuilder()
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  CheckMarkBuilder(key: string) {
    Stack() {
      if (this.selectedKeys.has(key)) {
        Circle()
          .width(22)
          .height(22)
          .fill(this.themeState.colors.checkboxColorSelected)
        Image($rawfile('contactlist/ic_check.svg'))
          .width(14)
          .height(14)
          .fillColor(this.themeState.colors.textColorButton)
      } else {
        Circle()
          .width(22)
          .height(22)
          .fill(Color.Transparent)
          .stroke(this.themeState.colors.textColorTertiary)
          .strokeWidth(1)
      }
    }
    .width(22)
    .height(22)
    .margin({ right: 12 })
    .opacity(this.lockedItems.includes(key) ? 0.4 : 1)
  }

  @Builder
  CustomUserItemBuilder(userData: UserPickerData<ESObject>, isLast: boolean) {
    Stack({ alignContent: Alignment.BottomStart }) {
      Row() {
        if (!this.isSingleTap()) {
          this.CheckMarkBuilder(userData.key)
        }

        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: userData.avatarUrl,
            name: userData.label,
          },
          avatarSize: AvatarSize.M,
        })

        Text(userData.label)
          .fontSize(17)
          .fontColor(this.lockedItems.includes(userData.key) ?
          this.themeState.colors.textColorTertiary :
          this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
          .margin({ left: 12 })

        if (userData.tag) {
          Text(userData.tag)
            .fontSize(11)
            .fontColor(this.themeState.colors.tagColorLevel1)
            .height(16)
            .padding({ left: 6, right: 6 })
            .margin({ left: 6 })
            .backgroundColor(`#1F${this.themeState.colors.tagColorLevel1.substring(3)}`)
            .borderRadius(3)
        }

        Blank()
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })

      if (!isLast) {
        Row()
          .width(`calc(100% - ${this.isSingleTap() ? 68 : 102}vp)`)
          .height(0.5)
          .margin({ left: this.isSingleTap() ? 68 : 102 })
          .backgroundColor(this.themeState.colors.strokeColorSecondary)
      }
    }
    .width('100%')
    .height(56)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .onClick(() => {
      if (!this.lockedItems.includes(userData.key)) {
        if (this.isSingleTap()) {
          this.selectedKeys.clear();
          this.selectedKeys.add(userData.key);
          this.selectedKeysOrder = [userData.key];
          this.updateStateSelectedItems();
          if (this.onSelectedChanged) {
            this.onSelectedChanged(this.getSelectedItems());
          }
        } else if (this.maxCount === 1) {
          this.handleItemClick(userData);
        } else {
          const isSelected: boolean = this.selectedKeys.has(userData.key);
          this.handleItemToggle(userData, !isSelected);
        }
      }
    })
  }

  private handleItemClick(item: UserPickerData<ESObject>): void {
    if (this.lockedItems.includes(item.key)) return;
    
    console.log('[UserPicker] handleItemClick - single select mode for:', item.key);
    
    this.selectedKeys.clear();
    this.selectedKeys.add(item.key);
    this.selectedKeysOrder = [item.key];
    
    this.updateStateSelectedItems();
  }
  
  private handleItemToggle(item: UserPickerData<ESObject>, isSelected: boolean): void {
    console.log('[UserPicker] handleItemToggle - key:', item.key, 'isSelected:', isSelected, 'current selectedKeys:', Array.from(this.selectedKeys));
    
    if (isSelected) {
      // Check if already selected to prevent duplicates
      if (this.selectedKeys.has(item.key)) {
        console.log('[UserPicker] Item already selected, skipping:', item.key);
        return;
      }
      
      // Check max count
      if (this.maxCount !== undefined && this.selectedKeysOrder.length >= this.maxCount) {
        const selectedItems: UserPickerData<ESObject>[] = this.getSelectedItems();
        if (this.onMaxCountExceed) {
          this.onMaxCountExceed(selectedItems);
        }
        return;
      }
      
      this.selectedKeys.add(item.key);
      this.selectedKeysOrder.push(item.key);
    } else {
      // Check if not selected to prevent unnecessary operations
      if (!this.selectedKeys.has(item.key)) {
        console.log('[UserPicker] Item not selected, skipping removal:', item.key);
        return;
      }
      
      this.selectedKeys.delete(item.key);
      const index: number = this.selectedKeysOrder.indexOf(item.key);
      if (index > -1) {
        this.selectedKeysOrder.splice(index, 1);
      }
    }
    
    console.log('[UserPicker] After toggle - selectedKeys:', Array.from(this.selectedKeys), 'selectedKeysOrder:', this.selectedKeysOrder);
    this.updateStateSelectedItems();

    if (!this.showNavigationBar && this.onSelectedChanged) {
      this.onSelectedChanged(this.getSelectedItems());
    }
  }
  
  private getSelectedItems(): UserPickerData<ESObject>[] {
    const items: UserPickerData<ESObject>[] = [];
    this.selectedKeysOrder.forEach((key: string) => {
      const item: UserPickerData<ESObject> | undefined = this.dataSource.find((d: UserPickerData<ESObject>) => d.key === key);
      if (item) {
        items.push(item);
      }
    });
    return items;
  }
  
  private updateSearchResults(keyword: string): void {
    this.searchKeyword = keyword;
  }

  private getFilteredDataSource(): UserPickerData<ESObject>[] {
    const keyword = this.searchKeyword.trim().toLowerCase();
    if (!keyword) {
      return this.dataSource;
    }
    return this.dataSource.filter((item: UserPickerData<ESObject>) => {
      return item.label.toLowerCase().includes(keyword) || item.key.toLowerCase().includes(keyword);
    });
  }

  private getGroupedDataSource(): UserPickerGroup[] {
    // Group items by first letter
    const grouped: Map<string, UserPickerData<ESObject>[]> = new Map<string, UserPickerData<ESObject>[]>();
    
    this.getFilteredDataSource().forEach((item: UserPickerData<ESObject>) => {
      const firstLetter = this.getFirstLetter(item.label);
      if (!grouped.has(firstLetter)) {
        grouped.set(firstLetter, []);
      }
      grouped.get(firstLetter)!.push(item);
    });
    
    // Sort items within each group and create UserPickerGroup objects
    const sortedGroups: UserPickerGroup[] = [];
    grouped.forEach((groupItems: UserPickerData<ESObject>[], letter: string) => {
      const sortedItems: UserPickerData<ESObject>[] = groupItems.sort((a: UserPickerData<ESObject>, b: UserPickerData<ESObject>) => a.label.localeCompare(b.label));
      sortedGroups.push({ letter, items: sortedItems });
    });
    
    // Sort groups: letters first, then '#'
    return sortedGroups.sort((a: UserPickerGroup, b: UserPickerGroup) => {
      if (a.letter === '#' && b.letter !== '#') return 1;
      if (a.letter !== '#' && b.letter === '#') return -1;
      return a.letter.localeCompare(b.letter);
    });
  }
  
  private getFirstLetter(name: string): string {
    return PinyinUtils.getSortLetter(name);
  }

  @Builder
  IndexBarBuilder() {
    Column() {
      ForEach(UserPicker.INDEX_LETTERS, (letter: string) => {
        Text(letter)
          .width(16)
          .height(UserPicker.INDEX_ITEM_HEIGHT)
          .fontSize(10)
          .textAlign(TextAlign.Center)
          .fontColor(letter === this.currentLetter ?
          this.themeState.colors.textColorButton : this.themeState.colors.textColorSecondary)
          .backgroundColor(letter === this.currentLetter ?
          this.themeState.colors.buttonColorPrimaryDefault : Color.Transparent)
          .borderRadius(8)
      }, (letter: string) => letter)
    }
    .width(16)
    .position({ x: '100%', y: '50%' })
    .translate({ x: -16, y: '-50%' })
    .onTouch((event: TouchEvent) => {
      if (event.touches.length === 0) {
        return;
      }
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.showCenterLetter = '';
        return;
      }
      const position: number = Math.floor(event.touches[0].y / UserPicker.INDEX_ITEM_HEIGHT);
      const letter: string | undefined = UserPicker.INDEX_LETTERS[position];
      if (letter) {
        this.scrollToLetter(letter);
      }
    })
  }

  @Builder
  CenterLetterBuilder() {
    Row() {
      Text(this.showCenterLetter)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
    }
    .width(80)
    .height(80)
    .backgroundColor(Color.Black)
    .opacity(0.8)
    .borderRadius(40)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .position({ x: '50%', y: '50%' })
    .translate({ x: '-50%', y: '-50%' })
  }

  private scrollToLetter(letter: string): void {
    const groups: UserPickerGroup[] = this.getGroupedDataSource();
    if (groups.length === 0) {
      return;
    }
    let groupIndex: number = groups.findIndex((group: UserPickerGroup) => group.letter === letter);
    if (groupIndex < 0) {
      groupIndex = groups.findIndex((group: UserPickerGroup) => group.letter !== '#' && group.letter > letter);
      if (groupIndex < 0) {
        groupIndex = groups.length - 1;
      }
    }
    this.showCenterLetter = groups[groupIndex].letter;
    this.currentLetter = groups[groupIndex].letter;
    this.listScroller.scrollToIndex(groupIndex, false, ScrollAlign.START);
  }

  private handleReachEnd(): void {
    if (this.reachEndTimer) {
      clearTimeout(this.reachEndTimer);
    }
    
    this.reachEndTimer = setTimeout(() => {
      console.log('[UserPicker] Reach end callback triggered');
      if (this.onReachEnd) {
        this.onReachEnd();
      }
      this.reachEndTimer = null;
    }, 300); 
  }

  @Builder
  HeaderConfirmBuilder() {
    if (this.maxCount === 1 && !this.confirmAsButton) {
      Text(this.confirmButtonText)
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorLink)
        .onClick(() => {
          if ((this.selectedKeysOrder.length > 0 || this.allowEmptyConfirm) && this.onSelectedChanged) {
            this.onSelectedChanged(this.getSelectedItems());
          }
        })
    } else {
      Button({ type: ButtonType.Normal }) {
        Text() {
          Span(this.confirmButtonText)
          if (this.selectedKeysOrder.length > 0) {
            Span(`(${this.selectedKeysOrder.length})`)
          }
        }
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorButton)
      }
      .height(32)
      .padding({ left: 12, right: 12 })
      .borderRadius(4)
      .backgroundColor(this.selectedKeysOrder.length > 0 || this.allowEmptyConfirm
        ? this.themeState.colors.buttonColorPrimaryDefault
        : this.themeState.colors.buttonColorPrimaryDisabled)
      .enabled(this.selectedKeysOrder.length > 0 || this.allowEmptyConfirm)
      .onClick(() => {
        if ((this.selectedKeysOrder.length > 0 || this.allowEmptyConfirm) && this.onSelectedChanged) {
          this.onSelectedChanged(this.getSelectedItems());
        }
      })
    }
  }

  @Builder
  TitleBarBuilder() {
    Stack() {
      Row() {
        if (this.showBackButton) {
          BackButton({
            leadingInset: 0,
            buttonHeight: 44,
            onBack: () => {
              if (this.onCancel) {
                this.onCancel();
              }
            }
          })
        } else {
          Text($r('app.string.cancel_button'))
            .fontSize(17)
            .fontColor(this.themeState.colors.textColorPrimary)
            .onClick(() => {
              if (this.onCancel) {
                this.onCancel();
              }
            })
        }

        Blank()

        if (this.showHeaderConfirm) {
          this.HeaderConfirmBuilder()
        } else {
          Blank()
            .width(44)
        }
      }
      .width('100%')
      .height(44)
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Center)

      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .align(Alignment.Center)
    }
    .width('100%')
    .height(44)
    .margin({ top: this.titleTopMargin })
    .padding({ left: this.showBackButton ? 12 : 16, right: 16 })
    .backgroundColor(this.themeState.colors.bgColorBottomBar)
  }
}
