import {
  ActionItem,
  ActionSheet,
  AlertDialog,
  AtomicxNavigator,
  Avatar,
  AvatarContentType,
  AvatarSize,
  BackButton,
  Switch,
  SwitchType,
  ThemeState,
  Toast,
  LanguageState,
  TUIEventBus,
  PublishParams
} from '../../basecomponent/Index';
import { ContactInfo, ContactState, ContactStore, ContactOnlineStatus } from '@tencentcloud/atomicxcore';
import { ConversationListStore } from '@tencentcloud/atomicxcore';
import { GroupJoinOption } from '@tencentcloud/atomicxcore';
import { GroupMember, GroupMemberRole } from '@tencentcloud/atomicxcore';
import { LoginStore } from '@tencentcloud/atomicxcore';
import { GroupType } from '@tencentcloud/atomicxcore';
import { GroupSettingState, GroupSettingStore } from '../viewmodel/GroupChatSettingViewModel';
import {
  muteConversationCompat,
  pinConversationCompat,
  clearConversationMessagesCompat,
  deleteConversationCompat,
  fetchConversationInfoCompat
} from '../viewmodel/GroupChatSettingViewModel';
import { GroupPermission, GroupPermissionManager } from '../manager/GroupPermissionManager';
import { ImmersiveMode, LevelMode, router } from '@kit.ArkUI';
import { AvatarSelector } from './AvatarSelector';
import { GroupNameEditDialog, GroupTextInputDialog, InviteGroupMethodDialog, JoinGroupMethodDialog } from '../dialog/GroupSettingDialogs';
import { GroupManagementView } from './GroupManagementView';
import { GroupMemberListPage } from './GroupMemberListPage';
import { UserPicker, UserPickerData } from '../../userpicker/Index';
import { CompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { C2CChatSetting } from './C2CChatSetting';
import { ContactDetailPage } from '../../contactlist/pages/dialog/ContactDetailPage';
import { UserInteractionHelper } from '../helper/UserInteractionHelper';
import { ChatBackgroundPickerDialog } from './ChatBackgroundPicker';

interface GroupMemberListRouteParams {
  groupID: string;
  groupName: string;
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onAddMember?: () => void;
}

interface GroupManagementRouteParams {
  groupID: string;
}

interface GroupAnnouncementRouteParams {
  groupID: string;
  onSave?: (announcement: string) => void;
}

type UserPickerDataType = ContactInfo | GroupMember;

function convertContactToUserPickerData(contact: ContactInfo): UserPickerData<ContactInfo> {
  return {
    key: contact.userID || '',
    label: contact.nickname || contact.userID || '',
    avatarUrl: contact.avatarURL || '',
    extraData: contact
  };
}

function convertGroupMemberToUserPickerData(member: GroupMember): UserPickerData<GroupMember> {
  return {
    key: member.userID || '',
    label: member.nameCard || member.nickname || member.userID || '',
    avatarUrl: member.avatarURL || '',
    tag: member.role === GroupMemberRole.ADMIN ? $r('app.string.chatsetting_admin') : undefined,
    extraData: member
  };
}

@CustomDialog
export struct GroupSettingDialog {
  controller: CustomDialogController;
  groupID: string = '';
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onGroupDelete?: () => void;

  build() {
    GroupChatSetting({
      groupID: this.groupID,
      onSendMessageClick: (newConversationID?: string, title?: string, avatarUrl?: string) => {
        if (this.onSendMessageClick) {
          this.onSendMessageClick(newConversationID, title, avatarUrl);
        }
      },
      onGroupDelete: () => {
        if (this.onGroupDelete) {
          this.onGroupDelete();
        }
      },
      dialogController: this.controller
    })
  }
}

interface LoadingProgress {
  groupInfo: boolean;
  conversationInfo: boolean;
  groupMembers: boolean;
  selfMemberInfo: boolean;
}

@CustomDialog
struct AvatarPickerDialog {
  controller: CustomDialogController;
  title: string | Resource = $r('app.string.chatsetting_select_avatar');
  urlList: string[] = [];
  onConfirm?: (selectedUrl: string, selectedIndex: number) => void;

  build() {
    AvatarSelector({
      title: this.title,
      urlList: this.urlList,
      onConfirm: this.onConfirm,
      onBack: () => {
        this.controller.close();
      }
    })
  }
}

@CustomDialog
struct GroupMemberListDialog {
  controller: CustomDialogController;
  groupID: string = '';
  groupName: string = '';
  onMemberSelect?: (member: GroupMember) => void;
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onAddMember?: () => void;

  build() {
    GroupMemberListPage({
      groupID: this.groupID,
      groupName: this.groupName,
      onMemberSelect: this.onMemberSelect,
      onSendMessageClick: this.onSendMessageClick,
      onAddMember: this.onAddMember,
      dialogController: this.controller
    })
  }
}

@CustomDialog
struct UserPickerDialog {
  controller: CustomDialogController;
  title: string | Resource = $r('app.string.chatsetting_select_user');
  dataSource: UserPickerData<UserPickerDataType>[] = [];
  preSelectedUsers: string[] = [];
  maxSelectCount: number = -1;
  confirmButtonText: string | Resource = $r('app.string.chatsetting_complete');
  action: string = '';
  onConfirm?: (selectedItems: UserPickerDataType[], action: string) => void;

  build() {
    UserPickerContent({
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

interface UserPickerPageArgs {
  title: string | Resource;
  dataSource: UserPickerData<UserPickerDataType>[];
  maxSelectCount: number;
  action: string;
  onConfirm: (selectedItems: UserPickerDataType[], action: string) => void;
}

@Builder
function UserPickerPageBuilder(args: Object) {
  UserPickerContent({
    title: (args as UserPickerPageArgs).title,
    dataSource: (args as UserPickerPageArgs).dataSource,
    maxSelectCount: (args as UserPickerPageArgs).maxSelectCount,
    action: (args as UserPickerPageArgs).action,
    onConfirm: (args as UserPickerPageArgs).onConfirm,
    titleTopMargin: 0,
    onClose: () => {
      AtomicxNavigator.pop();
    }
  })
}

@Component
struct UserPickerContent {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  title: string | Resource = $r('app.string.chatsetting_select_user');
  dataSource: UserPickerData<UserPickerDataType>[] = [];
  preSelectedUsers: string[] = [];
  maxSelectCount: number = -1;
  confirmButtonText: string | Resource = $r('app.string.chatsetting_complete');
  action: string = '';
  onConfirm?: (selectedItems: UserPickerDataType[], action: string) => void;
  onClose?: () => void;
  titleTopMargin: number = 24;

  build() {
    Column() {
      UserPicker({
        titleTopMargin: this.titleTopMargin,
        groupByLetter: this.action === 'addMember',
        confirmAsButton: true,
        showSearchBar: true,
        dataSource: this.dataSource,
        defaultSelectedItems: this.preSelectedUsers,
        lockedItems: [], // No locked items for now
        maxCount: this.maxSelectCount > 0 ? this.maxSelectCount : undefined,
        showNavigationBar: true,
        title: this.title,
        confirmButtonText: this.action === 'transferOwnership' ? $r('app.string.chatsetting_confirm') : this.confirmButtonText,
        onCancel: () => {
          this.onClose?.();
        },
        onSelectedChanged: (selectedItems: UserPickerData<UserPickerDataType>[]) => {
          if (this.onConfirm) {
            const selectedData: UserPickerDataType[] = selectedItems.map((item: UserPickerData<UserPickerDataType>): UserPickerDataType => item.extraData);
            this.onConfirm(selectedData, this.action);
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

@CustomDialog
struct GroupManagementDialog {
  controller: CustomDialogController;
  groupID: string = '';

  build() {
    GroupManagementView({
      groupID: this.groupID,
      onBack: () => {
        this.controller.close();
      }
    })
  }
}


@Component
export struct GroupChatSetting {
  private static readonly AVATAR_SIZE: number = 80;
  private static readonly CELL_HEIGHT: number = 56;
  private static readonly SECTION_MARGIN: number = 10;
  private static readonly HORIZONTAL_PADDING: number = 16;
  private static readonly MEMBER_AVATAR_SIZE: number = 40;
  private static readonly ACTION_BUTTON_SIZE: number = 56;
  private static readonly MEMBER_PREVIEW_COLUMNS: number = 5;
  private static readonly MEMBER_PREVIEW_MAX_ROWS: number = 2;
  private static readonly BORDER_RADIUS: number = 12;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State groupStore?: GroupSettingStore = undefined;
  @State groupState?: GroupSettingState = this.groupStore?.state;
  @State conversationStore?: ConversationListStore = ConversationListStore.create();
  @State conversationID: string = '';
  @State showMemberList: boolean = true;
  @State isLoading: boolean = true;
  @State loadingProgress: LoadingProgress = {
    groupInfo: false,
    conversationInfo: false,
    groupMembers: false,
    selfMemberInfo: false
  };
  @State showJoinGroupDialog: boolean = false;
  @State showInviteGroupDialog: boolean = false;
  @State joinMethodDisplayName: Resource = $r('app.string.chatsetting_join_method_need_approval');
  @State inviteMethodDisplayName: Resource = $r('app.string.chatsetting_invite_method_anyone_can_invite');
  groupID: string = '';
  dialogController?: CustomDialogController;
  navPathStack?: NavPathStack;
  onClose?: () => void;
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onGroupDelete?: () => void;
  private contactListStore: ContactStore = ContactStore.shared;
  @State private contactListState: ContactState = this.contactListStore.state as ContactState;
  private userInteractionHelper: UserInteractionHelper = new UserInteractionHelper();
  private loadingTimeoutId?: number;
  private joinGroupDialogController?: CustomDialogController;
  private inviteGroupDialogController?: CustomDialogController;
  private groupNameEditDialogController?: CustomDialogController;
  private groupNicknameEditDialogController?: CustomDialogController;
  private avatarPickerDialogController?: CustomDialogController;
  private groupAnnouncementDialogController?: CustomDialogController;
  private groupMemberListDialogController?: CustomDialogController;
  private userPickerDialogController?: CustomDialogController;
  private groupManagementDialogController?: CustomDialogController;
  private chatBackgroundDialogController?: CustomDialogController;
  private leaveGroupDialogController?: CustomDialogController;

  aboutToAppear(): void {
    console.info('[GroupSettingPage]aboutToAppear Param:', {
      groupID: this.groupID
    });

    if (this.groupID && this.groupID.length > 0) {
      this.conversationID = `group_${this.groupID}`;
      this.groupStore = GroupSettingStore.create(this.groupID);
      this.groupState = this.groupStore.state;
      this.loadGroupData();
    } else {
      this.isLoading = false;
    }
  }

  aboutToDisappear(): void {

    if (this.loadingTimeoutId) {
      clearTimeout(this.loadingTimeoutId);
      this.loadingTimeoutId = undefined;
    }

    // Clean up user interaction dialogs
    UserInteractionHelper.closeDialog();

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
            this.GroupHeaderSectionBuilder()
            if (this.showMemberList && this.hasPermission(GroupPermission.GET_GROUP_MEMBER_LIST)) {
              this.MemberPreviewSectionBuilder()
            }
            this.SettingsSectionBuilder()
            this.MyGroupNicknameSectionBuilder()
            this.NotificationSettingsSectionBuilder()
            this.ActionButtonsSectionBuilder()
          }
          .width('100%')
        }
        .layoutWeight(1)
        .backgroundColor(this.themeState.colors.bgColorDefault)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  StatusBarBuilder() {

    Blank().height(0)
  }

  @Builder
  LoadingStateBuilder() {
    Column({ space: 16 }) {

      LoadingProgress()
        .width(40)
        .height(40)
        .color('#0365F9')


      Text($r('app.string.chatsetting_loading_group_information'))
        .fontSize(16)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorSecondary)


      Column({ space: 8 }) {
        this.LoadingItemBuilder($r('app.string.chatsetting_group_info'),
          this.loadingProgress.groupInfo)
        this.LoadingItemBuilder($r('app.string.chatsetting_conversation_settings'),
          this.loadingProgress.conversationInfo)
        this.LoadingItemBuilder($r('app.string.chatsetting_group_members'),
          this.loadingProgress.groupMembers)
        this.LoadingItemBuilder($r('app.string.chatsetting_member_settings'),
          this.loadingProgress.selfMemberInfo)
      }
      .margin({ top: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor('#F2F2F7')
  }

  @Builder
  LoadingItemBuilder(label: Resource, isCompleted: boolean) {
    Row({ space: 8 }) {

      if (isCompleted) {
        Image($r('sys.symbol.checkmark_circle_fill'))
          .width(16)
          .height(16)
          .fillColor('#34C759')
      } else {
        LoadingProgress()
          .width(16)
          .height(16)
          .color('#0365F9')
      }


      Text(label)
        .fontSize(14)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(isCompleted ? '#34C759' : this.themeState.colors.textColorSecondary)
    }
    .width('100%')
    .justifyContent(FlexAlign.Start)
    .padding({ left: 40, right: 40 })
  }

  @Builder
  NavigationBarBuilder() {
    Stack() {
      Row() {
        BackButton({
          leadingInset: 12,
          buttonHeight: 44,
          onBack: () => {
            if (this.onClose) {
              this.onClose();
            } else if (this.dialogController) {
              this.dialogController.close();
            } else {
              console.warn('[GroupSettingPage] close handler not available');
            }
          }
        })
      }
      .width('100%')
      .height(44)
      .justifyContent(FlexAlign.Start)
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.chatsetting_group_info'))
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
  GroupHeaderSectionBuilder() {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: this.groupState?.avatarURL,
          name: this.getGroupInitials() || '',
        },
        avatarSize: 56 as AvatarSize,
      })
        .onClick(() => {
          if (this.hasPermission(GroupPermission.SET_GROUP_AVATAR)) {
            this.navigateToAvatarPicker();
          }
        })

      Column({ space: 6 }) {
        Row({ space: 6 }) {
          Text(this.groupState?.groupName || '')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeState.colors.textColorPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)

          if (this.hasPermission(GroupPermission.SET_GROUP_NAME)) {
            Image($rawfile('chatsetting/setting_edit_icon.svg'))
              .width(16)
              .height(16)
              .fillColor(this.themeState.colors.textColorTertiary)
              .flexShrink(0)
          }
        }
        .width('100%')
        .onClick(() => {
          if (this.hasPermission(GroupPermission.SET_GROUP_NAME)) {
            this.openGroupNameEditDialog();
          }
        })

        Text(`${getContext().resourceManager.getStringByNameSync('chatsetting_group_id_label')}${this.groupStore?.groupID || this.groupID}`)
          .fontSize(13)
          .fontColor(this.themeState.colors.textColorSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .margin({ left: 16 })
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 24, bottom: 28 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: GroupChatSetting.SECTION_MARGIN })
  }

  @Builder
  GroupInfoSectionBuilder() {
    Column() {

      Stack() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: this.groupState?.avatarURL,
            name: this.getGroupInitials() || '',
          },
          avatarSize: AvatarSize.XXL,
        })

        if (this.hasPermission(GroupPermission.SET_GROUP_AVATAR)) {
          Stack() {
            Circle()
              .width(24)
              .height(24)
              .fill('rgba(0, 0, 0, 0.6)')

            Image($rawfile('chatsetting/setting_edit_icon.svg'))
              .width(12)
              .height(12)
              .fillColor(this.themeState.colors.textColorLink)
          }
          .position({ x: GroupChatSetting.AVATAR_SIZE - 24, y: GroupChatSetting.AVATAR_SIZE - 24 })
        }
      }
      .onClick(() => {
        if (this.hasPermission(GroupPermission.SET_GROUP_AVATAR)) {
          this.navigateToAvatarPicker();
        }
      })
      .width(GroupChatSetting.AVATAR_SIZE)
      .height(GroupChatSetting.AVATAR_SIZE)
      .margin({ top: 24, bottom: 16 })


      Row() {
        Text((this.groupState?.groupName || ''))
          .fontSize(24)
          .fontWeight(600)
          .fontFamily('PingFang HK')
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
          .constraintSize({ maxWidth: '75%' })

        if (this.hasPermission(GroupPermission.SET_GROUP_NAME)) {
          Image($rawfile('chatsetting/setting_edit_icon.svg'))
            .width(15)
            .height(15)
            .margin({ left: 12 })
            .flexShrink(0)
            .fillColor(this.themeState.colors.textColorLink)
            .onClick(() => {
              this.openGroupNameEditDialog();
            })
        }
      }
      .width('100%')
      .padding({ left: 24, right: 24 })
      .justifyContent(FlexAlign.Center)
      .margin({ bottom: 16 })


      Text(`ID: ${this.groupStore?.groupID}`)
        .fontSize(15)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorSecondary)
        .margin({ bottom: 16 })

      Row({ space: 24 }) {
        this.QuickActionButtonBuilder($r('app.string.chatsetting_message'),
          $rawfile('chatsetting/setting_sendmessage_icon.svg'))
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceEvenly)
      .margin({ bottom: 24 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .borderRadius(GroupChatSetting.BORDER_RADIUS)
    .padding({
      left: GroupChatSetting.HORIZONTAL_PADDING,
      right: GroupChatSetting.HORIZONTAL_PADDING
    })
    .margin({
      top: GroupChatSetting.SECTION_MARGIN,
      bottom: GroupChatSetting.SECTION_MARGIN
    })
  }

  @Builder
  QuickActionButtonBuilder(label: string | Resource, icon: string | Resource) {
    Column({ space: 8 }) {

      Image(icon)
        .width(36)
        .height(36)
        .fillColor(this.themeState.colors.textColorLink)
        .borderRadius(12)


      Text(label)
        .fontSize(16)
        .fontWeight(400)
        .fontFamily('PingFang SC')
        .fontColor(this.themeState.colors.textColorPrimary)
        .textAlign(TextAlign.Center)
    }
    .width(92)
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .borderRadius(12)
    .padding({ top: 16, bottom: 16 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.handleQuickActionClick(label);
    })
  }

  @Builder
  NotificationSettingsSectionBuilder() {
    Column({ space: 0 }) {
      if (this.hasPermission(GroupPermission.SET_DO_NOT_DISTURB)) {
        this.MuteNotificationRowBuilder()
      }

      if (this.hasPermission(GroupPermission.PIN_GROUP)) {
        if (this.hasPermission(GroupPermission.SET_DO_NOT_DISTURB)) {
          this.DividerBuilder()
        }
        this.PinConversationRowBuilder()
      }

      if (this.hasPermission(GroupPermission.SET_BACKGROUND)) {
        this.DividerBuilder()
        this.ChatBackgroundRowBuilder()
      }
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({
      bottom: GroupChatSetting.SECTION_MARGIN
    })
  }

  @Builder
  MuteNotificationRowBuilder() {
    Row() {
      Text($r('app.string.chatsetting_mute_notifications'))
        .fontSize(17)
        .fontWeight(400)
                .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Switch({
        checked: this.groupState?.isNotDisturb ?? false,
        type: SwitchType.Basic,
        onCheckedChange: (isOn: boolean) => {
          if (this.conversationID && this.conversationStore) {
            muteConversationCompat(this.conversationStore, this.conversationID, isOn).then(() => {
              if (this.groupState) {
                this.groupState.isNotDisturb = isOn;
                this.groupState = this.groupStore?.state;
              }
            }).catch((error: Error) => {
            });
          }
        }
      })
    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
  }

  @Builder
  PinConversationRowBuilder() {
    Row() {
      Text($r('app.string.chatsetting_pin_conversation'))
        .fontSize(17)
        .fontWeight(400)
                .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Switch({
        checked: this.groupState?.isPinned ?? false,
        type: SwitchType.Basic,
        onCheckedChange: (isOn: boolean) => {
          if (this.conversationID && this.conversationStore) {
            pinConversationCompat(this.conversationStore, this.conversationID, isOn).then(() => {
              if (this.groupState) {
                this.groupState.isPinned = isOn;
                this.groupState = this.groupStore?.state;
              }
            }).catch((error: Error) => {

            });
          }
        }
      })
    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
  }

  @Builder
  GroupNoticeRowBuilder() {
    Row({ space: 12 }) {
      Text($r('app.string.chatsetting_group_announcement'))
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorPrimary)
        .flexShrink(0)

      Text(this.groupState?.notice || $r('app.string.chatsetting_group_announcement_empty'))
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.End)
        .layoutWeight(1)

      if (this.hasPermission(GroupPermission.SET_GROUP_NOTICE)) {
        this.EditIconBuilder()
      }
    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      if (this.hasPermission(GroupPermission.SET_GROUP_NOTICE)) {
        this.navigateToGroupAnnouncement();
      }
    })
  }

  @Builder
  ArrowBuilder() {
    Image($rawfile('search/right_arrow_icon.svg'))
      .width(8)
      .height(16)
      .fillColor(this.themeState.colors.textColorTertiary)
      .flexShrink(0)
  }

  @Builder
  EditIconBuilder() {
    Image($rawfile('chatsetting/setting_edit_icon.svg'))
      .width(16)
      .height(16)
      .fillColor(this.themeState.colors.textColorTertiary)
      .flexShrink(0)
  }

  @Builder
  SettingCellBuilder(title: ResourceStr, value: ResourceStr, showArrow: boolean, onTap: () => void) {
    Row() {
      Text(title)
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorPrimary)
        .flexShrink(0)

      Text(value)
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.End)
        .layoutWeight(1)
        .margin({ left: 12, right: showArrow ? 4 : 0 })

      if (showArrow) {
        this.ArrowBuilder()
      }
    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
    .onClick(onTap)
  }

  @Builder
  EditCellBuilder(title: ResourceStr, value: ResourceStr, showEditIcon: boolean, onTap: () => void) {
    Row() {
      Text(title)
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorPrimary)
        .flexShrink(0)

      Text(value)
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.End)
        .layoutWeight(1)
        .margin({ left: 12, right: showEditIcon ? 4 : 0 })

      if (showEditIcon) {
        this.EditIconBuilder()
      }
    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
    .onClick(onTap)
  }

  @Builder
  JoinInviteCellBuilder(title: ResourceStr, showArrow: boolean, isJoin: boolean, onTap: () => void) {
    Row() {
      Text(title)
        .fontSize(17)
        .fontColor(this.themeState.colors.textColorPrimary)
        .flexShrink(0)

      Text(isJoin ? this.joinMethodDisplayName : this.inviteMethodDisplayName)
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.End)
        .layoutWeight(1)
        .margin({ left: 12, right: showArrow ? 4 : 0 })

      if (showArrow) {
        this.ArrowBuilder()
      }
    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
    .onClick(onTap)
  }

  @Builder
  SettingsSectionBuilder() {
    Column({ space: 0 }) {
      this.GroupNoticeRowBuilder()
      this.DividerBuilder()
      if (this.hasPermission(GroupPermission.SET_GROUP_MANAGEMENT)) {
        this.GroupManagementRowBuilder()
        this.DividerBuilder()
      }
      this.GroupTypeRowBuilder()
      this.DividerBuilder()
      this.JoinMethodRowBuilder()
      this.DividerBuilder()
      this.InviteMethodRowBuilder()
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({
      bottom: GroupChatSetting.SECTION_MARGIN
    })
  }

  @Builder
  GroupManagementRowBuilder() {
    this.SettingCellBuilder($r('app.string.chatsetting_group_management'), '', true, () => {
      this.navigateToGroupManagement();
    })
  }

  @Builder
  GroupTypeRowBuilder() {
    this.SettingCellBuilder($r('app.string.chatsetting_group_type'), this.getGroupTypeDisplayName(), false, () => {})
  }

  @Builder
  JoinMethodRowBuilder() {
    this.JoinInviteCellBuilder($r('app.string.chatsetting_join_group_method'),
      this.hasPermission(GroupPermission.SET_JOIN_GROUP_APPROVAL_TYPE), true, () => {
    if (!this.hasPermission(GroupPermission.SET_JOIN_GROUP_APPROVAL_TYPE)) {
      return;
    }
    this.joinGroupDialogController = new CustomDialogController({
      builder: JoinGroupMethodDialog({
        currentOpt: this.groupState?.joinGroupApprovalType,
        onSelect: (opt: GroupJoinOption) => {
          if (this.groupState) {
            this.groupState.joinGroupApprovalType = opt;
            this.refreshJoinInviteDisplay();
          }
          this.groupStore?.setGroupJoinOption(opt).catch((error: Error) => {
            console.error('[GroupSettingPage] set join option failed:', error.message);
          });
        },
        onCancel: () => {
          // Dialog will close automatically
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)',
      autoCancel: true
    });
    this.joinGroupDialogController.open();
    })
  }

  @Builder
  InviteMethodRowBuilder() {
    this.JoinInviteCellBuilder($r('app.string.chatsetting_invite_method'),
      this.hasPermission(GroupPermission.SET_INVITE_TO_GROUP_APPROVAL_TYPE), false, () => {
    if (!this.hasPermission(GroupPermission.SET_INVITE_TO_GROUP_APPROVAL_TYPE)) {
      return;
    }
    this.inviteGroupDialogController = new CustomDialogController({
      builder: InviteGroupMethodDialog({
        currentOpt: this.groupState?.inviteToGroupApprovalType,
        onSelect: (opt: GroupJoinOption) => {
          console.log('Set invite method:', opt);
          if (this.groupState) {
            this.groupState.inviteToGroupApprovalType = opt;
            this.refreshJoinInviteDisplay();
          }
          this.groupStore?.setGroupInviteOption(opt).catch((error: Error) => {
            console.error('[GroupSettingPage] set invite option failed:', error.message);
          });
        },
        onCancel: () => {
          // Dialog will close automatically
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)',
      autoCancel: true
    });
    this.inviteGroupDialogController.open();
    })
  }

  @Builder
  DividerBuilder() {
    Divider()
      .height(0.5)
      .color(this.themeState.colors.strokeColorPrimary)
      .margin({ left: GroupChatSetting.HORIZONTAL_PADDING })
  }

  @Builder
  MyGroupNicknameSectionBuilder() {
    Column({ space: 0 }) {
      this.EditCellBuilder($r('app.string.chatsetting_mygroup_nickname'), this.getCurrentUserNickname(),
        this.hasPermission(GroupPermission.SET_GROUP_REMARK), () => {
          this.openGroupNicknameEditDialog();
        })
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({
      bottom: GroupChatSetting.SECTION_MARGIN
    })
  }

  @Builder
  ChatBackgroundRowBuilder() {
    this.SettingCellBuilder($r('app.string.chatsetting_chat_background'),
      this.groupState?.chatBackgroundImageUri ? $r('app.string.chatsetting_custom') : $r('app.string.chatsetting_default'),
      true, () => {
        this.openChatBackgroundPicker();
      })
  }

  private openChatBackgroundPicker(): void {
    if (!this.groupStore) {
      return;
    }
    this.chatBackgroundDialogController = new CustomDialogController({
      builder: ChatBackgroundPickerDialog({
        selectedImageUri: this.groupState?.chatBackgroundImageUri || null,
        onBackgroundSelected: (imageUri: string | null) => {
          this.groupStore?.setChatBackground(imageUri);
          this.groupState = this.groupStore?.state;
        }
      }),
      alignment: DialogAlignment.Center,
      customStyle: true,
      maskColor: Color.Transparent,
      autoCancel: false,
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND
    });
    this.chatBackgroundDialogController.open();
  }

  @Builder
  MemberPreviewSectionBuilder() {
    Column() {
      Row() {
        Text($r('app.string.chatsetting_group_members'))
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)

        Blank()

        Text(`${this.groupState?.memberCount ?? 0}`)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorSecondary)
          .margin({ right: 8 })

        this.ArrowBuilder()
      }
      .width('100%')
      .height(GroupChatSetting.CELL_HEIGHT)
      .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
      .onClick(() => {
        this.navigateToGroupMemberList();
      })

      Column({ space: 16 }) {
        Row() {
          ForEach(this.getFirstMemberPreviewRow(), (member: GroupMember) => {
            this.MemberPreviewItemBuilder(member)
          }, (member: GroupMember) => member.userID)

          if (this.shouldShowAddMemberActionInFirstRow()) {
            this.MemberActionItemBuilder('+', () => {
              this.navigateToAddMember();
            })
          }

          if (this.shouldShowRemoveMemberActionInFirstRow()) {
            this.MemberActionItemBuilder('−', () => {
              this.navigateToGroupMemberList();
            })
          }

          ForEach(this.getFirstMemberPreviewPlaceholderIndexes(), (index: number) => {
            Blank()
              .width(56)
          }, (index: number) => `${index}`)
        }
        .width('100%')
        .justifyContent(FlexAlign.Start)
        .alignItems(VerticalAlign.Top)

        if (this.hasSecondMemberPreviewRow()) {
          Row() {
            ForEach(this.getSecondMemberPreviewRow(), (member: GroupMember) => {
              this.MemberPreviewItemBuilder(member)
            }, (member: GroupMember) => member.userID)

            if (this.shouldShowAddMemberActionInSecondRow()) {
              this.MemberActionItemBuilder('+', () => {
                this.navigateToAddMember();
              })
            }

            if (this.shouldShowRemoveMemberActionInSecondRow()) {
              this.MemberActionItemBuilder('−', () => {
                this.navigateToGroupMemberList();
              })
            }

            ForEach(this.getSecondMemberPreviewPlaceholderIndexes(), (index: number) => {
              Blank()
                .width(56)
            }, (index: number) => `${index}`)
          }
          .width('100%')
          .justifyContent(FlexAlign.Start)
          .alignItems(VerticalAlign.Top)
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 16 })
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: GroupChatSetting.SECTION_MARGIN })
  }

  @Builder
  MemberPreviewItemBuilder(member: GroupMember) {
    Column({ space: 6 }) {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: member.avatarURL,
          name: (member.nameCard || member.nickname || member.userID).toString(),
        },
        avatarSize: 40 as AvatarSize,
      })

      Text((member.nameCard || member.nickname || member.userID).toString())
        .fontSize(11)
        .fontColor(this.themeState.colors.textColorSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .width(40)
    }
    .width(56)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      if (this.hasPermission(GroupPermission.GET_GROUP_MEMBER_INFO)) {
        this.showMemberOptions(member);
      }
    })
  }

  @Builder
  MemberActionItemBuilder(symbol: string, action: () => void) {
    Column({ space: 6 }) {
      Row() {
        Text(symbol)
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

      Row().height(14)
    }
    .width(56)
    .alignItems(HorizontalAlign.Center)
    .onClick(action)
  }

  @Builder
  MemberListSectionBuilder() {
    Column({ space: 0 }) {

      Row() {
        Text($r('app.string.chatsetting_members'))
          .fontSize(17)
          .fontWeight(600)
          .fontFamily('SF Pro Text')
          .fontColor(this.themeState.colors.textColorPrimary)

        Blank()

        Text($r('app.string.chatsetting_people_count',`${this.groupState?.memberCount ?? 0} `))
          .fontSize(17)
          .fontWeight(400)
          .fontFamily('SF Pro Text')
          .fontColor(this.themeState.colors.textColorPrimary)

        Image($rawfile('search/right_arrow_icon.svg'))
          .width(12)
          .height(24)
          .fillColor(this.themeState.colors.textColorSecondary)

      }
      .width('100%')
      .height(GroupChatSetting.CELL_HEIGHT)
      .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
      .onClick(() => {
        this.navigateToGroupMemberList();
      })

      this.DividerBuilder()


      if (this.hasPermission(GroupPermission.ADD_GROUP_MEMBER) && 
          this.groupState?.inviteToGroupApprovalType !== GroupJoinOption.FORBID) {
        this.AddMemberButtonBuilder()
        this.DividerBuilder()
      }


      ForEach(this.getDisplayMembers(), (member: GroupMember, index: number) => {
        this.MemberRowBuilder(member)
        if (index < this.getDisplayMembers().length - 1) {
          this.DividerBuilder()
        }
      })
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .borderRadius(GroupChatSetting.BORDER_RADIUS)
    .padding({
      left: GroupChatSetting.HORIZONTAL_PADDING,
      right: GroupChatSetting.HORIZONTAL_PADDING
    })
    .margin({
      bottom: GroupChatSetting.SECTION_MARGIN
    })
  }

  @Builder
  AddMemberButtonBuilder() {
    Row() {
      Stack() {
        Circle()
          .width(GroupChatSetting.MEMBER_AVATAR_SIZE)
          .height(GroupChatSetting.MEMBER_AVATAR_SIZE)
          .fill('rgba(3, 101, 249, 0.1)')

        Text('+')
          .fontSize(20)
          .fontColor(this.themeState.colors.textColorLink)
          .fontWeight(300)
      }
      .width(GroupChatSetting.MEMBER_AVATAR_SIZE)
      .height(GroupChatSetting.MEMBER_AVATAR_SIZE)

      Text($r('app.string.chatsetting_add_member'))
        .fontSize(16)
        .fontWeight(400)
        .fontFamily('PingFang SC')
        .fontColor(this.themeState.colors.textColorLink)
        .margin({ left: 12 })

      Blank()
    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
    .onClick(() => {
      this.navigateToAddMember();
    })
  }

  @Builder
  MemberRowBuilder(member: GroupMember) {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: member.avatarURL,
          name: (member.nameCard || member.nickname || member.userID).toString() || '',
        },
        avatarSize: AvatarSize.M,
      })
      Column({ space: 2 }) {
        Row() {
          Text((member.nameCard || member.nickname || member.userID).toString())
            .fontSize(17)
            .fontWeight(400)
            .fontFamily('SF Pro Text')
            .fontColor(this.themeState.colors.textColorPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })


          if (member.role === GroupMemberRole.OWNER) {
            Text($r('app.string.chatsetting_owner_role'))
              .fontSize(13)
              .fontWeight(500)
              .fontFamily('SF Pro Text')
              .fontColor('#FF9500')
              .margin({ left: 8 })
              .padding({
                left: 6,
                right: 6,
                top: 2,
                bottom: 2
              })
              .backgroundColor('rgba(255, 149, 0, 0.1)')
              .borderRadius(4)
          } else if (member.role === GroupMemberRole.ADMIN) {
            Text($r('app.string.chatsetting_admin_role'))
              .fontSize(13)
              .fontWeight(500)
              .fontFamily('SF Pro Text')
              .fontColor('#0365F9')
              .margin({ left: 8 })
              .padding({
                left: 6,
                right: 6,
                top: 2,
                bottom: 2
              })
              .backgroundColor('rgba(0, 122, 255, 0.1)')
              .borderRadius(4)
          }
        }

        if (member.userID !== (member.nameCard || member.nickname) && member.userID) {
          Text(`@${member.userID.toString()}`)
            .fontSize(15)
            .fontWeight(400)
            .fontFamily('SF Pro Text')
            .fontColor(this.themeState.colors.textColorSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)


      Image($rawfile('search/right_arrow_icon.svg'))
        .width(12)
        .height(24)
        .fillColor(this.themeState.colors.textColorSecondary)

    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .padding({ left: GroupChatSetting.HORIZONTAL_PADDING, right: GroupChatSetting.HORIZONTAL_PADDING })
    .onClick(() => {
      if (this.hasPermission(GroupPermission.GET_GROUP_MEMBER_INFO)) {
        console.log(`View member info: ${member.userID}`);
        this.showMemberOptions(member);
      }
    })
  }

  @Builder
  ActionButtonsSectionBuilder() {
    if (this.hasPermission(GroupPermission.CLEAR_HISTORY_MESSAGES) || this.hasPermission(GroupPermission.TRANSFER_OWNER)) {
      Column({ space: 0 }) {
        if (this.hasPermission(GroupPermission.TRANSFER_OWNER)) {
          this.SettingCellBuilder($r('app.string.chatsetting_transfer_ownership'), '', true, () => {
            this.navigateToTransferOwnership();
          })
        }

        if (this.hasPermission(GroupPermission.CLEAR_HISTORY_MESSAGES) &&
          this.hasPermission(GroupPermission.TRANSFER_OWNER)) {
          this.DividerBuilder()
        }

        if (this.hasPermission(GroupPermission.CLEAR_HISTORY_MESSAGES)) {
          this.SettingCellBuilder($r('app.string.chatsetting_clear_chat_history'), '', true, () => {
            this.showClearHistoryConfirmDialog();
          })
        }
      }
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .margin({
        bottom: GroupChatSetting.SECTION_MARGIN
      })
    }

    if (this.hasPermission(GroupPermission.DELETE_AND_QUIT) || this.hasPermission(GroupPermission.DISMISS_GROUP) ||
      this.hasPermission(GroupPermission.REPORT_GROUP)) {
      Column({ space: 0 }) {
        if (this.hasPermission(GroupPermission.DELETE_AND_QUIT)) {
          this.ActionButtonBuilder($r('app.string.chatsetting_leave_group'),
            this.themeState.colors.textColorError, () => {
              this.showLeaveGroupConfirmDialog();
            })

          if (this.hasPermission(GroupPermission.DISMISS_GROUP) ||
            this.hasPermission(GroupPermission.REPORT_GROUP)) {
            this.DividerBuilder()
          }
        }

        if (this.hasPermission(GroupPermission.DISMISS_GROUP)) {
          this.ActionButtonBuilder($r('app.string.chatsetting_dismiss_group'),
            this.themeState.colors.textColorError, () => {
              this.showDismissGroupConfirmDialog();
            })

          if (this.hasPermission(GroupPermission.REPORT_GROUP)) {
            this.DividerBuilder()
          }
        }

        if (this.hasPermission(GroupPermission.REPORT_GROUP)) {
          this.ActionButtonBuilder($r('app.string.chatsetting_report_group'),
            this.themeState.colors.textColorError, () => {
              Toast.info($r('app.string.chatsetting_report_group_toast'), this.getUIContext());
            })
        }
      }
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .margin({
        bottom: GroupChatSetting.SECTION_MARGIN
      })
    }
  }

  @Builder
  ActionButtonBuilder(title: string | Resource, textColor: string, action: () => void) {
    Row() {
      Text(title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(textColor)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height(GroupChatSetting.CELL_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .onClick(action)
  }

  private closeDialog(): void {
    if (this.onClose) {
      this.onClose();
    } else if (this.dialogController) {
      this.dialogController.close();
    }
  }

  private async loadGroupData(): Promise<void> {
    if (!this.groupStore) {
      return;
    }

    console.info('[GroupSettingPage] Starting to load group data...');

    try {

      const promises = [
        this.loadGroupInfo(),
        this.loadConversationInfo(),
        this.loadGroupMembers()
      ];

      await Promise.all(promises);
      await this.loadSelfMemberInfo();
      console.info('[GroupSettingPage] All data loaded successfully');
    } catch (error) {
      console.error('[GroupSettingPage] Error loading group data:', error);
    } finally {
      this.isLoading = false;

      if (this.loadingTimeoutId) {
        clearTimeout(this.loadingTimeoutId);
        this.loadingTimeoutId = undefined;
      }
    }


    this.loadingTimeoutId = setTimeout(() => {
      if (this.isLoading) {
        console.warn('[GroupSettingPage] Loading timeout, forcing completion');
        this.isLoading = false;
      }
    }, 10000);
  }

  private async loadGroupInfo(): Promise<void> {
    try {
      await this.groupStore?.fetchGroupInfo();
      this.refreshJoinInviteDisplay();
      this.loadingProgress.groupInfo = true;
      console.info('[GroupSettingPage] Group info loaded');
    } catch (error) {
      console.error('[GroupSettingPage] Failed to load group info:', error);
      this.loadingProgress.groupInfo = true;
    }
  }

  private async loadConversationInfo(): Promise<void> {
    try {
      if (this.conversationStore) {
        await fetchConversationInfoCompat(this.conversationStore, this.conversationID);
      }
      this.loadingProgress.conversationInfo = true;
      console.info('[GroupSettingPage] Conversation info loaded');
    } catch (error) {
      console.error('[GroupSettingPage] Failed to load conversation info:', error);
      this.loadingProgress.conversationInfo = true;
    }
  }

  private async loadGroupMembers(): Promise<void> {
    try {
      await this.groupStore?.fetchGroupMemberList(GroupMemberRole.MEMBER);
      this.loadingProgress.groupMembers = true;
      console.info('[GroupSettingPage] Group members loaded');
    } catch (error) {
      console.error('[GroupSettingPage] Failed to load group members:', error);
      this.loadingProgress.groupMembers = true;
    }
  }

  private async loadSelfMemberInfo(): Promise<void> {
    try {
      await this.groupStore?.fetchSelfMemberInfo();
      this.loadingProgress.selfMemberInfo = true;
      console.info('[GroupSettingPage] Self member info loaded');
    } catch (error) {
      console.error('[GroupSettingPage] Failed to load self member info:', error);
      this.loadingProgress.selfMemberInfo = true;
    }
  }

  private hasPermission(permission: GroupPermission): boolean {
    let userRole = this.groupState?.currentUserRole;
    if (!userRole) {
      userRole = GroupMemberRole.MEMBER;
    }

    const currentUserID = LoginStore.shared().state.loginUserInfo?.userID;
    const ownerID = this.groupState?.groupOwner?.userID;
    if (currentUserID && ownerID && currentUserID === ownerID) {
      userRole = GroupMemberRole.OWNER;
    }

    const groupType = this.convertStringToGroupType(this.groupState?.groupType);

    return GroupPermissionManager.hasPermission(
      groupType,
      userRole,
      permission
    );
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

  private showMemberOptions(member: GroupMember): void {
    console.log(`[GroupSettingPage] Show options for member: ${member.userID}`);
    
    if (!member.userID) {
      console.error(`[GroupSettingPage] Member userID is empty`);
      return;
    }

    // Use UserInteractionHelper to show user profile based on friendship
    this.userInteractionHelper.showUserProfileByFriendship(
      member.userID,
      this.getUIContext(),
      this.onSendMessageClick
    );
  }


  private getGroupInitials(): string {
    const groupName = this.groupState?.groupName || 'Group';
    const words = groupName.split(' ');
    if (words.length >= 2) {
      return (words[0].charAt(0) + words[1].charAt(0)).toUpperCase();
    }
    return groupName.charAt(0).toUpperCase();
  }

  private getMemberInitials(member: GroupMember): string {
    const name = member.nameCard || member.nickname || member.userID;
    const words = name.split(' ');
    if (words.length >= 2) {
      return (words[0].charAt(0) + words[1].charAt(0)).toUpperCase();
    }
    return name.charAt(0).toUpperCase();
  }

  private shouldShowAddMemberAction(): boolean {
    return this.hasPermission(GroupPermission.ADD_GROUP_MEMBER) &&
      this.groupState?.inviteToGroupApprovalType !== GroupJoinOption.FORBID;
  }

  private shouldShowRemoveMemberAction(): boolean {
    return this.hasPermission(GroupPermission.REMOVE_GROUP_MEMBER);
  }

  private getMemberPreviewCapacity(): number {
    const actionCount = (this.shouldShowAddMemberAction() ? 1 : 0) +
      (this.shouldShowRemoveMemberAction() ? 1 : 0);
    return GroupChatSetting.MEMBER_PREVIEW_COLUMNS * GroupChatSetting.MEMBER_PREVIEW_MAX_ROWS - actionCount;
  }

  private getFirstMemberPreviewRow(): GroupMember[] {
    return this.getDisplayMembers().slice(0, GroupChatSetting.MEMBER_PREVIEW_COLUMNS);
  }

  private getSecondMemberPreviewRow(): GroupMember[] {
    return this.getDisplayMembers().slice(GroupChatSetting.MEMBER_PREVIEW_COLUMNS);
  }

  private shouldShowAddMemberActionInFirstRow(): boolean {
    return this.shouldShowAddMemberAction() &&
      this.getFirstMemberPreviewRow().length < GroupChatSetting.MEMBER_PREVIEW_COLUMNS;
  }

  private shouldShowRemoveMemberActionInFirstRow(): boolean {
    const occupiedSlots = this.getFirstMemberPreviewRow().length +
      (this.shouldShowAddMemberActionInFirstRow() ? 1 : 0);
    return this.shouldShowRemoveMemberAction() && occupiedSlots < GroupChatSetting.MEMBER_PREVIEW_COLUMNS;
  }

  private shouldShowAddMemberActionInSecondRow(): boolean {
    return this.shouldShowAddMemberAction() && !this.shouldShowAddMemberActionInFirstRow();
  }

  private shouldShowRemoveMemberActionInSecondRow(): boolean {
    return this.shouldShowRemoveMemberAction() && !this.shouldShowRemoveMemberActionInFirstRow();
  }

  private hasSecondMemberPreviewRow(): boolean {
    return this.getSecondMemberPreviewRow().length > 0 ||
      this.shouldShowAddMemberActionInSecondRow() ||
      this.shouldShowRemoveMemberActionInSecondRow();
  }

  private getFirstMemberPreviewPlaceholderIndexes(): number[] {
    const occupiedSlots = this.getFirstMemberPreviewRow().length +
      (this.shouldShowAddMemberActionInFirstRow() ? 1 : 0) +
      (this.shouldShowRemoveMemberActionInFirstRow() ? 1 : 0);
    return this.getMemberPreviewPlaceholderIndexes(occupiedSlots);
  }

  private getSecondMemberPreviewPlaceholderIndexes(): number[] {
    const occupiedSlots = this.getSecondMemberPreviewRow().length +
      (this.shouldShowAddMemberActionInSecondRow() ? 1 : 0) +
      (this.shouldShowRemoveMemberActionInSecondRow() ? 1 : 0);
    return this.getMemberPreviewPlaceholderIndexes(occupiedSlots);
  }

  private getMemberPreviewPlaceholderIndexes(occupiedSlots: number): number[] {
    return Array.from<undefined, number>(
      { length: GroupChatSetting.MEMBER_PREVIEW_COLUMNS - occupiedSlots },
      (_: undefined, index: number): number => index
    );
  }

  private getDisplayMembers(): GroupMember[] {
    const allMembers: GroupMember[] = this.groupState?.allMembers ?? [];
    const currentUserID = LoginStore.shared().state.loginUserInfo?.userID;
    const currentUser = allMembers.find((member: GroupMember) => member.userID === currentUserID);
    const otherMembers = allMembers.filter((member: GroupMember) => member.userID !== currentUserID);
    const orderedMembers = currentUser ? [currentUser, ...otherMembers] : otherMembers;
    return orderedMembers.slice(0, this.getMemberPreviewCapacity());
  }

  private getCurrentUserNickname(): string {

    if (this.groupState?.selfNameCard && this.groupState.selfNameCard.length > 0) {
      return this.groupState.selfNameCard;
    }


    const allMembers: GroupMember[] = this.groupState?.allMembers ?? [];
    const currentUserID = LoginStore.shared().state.loginUserInfo?.userID;


    const currentUser = allMembers.find((member: GroupMember) => member.userID === currentUserID);

    if (currentUser?.nameCard && currentUser.nameCard.length > 0) {
      return currentUser.nameCard;
    }

    return getContext(this).resourceManager.getStringSync($r('app.string.chatsetting_not_set').id);
  }

  private getGroupTypeDisplayName(): Resource {
    const groupType = this.groupState?.groupType;
    if (!groupType) {
      return $r('app.string.chatsetting_group_type_work_group');
    }
    switch (groupType) {
      case GroupType.WORK:
        return $r('app.string.chatsetting_group_type_work');
      case GroupType.PUBLIC_GROUP:
        return $r('app.string.chatsetting_group_type_public_group');
      case GroupType.MEETING:
        return $r('app.string.chatsetting_group_type_meeting');
      case GroupType.AV_CHAT_ROOM:
        return $r('app.string.chatsetting_group_type_chat_room');
      case GroupType.COMMUNITY:
        return $r('app.string.chatsetting_group_type_community');
      default:
        return $r('app.string.chatsetting_group_type_work_group');
    }
  }

  private refreshJoinInviteDisplay(): void {
    this.joinMethodDisplayName = this.getJoinMethodDisplayName();
    this.inviteMethodDisplayName = this.getInviteMethodDisplayName();
  }

  private getJoinMethodDisplayName(): Resource {
    const joinOption = this.groupState?.joinGroupApprovalType;
    if (joinOption === undefined) {
      return $r('app.string.chatsetting_join_method_need_approval');
    }

    switch (joinOption) {
      case GroupJoinOption.AUTH:
        return $r('app.string.chatsetting_join_method_need_admin_approval');
      case GroupJoinOption.ANY:
        return $r('app.string.chatsetting_auto_approve');
      case GroupJoinOption.FORBID:
        return $r('app.string.chatsetting_forbid_add_group');
      default:
        return $r('app.string.chatsetting_join_method_need_approval');
    }
  }

  private getInviteMethodDisplayName(): Resource {
    switch (this.groupState?.inviteToGroupApprovalType) {
      case GroupJoinOption.AUTH:
        return $r('app.string.chatsetting_join_method_need_admin_approval');
      case GroupJoinOption.ANY:
        return $r('app.string.chatsetting_invite_method_anyone_can_invite');
      case GroupJoinOption.FORBID:
        return $r('app.string.chatsetting_forbid_invite');
      default:
        return $r('app.string.chatsetting_invite_method_anyone_can_invite');
    }
  }

  private navigateToGroupMemberList(): void {
    try {
      console.log('[GroupSettingPage] Show group member list dialog');
      this.showGroupMemberListDialog();
    } catch (error) {
      console.error('[GroupSettingPage] Error showing group member list dialog:', error);
      Toast.error($r('app.string.chatsetting_open_group_member_list_fail'), this.getUIContext());
    }
  }

  private navigateToGroupManagement(): void {
    try {
      console.log('[GroupSettingPage] Show group management dialog');
      this.showGroupManagementDialog();
    } catch (error) {
      console.error('[GroupSettingPage] Error showing group management dialog:', error);
      Toast.error($r('app.string.chatsetting_open_group_management_fail'), this.getUIContext());
    }
  }

  private navigateToGroupAnnouncement(): void {
    try {
      console.log('[GroupSettingPage] Show group announcement dialog');
      this.showGroupAnnouncementDialog();

    } catch (error) {
      console.error('[GroupSettingPage] Error navigating to group announcement:', error);
      Toast.error($r('app.string.chatsetting_open_group_announcement_fail'), this.getUIContext());
    }
  }

  private navigateToAvatarPicker(): void {
    try {
      console.log('[GroupSettingPage] Navigate to avatar picker for group:', this.groupStore?.groupID);


      const avatarUrlList: string[] =
        Array.from<undefined, string>({ length: 24 }, (_: undefined, index: number): string =>
        `https://im.sdk.qcloud.com/download/tuikit-resource/group-avatar/group_avatar_${index + 1}.png`
        );

      console.log('[GroupSettingPage] Avatar URL list:', avatarUrlList);


      if (!avatarUrlList || avatarUrlList.length === 0) {
        console.error('[GroupSettingPage] Avatar URL list is empty');
        Toast.info($r('app.string.chatsetting_no_avatar_available'), this.getUIContext());
        return;
      }

      console.log('[GroupSettingPage] Show avatar picker dialog');
      this.showAvatarPickerDialog(avatarUrlList);

    } catch (error) {
      console.error('[GroupSettingPage] Error navigating to avatar picker:', error);
      Toast.error($r('app.string.chatsetting_open_avatar_picker_fail'), this.getUIContext());
    }
  }

  private openGroupNameEditDialog(): void {
    this.groupNameEditDialogController = new CustomDialogController({
      builder: GroupNameEditDialog({
        currentName: this.groupState?.groupName || '',
        avatarUrl: this.groupState?.avatarURL || '',
        avatarName: this.groupState?.groupName || '',
        onSave: (newName: string) => {
          if (newName && newName.trim().length > 0) {
            this.groupStore?.updateGroupProfile(newName.trim())
              .then(() => {
                Toast.success($r('app.string.chatsetting_group_name_update_success'), this.getUIContext());

                this.groupStore?.fetchGroupInfo();
              })
              .catch((error: Error) => {
                console.error('[GroupSettingPage] Failed to update group name:', error);
                Toast.error($r('app.string.chatsetting_group_name_update_fail'), this.getUIContext());
              });
          }
        },
        onCancel: () => {
          // Dialog will close automatically
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)',
      autoCancel: true
    });

    this.groupNameEditDialogController.open();
  }

  private openGroupNicknameEditDialog(): void {
    if (!this.hasPermission(GroupPermission.SET_GROUP_REMARK)) {
      return;
    }
    this.groupNicknameEditDialogController = new CustomDialogController({
      builder: GroupTextInputDialog({
        title: $r('app.string.chatsetting_edit_my_group_nickname'),
        initialText: this.groupState?.selfNameCard ?? '',
        subtitle: $r('app.string.chatsetting_group_name_help_text'),
        placeholder: $r('app.string.chatsetting_input_group_nickname_placeholder'),
        onConfirm: (newNickname: string): void => {
          this.groupStore?.setSelfGroupNameCard(newNickname)
            .then(() => {
              Toast.success($r('app.string.chatsetting_group_nickname_update_success'), this.getUIContext());
            })
            .catch((error: Error) => {
              console.error('[GroupSettingPage] Failed to update group nickname:', error);
              Toast.error($r('app.string.chatsetting_group_nickname_update_fail'), this.getUIContext());
            });
        }
      }),
      alignment: DialogAlignment.Center,
      customStyle: true,
      maskColor: Color.Transparent,
      autoCancel: false,
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND
    });
    this.groupNicknameEditDialogController.open();
  }



  private async navigateToTransferOwnership(): Promise<void> {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }

    try {
      console.log('[GroupSettingPage] Navigate to transfer ownership page');


      const currentUserID = LoginStore.shared().state.loginUserInfo?.userID;
      const allMembers: GroupMember[] = this.groupState?.allMembers ?? [];


      const availableMembers: GroupMember[] = allMembers.filter((member: GroupMember) =>
      member.userID !== currentUserID
      );

      if (availableMembers.length === 0) {
        Toast.info($r('app.string.chatsetting_no_transferable_member'), this.getUIContext());
        return;
      }


      const memberUserPickerData: UserPickerData<GroupMember>[] = availableMembers.map((member: GroupMember): UserPickerData<GroupMember> =>
        convertGroupMemberToUserPickerData(member)
      );

      this.showUserPickerDialog(
        memberUserPickerData,
        'transferOwnership',
        $r('app.string.chatsetting_select_new_owner'),
        1
      );

    } catch (error) {
      console.error('[GroupSettingPage] Error navigating to transfer ownership:', error);
      Toast.error($r('app.string.chatsetting_open_member_picker_fail'), this.getUIContext());
    }
  }

  private async navigateToAddMember(): Promise<void> {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }

    try {
      console.log('[GroupSettingPage] Navigate to add member page');


      Toast.info($r('app.string.chatsetting_getting_friend_list'), this.getUIContext());


      const currentMemberIds: string[] = (this.groupState?.allMembers ?? []).map((member: GroupMember): string => member.userID);


      const friendList: UserPickerData<ContactInfo>[] = await this.getFriendList();


      const availableFriends: UserPickerData<ContactInfo>[] = friendList.filter((friend: UserPickerData<ContactInfo>) =>
      !currentMemberIds.includes(friend.key)
      );

      if (availableFriends.length === 0) {
        Toast.info($r('app.string.chatsetting_no_friends_to_add'), this.getUIContext());
        return;
      }


      this.showUserPickerDialog(
        availableFriends,
        'addMember',
        $r('app.string.chatsetting_select_friends_to_add')
      );

    } catch (error) {
      console.error('[GroupSettingPage] Error navigating to add member:', error);
      Toast.error($r('app.string.chatsetting_open_friend_picker_fail'), this.getUIContext());
    }
  }

  private async getFriendList(): Promise<UserPickerData<ContactInfo>[]> {
    try {

      await new Promise<void>((resolve: () => void, reject: (e: Error) => void) => {
        const completion = new CompletionHandlerAdapter(() => {
          resolve();
        }, (code: number, desc: string) => {
          reject(new Error(`loadFriends failed: code=${code}, desc=${desc}`));
        });
        this.contactListStore.loadFriends(completion);
      });

      Toast.closeDialog();


      const friendList: UserPickerData<ContactInfo>[] = [];
      const contacts: ContactInfo[] = this.contactListState.friendList;
      for (let i = 0; i < contacts.length; i++) {
        const contact = contacts[i];
        if (contact) {
          const userPickerData = convertContactToUserPickerData(contact);
          friendList.push(userPickerData);
        }
      }

      console.log(`[GroupSettingPage] getFriendList count: ${friendList.length}`);
      return friendList;

    } catch (error) {
      Toast.error($r('app.string.chatsetting_get_friend_list_fail'), this.getUIContext());
      return [];
    }
  }

  private handleSelectedContactsForAddMember(selectedContacts: ContactInfo[]): void {
    if (!this.groupStore || selectedContacts.length === 0) {
      return;
    }

    console.log('[GroupSettingPage] Handle selected contacts for adding to group:', selectedContacts.map((c: ContactInfo): string => c.nickname || c.userID));


    AlertDialog.show(
      $r('app.string.chatsetting_invite_friends_to_group'),
      $r('app.string.chatsetting_confirm_add_members_dialog_format', selectedContacts.length.toString()),
      $r('app.string.chatsetting_cancel'),
      $r('app.string.chatsetting_confirm'),
      undefined, // onDismiss
      () => {
        console.log('[GroupSettingPage] User cancelled add member operation');
      },
      () => {
        this.addSelectedContactsToGroup(selectedContacts);
      },
      this.getUIContext()
    );
  }

  private async addSelectedContactsToGroup(selectedContacts: ContactInfo[]): Promise<void> {
    if (!this.groupStore) {
      return;
    }

    Toast.info($r('app.string.chatsetting_inviting_friends_to_group'), this.getUIContext());

    try {

      const userIDs: string[] = selectedContacts.map((contact: ContactInfo): string => contact.userID);


      await this.groupStore.addGroupMember(userIDs);

      Toast.success($r('app.string.chatsetting_success_invite_friends_format', selectedContacts.length), this.getUIContext());
      console.log('[GroupSettingPage] Successfully added users to group');


      await this.loadGroupData();

    } catch (error) {
      console.error('[GroupSettingPage] Failed to add users to group:', error);
      Toast.error($r('app.string.chatsetting_invite_friends_to_group_fail'), this.getUIContext());
    }
  }

  private handleSelectedMemberForTransferOwnership(selectedMembers: GroupMember[]): void {
    if (!this.groupStore || selectedMembers.length === 0) {
      return;
    }

    const selectedMember = selectedMembers[0];
    console.log('[GroupSettingPage] Handle selected member for transfer ownership:', selectedMember.nameCard || selectedMember.nickname || selectedMember.userID);


    AlertDialog.show(
      $r('app.string.chatsetting_transfer_ownership_title'),
      $r('app.string.chatsetting_confirm_transfer_ownership_dialog_format', selectedMember.nameCard || selectedMember.nickname || selectedMember.userID),
      $r('app.string.chatsetting_cancel_transfer'),
      $r('app.string.chatsetting_confirm_transfer'),
      () => {
        //onDismiss
      },
      () => {
        console.log('[GroupSettingPage] User cancelled transfer ownership operation');
      },
      () => {
        this.transferOwnershipToMember(selectedMember);
      },
      this.getUIContext()

    );
  }

  private async transferOwnershipToMember(targetMember: GroupMember): Promise<void> {
    if (!this.groupStore) {
      return;
    }

    Toast.info($r('app.string.chatsetting_transferring_ownership'), this.getUIContext());

    try {

      await this.groupStore.changeGroupOwner(targetMember.userID);

      Toast.success($r('app.string.chatsetting_transfer_ownership_success_format', targetMember.nameCard || targetMember.nickname || targetMember.userID), this.getUIContext());
      console.log('[GroupSettingPage] Successfully transferred ownership to:', targetMember.userID);


      await this.loadGroupData();

    } catch (error) {
      console.error('[GroupSettingPage] Failed to transfer ownership:', error);
      Toast.error($r('app.string.chatsetting_transfer_ownership_failed'), this.getUIContext());
    }
  }

  private getMemberRoleDisplayName(role: GroupMemberRole): string | Resource {
    switch (role) {
      case GroupMemberRole.OWNER:
        return $r('app.string.chatsetting_owner_role');
      case GroupMemberRole.ADMIN:
        return $r('app.string.chatsetting_admin_role');
      case GroupMemberRole.MEMBER:
        return $r('app.string.chatsetting_regular_member_role');
      default:
        return $r('app.string.chatsetting_member_role');
    }
  }

  private handleAvatarSelected(selectedAvatar: string): void {
    console.log('[GroupSettingPage] Avatar selected:', selectedAvatar);

    if (!selectedAvatar || !this.groupStore) {
      console.error('[GroupSettingPage] Invalid avatar or group state');
      return;
    }

    try {

      Toast.info($r('app.string.chatsetting_updating_group_avatar'), this.getUIContext());


      this.groupStore.updateGroupProfile(undefined, undefined, selectedAvatar)
        .then(() => {
          Toast.success($r('app.string.chatsetting_group_avatar_update_successful'), this.getUIContext());
          console.log('[GroupSettingPage] Group avatar updated successfully');


          this.groupStore?.fetchGroupInfo();
        })
        .catch((error: Error) => {
          console.error('[GroupSettingPage] Failed to update group avatar:', error);
          Toast.error($r('app.string.chatsetting_group_avatar_update_failed'), this.getUIContext());
        });
    } catch (error) {
      console.error('[GroupSettingPage] Error handling avatar selection:', error);
      Toast.error($r('app.string.chatsetting_avatar_processing_failed'), this.getUIContext());
    }
  }

  private showDismissGroupConfirmDialog(): void {
    AlertDialog.show(
      undefined,
      $r('app.string.chatsetting_dismiss_group_confirm'),
      $r('app.string.chatsetting_cancel_dismiss'),
      $r('app.string.chatsetting_confirm_dismiss'),
      undefined,
      () => {
        console.log('[GroupSettingPage] User cancelled dismiss group');
      },
      () => {
        console.log('[GroupSettingPage] User confirmed dismiss group');
        this.performDismissGroup();
      },
      this.getUIContext(),
      true
    );
  }

  private performDismissGroup(): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }


    Toast.info($r('app.string.chatsetting_dismissing_group_progress'), this.getUIContext());

    this.groupStore.dismissGroup()
      .then(() => {
        Toast.success($r('app.string.chatsetting_dismiss_group_successful'), this.getUIContext());
        console.log('[GroupSettingPage] Group dismissed successfully');

        // Delete conversation after dismissing group
        if (this.conversationStore) {
          return deleteConversationCompat(this.conversationStore, this.conversationID);
        }
        return Promise.resolve();
      })
      .then(() => {
        console.log('[GroupSettingPage] Conversation deleted after group dismiss');
        
        // Trigger onGroupDelete callback
        if (this.onGroupDelete) {
          this.onGroupDelete();
        }
        
        // Close dialog
        this.closeDialog();
      })
      .catch((error: Error) => {
        console.error('[GroupSettingPage] Failed to dismiss group or delete conversation:', error);
        Toast.error($r('app.string.chatsetting_dismiss_group_failed'), this.getUIContext());
      });
  }

  private showClearHistoryConfirmDialog(): void {
    AlertDialog.show(
      undefined,
      $r('app.string.chatsetting_clear_group_history_confirm'),
      $r('app.string.chatsetting_cancel_clear'),
      $r('app.string.chatsetting_confirm_clear'),
      undefined, // onDismiss
      () => {

        console.log('[GroupSettingPage] User cancelled clear history');
      },
      () => {

        console.log('[GroupSettingPage] User confirmed clear history');
        this.performClearHistory();
      },
      this.getUIContext(),
      true
    );
  }

  private performClearHistory(): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }


    Toast.info($r('app.string.chatsetting_clearing_chat_history'), this.getUIContext());

    if (this.conversationStore) {
      clearConversationMessagesCompat(this.conversationStore, this.conversationID).then(() => {
        Toast.success($r('app.string.chatsetting_clear_chat_history_successful'), this.getUIContext());
        console.log('[GroupSettingPage] Chat history cleared successfully');
        const data: Record<string, Object> = {
          'conversationID': this.conversationID as Object,
        };
        TUIEventBus.getInstance().publish('chat.messageList.chatHistoryCleared', null, new PublishParams(false, data));
      }).catch((error: Error) => {
        console.error('[GroupSettingPage] Failed to clear history:', error);
        Toast.error($r('app.string.chatsetting_clear_chat_history_failed'), this.getUIContext());
      });
    }
  }

  private showLeaveGroupConfirmDialog(): void {
    const options: ActionItem[] = [
      {
        text: $r('app.string.chatsetting_confirm_leave'),
        value: 'leave'
      }
    ];
    this.leaveGroupDialogController = new CustomDialogController({
      builder: ActionSheet({
        title: $r('app.string.chatsetting_leave_group_sheet_message'),
        options: options,
        showCancel: true,
        cancelText: $r('app.string.chatsetting_cancel_leave'),
        controller: this.leaveGroupDialogController,
        onActionSelected: () => {
          this.performLeaveGroup();
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.5)',
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND
    });
    this.leaveGroupDialogController.open();
  }

  private performLeaveGroup(): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }


    Toast.info($r('app.string.chatsetting_leaving_group_progress'), this.getUIContext());

    this.groupStore.quitGroup()
      .then(() => {
        Toast.success($r('app.string.chatsetting_leave_group_successful'), this.getUIContext());
        console.log('[GroupSettingPage] Left group successfully');

        // Delete conversation after leaving group
        if (this.conversationStore) {
          return deleteConversationCompat(this.conversationStore, this.conversationID);
        }
        return Promise.resolve();
      })
      .then(() => {
        console.log('[GroupSettingPage] Conversation deleted after leaving group');
        
        // Trigger onGroupDelete callback
        if (this.onGroupDelete) {
          this.onGroupDelete();
        }
        
        // Close dialog
        this.closeDialog();
      })
      .catch((error: Error) => {
        console.error('[GroupSettingPage] Failed to leave group or delete conversation:', error);
        Toast.error($r('app.string.chatsetting_leave_group_failed'), this.getUIContext());
      });
  }

  private handleQuickActionClick(label: string | Resource): void {
    if (!this.groupStore) {
      Toast.info($r('app.string.chatsetting_group_info_unavailable'), this.getUIContext());
      return;
    }

    this.handleSendMessageClick();
  }

  private handleSendMessageClick(): void {

    if (this.onSendMessageClick) {
      const contactTitle = this.groupState?.groupName  || '';
      const contactAvatarUrl = this.groupState?.avatarURL || '';
      this.onSendMessageClick(this.conversationID, contactTitle, contactAvatarUrl);
    }

    this.closeDialog();
  }

  private showAvatarPickerDialog(urlList: string[]): void {
    try {
      if (this.avatarPickerDialogController) {
        this.avatarPickerDialogController.close();
        this.avatarPickerDialogController = undefined;
      }

      this.avatarPickerDialogController = new CustomDialogController({
        builder: AvatarPickerDialog({
          title: $r('app.string.chatsetting_select_avatar'),
          urlList: urlList,
          onConfirm: (selectedUrl: string, selectedIndex: number) => {
            this.handleAvatarSelected(selectedUrl);
          }
        }),
        alignment: DialogAlignment.Bottom,
        customStyle: true,
        maskColor: 'rgba(0, 0, 0, 0.6)',
        autoCancel: true,
        immersiveMode: ImmersiveMode.EXTEND,
        cancel: () => {
          this.avatarPickerDialogController = undefined;
        }
      });

      this.avatarPickerDialogController.open();
    } catch (error) {

    }
  }

  private showGroupAnnouncementDialog(): void {
    if (!this.hasPermission(GroupPermission.SET_GROUP_NOTICE)) {
      return;
    }
    if (this.navPathStack && this.groupStore?.groupID) {
      const params: GroupAnnouncementRouteParams = {
        groupID: this.groupStore.groupID,
        onSave: () => {
          this.loadGroupData();
        }
      };
      this.navPathStack.pushPathByName('groupAnnouncement', params, true);
      return;
    }
    this.groupAnnouncementDialogController = new CustomDialogController({
      builder: GroupTextInputDialog({
        title: $r('app.string.chatsetting_group_announcement'),
        initialText: this.groupState?.notice ?? '',
        placeholder: $r('app.string.chatsetting_input_announcement_placeholder'),
        multiline: true,
        maxLength: 300,
        onConfirm: (announcement: string): void => {
          if (announcement === (this.groupState?.notice ?? '')) {
            return;
          }
          this.groupStore?.updateGroupProfile(undefined, announcement)
            .then(() => {
              Toast.success($r('app.string.chatsetting_group_announcement_save_success'), this.getUIContext());
            })
            .catch((error: Error) => {
              console.error('[GroupSettingPage] Failed to update group announcement:', error);
              Toast.error($r('app.string.chatsetting_group_announcement_save_fail'), this.getUIContext());
            });
        }
      }),
      alignment: DialogAlignment.Center,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)',
      autoCancel: true,
      cancel: () => {
        this.groupAnnouncementDialogController = undefined;
      }
    });
    this.groupAnnouncementDialogController.open();
  }

  private showGroupMemberListDialog(): void {
    try {
      if (!this.groupStore?.groupID) {
        return;
      }

      if (this.navPathStack) {
        const params: GroupMemberListRouteParams = {
          groupID: this.groupStore.groupID,
          groupName: getContext(this).resourceManager.getStringSync($r('app.string.chatsetting_group_members_title').id),
          onSendMessageClick: this.onSendMessageClick,
          onAddMember: () => {
            this.navigateToAddMember();
          }
        };
        this.navPathStack.pushPathByName('groupMemberList', params, true);
        return;
      }

      if (this.groupMemberListDialogController) {
        this.groupMemberListDialogController.close();
        this.groupMemberListDialogController = undefined;
      }

      if (!this.groupStore?.groupID) {

        return;
      }

      this.groupMemberListDialogController = new CustomDialogController({
        builder: GroupMemberListDialog({
          groupID: this.groupStore?.groupID || '',
          groupName: getContext(this).resourceManager.getStringSync($r('app.string.chatsetting_group_members_title').id),
          onMemberSelect: (member: GroupMember) => {
            console.log('[GroupSettingPage] Select member:', member.userID);
          },
          onSendMessageClick: this.onSendMessageClick,
          onAddMember: () => {
            this.navigateToAddMember();
          }
        }),
        alignment: DialogAlignment.Default,
        customStyle: true,
        autoCancel: true,
        keyboardAvoidMode: KeyboardAvoidMode.NONE,
        levelMode: LevelMode.EMBEDDED,
        immersiveMode: ImmersiveMode.EXTEND,
        cancel: () => {
          this.groupMemberListDialogController = undefined;
          this.loadGroupData();
        }
      });

      this.groupMemberListDialogController.open();
    } catch (error) {

    }
  }

  private showUserPickerDialog(dataSource: UserPickerData<UserPickerDataType>[], action: string, title?: string | Resource, maxSelectCount?: number): void {
    const pageArgs: UserPickerPageArgs = {
      title: title || $r('app.string.chatsetting_select_user'),
      dataSource: dataSource,
      maxSelectCount: maxSelectCount ?? -1,
      action: action,
      onConfirm: (selectedItems: UserPickerDataType[], actionType: string) => {
        this.handleSelectedUsersResult(selectedItems, actionType);
      }
    };
    if (AtomicxNavigator.push(wrapBuilder(UserPickerPageBuilder), pageArgs)) {
      return;
    }
    try {
      if (this.userPickerDialogController) {
        this.userPickerDialogController.close();
        this.userPickerDialogController = undefined;
      }

      this.userPickerDialogController = new CustomDialogController({
        builder: UserPickerDialog({
          title: title || $r('app.string.chatsetting_select_user'),
          dataSource: dataSource,
          preSelectedUsers: [],
          maxSelectCount: maxSelectCount ?? -1,
          confirmButtonText: $r('app.string.chatsetting_complete'),
          action: action,
          onConfirm: (selectedItems: UserPickerDataType[], actionType: string) => {
            this.handleSelectedUsersResult(selectedItems, actionType);
          }
        }),
        alignment: DialogAlignment.Default,
        levelMode: LevelMode.EMBEDDED,
        immersiveMode: ImmersiveMode.EXTEND,
        customStyle: true,
        autoCancel: true,
        cancel: () => {
          this.userPickerDialogController = undefined;
        }
      });

      this.userPickerDialogController.open();
    } catch (error) {

    }
  }

  private handleSelectedUsersResult(selectedItems: UserPickerDataType[], action: string): void {
    console.log('[GroupSettingPage] handleSelectedUsersResult action:', action, 'selectedItems.length:', selectedItems.length);

    switch (action) {
      case 'addMember':
        // selectedItems are ContactInfo objects
        this.handleSelectedContactsForAddMember(selectedItems as ContactInfo[]);
        break;
      case 'transferOwnership':
        // selectedItems are GroupMember objects
        this.handleSelectedMemberForTransferOwnership(selectedItems as GroupMember[]);
        break;
      default:
        console.warn('[GroupSettingPage]unkown action:', action);
    }
  }

  private showGroupManagementDialog(): void {
    try {
      if (!this.groupStore?.groupID) {
        return;
      }

      if (this.navPathStack) {
        const params: GroupManagementRouteParams = {
          groupID: this.groupStore.groupID
        };
        this.navPathStack.pushPathByName('groupManagement', params, true);
        return;
      }

      if (this.groupManagementDialogController) {
        this.groupManagementDialogController.close();
        this.groupManagementDialogController = undefined;
      }

      if (!this.groupStore?.groupID) {

        return;
      }

      this.groupManagementDialogController = new CustomDialogController({
        builder: GroupManagementDialog({
          groupID: this.groupStore?.groupID || ''
        }),
        alignment: DialogAlignment.Default,
        customStyle: true,
        autoCancel: true,
        levelMode: LevelMode.EMBEDDED,
        immersiveMode: ImmersiveMode.EXTEND,
        cancel: () => {
          this.groupManagementDialogController = undefined;
        }
      });

      this.groupManagementDialogController.open();
    } catch (error) {

    }
  }
}