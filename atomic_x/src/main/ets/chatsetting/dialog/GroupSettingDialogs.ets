import { ActionItem, ActionSheet, Avatar, AvatarContentType, AvatarSize, ThemeState } from '../../basecomponent/Index';
import { GroupJoinOption } from '@tencentcloud/atomicxcore';
import { window } from '@kit.ArkUI';

export interface ActionButtonConfig {
  text: string | Resource;
  action: string;
  color?: string;
  showDivider?: boolean;
}

@CustomDialog
export struct JoinGroupMethodDialog {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  currentOpt?: GroupJoinOption = undefined;
  onSelect?: (opt: GroupJoinOption) => void;
  onCancel?: () => void;
  controller: CustomDialogController;

  build() {
    ActionSheet({
      options: [
        {
          text: $r('app.string.chatsetting_forbid_add_group'),
          value: GroupJoinOption.FORBID,
          isSelected: this.currentOpt === GroupJoinOption.FORBID
        },
        {
          text: $r('app.string.chatsetting_require_admin_approval'),
          value: GroupJoinOption.AUTH,
          isSelected: this.currentOpt === GroupJoinOption.AUTH
        },
        {
          text: $r('app.string.chatsetting_auto_approve'),
          value: GroupJoinOption.ANY,
          isSelected: this.currentOpt === GroupJoinOption.ANY
        }
      ],
      onActionSelected: (item: ActionItem) => {
        if (this.onSelect) {
          this.onSelect(item.value as GroupJoinOption);
        }
      },
      onDismiss: this.onCancel,
      controller: this.controller
    })
  }
}

@CustomDialog
export struct InviteGroupMethodDialog {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  currentOpt?: GroupJoinOption = undefined;
  onSelect?: (opt: GroupJoinOption) => void;
  onCancel?: () => void;
  controller: CustomDialogController;

  build() {
    ActionSheet({
      options: [
        {
          text: $r('app.string.chatsetting_forbid_invite'),
          value: GroupJoinOption.FORBID,
          isSelected: this.currentOpt === GroupJoinOption.FORBID
        },
        {
          text: $r('app.string.chatsetting_require_admin_approval'),
          value: GroupJoinOption.AUTH,
          isSelected: this.currentOpt === GroupJoinOption.AUTH
        },
        {
          text: $r('app.string.chatsetting_auto_approve'),
          value: GroupJoinOption.ANY,
          isSelected: this.currentOpt === GroupJoinOption.ANY
        }
      ],
      onActionSelected: (item: ActionItem) => {
        if (this.onSelect) {
          this.onSelect(item.value as GroupJoinOption);
        }
      },
      onDismiss: this.onCancel,
      controller: this.controller
    })
  }
}

@Component
struct GroupTextEditContent {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  title: string | Resource = '';
  subtitle: string | Resource = '';
  placeholder: string | Resource = '';
  confirmText: string | Resource = $r('app.string.chatsetting_complete');
  maxLength: number = 30;
  avatarUrl: string = '';
  avatarName: string = '';
  @Link inputText: string;
  @State topInset: number = 0;
  onCancel?: () => void;
  onConfirm?: () => void;

  private statusBarOverlayId: number = -1;

  aboutToAppear() {
    this.statusBarOverlayId = this.themeState.pushStatusBarOverlay(
      () => this.themeState.colors.bgColorOperate, () => this.themeState.colors.bgColorOperate);
    window.getLastWindow(getContext(this)).then((win: window.Window) => {
      this.topInset = px2vp(win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height);
    });
  }

