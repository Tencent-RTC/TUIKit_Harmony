import { ThemeState } from '../../basecomponent/Index';
import { GroupMember, GroupMemberFilterRole, GroupMemberStore } from '@tencentcloud/atomicxcore';
import { UserPicker, UserPickerData } from '../../userpicker/Index';
import { MentionInfo } from './MentionInfo';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';

/**
 * Dialog for selecting group members to mention
 * - Built on top of UserPicker
 * - Provides a fixed "@All" entry at the top
 */
@CustomDialog
export struct MentionMemberDialog {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();

  @State private isLoading: boolean = true;
  @State private isLoadingMore: boolean = false;
  @State private dataSource: UserPickerData<GroupMember>[] = [];
  @State private selectedItems: UserPickerData<GroupMember>[] = [];
  @State private selectedKeysOrder: string[] = [];

  controller?: CustomDialogController;
  groupID: string = '';
  atPosition: number = 0;
  onMembersSelected?: (mentions: MentionInfo[]) => void;
  onCancel?: () => void;

  private groupMemberStore?: GroupMemberStore;

  aboutToAppear() {
    if (this.groupID) {
      this.groupMemberStore = GroupMemberStore.create(this.groupID);
      this.loadMembers();
    } else {
      this.isLoading = false;
    }
  }

  private loadMembers(): void {
    if (!this.groupMemberStore) {
      this.isLoading = false;
      return;
    }

    this.groupMemberStore.loadMembers([GroupMemberFilterRole.ALL], new CompletionHandlerAdapter(() => {
      this.updateMembersFromState();
      this.isLoading = false;
    }, (_code: number, desc: string) => {
      console.error('[MentionMemberDialog] Failed to load group members:', desc);
      this.isLoading = false;
    }));
  }

  private loadMoreMembers(): void {
    if (!this.groupMemberStore || this.isLoadingMore) {
      return;
    }

    const state = this.groupMemberStore.state;
    if (!state.hasMoreMembers) {
      return;
    }

    this.isLoadingMore = true;
    this.groupMemberStore.loadMoreMembers(new CompletionHandlerAdapter(() => {
      this.updateMembersFromState();
      this.isLoadingMore = false;
    }, (_code: number, desc: string) => {
      console.error('[MentionMemberDialog] Failed to load more group members:', desc);
      this.isLoadingMore = false;
    }));
  }

  private updateMembersFromState(): void {
    if (!this.groupMemberStore) {
      return;
    }

    const members = this.groupMemberStore.state.memberList;
    const list: UserPickerData<GroupMember>[] = members.map((member: GroupMember): UserPickerData<GroupMember> => {
      const displayName = this.getDisplayName(member);
      const data: UserPickerData<GroupMember> = {
        key: member.userID,
        label: displayName,
        avatarUrl: member.avatarURL,
        extraData: member
      };
      return data;
    });

    this.dataSource = list;
  }

  private getDisplayName(member: GroupMember): string {
    if (member.nameCard && member.nameCard.length > 0) {
      return member.nameCard;
    }
    if (member.nickname && member.nickname.length > 0) {
      return member.nickname;
    }
    return member.userID;
  }

  private handleAtAllClick(): void {
    const mentionInfo: MentionInfo = MentionInfo.create(
      MentionInfo.AT_ALL_USER_ID,
      getContext().resourceManager.getStringSync($r('app.string.mention_all').id),
      this.atPosition
    );

    if (this.onMembersSelected) {
      this.onMembersSelected([mentionInfo]);
    }
    this.controller?.close();
  }

  private handleConfirmClick(): void {
    const selectedMentions: MentionInfo[] = [];

    this.selectedItems.forEach((user: UserPickerData<GroupMember>) => {
      const member = user.extraData;
      if (member) {
        selectedMentions.push(MentionInfo.create(member.userID, this.getDisplayName(member), this.atPosition));
      }
    });

    if (this.onMembersSelected && selectedMentions.length > 0) {
      this.onMembersSelected(selectedMentions);
    }

    this.controller?.close();
  }

  private handleCancelInternal = () => {
    if (this.onCancel) {
      this.onCancel();
    }
    this.controller?.close();
  }

  build() {
    Column() {
      // Custom Title Bar to replace UserPicker's internal one
      this.TitleBarBuilder()
      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(this.themeState.colors.textColorLink)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Column() {
          // Fixed "@All" entry
          this.AtAllHeaderBuilder()
          
          UserPicker({
            dataSource: this.dataSource,
            defaultSelectedItems: [],
            selectOnTap: false,
            showNavigationBar: false,
            showSelectedTags: true,
            showBottomConfirm: false,
            confirmButtonText: $r('app.string.chatsetting_confirm'),
            onSelectedChanged: (items: UserPickerData<ESObject>[]) => {
              // Aligned with Android setOnSelectedChangedListener: only record the selection,
              // keep the dialog open so multiple members can be picked.
              this.selectedItems = items as UserPickerData<GroupMember>[];
              this.selectedKeysOrder = items.map((i: UserPickerData<ESObject>): string => i.key);
            },
            onReachEnd: () => {
              this.loadMoreMembers();
            }
          })
          .layoutWeight(1)
        }
        .layoutWeight(1)
      }

      if (this.isLoadingMore) {
        Row() {
          LoadingProgress()
            .width(24)
            .height(24)
            .color(this.themeState.colors.textColorLink)
        }
        .width('100%')
        .height(40)
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('70%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .borderRadius({ topLeft: 12, topRight: 12 })
  }

  @Builder
  TitleBarBuilder() {
    Row() {
      Text($r('app.string.cancel_button'))
        .fontSize(17)
        .fontWeight(400)
        .fontColor(this.themeState.colors.textColorPrimary)
        .onClick(() => {
          this.handleCancelInternal();
        })

      Blank()

      Text($r('app.string.mention_select_member'))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Text($r('app.string.chatsetting_confirm'))
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.themeState.colors.textColorButton)
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .borderRadius(4)
        .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
        .onClick(() => {
          this.handleConfirmClick();
        })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  AtAllHeaderBuilder() {
    Column() {
      Row() {
        // @All icon
        Stack() {
          Text('@')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
        .width(40)
        .height(40)
        .borderRadius(4)
        .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)

        Text($r('app.string.mention_all'))
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .onClick(() => {
        this.handleAtAllClick();
      })

      Divider()
        .height(0.5)
        .color(this.themeState.colors.strokeColorSecondary)
    }
  }
}