import { Avatar, AvatarContentType, AvatarSize,
  IMErrorCode, PageNavBar,
  ThemeState, Toast, ToastType } from '../../../basecomponent/Index';
import { ContactInfo, ContactStore } from '@tencentcloud/atomicxcore';
import { LoginStore } from '@tencentcloud/atomicxcore';
import { CompletionHandlerAdapter } from '../../../basecomponent/utils/CompletionHandlers';

@Entry({ routeName: 'ContactDetailPage' })
@Component
export struct ContactDetailPage {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Prop userInfo?: ContactInfo;
  onClose?: () => void;
  @State isAddingFriend: boolean = false;
  @State remarkName: string = '';
  @State isEditingRemark: boolean = false;
  @State verificationMessage: string = '';
  @State @Watch('onSendFormChanged') showSendForm: boolean = false;
  initialSendForm: boolean = false;
  @State groupName: string = '';
  @State private internalUserInfo: ContactInfo | null = null;
  private contactStore: ContactStore = ContactStore.shared;
  private formOverlayId: number = -1;

  onSendFormChanged(): void {
    this.syncFormOverlay();
  }

  private syncFormOverlay(): void {
    if (this.showSendForm && this.formOverlayId < 0) {
      this.formOverlayId = this.themeState.pushStatusBarOverlay(() => this.themeState.colors.bgColorOperate);
    } else if (!this.showSendForm && this.formOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.formOverlayId);
      this.formOverlayId = -1;
    }
  }

  aboutToDisappear() {
    if (this.formOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.formOverlayId);
      this.formOverlayId = -1;
    }
  }

  aboutToAppear() {
    if (this.userInfo) {
      this.internalUserInfo = this.userInfo;
    }
    this.showSendForm = this.initialSendForm;
    this.syncFormOverlay();
    if (this.internalUserInfo) {
      this.remarkName = '';
      this.verificationMessage = this.getDefaultVerificationMessage();
      this.groupName = getContext(this).resourceManager.getStringSync($r('app.string.my_friend'));
    }
  }

  private getDefaultVerificationMessage(): string {
    const loginUser = LoginStore.shared().state.loginUserInfo;
    const nickname = loginUser?.nickname || loginUser?.userID || '';
    return `我是${nickname}`;
  }

  private handleClose(): void {
    if (this.showSendForm) {
      this.showSendForm = false;
      return;
    }
    if (this.onClose) {
      this.onClose();
    }
  }

  private handleAddFriend() {
    if (!this.internalUserInfo || this.isAddingFriend) {
      return;
    }
    this.isAddingFriend = true;
    this.contactStore.addFriend(
      this.internalUserInfo.userID || '',
      this.remarkName,
      this.verificationMessage ?? ' ',
      new CompletionHandlerAdapter(() => {
        this.isAddingFriend = false;
        Toast.show($r('app.string.friend_request_sent'), ToastType.Success, this.getUIContext(), 3000);
        this.handleClose();
      }, (code: number, desc: string) => {
        this.isAddingFriend = false;
        const localizedMessage = IMErrorCode.getErrorMessage(code, '' + code + desc);
        Toast.error(localizedMessage, this.getUIContext());
      })
    );
  }

  @Builder
  ProfileCardBuilder() {
    if (this.internalUserInfo) {
      Row() {
        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: this.internalUserInfo.avatarURL,
            name: this.internalUserInfo.nickname || this.internalUserInfo.userID || '',
          },
          avatarSize: AvatarSize.XL,
        })

        Column() {
          Text(this.internalUserInfo.nickname || this.internalUserInfo.userID || '')
            .fontSize(20)
            .fontWeight(600)
            .fontColor(this.themeState.colors.textColorPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text($r('app.string.user_id_detail', this.internalUserInfo.userID || ''))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 6 })

          if (this.internalUserInfo.aboutMe) {
            Text($r('app.string.personal_signature_detail', this.internalUserInfo.aboutMe))
              .fontSize(14)
              .fontColor(this.themeState.colors.textColorSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 6 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .margin({ left: 16 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 24, bottom: 24 })
      .alignItems(VerticalAlign.Top)
      .backgroundColor(this.themeState.colors.bgColorOperate)
    }
  }

  @Builder
  ProfileBuilder() {
    PageNavBar({
      title: '',
      navBackground: this.themeState.colors.bgColorOperate,
      onBack: () => {
        this.handleClose();
      }
    })

    this.ProfileCardBuilder()

    Text($r('app.string.add_contacts_title'))
      .fontSize(17)
      .fontColor(this.themeState.colors.textColorLink)
      .width('100%')
      .height(56)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .margin({ top: 8 })
      .onClick(() => {
        this.showSendForm = true;
      })
  }

  @Builder
  SendFormBuilder() {
    PageNavBar({
      title: $r('app.string.add_contacts_title'),
      navBackground: this.themeState.colors.bgColorTopBar,
      onBack: () => {
        this.handleClose();
      }
    })

    Text($r('app.string.enter_verification_info'))
      .fontSize(14)
      .fontColor(this.themeState.colors.textColorSecondary)
      .width('100%')
      .padding({ left: 16, top: 12, bottom: 12 })

    TextArea({ text: this.verificationMessage })
      .fontSize(17)
      .fontColor(this.themeState.colors.textColorPrimary)
      .caretColor(this.themeState.colors.buttonColorPrimaryDefault)
      .width('100%')
      .height(96)
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .borderRadius(0)
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .onChange((value: string) => {
        this.verificationMessage = value;
      })

    TextInput({ text: this.remarkName, placeholder: $r('app.string.remarks') })
      .fontSize(17)
      .fontColor(this.themeState.colors.textColorPrimary)
      .placeholderColor(this.themeState.colors.textColorPrimary)
      .caretColor(this.themeState.colors.buttonColorPrimaryDefault)
      .width('100%')
      .height(56)
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .borderRadius(0)
      .padding({ left: 16, right: 16 })
      .margin({ top: 8 })
      .onChange((value: string) => {
        this.remarkName = value;
      })

    Text(this.isAddingFriend ? $r('app.string.sending') : $r('app.string.send'))
      .fontSize(17)
      .fontColor(this.themeState.colors.textColorLink)
      .width('100%')
      .height(56)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .margin({ top: 8 })
      .onClick(() => {
        if (!this.isAddingFriend) {
          this.handleAddFriend();
        }
      })
  }

  build() {
    Column() {
      if (!this.showSendForm) {
        this.ProfileBuilder()
      } else {
        this.SendFormBuilder()
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
