import {
  AlertDialog,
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
  TUIEventBus,
  PublishParams
} from '../../basecomponent/Index';
import { ConversationInfo, ConversationListStore, ConversationListState } from '@tencentcloud/atomicxcore';
import { C2CSettingState, C2CSettingStore } from '../viewmodel/C2CChatSettingViewModel';
import {
  muteConversationCompat,
  pinConversationCompat,
  clearConversationMessagesCompat,
  deleteConversationCompat,
  fetchConversationInfoCompat
} from '../viewmodel/C2CChatSettingViewModel';
import { GroupNameEditDialog } from '../dialog/GroupSettingDialogs';
import { AtomicCallEventPublisher } from '../../common/AtomicCallEventPublisher';
import { ChatBackgroundPickerDialog } from './ChatBackgroundPicker';
import { ImmersiveMode, LevelMode } from '@kit.ArkUI';

@CustomDialog
export struct C2CSettingDialog {
  controller: CustomDialogController;
  userID: string = '';
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onContactDelete?: () => void;
  onVoiceCallClick?: () => void;
  onVideoCallClick?: () => void;

  build() {
    C2CChatSetting({
      userID: this.userID,
      onSendMessageClick: (newConversationID?: string, title?: string, avatarUrl?: string) => {
        if (this.onSendMessageClick) {
          this.onSendMessageClick(newConversationID, title, avatarUrl);
        }
      },
      onContactDelete: () => {
        if (this.onContactDelete) {
          this.onContactDelete();
        }
      },
      onVoiceCallClick: () => {
        if (this.onVoiceCallClick) {
          this.onVoiceCallClick();
        }
      },
      onVideoCallClick: () => {
        if (this.onVideoCallClick) {
          this.onVideoCallClick();
        }
      },
      dialogController: this.controller
    })
  }
}

@Component
export struct C2CChatSetting {
  private static readonly CELL_HEIGHT: number = 56;
  private static readonly SECTION_MARGIN: number = 10;
  private static readonly HORIZONTAL_PADDING: number = 16;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State c2cStore?: C2CSettingStore = undefined;
  @State c2cState?: C2CSettingState = undefined;
  @State conversationStore?: ConversationListStore = ConversationListStore.create();
  @State conversationState?: ConversationListState = this.conversationStore?.state;
  @State conversationID: string = '';
  @State isLoading: boolean = true;
  userID: string = '';
  dialogController?: CustomDialogController;
  onClose?: () => void;
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onContactDelete?: () => void;
  /**
   * Voice call entry callback. If the host app provides one, it takes
   * precedence and the built-in `AtomicCallEventPublisher.publishStartCall`
   * will NOT be invoked. If unset, tapping the voice call action publishes a
   * default start-call event to the current userID (aligned with Android
   * `C2CChatSettingView`).
   */
  onVoiceCallClick?: () => void;
  /** Video call entry callback; see `onVoiceCallClick`. */
  onVideoCallClick?: () => void;
  private chatBackgroundDialogController?: CustomDialogController;
  private remarkEditDialogController?: CustomDialogController = new CustomDialogController({
    builder: GroupNameEditDialog({
      title: $r('app.string.chatsetting_set_remark'),
      currentName: this.c2cState?.remark || '',
      placeholder: $r('app.string.chatsetting_input_remark_name'),
      helpText: $r('app.string.chatsetting_remark_help_text'),
      maxLength: 30,
      onSave: (newRemark: string) => {
        this.handleRemarkSave(newRemark);
      }
    }),
    alignment: DialogAlignment.Center,
    customStyle: true,
    maskColor: Color.Transparent,
    autoCancel: false,
    levelMode: LevelMode.EMBEDDED,
    immersiveMode: ImmersiveMode.EXTEND
  });

  aboutToAppear(): void {
    console.info('[C2CChatSettingPage] parm:', {
      userID: this.userID
    });
    if (this.userID && this.userID.length > 0) {
      this.conversationID = `c2c_${this.userID}`;
      this.initializeWithUserID();
    } else {
      this.isLoading = false;
    }
  }

  aboutToDisappear(): void {
    if (this.remarkEditDialogController) {
      this.remarkEditDialogController = undefined;
    }
    this.c2cStore = undefined;
  }