  aboutToDisappear() {
    if (this.statusBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.statusBarOverlayId);
      this.statusBarOverlayId = -1;
    }
  }

  build() {
    Column() {
      Row() {
        Text($r('app.string.chatsetting_cancel_button'))
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .onClick(() => {
            this.onCancel?.();
          })
      }
      .width('100%')
      .height(44 + this.topInset)
      .padding({ left: 16, top: this.topInset })

      Text(this.title)
        .fontSize(22)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)
        .margin({ top: 32 })

      Text(this.subtitle)
        .fontSize(14)
        .fontColor(this.themeState.colors.textColorSecondary)
        .margin({ top: 12 })

      Row() {
        if (this.avatarUrl.length > 0 || this.avatarName.length > 0) {
          Avatar({
            content: {
              type: AvatarContentType.Image,
              url: this.avatarUrl,
              name: this.avatarName
            },
            avatarSize: AvatarSize.M
          })
          .margin({ right: 12 })
        }

        TextInput({ text: this.inputText, placeholder: this.placeholder })
          .layoutWeight(1)
          .height(56)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .placeholderColor(this.themeState.colors.textColorTertiary)
          .caretColor(this.themeState.colors.buttonColorPrimaryDefault)
          .backgroundColor(Color.Transparent)
          .padding(0)
          .maxLength(this.maxLength)
          .onChange((value: string) => {
            this.inputText = value;
          })

        if (this.inputText.length > 0) {
          Text('×')
            .fontSize(14)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .width(18)
            .height(18)
            .borderRadius(9)
            .backgroundColor(this.themeState.colors.textColorTertiary)
            .onClick(() => {
              this.inputText = '';
            })
        }
      }
      .width(327)
      .height(56)
      .margin({ top: 40 })
      .border({
        width: { top: 0.5, bottom: 0.5 },
        color: this.themeState.colors.strokeColorPrimary
      })

      Blank()

      Text(this.confirmText)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorButton)
        .textAlign(TextAlign.Center)
        .width(184)
        .height(48)
        .borderRadius(8)
        .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
        .margin({ bottom: 72 })
        .onClick(() => {
          this.onConfirm?.();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .alignItems(HorizontalAlign.Center)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}

@CustomDialog
export struct GroupNameEditDialog {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  title: string | Resource = $r('app.string.chatsetting_edit_group_name');
  currentName: string = '';
  placeholder: string | Resource = $r('app.string.chatsetting_input_group_name');
  helpText: string | Resource = $r('app.string.chatsetting_group_name_notify_hint');
  maxLength: number = 30;
  avatarUrl: string = '';
  avatarName: string = '';
  onSave?: (newName: string) => void;
  onCancel?: () => void;
  controller: CustomDialogController;
  @State inputText: string = '';

  aboutToAppear() {
    this.inputText = this.currentName;
  }

  build() {
    GroupTextEditContent({
      title: this.title,
      subtitle: this.helpText,
      placeholder: this.placeholder,
      maxLength: this.maxLength,
      avatarUrl: this.avatarUrl,
      avatarName: this.avatarName,
      inputText: $inputText,
      onCancel: () => {
        this.onCancel?.();
        this.controller.close();
      },
      onConfirm: () => {
        this.handleSave();
      }
    })
  }

  private handleSave() {
    const trimmedText = this.inputText.trim();

    if (this.onSave) {
      this.onSave(trimmedText);
    }

    this.controller.close();
  }
}

@CustomDialog
export struct GroupTextInputDialog {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  title: string | Resource = '';
  initialText: string = '';
  placeholder: string | Resource = '';
  multiline: boolean = false;
  maxLength: number = 0;
  subtitle: string | Resource = '';
  confirmText: string | Resource = $r('app.string.chatsetting_save');
  onConfirm?: (value: string) => void;
  controller: CustomDialogController;
  @State inputText: string = '';

  aboutToAppear(): void {
    this.inputText = this.initialText;
  }

  build() {
    if (this.multiline) {
      this.MultilineBuilder()
    } else {
      GroupTextEditContent({
        title: this.title,
        subtitle: this.subtitle,
        placeholder: this.placeholder,
        confirmText: this.confirmText,
        maxLength: this.maxLength > 0 ? this.maxLength : 30,
        inputText: $inputText,
        onCancel: () => {
          this.controller.close();
        },
        onConfirm: () => {
          this.onConfirm?.(this.inputText.trim());
          this.controller.close();
        }
      })
    }
  }

  @Builder
  MultilineBuilder() {
    Column() {
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.themeState.colors.textColorPrimary)
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ bottom: 20 })

      if (this.multiline) {
        TextArea({ text: this.inputText, placeholder: this.placeholder })
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorPrimary)
          .placeholderColor(this.themeState.colors.textColorTertiary)
          .width('100%')
          .height(160)
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .backgroundColor(this.themeState.colors.bgColorDialog)
          .border({ width: 1, color: this.themeState.colors.strokeColorPrimary })
          .borderRadius(8)
          .maxLength(this.maxLength)
          .onChange((value: string): void => {
            this.inputText = value;
          })

        Text(`${this.inputText.length}/${this.maxLength}`)
          .fontSize(12)
          .fontColor(this.themeState.colors.textColorTertiary)
          .width('100%')
          .textAlign(TextAlign.End)
          .margin({ top: 6, bottom: 20 })
      } else {
        TextInput({ text: this.inputText, placeholder: this.placeholder })
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorPrimary)
          .placeholderColor(this.themeState.colors.textColorTertiary)
          .width('100%')
          .height(40)
          .padding({ left: 16, right: 16 })
          .backgroundColor(this.themeState.colors.bgColorDialog)
          .border({ width: 1, color: this.themeState.colors.strokeColorPrimary })
          .borderRadius(8)
          .onChange((value: string): void => {
            this.inputText = value;
          })
          .margin({ bottom: 20 })
      }

      Button() {
        Text($r('app.string.chatsetting_confirm'))
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorButton)
      }
      .width('100%')
      .height(36)
      .type(ButtonType.Capsule)
      .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
      .onClick((): void => {
        this.onConfirm?.(this.inputText.trim());
        this.controller.close();
      })
    }
    .width('80%')
    .padding(20)
    .backgroundColor(this.themeState.colors.bgColorDialog)
    .borderRadius(12)
  }
}
