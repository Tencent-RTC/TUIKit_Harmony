import { ImmersiveMode } from '@kit.ArkUI';
import { Avatar, AvatarContentType, AvatarSize, BackButton, TextUtils, ThemeState, Toast, LanguageState } from '../../basecomponent/Index';
import { LoginStore } from '@tencentcloud/atomicxcore';
import { GroupType } from '@tencentcloud/atomicxcore';
import { GroupSettingState, GroupSettingStore } from '../viewmodel/GroupChatSettingViewModel';
import { GroupPermission, GroupPermissionManager } from '../manager/GroupPermissionManager';

@Component
export struct GroupAnnouncementView {
  private static readonly HORIZONTAL_PADDING: number = 16;
  private static readonly VERTICAL_PADDING: number = 12;
  private static readonly BORDER_RADIUS: number = 12;
  private static readonly MIN_HEIGHT: number = 120;
  private static readonly MAX_LENGTH: number = 300;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State groupStore?: GroupSettingStore = undefined;
  @State groupState?: GroupSettingState = this.groupStore?.state;
  @State isEditing: boolean = false;
  @State announcement: string = '';
  @State originalAnnouncement: string = '';
  @State isLoading: boolean = false;
  @State isInitializing: boolean = true;
  groupID: string = '';
  onBack?: () => void;
  onSave?: (announcement: string) => void;
  dialogController?: CustomDialogController;
  onDialogClose?: () => void;

  private statusBarOverlayId: number = -1;

  aboutToAppear(): void {
    this.statusBarOverlayId = this.themeState.pushStatusBarOverlay(
      () => this.themeState.colors.bgColorOperate, () => this.themeState.colors.bgColorOperate);
    if (this.groupID) {
      this.groupStore = GroupSettingStore.create(this.groupID);
      // Bind first-level observable state to avoid deep observation
      this.groupState = this.groupStore.state;
      this.initAnnouncementContent();
    }
  }