  build() {
    Column() {
      this.NavigationBarBuilder()

      if (this.isLoading) {

        this.LoadingStateBuilder()
      } else {

        Scroll() {
          Column({ space: 0 }) {
            this.UserInfoSectionBuilder()
            this.RemarkSectionBuilder()
            this.NotificationSettingsSectionBuilder()
            this.ChatBackgroundSectionBuilder()
            this.BlacklistSectionBuilder()
            this.ActionButtonsSectionBuilder()
          }
          .width('100%')
        }
        .layoutWeight(1)
        .backgroundColor(this.themeState.colors.bgColorTopBar)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  LoadingStateBuilder() {
    Column({ space: 16 }) {

      LoadingProgress()
        .width(40)
        .height(40)
        .color(this.themeState.colors.textColorLink)


      Text($r('app.string.chatsetting_loading_contact_information'))
        .fontSize(16)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorSecondary)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.themeState.colors.bgColorTopBar)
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
              console.warn('[C2CChatSettingPage] close handler not available');
            }
          }
        })
      }
      .width('100%')
      .height(44)
      .justifyContent(FlexAlign.Start)
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.chatsetting_contact_info_title'))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .align(Alignment.Center)
    }
    .width('100%')
    .height(44)
    .backgroundColor(this.themeState.colors.bgColorTopBar)
  }

  @Builder
  UserInfoSectionBuilder() {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: this.c2cState?.avatarURL,
          name: this.getUserInitials() || '',
        },
        avatarSize: AvatarSize.L,
      })

      Column({ space: 4 }) {
        Text(this.c2cState?.nickname || this.c2cStore?.userID || '')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeState.colors.textColorPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(`ID: ${this.c2cStore?.userID || ''}`)
          .fontSize(13)
          .fontColor(this.themeState.colors.textColorSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.c2cState?.signature) {
          Text(this.c2cState.signature)
            .fontSize(13)
            .fontColor(this.themeState.colors.textColorSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .margin({ left: 16 })
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({
      left: C2CChatSetting.HORIZONTAL_PADDING,
      right: C2CChatSetting.HORIZONTAL_PADDING,
      top: 12,
      bottom: 12
    })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: C2CChatSetting.SECTION_MARGIN })
  }

  @Builder
  RemarkSectionBuilder() {
    Column({ space: 0 }) {
      this.RemarkRowBuilder()
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: C2CChatSetting.SECTION_MARGIN })
  }

  @Builder
  NotificationSettingsSectionBuilder() {
    Column({ space: 0 }) {
      this.DoNotDisturbRowBuilder()
      this.DividerBuilder()
      this.TopChatRowBuilder()
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: C2CChatSetting.SECTION_MARGIN })
  }

  @Builder
  ChatBackgroundSectionBuilder() {
    Column({ space: 0 }) {
      this.ChatBackgroundRowBuilder()
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: C2CChatSetting.SECTION_MARGIN })
  }

  @Builder
  BlacklistSectionBuilder() {
    Column({ space: 0 }) {
      this.BlacklistRowBuilder()
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: C2CChatSetting.SECTION_MARGIN })
  }

  @Builder
  RemarkRowBuilder() {
    Row() {
      Text($r('app.string.chatsetting_set_remark_title'))
        .fontSize(17)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Row({ space: 8 }) {
        Text(this.c2cState?.remark || $r('app.string.chatsetting_not_set'))
          .fontSize(17)
          .fontWeight(400)
          .fontFamily('SF Pro Text')
          .fontColor(this.themeState.colors.textColorSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Image($rawfile('search/right_arrow_icon.svg'))
          .width(12)
          .height(24)
          .fillColor(this.themeState.colors.textColorSecondary)
      }
    }
    .width('100%')
    .height(C2CChatSetting.CELL_HEIGHT)
    .padding({ left: C2CChatSetting.HORIZONTAL_PADDING, right: C2CChatSetting.HORIZONTAL_PADDING })
    .onClick(() => {
      this.showRemarkEditDialog();
    })
  }

  @Builder
  DoNotDisturbRowBuilder() {
    Row() {
      Text($r('app.string.chatsetting_mute_notifications'))
        .fontSize(17)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Switch({
        checked: this.c2cState?.isNotDisturb || false,
        onCheckedChange: (isOn: boolean) => {
          if (this.conversationID && this.conversationStore) {
            muteConversationCompat(this.conversationStore, this.conversationID, isOn).then(() => {
              if (this.c2cState) {
                this.c2cState.isNotDisturb = isOn;
                this.c2cState = this.c2cStore?.state;
              }
            }).catch((error: Error) => {
              console.error('setChatMuted failed:', error);
            });
          }
        },
        type: SwitchType.Basic
      })
    }
    .width('100%')
    .height(C2CChatSetting.CELL_HEIGHT)
    .padding({ left: C2CChatSetting.HORIZONTAL_PADDING, right: C2CChatSetting.HORIZONTAL_PADDING })
  }

  @Builder
  TopChatRowBuilder() {
    Row() {
      Text($r('app.string.pin_conversation'))
        .fontSize(17)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Switch({
        checked: this.c2cState?.isPinned || false,
        type: SwitchType.Basic,
        onCheckedChange: (isOn: boolean) => {
          if (this.conversationID && this.conversationStore) {
            pinConversationCompat(this.conversationStore, this.conversationID, isOn).then(() => {
              if (this.c2cState) {
                this.c2cState.isPinned = isOn;
                this.c2cState = this.c2cStore?.state;
              }
            }).catch((error: Error) => {
              console.error('setChatMuted failed:', error);
            });
          }
        }
      })
    }
    .width('100%')
    .height(C2CChatSetting.CELL_HEIGHT)
    .padding({ left: C2CChatSetting.HORIZONTAL_PADDING, right: C2CChatSetting.HORIZONTAL_PADDING })
  }

  @Builder
  ChatBackgroundRowBuilder() {
    Row() {
      Text($r('app.string.chatsetting_chat_background'))
        .fontSize(17)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Row({ space: 8 }) {
        Text(this.c2cState?.chatBackgroundImageUri
          ? $r('app.string.chatsetting_custom')
          : $r('app.string.chatsetting_default'))
          .fontSize(17)
          .fontWeight(400)
          .fontFamily('SF Pro Text')
          .fontColor(this.themeState.colors.textColorSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Image($rawfile('search/right_arrow_icon.svg'))
          .width(12)
          .height(24)
          .fillColor(this.themeState.colors.textColorSecondary)
      }
    }
    .width('100%')
    .height(C2CChatSetting.CELL_HEIGHT)
    .padding({ left: C2CChatSetting.HORIZONTAL_PADDING, right: C2CChatSetting.HORIZONTAL_PADDING })
    .onClick(() => {
      this.openChatBackgroundPicker();
    })
  }

  private openChatBackgroundPicker(): void {
    if (!this.c2cStore) {
      return;
    }
    this.chatBackgroundDialogController = new CustomDialogController({
      builder: ChatBackgroundPickerDialog({
        selectedImageUri: this.c2cState?.chatBackgroundImageUri || null,
        onBackgroundSelected: (imageUri: string | null) => {
          this.c2cStore?.setChatBackground(imageUri);
          this.c2cState = this.c2cStore?.state;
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
  BlacklistRowBuilder() {
    Row() {
      Text($r('app.string.chatsetting_blacklist'))
        .fontSize(17)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(this.themeState.colors.textColorPrimary)

      Blank()

      Switch({
        checked: this.c2cState?.isInBlacklist || false,
        type: SwitchType.Basic,
        onCheckedChange: (isOn: boolean) => {
          if (isOn) {
            this.c2cStore?.addToBlacklist()
              .then(() => {
                this.c2cState = this.c2cStore?.state;
                Toast.success($r('app.string.chatsetting_added_to_blacklist'), this.getUIContext());
              })
              .catch((error: Error) => {
                Toast.error($r('app.string.chatsetting_add_blacklist_fail'), this.getUIContext());
                console.error('Add to blacklist failed:', error);
              });
          } else {
            this.c2cStore?.removeFromBlacklist()
              .then(() => {
                this.c2cState = this.c2cStore?.state;
                Toast.success($r('app.string.chatsetting_removed_from_blacklist'), this.getUIContext());
              })
              .catch((error: Error) => {
                Toast.error($r('app.string.chatsetting_remove_blacklist_fail'), this.getUIContext());
                console.error('Remove from blacklist failed:', error);
              });
          }
        }
      })
    }
    .width('100%')
    .height(C2CChatSetting.CELL_HEIGHT)
    .padding({ left: C2CChatSetting.HORIZONTAL_PADDING, right: C2CChatSetting.HORIZONTAL_PADDING })
  }

  @Builder
  DividerBuilder() {
    Divider()
      .height(0.5)
      .color(this.themeState.colors.strokeColorSecondary)
  }

  @Builder
  ActionButtonsSectionBuilder() {
    Column({ space: 0 }) {
      this.ActionButtonBuilder($r('app.string.chatsetting_message'),
        this.themeState.colors.textColorLink, () => {
          this.handleSendMessageClick();
        })
      this.DividerBuilder()

      this.ActionButtonBuilder($r('app.string.menu_voice_call'),
        this.themeState.colors.textColorLink, () => {
          this.handleVoiceCallClick();
        })
      this.DividerBuilder()

      this.ActionButtonBuilder($r('app.string.menu_video_call'),
        this.themeState.colors.textColorLink, () => {
          this.handleVideoCallClick();
        })
      this.DividerBuilder()

      this.ActionButtonBuilder($r('app.string.chatsetting_clear_chat_history_title'),
        this.themeState.colors.textColorError, () => {
          this.showClearHistoryConfirmDialog();
        })

      this.DividerBuilder()


      this.ActionButtonBuilder($r('app.string.chatsetting_delete_friend'),
        this.themeState.colors.textColorError, () => {
          this.c2cStore?.deleteFriend().then(() => {
            Toast.success($r('app.string.chatsetting_delete_friend_success'), this.getUIContext());

            // Delete conversation after deleting friend
            if (this.conversationID.length > 0 && this.conversationStore) {
              return deleteConversationCompat(this.conversationStore, this.conversationID);
            }
            return Promise.resolve();
          }).then(() => {
            console.log('[C2CChatSetting] Conversation deleted after friend deletion');
            
            // Trigger onContactDelete callback first
            if (this.onContactDelete) {
              console.log('[C2CChatSetting] Calling onContactDelete callback');
              this.onContactDelete();
            }

            // Then close the setting page
            if (this.onClose) {
              this.onClose();
            } else if (this.dialogController) {
              this.dialogController.close();
            }
          }).catch((error: Error) => {
            Toast.error($r('app.string.chatsetting_delete_friend_fail'), this.getUIContext());
            console.error('Delete friend or conversation failed:', error);
          });
        })
      this.DividerBuilder()

      this.ActionButtonBuilder($r('app.string.chatsetting_report_group'),
        this.themeState.colors.textColorError, () => {
          Toast.info($r('app.string.chatsetting_report_contact_toast'), this.getUIContext());
        })
    }
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: C2CChatSetting.SECTION_MARGIN })
  }

  @Builder
  ActionButtonBuilder(title: string | Resource, textColor: string, action: () => void) {
    Row() {
      Text(title)
        .fontSize(17)
        .fontWeight(400)
        .fontFamily('SF Pro Text')
        .fontColor(textColor)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height(C2CChatSetting.CELL_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .onClick(action)
  }

  private showRemarkEditDialog(): void {

    this.remarkEditDialogController = new CustomDialogController({
      builder: GroupNameEditDialog({
        title: $r('app.string.chatsetting_set_remark'),
        currentName: this.c2cState?.remark || '',
        placeholder: $r('app.string.chatsetting_input_remark_name'),
        helpText: $r('app.string.chatsetting_remark_help_text'),
        maxLength: 30,
        onSave: (newRemark: string) => {
          this.handleRemarkSave(newRemark);
        }
      }),
      alignment: DialogAlignment.Center,
      customStyle: true,
      maskColor: Color.Transparent,
      autoCancel: false,
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND
    });

    this.remarkEditDialogController.open();
  }

  private handleRemarkSave(newRemark: string): void {
    if (!this.c2cStore) {
      Toast.error($r('app.string.chatsetting_user_status_error'), this.getUIContext());
      return;
    }


    this.c2cStore.setUserRemark(newRemark)
      .then(() => {
        Toast.success($r('app.string.chatsetting_remark_set_success'), this.getUIContext());
      })
      .catch((error: Error) => {
        Toast.error($r('app.string.chatsetting_remark_set_fail',""), this.getUIContext());
      });
  }

  private showClearHistoryConfirmDialog(): void {
    AlertDialog.show(
      undefined,
      $r('app.string.chatsetting_clear_contact_history_confirm'),
      $r('app.string.chatsetting_cancel_clear'),
      $r('app.string.chatsetting_confirm_clear'),
      undefined,
      () => {
      },
      () => {
        this.performClearHistory();
      },
      this.getUIContext(),
      true
    );
  }

  private performClearHistory(): void {
    if (this.conversationID && this.conversationStore) {
      clearConversationMessagesCompat(this.conversationStore, this.conversationID).then(() => {
        Toast.success($r('app.string.chatsetting_clear_chat_success'), this.getUIContext());
        const data: Record<string, Object> = {
          'conversationID': this.conversationID as Object,
        };
        TUIEventBus.getInstance().publish('chat.messageList.chatHistoryCleared', null, new PublishParams(false, data));
      }).catch((error: Error) => {
        Toast.error($r('app.string.chatsetting_clear_chat_fail'), this.getUIContext());
        console.error('Clear history failed:', error);
      });
    }
  }

  private handleSendMessageClick(): void {
    if (this.onSendMessageClick) {
      const contactTitle: string = this.c2cState?.remark || this.c2cState?.nickname || this.c2cStore?.userID || 'Contact';
      const contactAvatarUrl: string = this.c2cState?.avatarURL || '';
      this.onSendMessageClick(this.conversationID, contactTitle, contactAvatarUrl);
      if (!this.onClose && this.dialogController) {
        this.dialogController.close();
      }
      return;
    }
    if (this.onClose) {
      this.onClose();
    } else if (this.dialogController) {
      this.dialogController.close();
    }
  }

  /**
   * Voice call entry handler used by future voice call action UI in this
   * page. Aligned with Android `C2CChatSettingView.createVoiceCallButton`:
   * host callback takes precedence, otherwise the default publisher is
   * invoked (which is a no-op when TUICallKit is not integrated).
   */
  private handleVoiceCallClick(): void {
    if (this.onVoiceCallClick) {
      this.onVoiceCallClick();
      return;
    }
    if (this.userID.length > 0) {
      AtomicCallEventPublisher.publishStartCall(
        [this.userID],
        AtomicCallEventPublisher.MEDIA_TYPE_AUDIO
      );
    }
  }

  /** Video call counterpart of `handleVoiceCallClick`. */
  private handleVideoCallClick(): void {
    if (this.onVideoCallClick) {
      this.onVideoCallClick();
      return;
    }
    if (this.userID.length > 0) {
      AtomicCallEventPublisher.publishStartCall(
        [this.userID],
        AtomicCallEventPublisher.MEDIA_TYPE_VIDEO
      );
    }
  }

  private initializeWithUserID(): void {
    console.info('[C2CChatSettingPage] userID:', this.userID);

    if (this.userID) {
      try {
        this.c2cStore = C2CSettingStore.create(this.userID);
        this.c2cState = this.c2cStore.state;
        this.c2cStore?.fetchUserInfo()
          .then(() => {
            // User info fetched
          });
        this.c2cStore.checkBlacklistStatus()
          .then(() => {
            // Blacklist status checked
          });

        if (this.conversationID) {
          let conversation = new ConversationInfo();
          conversation.conversationID = this.conversationID;
          if (this.conversationStore) {
            fetchConversationInfoCompat(this.conversationStore, this.conversationID).then(() => {
              this.isLoading = false;
            }).catch((error: Error) => {
              Toast.error($r('app.string.chatsetting_clear_chat_fail'), this.getUIContext());
              console.error('Fetch conversation info failed:', error);
            });
          }
        }

      } catch (error) {
        console.error('[C2CChatSettingPage] Initialize failed:', error);
      }
    }
  }

  private getUserInitials(): string {
    const name: string = this.c2cState?.nickname || this.c2cStore?.userID || 'Dominik';
    const words: string[] = name.split(' ');
    if (words.length >= 2) {
      return (words[0].charAt(0) + words[1].charAt(0)).toUpperCase();
    }
    return name.charAt(0).toUpperCase();
  }
}