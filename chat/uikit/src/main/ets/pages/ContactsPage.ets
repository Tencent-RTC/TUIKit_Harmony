import {
  ContactList,
  AddContactDialog,
  SearchResultType
} from '@tencentcloud/atomicx/src/main/ets/contactlist/Index'
import { AppBuilderConfig, FilterSearchBar, ThemeState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index'
import { ContactInfo, ContactStore } from '@tencentcloud/atomicxcore'
import { GroupStore } from '@tencentcloud/atomicxcore'


@Component
export struct ContactsPage {
  private static readonly TITLE_HEIGHT: number = 44;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @ObjectLink contactStore: ContactStore;
  @ObjectLink groupStore: GroupStore;
  @State showAddMenu: boolean = false;
  @State private searchKeyword: string = '';
  private addContactDialogController: CustomDialogController | null = null;
  onContactClick?: (contact: ContactInfo) => void;
  onGroupClick?: (group: ContactInfo) => void;
  navPathStack?: NavPathStack;

  @Builder
  LargeTitleBuilder() {
    Stack() {
      Text($r('app.string.contacts_title'))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .textAlign(TextAlign.Center)
        .width('100%')

      Row() {
        Image($r('app.media.contacts_nav_add'))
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
    .height(ContactsPage.TITLE_HEIGHT)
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
        this.AddMenuItem($r('app.media.contacts_add_menu_friend'), $r('app.string.add_friend'), () => {
          this.showAddMenu = false;
          this.handleAddFriend();
        })

        Divider()
          .color(this.themeState.colors.textColorFloating)
          .opacity(0.12)
          .strokeWidth(1)

        this.AddMenuItem($r('app.media.contacts_add_menu_group'), $r('app.string.add_group_chat'), () => {
          this.showAddMenu = false;
          this.handleAddGroup();
        })
      }
      .backgroundColor(this.themeState.colors.floatingColorDefault)
      .borderRadius(8)
      .clip(true)
      .width(156)
    }
    .position({ x: '100%', y: ContactsPage.TITLE_HEIGHT - 8 })
    .markAnchor({ x: 156 + 8, y: 0 })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.LargeTitleBuilder()
        if (!AppBuilderConfig.getInstance().hideSearch) {
          FilterSearchBar({ text: $searchKeyword })
        }
        ContactList({
          contactStore: this.contactStore,
          groupStore: this.groupStore,
          searchKeyword: this.searchKeyword,
          navPathStack: this.navPathStack,
          onContactClick: (contact: ContactInfo) => {
            if (this.onContactClick) {
              this.onContactClick(contact);
            }
          },
          onGroupClick: (group: ContactInfo) => {
            if (this.onGroupClick) {
              this.onGroupClick(group);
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

  private handleAddFriend = () => {
    console.info('[ContactPage] handleAddFriend')
    if (this.addContactDialogController) {
      this.addContactDialogController.close();
      this.addContactDialogController = null;
    }
    this.addContactDialogController = new CustomDialogController({
      builder: AddContactDialog({
        onCancel: () => {

          this.addContactDialogController = null;
        },
        onSearchUser: (keyword: string) => {

        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Default,
      customStyle: true,
      keyboardAvoidMode: KeyboardAvoidMode.NONE,
      cancel: () => {
        this.addContactDialogController = null;
      }
    });


    this.addContactDialogController.open();
  }
  private handleAddGroup = () => {
    console.info('[ContactPage] handleAddGroup')
    if (this.addContactDialogController) {
      this.addContactDialogController.close();
      this.addContactDialogController = null;
    }
    this.addContactDialogController = new CustomDialogController({
      builder: AddContactDialog({
        initialSearchType: SearchResultType.GROUP,
        onCancel: () => {
          this.addContactDialogController = null;
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Default,
      customStyle: true,
      keyboardAvoidMode: KeyboardAvoidMode.NONE,
      cancel: () => {
        this.addContactDialogController = null;
      }
    });


    this.addContactDialogController.open();
  }
}