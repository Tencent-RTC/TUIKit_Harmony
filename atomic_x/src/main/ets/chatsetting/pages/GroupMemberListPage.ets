import { ImmersiveMode, LevelMode } from '@kit.ArkUI';
import {
  ActionItem,
  ActionSheet,
  Avatar,
  AvatarContentType,
  AvatarSize,
  BackButton,
  TextUtils,
  ThemeState,
  Toast,
  LanguageState
} from '../../basecomponent/Index';
import { GroupMember, GroupMemberRole } from '@tencentcloud/atomicxcore';
import { LoginStore } from '@tencentcloud/atomicxcore';
import { GroupType } from '@tencentcloud/atomicxcore';
import { GroupSettingState, GroupSettingStore } from '../viewmodel/GroupChatSettingViewModel';
import { GroupPermission, GroupPermissionManager } from '../manager/GroupPermissionManager';
import { ActionButtonConfig } from '../dialog/GroupSettingDialogs';
import { UserInteractionHelper } from '../helper/UserInteractionHelper';

@Component
export struct GroupMemberListPage {
  private static readonly CELL_HEIGHT: number = 56;
  private static readonly SECTION_MARGIN: number = 12;
  private static readonly HORIZONTAL_PADDING: number = 16;
  private static readonly BORDER_RADIUS: number = 12;
  private static readonly MEMBER_AVATAR_SIZE: number = 40;
  private static readonly SEARCH_BAR_HEIGHT: number = 36;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State groupStore?: GroupSettingStore = undefined;
  @State groupState?: GroupSettingState = this.groupStore?.state;
  @State isLoading: boolean = true;
  @State searchText: string = '';
  @State filteredMembers: GroupMember[] = [];
  @State showSearchBar: boolean = false;
  @State selectedMember?: GroupMember = undefined;
  @Prop groupID: string = '';
  @Prop groupName: string | Resource = $r('app.string.chatsetting_group_members_title');
  onMemberSelect?: (member: GroupMember) => void;
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onBack?: () => void;
  onAddMember?: () => void;
  dialogController?: CustomDialogController;
  private memberOptionsDialogController?: CustomDialogController;
  private userInteractionHelper: UserInteractionHelper = new UserInteractionHelper();

  aboutToAppear(): void {
    if (this.groupID) {
      this.groupStore = GroupSettingStore.create(this.groupID);
      this.groupState = this.groupStore.state;
      this.loadGroupData();
    }
  }

  aboutToDisappear(): void {
    this.groupStore = undefined;
    this.groupState = undefined;

    if (this.memberOptionsDialogController) {
      this.memberOptionsDialogController = undefined;
    }

    // Clean up user interaction dialogs
    UserInteractionHelper.closeDialog();
  }

