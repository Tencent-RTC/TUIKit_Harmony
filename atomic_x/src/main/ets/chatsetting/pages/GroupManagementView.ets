import {
  AtomicxNavigator,
  Avatar,
  AvatarContentType,
  AvatarSize,
  BackButton,
  Switch,
  SwitchType,
  TextUtils,
  ThemeState,
  Toast,
  LanguageState,
  ActionSheet,
  ActionItem
} from '../../basecomponent/Index';
import { GroupMember, GroupMemberRole } from '@tencentcloud/atomicxcore';
import { LoginStore } from '@tencentcloud/atomicxcore';
import { GroupType } from '@tencentcloud/atomicxcore';
import { GroupSettingState, GroupSettingStore } from '../viewmodel/GroupChatSettingViewModel';
import { UserPicker, UserPickerData } from '../../userpicker/Index';
import { ImmersiveMode, LevelMode } from '@ohos.promptAction';
import { GroupPermission, GroupPermissionManager } from '../manager/GroupPermissionManager';


@CustomDialog
struct UserPickerDialogInManagement {
  controller: CustomDialogController;
  title: string | Resource = $r('app.string.chatsetting_select_user');
  dataSource: UserPickerData<GroupMember>[] = [];
  preSelectedUsers: string[] = [];
  maxSelectCount: number = -1;
  confirmButtonText: string | Resource = $r('app.string.chatsetting_complete');
  action: string = '';
  onConfirm?: (selectedMembers: GroupMember[], action: string) => void;

  build() {
    ManagementUserPickerContent({
      title: this.title,
      dataSource: this.dataSource,
      preSelectedUsers: this.preSelectedUsers,
      maxSelectCount: this.maxSelectCount,
      confirmButtonText: this.confirmButtonText,
      action: this.action,
      onConfirm: this.onConfirm,
      onClose: () => {
        this.controller.close();
      }
    })
  }
}

interface ManagementUserPickerArgs {
  title: string | Resource;
  dataSource: UserPickerData<GroupMember>[];
  preSelectedUsers: string[];
  confirmButtonText: string | Resource;
  action: string;
  onConfirm: (selectedMembers: GroupMember[], action: string) => void;
}

@Builder
function ManagementUserPickerPageBuilder(args: Object) {
  ManagementUserPickerContent({
    title: (args as ManagementUserPickerArgs).title,
    dataSource: (args as ManagementUserPickerArgs).dataSource,
    preSelectedUsers: (args as ManagementUserPickerArgs).preSelectedUsers,
    confirmButtonText: (args as ManagementUserPickerArgs).confirmButtonText,
    action: (args as ManagementUserPickerArgs).action,
    onConfirm: (args as ManagementUserPickerArgs).onConfirm,
    titleTopMargin: 0,
    onClose: () => {
      AtomicxNavigator.pop();
    }
  })
}

@Component
struct ManagementUserPickerContent {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  title: string | Resource = $r('app.string.chatsetting_select_user');
  dataSource: UserPickerData<GroupMember>[] = [];
  preSelectedUsers: string[] = [];
  maxSelectCount: number = -1;
  confirmButtonText: string | Resource = $r('app.string.chatsetting_complete');
  action: string = '';
  onConfirm?: (selectedMembers: GroupMember[], action: string) => void;
  onClose?: () => void;
  titleTopMargin: number = 24;

