import {
  Avatar,
  AvatarContentType,
  AvatarSize,
  IMErrorCode,
  PageNavBar,
  ThemeState,
  Toast,
  ToastType
} from '../../../basecomponent/Index';
import { ContactInfo } from '@tencentcloud/atomicxcore';
import { GroupStore } from '@tencentcloud/atomicxcore';
import { CompletionHandlerAdapter } from '../../../basecomponent/utils/CompletionHandlers';
import router from '@ohos.router';

@Entry({ routeName: 'GroupDetailPage' })
@Component
export struct GroupDetailPage {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @Prop groupInfo?: ContactInfo;
  onClose?: () => void;
  @State isJoiningGroup: boolean = false;
  @State verificationMessage: string = '';
  @State private internalGroupInfo: ContactInfo | null = null;
  private groupStore: GroupStore = GroupStore.shared;

  aboutToAppear() {
    if (this.groupInfo) {
      this.internalGroupInfo = this.groupInfo;
    } else {
      const params = router.getParams() as Record<string, Object>;
      if (params && params['groupInfo']) {
        this.internalGroupInfo = params['groupInfo'] as ContactInfo;
      }
    }
  }

  build() {
    Column() {
      PageNavBar({
        title: $r('app.string.group_detail_title'),
        navBackground: this.themeState.colors.bgColorOperate,
        onBack: () => {
          this.handleClose();
        }
      })

      if (this.internalGroupInfo) {
        Column() {
          Avatar({
            content: {
              type: AvatarContentType.Image,
              url: this.internalGroupInfo.avatarURL,
              name: this.internalGroupInfo.nickname || this.internalGroupInfo.userID || '',
            },
            avatarSize: 72 as AvatarSize,
          })

          Text(this.internalGroupInfo.nickname || this.internalGroupInfo.userID || '')
            .fontSize(20)
            .fontWeight(600)
            .fontColor(this.themeState.colors.textColorPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 10 })

          Text($r('app.string.group_id_detail', this.internalGroupInfo.userID || ''))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .margin({ top: 10 })
        }
        .width('100%')
        .padding({ top: 24, bottom: 36, left: 16, right: 16 })
      }

      Column() {
        Text($r('app.string.validation_message'))
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorSecondary)
          .margin({ left: 24 })

        TextArea({
          text: this.verificationMessage,
          placeholder: $r('app.string.enter_verification_info')
        })
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .placeholderColor(this.themeState.colors.textColorTertiary)
          .caretColor(this.themeState.colors.buttonColorPrimaryDefault)
          .height(80)
          .backgroundColor(this.themeState.colors.bgColorEntryCard)
          .borderRadius(4)
          .padding({ left: 12, right: 12, top: 12, bottom: 12 })
          .margin({ top: 10, left: 24, right: 24 })
          .onChange((value: string) => {
            this.verificationMessage = value;
          })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Blank()

      Button(this.isJoiningGroup ? $r('app.string.sending') : $r('app.string.apply_join_group'))
        .fontSize(17)
        .fontWeight(600)
        .fontColor(this.themeState.colors.textColorButton)
        .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
        .borderRadius(8)
        .width(184)
        .height(48)
        .margin({ bottom: 72 })
        .onClick(() => {
          if (!this.isJoiningGroup) {
            this.handleJoinGroup();
          }
        })
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  private handleClose() {
    if (this.onClose) {
      this.onClose();
    } else {
      router.back();
    }
  }

  private handleJoinGroup() {
    if (!this.internalGroupInfo || this.isJoiningGroup) {
      return;
    }
    this.isJoiningGroup = true;


    if (this.internalGroupInfo.userID) {
      this.groupStore.joinGroup(this.internalGroupInfo.userID, this.verificationMessage || '', new CompletionHandlerAdapter(() => {
        this.isJoiningGroup = false;
        Toast.show($r('app.string.group_request_sent'), ToastType.Success, this.getUIContext(), 3000);
        this.handleClose();
      }, (code: number, desc: string) => {
        const localizedMessage = IMErrorCode.getErrorMessage(code, '' + code + desc);
        Toast.error(localizedMessage, this.getUIContext());
        this.handleClose();
      }));
    }
  }
}