  build() {
    Column() {
      this.NavigationBarBuilder()

      if (this.isLoading) {
        this.LoadingStateBuilder()
      } else {
        Column() {
          this.MemberListBuilder()
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.themeState.colors.bgColorOperate)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  onBackPress(): boolean {
    this.closeDialog();
    return true;
  }

  @Builder
  NavigationBarBuilder() {
    Stack() {
      Row() {
        BackButton({
          leadingInset: 12,
          buttonHeight: 44,
          onBack: () => {
            this.closeDialog();
          }
        })
      }
      .width('100%')
      .height(44)
      .justifyContent(FlexAlign.Start)
      .alignItems(VerticalAlign.Center)

      Text(this.groupName)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .align(Alignment.Center)
    }
    .width('100%')
    .height(44)
    .backgroundColor(this.themeState.colors.bgColorDefault)
  }

  @Builder
  LoadingStateBuilder() {
    Column({ space: 16 }) {
      LoadingProgress()
        .width(40)
        .height(40)
        .color(this.themeState.colors.textColorLink)

      Text($r('app.string.chatsetting_loading_group_members'))
        .fontSize(16)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorSecondary)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  MemberListBuilder() {
    List() {
      ForEach(this.getCurrentUserMembers(), (member: GroupMember) => {
        ListItem() {
          this.MemberRowBuilder(member)
        }
      })

      ForEach(this.getGroupOwnerMembers(), (member: GroupMember) => {
        ListItem() {
          this.MemberRowBuilder(member)
        }
      })

      ForEach(this.getAdminMembers(), (member: GroupMember) => {
        ListItem() {
          this.MemberRowBuilder(member)
        }
      })

      ForEach(this.getOrdinaryMembers(), (member: GroupMember) => {
        ListItem() {
          this.MemberRowBuilder(member)
        }
      })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  private withAlpha(color: string, alpha: string): string {
    return `#${alpha}${color.substring(3)}`;
  }

  @Builder
  RoleTagBuilder(label: Resource, color: string) {
    Text(label)
      .fontSize(11)
      .fontColor(color)
      .height(16)
      .padding({ left: 6, right: 6 })
      .margin({ left: 6 })
      .backgroundColor(this.withAlpha(color, '1F'))
      .borderRadius(3)
  }

  @Builder
  MemberRowBuilder(member: GroupMember) {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: member.avatarURL,
          name: TextUtils.getAvatarLetter((member.nameCard || member.nickname || member.userID).toString()) || '',
        },
        avatarSize: AvatarSize.M,
      })

      Row() {
        Text((member.nameCard || member.nickname || member.userID).toString())
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)

        if (member.role === GroupMemberRole.OWNER) {
          this.RoleTagBuilder($r('app.string.chatsetting_owner'), this.themeState.colors.tagColorLevel2)
        } else if (member.role === GroupMemberRole.ADMIN) {
          this.RoleTagBuilder($r('app.string.chatsetting_admin'), this.themeState.colors.tagColorLevel1)
        }

        if (member.muteUntil && member.muteUntil > Date.now() / 1000) {
          this.RoleTagBuilder($r('app.string.chatsetting_muted'), this.themeState.colors.textColorTertiary)
        }
      }
      .layoutWeight(1)
      .height(56)
      .margin({ left: 12 })
      .alignItems(VerticalAlign.Center)
      .border({ width: { bottom: 0.5 }, color: this.themeState.colors.strokeColorPrimary })
    }
    .width('100%')
    .height(GroupMemberListPage.CELL_HEIGHT)
    .padding({ left: GroupMemberListPage.HORIZONTAL_PADDING })
    .onClick(() => {
      if (this.canManageMember(member)) {
        this.showMemberOptions(member);
      } else {
        this.handleMemberClick(member);
      }
    })
  }

  private closeDialog(): void {
    if (this.onBack) {
      this.onBack();
    } else if (this.dialogController) {
      this.dialogController.close();
    }
  }

  private async loadGroupData(): Promise<void> {
    if (!this.groupStore) {
      return;
    }

    try {
      await Promise.all([
        this.groupStore.fetchGroupInfo(),
        this.groupStore.fetchGroupMemberList(GroupMemberRole.MEMBER)
      ]);
      this.filterMembers();
      console.log('[GroupMemberListPage] Group data loaded successfully');
    } catch (error) {
      console.error('[GroupMemberListPage] Failed to load group data:', error);
      Toast.info($r('app.string.chatsetting_load_group_info_fail_toast'), this.getUIContext());
    } finally {
      this.isLoading = false;
    }
  }

  private filterMembers(): void {
    const allMembers: GroupMember[] = this.groupState?.allMembers || [];

    if (this.searchText.trim().length === 0) {
      this.filteredMembers = allMembers;
    } else {
      const searchLower = this.searchText.toLowerCase();
      this.filteredMembers = allMembers.filter((member: GroupMember): boolean => {
        const name = (member.nameCard || member.nickname || member.userID).toLowerCase();
        const userID = member.userID.toLowerCase();
        return name.includes(searchLower) || userID.includes(searchLower);
      });
    }
  }

  private getCurrentUserMembers(): GroupMember[] {
    const currentUserID = LoginStore.shared().state.loginUserInfo?.userID;
    if (!currentUserID) {
      return [];
    }
    return this.filteredMembers.filter((member: GroupMember): boolean => member.userID === currentUserID);
  }

  private getGroupOwnerMembers(): GroupMember[] {
    const currentUserID = LoginStore.shared().state.loginUserInfo?.userID;
    return this.filteredMembers.filter((member: GroupMember): boolean =>
    member.role === GroupMemberRole.OWNER && member.userID !== currentUserID
    );
  }

  private getAdminMembers(): GroupMember[] {
    const currentUserID = LoginStore.shared().state.loginUserInfo?.userID;
    return this.filteredMembers.filter((member: GroupMember): boolean =>
    member.role === GroupMemberRole.ADMIN && member.userID !== currentUserID
    );
  }

  private getOrdinaryMembers(): GroupMember[] {
    const currentUserID = LoginStore.shared().state.loginUserInfo?.userID;
    return this.filteredMembers.filter((member: GroupMember): boolean =>
    member.role === GroupMemberRole.MEMBER && member.userID !== currentUserID
    );
  }

  private getFilteredOrdinaryMembers(): GroupMember[] {
    return this.filteredMembers.filter((member: GroupMember): boolean =>
    member.role === GroupMemberRole.MEMBER
    );
  }

  private hasPermission(permission: GroupPermission): boolean {
    const userRole = this.groupState?.currentUserRole;
    if (!userRole) {
      return false;
    }

    const groupType = this.convertStringToGroupType(this.groupState?.groupType);
    return GroupPermissionManager.hasPermission(groupType, userRole, permission);
  }

  private convertStringToGroupType(typeString: string | undefined): GroupType {
    if (!typeString) {
      return GroupType.WORK;
    }
    switch (typeString) {
      case 'Work':
        return GroupType.WORK;
      case 'Public':
        return GroupType.PUBLIC_GROUP;
      case 'Meeting':
        return GroupType.MEETING;
      case 'AVChatRoom':
        return GroupType.AV_CHAT_ROOM;
      case 'ChatRoom':
        return GroupType.MEETING;
      case 'Community':
        return GroupType.COMMUNITY;
      default:
        return GroupType.WORK;
    }
  }

  private canManageMember(member: GroupMember): boolean {
    if (member.userID === LoginStore.shared().state.loginUserInfo?.userID) {
      return false;
    }

    if (this.groupState?.currentUserRole === GroupMemberRole.OWNER) {
      return member.role !== GroupMemberRole.OWNER;
    }

    return this.groupState?.currentUserRole === GroupMemberRole.ADMIN &&
      member.role === GroupMemberRole.MEMBER;
  }

  private handleMemberClick(member: GroupMember): void {
    console.log('[GroupMemberListPage] Member clicked:', member.userID);
    // Show member detail dialog
    this.showMemberDetail(member);
  }

  private showMemberOptions(member: GroupMember): void {
    this.selectedMember = member;

    const actionItems: ActionItem[] = [];

    if (this.groupState?.currentUserRole === GroupMemberRole.OWNER && member.role === GroupMemberRole.MEMBER) {
      actionItems.push({ text: $r('app.string.chatsetting_member_set_admin'), value: 'setAdmin' });
    } else if (this.groupState?.currentUserRole === GroupMemberRole.OWNER && member.role === GroupMemberRole.ADMIN) {
      actionItems.push({ text: $r('app.string.chatsetting_member_remove_admin'), value: 'removeAdmin' });
    }

    if (member.muteUntil && member.muteUntil > Date.now() / 1000) {
      actionItems.push({ text: $r('app.string.chatsetting_unmute'), value: 'unmute' });
    } else {
      actionItems.push({ text: $r('app.string.chatsetting_mute'), value: 'mute' });
    }

    if (this.canRemoveMember(member)) {
      actionItems.push({ text: $r('app.string.chatsetting_member_remove'), value: 'removeMember', isDestructive: true });
    }

    this.memberOptionsDialogController = new CustomDialogController({
      builder: ActionSheet({
        title: (member.nameCard || member.nickname || member.userID).toString(),
        options: actionItems,
        controller: this.memberOptionsDialogController,
        onActionSelected: (item: ActionItem) => {
          this.handleMemberAction(item.value as string, member);
        },
        onDismiss: () => {
          this.selectedMember = undefined;
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.5)',
      autoCancel: true,
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND
    });

    this.memberOptionsDialogController.open();
  }

  private canRemoveMember(member: GroupMember): boolean {
    return this.canManageMember(member);
  }

  private handleMemberAction(action: string, member: GroupMember): void {
    console.log('[GroupMemberListPage] Handle member action:', action, 'for member:', member.userID);

    switch (action) {
      case 'detail':
        this.showMemberDetail(member);
        break;
      case 'setAdmin':
        this.setMemberAsAdmin(member);
        break;
      case 'removeAdmin':
        this.removeMemberAdmin(member);
        break;
      case 'removeMember':
        this.removeMemberFromGroup(member);
        break;
      case 'mute':
        this.setMemberMuted(member, true);
        break;
      case 'unmute':
        this.setMemberMuted(member, false);
        break;
      default:
        console.warn('[GroupMemberListPage] Unknown action:', action);
    }


    this.selectedMember = undefined;
  }

  private showMemberDetail(member: GroupMember): void {
    console.log('[GroupMemberListPage] Show member detail for:', member.userID);

    if (!member.userID) {
      console.error('[GroupMemberListPage] Member userID is empty');
      return;
    }

    // Use UserInteractionHelper to show user profile based on friendship
    this.userInteractionHelper.showUserProfileByFriendship(
      member.userID,
      this.getUIContext(),
      this.onSendMessageClick
    );
  }

  private setMemberAsAdmin(member: GroupMember): void {
    console.log('[GroupMemberListPage] Set member as admin:', member.userID);

    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable_toast'), this.getUIContext());
      return;
    }


    Toast.info($r('app.string.chatsetting_member_setting_admin'), this.getUIContext());

    this.groupStore.setGroupMemberRole(member.userID, GroupMemberRole.ADMIN)
      .then(() => {
        this.loadGroupData();
      })
      .catch((error: Error) => {
        console.error('[GroupMemberListPage] Failed to set member as admin:', error);
        Toast.info($r('app.string.chatsetting_member_setting_admin_fail'), this.getUIContext());
      });
  }

  private setMemberMuted(member: GroupMember, muted: boolean): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable_toast'), this.getUIContext());
      return;
    }

    this.groupStore.setGroupMemberMuteTime(member.userID, muted ? 24 * 60 * 60 : 0)
      .then(() => {
        if (muted) {
          Toast.info($r('app.string.chatsetting_mute_success', '1'), this.getUIContext());
        } else {
          Toast.info($r('app.string.chatsetting_unmute_success', (member.nameCard || member.nickname || member.userID).toString()), this.getUIContext());
        }
        this.loadGroupData();
      })
      .catch((error: Error) => {
        console.error('[GroupMemberListPage] Failed to change member mute state:', error);
        Toast.info(muted ? $r('app.string.chatsetting_mute_fail') : $r('app.string.chatsetting_unmute_fail'), this.getUIContext());
      });
  }

  private removeMemberAdmin(member: GroupMember): void {
    console.log('[GroupMemberListPage] Remove member admin:', member.userID);

    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable_toast'), this.getUIContext());
      return;
    }

    Toast.info($r('app.string.chatsetting_member_removing_admin'), this.getUIContext());

    this.groupStore.setGroupMemberRole(member.userID, GroupMemberRole.MEMBER)
      .then(() => {
        this.loadGroupData();
      })
      .catch((error: Error) => {
        console.error('[GroupMemberListPage] Failed to remove member admin:', error);
        Toast.info($r('app.string.chatsetting_member_remove_admin_fail'), this.getUIContext());
      });
  }

  private removeMemberFromGroup(member: GroupMember): void {
    console.log('[GroupMemberListPage] Remove member from group:', member.userID);

    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable_toast'), this.getUIContext());
      return;
    }


    Toast.info($r('app.string.chatsetting_member_removing'), this.getUIContext());

    this.groupStore.deleteGroupMember([member])
      .then(() => {
        this.loadGroupData();
      })
      .catch((error: Error) => {
        console.error('[GroupMemberListPage] Failed to remove member from group:', error);
        Toast.info($r('app.string.chatsetting_member_remove_fail'), this.getUIContext());
      });
  }
}