  aboutToDisappear(): void {
    if (this.statusBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.statusBarOverlayId);
      this.statusBarOverlayId = -1;
    }
    this.groupStore = undefined;
    this.groupState = undefined;
  }

  build() {
    Column() {
      this.NavigationBarBuilder()

      if (this.isInitializing) {

        this.LoadingStateBuilder()
      } else {
        Scroll() {
          Column() {
            this.AnnouncementContentBuilder()
          }
          .width('100%')
        }
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .backgroundColor(this.themeState.colors.bgColorOperate)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  LoadingStateBuilder() {
    Column({ space: 16 }) {

      LoadingProgress()
        .width(40)
        .height(40)
        .color(this.themeState.colors.textColorLink)


      Text($r('app.string.chatsetting_group_announcement_loading'))
        .fontSize(16)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorSecondary)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  @Builder
  NavigationBarBuilder() {
    Stack() {
      Row() {
        if (this.isEditing) {
          Text($r('app.string.chatsetting_cancel_button'))
            .fontSize(17)
            .fontColor(this.themeState.colors.textColorPrimary)
            .padding({ left: 16 })
            .height(44)
            .onClick(() => {
              this.handleBackClick();
            })
        } else {
          BackButton({
            leadingInset: 12,
            buttonHeight: 44,
            onBack: () => {
              this.handleBackClick();
            }
          })
        }

        Blank()

        if (this.hasEditPermission()) {
          if (this.isEditing) {
            Text($r('app.string.chatsetting_complete'))
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.themeState.colors.textColorButton)
              .textAlign(TextAlign.Center)
              .width(54)
              .height(32)
              .borderRadius(4)
              .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
              .opacity(this.canSave() ? 1 : 0.5)
              .margin({ right: 16 })
              .onClick(() => {
                if (this.canSave()) {
                  this.saveAnnouncement();
                }
              })
          } else {
            Text($r('app.string.chatsetting_edit'))
              .fontSize(17)
              .fontColor(this.themeState.colors.textColorLink)
              .padding({ right: 16 })
              .height(44)
              .onClick(() => {
                this.enterEditMode();
              })
          }
        }
      }
      .width('100%')
      .height(44)
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.chatsetting_group_announcement_title'))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
    }
    .width('100%')
    .height(44)
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  private formatNow(): string {
    const now = new Date();
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    return `${now.getMonth() + 1}月${now.getDate()}日 ${pad(now.getHours())}:${pad(now.getMinutes())}`;
  }

  @Builder
  AnnouncementContentBuilder() {
    Column() {
      if (this.isEditing) {
        Row() {
          Avatar({
            content: {
              type: AvatarContentType.Image,
              url: LoginStore.shared().state.loginUserInfo?.avatarURL ?? '',
              name: TextUtils.getAvatarLetter(LoginStore.shared().state.loginUserInfo?.nickname ??
              LoginStore.shared().state.loginUserInfo?.userID ?? '') || ''
            },
            avatarSize: AvatarSize.M
          })

          Column() {
            Text(LoginStore.shared().state.loginUserInfo?.nickname ?? LoginStore.shared().state.loginUserInfo?.userID ?? '')
              .fontSize(15)
              .fontColor(this.themeState.colors.textColorPrimary)
              .maxLines(1)
            Text(this.formatNow())
              .fontSize(12)
              .fontColor(this.themeState.colors.textColorTertiary)
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .margin({ left: 12 })
        }
        .width('100%')
        .height(57)
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, right: 16 })
        .margin({ top: 16 })

        Divider()
          .strokeWidth(0.5)
          .color(this.themeState.colors.strokeColorPrimary)
          .margin({ left: 16, right: 16 })

        TextArea({ text: this.announcement, placeholder: $r('app.string.chatsetting_input_announcement_placeholder') })
          .fontSize(17)
          .lineHeight(28)
          .fontColor(this.themeState.colors.textColorPrimary)
          .placeholderColor(this.themeState.colors.textColorTertiary)
          .caretColor(this.themeState.colors.buttonColorPrimaryDefault)
          .backgroundColor(Color.Transparent)
          .border({ width: 0 })
          .padding({ left: 16, right: 16, top: 16, bottom: 16 })
          .width('100%')
          .height(400)
          .onChange((value: string) => {
            this.announcement = value;
          })
          .maxLength(GroupAnnouncementView.MAX_LENGTH)
      } else {
        if (this.announcement && this.announcement.length > 0) {
          Text(this.announcement)
            .fontSize(17)
            .lineHeight(28)
            .fontColor(this.themeState.colors.textColorPrimary)
            .width('100%')
            .padding({ left: 16, right: 16, top: 16, bottom: 16 })
        } else {
          Column({ space: 12 }) {
            Text($r('app.string.chatsetting_group_announcement_empty'))
              .fontSize(16)
              .fontColor(this.themeState.colors.textColorSecondary)

            if (this.hasEditPermission()) {
              Text($r('app.string.chatsetting_group_announcement_add_tip'))
                .fontSize(14)
                .fontColor(this.themeState.colors.textColorTertiary)
            }
          }
          .width('100%')
          .padding({ top: 40, bottom: 40 })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
      }
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  onBackPress(): boolean {
    this.handleBackClick();
    return true;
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
      console.warn('[GroupAnnouncementPage] click back');
    }
  }

  private async initAnnouncementContent(): Promise<void> {
    if (!this.groupStore) {
      return;
    }

    try {

      await this.groupStore.fetchGroupInfo();


      this.announcement = this.groupState?.notice || '';
      this.originalAnnouncement = this.announcement;
    } catch (error) {
      const e = error as Error;
      console.error('[GroupAnnouncementPage] Failed to load group info:', e?.message);
      this.announcement = '';
      this.originalAnnouncement = '';
    } finally {
      this.isInitializing = false;
    }
  }

  private hasEditPermission(): boolean {
    if (!this.groupStore) {
      return false;
    }

    const userRole = this.groupState?.currentUserRole;
    if (!userRole) {
      return false;
    }


    const groupType = this.convertStringToGroupType(this.groupState?.groupType);

    return GroupPermissionManager.hasPermission(
      groupType,
      userRole,
      GroupPermission.SET_GROUP_NOTICE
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

  private canSave(): boolean {
    return this.announcement.length <= GroupAnnouncementView.MAX_LENGTH &&
      this.announcement !== this.originalAnnouncement;
  }

  private enterEditMode(): void {
    this.isEditing = true;
  }

  private handleBackClick(): void {
    if (this.isEditing && this.announcement !== this.originalAnnouncement) {

      AlertDialog.show({
        immersiveMode: ImmersiveMode.EXTEND,
        title: $r('app.string.chatsetting_leave_confirm'),
        message: $r('app.string.chatsetting_unsaved_changes_leave'),
        primaryButton: {
          value: $r('app.string.chatsetting_save'),
          action: () => {
            this.saveAnnouncement();
          }
        },
        secondaryButton: {
          value: $r('app.string.chatsetting_dont_save'),
          action: () => {
            this.closeDialog();
          }
        }
      });
    } else {
      this.closeDialog();
    }
  }

  private saveAnnouncement(): void {
    if (!this.groupStore || this.isLoading) {
      return;
    }

    if (this.announcement.length > GroupAnnouncementView.MAX_LENGTH) {
      Toast.info(`max length${GroupAnnouncementView.MAX_LENGTH}`, this.getUIContext());
      return;
    }

    this.isLoading = true;

    this.groupStore.updateGroupProfile(undefined, this.announcement)
      .then(() => {
        Toast.success($r('app.string.chatsetting_group_announcement_save_success'), this.getUIContext());
        this.originalAnnouncement = this.announcement;
        this.isEditing = false;
        this.isLoading = false;


        this.groupStore?.fetchGroupInfo();


        if (this.onSave) {
          this.onSave(this.announcement);
        }
      })
      .catch((error: Error) => {
        console.error('[GroupAnnouncementPage] Failed to update group announcement:', error);
        Toast.info($r('app.string.chatsetting_group_announcement_save_fail'), this.getUIContext());
        this.isLoading = false;
      });
  }
}