  build() {
    Column() {
      UserPicker({
        titleTopMargin: this.titleTopMargin,
        dataSource: this.dataSource,
        defaultSelectedItems: this.preSelectedUsers,
        lockedItems: [], // No locked items for now
        maxCount: this.maxSelectCount > 0 ? this.maxSelectCount : undefined,
        showNavigationBar: true,
        showSearchBar: true,
        groupByLetter: false,
        confirmAsButton: true,
        title: this.title,
        confirmButtonText: this.confirmButtonText,
        allowEmptyConfirm: true,
        onCancel: () => {
          this.onClose?.();
        },
        onSelectedChanged: (selectedItems: UserPickerData<GroupMember>[]) => {
          if (this.onConfirm) {
            const selectedMembers: GroupMember[] = selectedItems.map((item: UserPickerData<GroupMember>): GroupMember => item.extraData as GroupMember);
            this.onConfirm(selectedMembers, this.action);
          }
          this.onClose?.();
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}

@Component
export struct GroupManagementView {
  private static readonly CELL_HEIGHT: number = 56;
  private static readonly SECTION_MARGIN: number = 12;
  private static readonly HORIZONTAL_PADDING: number = 16;
  private static readonly BORDER_RADIUS: number = 12;
  @Provide themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State groupStore?: GroupSettingStore = undefined;
  @State groupState?: GroupSettingState = this.groupStore?.state;
  @State isLoading: boolean = true;
  groupID: string = '';
  onBack?: () => void;
  dialogController?: CustomDialogController;
  onDialogClose?: () => void;
  private userPickerDialogController?: CustomDialogController;
  private mutedMemberSheetController?: CustomDialogController;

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
  }

  build() {
    Column() {
      this.NavigationBarBuilder()

      if (this.isLoading) {
        this.LoadingStateBuilder()
      } else {
        Scroll() {
          Column({ space: 0 }) {
            this.GroupManagementSectionBuilder()
          }
          .width('100%')
        }
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .backgroundColor(this.themeState.colors.bgColorDefault)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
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

      Text($r('app.string.chatsetting_group_management_title'))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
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

      Text($r('app.string.chatsetting_loading_group_management'))
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  GroupManagementSectionBuilder() {
    Row().height(8)

    if (this.canManageAdmins()) {
      this.GroupAdminSectionBuilder()
      Row().height(8)
    }

    this.MuteAllMembersRowBuilder()

    this.MuteAllTipsBuilder()

    if (!(this.groupState?.isAllMuted ?? false)) {
      Row().height(8)
      this.MutedMembersListBuilder()
    }
  }

  @Builder
  GroupAdminSectionBuilder() {
    Column() {
      Text($r('app.string.chatsetting_group_admins'))
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
        .padding({
          left: GroupManagementView.HORIZONTAL_PADDING,
          right: GroupManagementView.HORIZONTAL_PADDING,
          top: 12,
          bottom: 14
        })
        .width('100%')

      Scroll() {
        Row({ space: 12 }) {
          ForEach(this.getAdminMembers(), (member: GroupMember) => {
            Column({ space: 4 }) {
              Avatar({
                content: {
                  type: AvatarContentType.Image,
                  url: member.avatarURL,
                  name: TextUtils.getAvatarLetter(member.nameCard || member.nickname || member.userID) || '',
                },
                avatarSize: AvatarSize.M,
              })

              Text(member.nameCard || member.nickname || member.userID)
                .fontSize(12)
                .fontColor(this.themeState.colors.textColorSecondary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 48 })
            }
            .onClick(() => {
              this.showRevokeAdminConfirmDialog(member);
            })
          }, (member: GroupMember) => member.userID)

          this.AdminActionButtonBuilder('+', () => {
            this.navigateToSetAdminPicker();
          })

          if (this.getAdminMembers().length > 0) {
            this.AdminActionButtonBuilder('−', () => {
              this.navigateToRevokeAdminPicker();
            })
          }
        }
        .justifyContent(FlexAlign.Start)
        .constraintSize({ minWidth: '100%' })
        .padding({ left: GroupManagementView.HORIZONTAL_PADDING, right: GroupManagementView.HORIZONTAL_PADDING })
      }
      .width('100%')
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .padding({ bottom: 16 })
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  AdminActionButtonBuilder(label: string, action: () => void) {
    Row() {
      Text(label)
        .fontSize(22)
        .fontColor(this.themeState.colors.textColorTertiary)
    }
    .width(40)
    .height(40)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .border({
      width: 1.5,
      color: this.themeState.colors.textColorTertiary,
      radius: 4,
      style: BorderStyle.Dashed
    })
    .alignSelf(ItemAlign.Start)
    .onClick(action)
  }

  @Builder
  MuteAllMembersRowBuilder() {
    Row() {
      Text($r('app.string.chatsetting_mute_all_members'))
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorPrimary)
        .layoutWeight(1)

      Switch({
        checked: this.groupState?.isAllMuted ?? false,
        type: SwitchType.Basic,
        onCheckedChange: (isOn: boolean) => {
          this.handleMuteAllMembersChange(isOn);
        }
      })
    }
    .width('100%')
    .height(GroupManagementView.CELL_HEIGHT)
    .padding({ left: GroupManagementView.HORIZONTAL_PADDING, right: GroupManagementView.HORIZONTAL_PADDING })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  MuteAllTipsBuilder() {
    Text($r('app.string.chatsetting_mute_all_tips'))
      .fontSize(14)
      .lineHeight(20)
      .fontColor(this.themeState.colors.textColorSecondary)
      .padding({ left: GroupManagementView.HORIZONTAL_PADDING, right: GroupManagementView.HORIZONTAL_PADDING, top: 8 })
      .height(28)
      .width('100%')
  }

  @Builder
  AddMutedMemberRowBuilder() {
    Row() {
      Row() {
        Text('+')
          .fontSize(20)
          .fontColor(this.themeState.colors.textColorSecondary)
      }
      .width(24)
      .height(56)
      .justifyContent(FlexAlign.Center)

      Row() {
        Text($r('app.string.chatsetting_select_members_to_mute'))
          .fontSize(12)
          .fontColor(this.themeState.colors.textColorSecondary)
      }
      .layoutWeight(1)
      .height(56)
      .margin({ left: 8 })
    }
    .width('100%')
    .height(56)
    .padding({ left: GroupManagementView.HORIZONTAL_PADDING })
    .onClick(() => {
      this.navigateToMutedMemberList();
    })
  }

  @Builder
  MutedMembersListBuilder() {
    Column() {
      this.AddMutedMemberRowBuilder()

      ForEach(this.getMutedMembers(), (member: GroupMember) => {
        this.MutedMemberRowBuilder(member)
      }, (member: GroupMember) => member.userID)
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  MutedMemberRowBuilder(member: GroupMember) {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: member.avatarURL,
          name: TextUtils.getAvatarLetter(member.nameCard || member.nickname || member.userID) || '',
        },
        avatarSize: AvatarSize.M,
      })

      Row() {
        Text(member.nameCard || member.nickname || member.userID)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .layoutWeight(1)
      .height(56)
      .margin({ left: 12 })
      .border({ width: { bottom: 0.5 }, color: this.themeState.colors.strokeColorPrimary })
    }
    .width('100%')
    .height(56)
    .padding({ left: GroupManagementView.HORIZONTAL_PADDING })
    .onClick(() => {
      this.showMutedMemberActionSheet(member);
    })
  }

  private showMutedMemberActionSheet(member: GroupMember): void {
    this.mutedMemberSheetController = new CustomDialogController({
      builder: ActionSheet({
        title: member.nameCard || member.nickname || member.userID,
        options: [{
          text: $r('app.string.chatsetting_unmute'),
          value: 'unmute'
        }],
        cancelText: $r('app.string.cancel'),
        controller: this.mutedMemberSheetController,
        onActionSelected: (item: ActionItem) => {
          if (item.value === 'unmute') {
            this.showUnmuteConfirmDialog(member);
          }
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.5)'
    });
    this.mutedMemberSheetController.open();
  }

  private closeDialog(): void {
    if (this.dialogController) {

      this.dialogController.close();
      if (this.onDialogClose) {
        this.onDialogClose();
      }
    } else if (this.onBack) {

      this.onBack();
    } else {

    }
  }

  private getMutedMembers(): GroupMember[] {
    return (this.groupState?.allMembers ?? []).filter((member: GroupMember) =>
    member.muteUntil > Date.now() / 1000
    ) ?? [];
  }

  private getAdminMembers(): GroupMember[] {
    return (this.groupState?.allMembers ?? []).filter((member: GroupMember) =>
    member.role === GroupMemberRole.ADMIN
    );
  }

  private canManageAdmins(): boolean {
    if (!this.groupState) {
      return false;
    }
    return GroupPermissionManager.canPerformAction(
      this.groupState.groupType,
      this.groupState.currentUserRole,
      GroupPermission.SET_GROUP_MEMBER_ROLE
    );
  }

  private navigateToSetAdminPicker(): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }

    const candidates: GroupMember[] = (this.groupState?.allMembers ?? []).filter((member: GroupMember): boolean => {
      if (member.userID === LoginStore.shared().state.loginUserInfo?.userID) {
        return false;
      }
      return member.role === GroupMemberRole.MEMBER;
    });

    if (candidates.length === 0) {
      Toast.info($r('app.string.chatsetting_no_members_to_set_admin'), this.getUIContext());
      return;
    }

    const pickerData: UserPickerData<GroupMember>[] = candidates.map((member: GroupMember): UserPickerData<GroupMember> =>
    this.convertMemberToUserPickerData(member)
    );

    this.showUserPickerDialog(
      pickerData,
      'setAdmin',
      $r('app.string.chatsetting_set_admin')
    );
  }

  private navigateToRevokeAdminPicker(): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }

    const admins: GroupMember[] = this.getAdminMembers();
    if (admins.length === 0) {
      return;
    }

    const pickerData: UserPickerData<GroupMember>[] = admins.map((member: GroupMember): UserPickerData<GroupMember> =>
    this.convertMemberToUserPickerData(member)
    );

    this.showUserPickerDialog(
      pickerData,
      'revokeAdmin',
      $r('app.string.chatsetting_remove_admin')
    );
  }

  private showRevokeAdminConfirmDialog(member: GroupMember): void {
    if (!this.canManageAdmins()) {
      return;
    }
    AlertDialog.show({
      immersiveMode: ImmersiveMode.EXTEND,
      title: $r('app.string.chatsetting_remove_admin'),
      message: member.nameCard || member.nickname || member.userID,
      primaryButton: {
        value: $r('app.string.chatsetting_confirm'),
        action: () => {
          this.applyMemberRoleChange([member], GroupMemberRole.MEMBER);
        }
      },
      secondaryButton: {
        value: $r('app.string.chatsetting_cancel'),
        action: () => {
        }
      }
    });
  }

  private async applyMemberRoleChange(members: GroupMember[], role: GroupMemberRole): Promise<void> {
    if (!this.groupStore || members.length === 0) {
      return;
    }
    try {
      const tasks: Promise<void>[] = members.map((member: GroupMember): Promise<void> =>
      this.groupStore!.setGroupMemberRole(member.userID, role)
      );
      await Promise.all(tasks);
      await this.loadGroupData();
    } catch (error) {
      const err = error as Error;
      const desc: string = err?.message ?? '';
      Toast.info($r('app.string.chatsetting_admin_operation_failed', desc), this.getUIContext());
      console.error('[GroupManagementPage] applyMemberRoleChange failed:', err);
    }
  }

  private handleMuteAllMembersChange(isOn: boolean): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }


    this.groupStore.setMuteAllMembers(isOn)
      .then(() => {
        console.log(`[GroupManagementPage] Mute all members ${isOn ? 'enabled' : 'disabled'} successfully`);
      })
      .catch((error: Error) => {
        const errorMessage = isOn ? $r('app.string.chatsetting_enable_mute_all_members_fail') :
        $r('app.string.chatsetting_disable_mute_all_members_fail');
        Toast.info(errorMessage, this.getUIContext());
        console.error(`[GroupManagementPage] Failed to ${isOn ? 'enable' : 'disable'} mute all members:`, error);
      });
  }

  public convertMemberToUserPickerData(member: GroupMember): UserPickerData<GroupMember> {
    return {
      key: member.userID,
      label: member.nameCard || member.nickname || member.userID,
      avatarUrl: member.avatarURL,
      extraData: member
    };
  }
  private navigateToMutedMemberList(): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }

    if (this.groupState?.groupType == GroupType.WORK) {
      Toast.info($r('app.string.chatsetting_work_group_mute_members_unsupported'), this.getUIContext());
      return;
    }
    try {
      console.log('[GroupManagementPage] Navigate to user picker for muted members');


      const nowSeconds = Date.now() / 1000;
      const mutedMemberIds: string[] = (this.groupState?.allMembers ?? [])
        .filter((member: GroupMember) => member.muteUntil > nowSeconds)
        .map((member: GroupMember): string => member.userID);


      const currentUserRole = this.groupState?.currentUserRole;
      console.log(`[GroupManagementPage] Current user role: ${currentUserRole}, total members: ${(this.groupState?.allMembers ??
        []).length}`);

      const filteredMembers: GroupMember[] = (this.groupState?.allMembers ?? []).filter((member: GroupMember): boolean => {

        if (member.userID === LoginStore.shared().state.loginUserInfo?.userID) {
          return false;
        }

        if (mutedMemberIds.includes(member.userID)) {
          return false;
        }

        if (currentUserRole === 300) { // GroupMemberRole.ADMIN
          return member.role === 200;
        }


        if (currentUserRole === 400) { // GroupMemberRole.OWNER
          return member.role === 300 || member.role === 200;
        }


        return false;
      });

      console.log(`[GroupManagementPage] Filtered ${filteredMembers.length} members available for muting`);

      const userPickerData: UserPickerData<GroupMember>[] = filteredMembers.map((member: GroupMember): UserPickerData<GroupMember> =>
      this.convertMemberToUserPickerData(member)
      );


      if (userPickerData.length === 0) {
        Toast.info($r('app.string.chatsetting_no_members_to_mute'), this.getUIContext());
        console.log('[GroupManagementPage] No members available to mute');
        return;
      }


      this.showUserPickerDialog(
        userPickerData,
        'muteMember',
        $r('app.string.chatsetting_select_members_to_mute')
      );

    } catch (error) {
      console.error('[GroupManagementPage] Error navigating to user picker:', error);
      Toast.info($r('app.string.chatsetting_open_member_picker_fail'), this.getUIContext());
    }
  }

  private handleSelectedMembersForMute(selectedMembers: GroupMember[]): void {
    if (!this.groupStore || selectedMembers.length === 0) {
      return;
    }

    console.log('[GroupManagementPage] Handle selected members for mute:', selectedMembers.map((m: GroupMember): string => m.nameCard || m.nickname || m.userID));


    AlertDialog.show({
      immersiveMode: ImmersiveMode.EXTEND,
      title: $r('app.string.chatsetting_mute_confirm'),
      message: $r('app.string.chatsetting_mute_confirm_message',selectedMembers.length.toString()),
      primaryButton: {
        value: $r('app.string.chatsetting_confirm'),
        action: () => {
          this.muteSelectedMembers(selectedMembers);
        }
      },
      secondaryButton: {
        value: $r('app.string.chatsetting_cancel'),
        action: () => {
          console.log('[GroupManagementPage] User cancelled mute operation');
        }
      }
    });
  }

  private async muteSelectedMembers(selectedMembers: GroupMember[]): Promise<void> {
    if (!this.groupStore) {
      return;
    }

    try {

      const muteTime = 24 * 60 * 60;
      const mutePromises: Promise<void>[] = selectedMembers.map((member: GroupMember): Promise<void> =>
      this.groupStore!.setGroupMemberMuteTime(member.userID, muteTime)
      );

      await Promise.all(mutePromises);

      console.log('[GroupManagementPage] Successfully muted selected users');

      await this.loadGroupData();

    } catch (error) {
      console.error('[GroupManagementPage] Failed to mute selected users:', error);
      Toast.info($r('app.string.chatsetting_mute_fail'), this.getUIContext());
    }
  }

  private getMuteTimeText(muteUntil: number): string | Resource {
    if (muteUntil <= 0) {
      return '';
    }

    const now = Date.now() / 1000;
    const remainingSeconds = muteUntil - now;

    if (remainingSeconds <= 0) {
      return $r('app.string.chatsetting_mute_time_text_unmuted');
    }

    const days = Math.floor(remainingSeconds / (24 * 60 * 60));
    const hours = Math.floor((remainingSeconds % (24 * 60 * 60)) / (60 * 60));
    const minutes = Math.floor((remainingSeconds % (60 * 60)) / 60);

    if (days > 0) {
      return $r('app.string.chatsetting_mute_time_text_remaining',days.toString(),hours.toString())
    } else if (hours > 0) {
      return $r('app.string.chatsetting_mute_time_text_remaining2',hours.toString(),minutes.toString())
    } else {
      return $r('app.string.chatsetting_mute_time_text_remaining3',minutes.toString())
    }
  }

  private showUnmuteConfirmDialog(member: GroupMember): void {
    AlertDialog.show({
      immersiveMode: ImmersiveMode.EXTEND,
      title: $r('app.string.chatsetting_unmute_confirm'),
      message: $r('app.string.chatsetting_unmute_confirm_message', member.nameCard || member.nickname || member.userID),
      primaryButton: {
        value: $r('app.string.chatsetting_confirm'),
        action: () => {
          this.unmuteMember(member);
        }
      },
      secondaryButton: {
        value: $r('app.string.chatsetting_cancel'),
        action: () => {
          console.log('[GroupManagementPage] User cancelled unmute operation');
        }
      }
    });
  }

  private async unmuteMember(member: GroupMember): Promise<void> {
    if (!this.groupStore) {
      return;
    }

    try {
      await this.groupStore.setGroupMemberMuteTime(member.userID, 0);

      console.log(`[GroupManagementPage] Successfully unmuted member: ${member.userID}`);
      await this.loadGroupData();

    } catch (error) {
      console.error('[GroupManagementPage] Failed to unmute member:', error);
      Toast.info($r('app.string.chatsetting_unmute_fail'), this.getUIContext());
    }
  }

  private async loadGroupData(): Promise<void> {
    if (!this.groupStore) {
      return;
    }

    try {
      await this.groupStore.fetchGroupInfo();
      await this.groupStore.fetchGroupMemberList(GroupMemberRole.MEMBER);
      console.log('[GroupManagementPage] Group info loaded successfully');
    } catch (error) {
      console.error('[GroupManagementPage] Failed to load group info:', error);
      Toast.info($r('app.string.chatsetting_load_group_info_fail'), this.getUIContext());
    } finally {
      this.isLoading = false;
    }
  }

  private showUserPickerDialog(dataSource: UserPickerData<GroupMember>[], action: string, title: string | Resource): void {
    const pageArgs: ManagementUserPickerArgs = {
      title: title,
      dataSource: dataSource,
      preSelectedUsers: action === 'muteMember' ? this.getMutedMemberIds() : [],
      confirmButtonText: action === 'muteMember' ? $r('app.string.chatsetting_mute') :
        $r('app.string.chatsetting_complete'),
      action: action,
      onConfirm: (selectedMembers: GroupMember[], actionType: string) => {
        this.handleUserPickerResult(selectedMembers, actionType);
      }
    };
    if (AtomicxNavigator.push(wrapBuilder(ManagementUserPickerPageBuilder), pageArgs)) {
      return;
    }
    try {
      if (this.userPickerDialogController) {
        this.userPickerDialogController.close();
        this.userPickerDialogController = undefined;
      }

      this.userPickerDialogController = new CustomDialogController({
        builder: UserPickerDialogInManagement({
          title: title,
          dataSource: dataSource,
          preSelectedUsers: action === 'muteMember' ? this.getMutedMemberIds() : [],
          maxSelectCount: -1,
          confirmButtonText: action === 'muteMember' ? $r('app.string.chatsetting_mute') :
          $r('app.string.chatsetting_complete'),
          action: action,
          onConfirm: (selectedMembers: GroupMember[], actionType: string) => {
            this.handleUserPickerResult(selectedMembers, actionType);
          }
        }),
        alignment: DialogAlignment.Default,
        customStyle: true,
        autoCancel: true,
        keyboardAvoidMode: KeyboardAvoidMode.NONE,
        levelMode: LevelMode.EMBEDDED,
        immersiveMode: ImmersiveMode.EXTEND,
        cancel: () => {
          this.userPickerDialogController = undefined;
        }
      });

      this.userPickerDialogController.open();
    } catch (error) {

    }
  }

  private handleUserPickerResult(selectedMembers: GroupMember[], action: string): void {
    console.log('[GroupManagementPage] handleUserPickerResult action :', action, 'selectedMembers.length:', selectedMembers.length);

    switch (action) {
      case 'muteMember':
        this.handleSelectedMembersForMute(selectedMembers);
        break;
      case 'setAdmin':
        this.applyMemberRoleChange(selectedMembers, GroupMemberRole.ADMIN);
        break;
      case 'revokeAdmin':
        this.applyMemberRoleChange(selectedMembers, GroupMemberRole.MEMBER);
        break;
      default:
        console.warn('[GroupManagementPage] unknown action:', action);
    }
  }

  private getMutedMemberIds(): string[] {
    if (!this.groupState) {
      return [];
    }

    const currentTime = Date.now() / 1000;
    return this.groupState.allMembers
      .filter((member: GroupMember) => member.muteUntil && member.muteUntil > currentTime)
      .map((member: GroupMember): string => member.userID);
  }
}
