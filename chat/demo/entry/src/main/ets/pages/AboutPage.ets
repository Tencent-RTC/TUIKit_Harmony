import { LoginStore } from '@tencentcloud/atomicxcore';
import { AlertDialog, PageNavBar, ThemeState, Toast, Log } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import { getImSdkVersion } from '@tencentcloud/atomicx/src/main/ets/common/ImSdkVersion';
import { MMKV } from '@tencent/mmkv';
import router from '@ohos.router';
import HttpManager from '../network/HttpManager';
import DemoConstants from '../utils/DemoConstants';
import { DemoUrls, openUrl } from '../utils/UrlOpener';
import { TIMPushInterfaces, clearPendingOfflinePush } from '../push/TIMPushInterfaces';

@Component
struct AboutRow {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  label: ResourceStr = '';
  value: string = '';
  showChevron: boolean = true;
  isDestructive: boolean = false;
  showDivider: boolean = true;

  build() {
    Column() {
      Row() {
        Text(this.label)
          .fontSize(17)
          .fontColor(this.isDestructive ? this.themeState.colors.textColorError : this.themeState.colors.textColorPrimary)
          .layoutWeight(1)
        if (this.value.length > 0) {
          Text(this.value)
            .fontSize(17)
            .fontColor(this.themeState.colors.textColorSecondary)
        }
        if (this.showChevron) {
          Image($rawfile('settings_chevron.svg')).width(16).height(16).margin({ left: 4 })
        }
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })

      if (this.showDivider) {
        Divider()
          .strokeWidth(0.5)
          .color(this.themeState.colors.strokeColorSecondary)
          .margin({ left: 16 })
      }
    }
  }
}

@Component
export struct AboutPage {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  onClose?: () => void;
  onCancelAccount?: () => void;

  private openLink(url: string): void {
    openUrl(getContext(), url);
  }

  build() {
    Column() {
      PageNavBar({
        title: $r('app.string.demo_about_button_name'),
        onBack: () => {
          this.onClose?.();
        }
      })

      Scroll() {
        Column() {
          Column() {
            Image($r('app.media.app_icon'))
              .width(72)
              .height(72)
              .borderRadius(16)
            Text($r('app.string.demo_about_app_name'))
              .fontSize(17)
              .fontColor(this.themeState.colors.textColorPrimary)
              .margin({ top: 16 })
          }
          .width('100%')
          .padding({ top: 40, bottom: 40 })

          Column() {
            AboutRow({
              label: $r('app.string.demo_about_sdk_version'),
              value: getImSdkVersion(),
              showChevron: false
            })
            AboutRow({ label: $r('app.string.demo_about_contact_us') })
              .onClick(() => {
                this.openLink(DemoUrls.CONTACT_US);
              })
            AboutRow({ label: $r('app.string.demo_about_privacy') })
              .onClick(() => {
                this.openLink(DemoUrls.PRIVACY);
              })
            AboutRow({ label: $r('app.string.demo_about_user_agreement') })
              .onClick(() => {
                this.openLink(DemoUrls.USER_AGREEMENT);
              })
            AboutRow({ label: $r('app.string.demo_about_statement') })
              .onClick(() => {
                AlertDialog.show($r('app.string.demo_about_statement_content'), $r('app.string.demo_about_confirm'),
                  undefined, undefined, this.getUIContext());
              })
            AboutRow({ label: $r('app.string.demo_about_personal_info') })
              .onClick(() => {
                this.openLink(DemoUrls.PERSONAL_INFO_COLLECTION);
              })
            AboutRow({ label: $r('app.string.demo_about_third_party'), showDivider: false })
              .onClick(() => {
                this.openLink(DemoUrls.THIRD_PARTY_SHARING);
              })
          }
          .width('100%')
          .backgroundColor(this.themeState.colors.bgColorOperate)

          Column() {
            AboutRow({
              label: $r('app.string.demo_about_cancel_account'),
              isDestructive: true,
              showDivider: false
            })
              .onClick(() => {
                this.onCancelAccount?.();
              })
          }
          .width('100%')
          .backgroundColor(this.themeState.colors.bgColorOperate)
          .margin({ top: 8, bottom: 8 })
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}

@Component
export struct CancelAccountPage {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  onClose?: () => void;
  private inProgress: boolean = false;

  private currentUserId(): string {
    return LoginStore.shared().state.loginUserInfo?.userID ?? '';
  }

  private confirmCancel(): void {
    AlertDialog.show($r('app.string.demo_cancel_account_confirm_title'), undefined,
      $r('app.string.cancel'), $r('app.string.demo_cancel_account_action'), undefined, undefined, () => {
        this.cancelAccount();
      }, this.getUIContext(), true);
  }

  private cancelAccount(): void {
    if (this.inProgress) {
      return;
    }
    const mmkv = MMKV.defaultMMKV();
    const account = mmkv.decodeString(DemoConstants.LOGIN_USER_ID) || this.currentUserId();
    const token = mmkv.decodeString(DemoConstants.LOGIN_TOKEN);
    if (!token || token.length === 0) {
      Toast.error($r('app.string.demo_cancel_account_failed'), this.getUIContext());
      return;
    }
    this.inProgress = true;
    HttpManager.deleteAccount(account, token)
      .then(() => {
        Toast.success($r('app.string.demo_cancel_account_success'), this.getUIContext());
        LoginStore.shared().logout()
          .catch((reason: Object) => {
            Log.e('CancelAccountPage', 'logout failed, ' + reason);
          })
          .finally(() => {
            mmkv.removeValueForKey(DemoConstants.AUTO_LOGIN);
            mmkv.removeValueForKey(DemoConstants.LOGIN_TOKEN);
            clearPendingOfflinePush();
            TIMPushInterfaces.unRegisterPush();
            router.replaceUrl({ url: 'pages/LoginPage' });
          });
      })
      .catch((reason: Object) => {
        this.inProgress = false;
        Log.e('CancelAccountPage', 'delete account failed, ' + reason);
        Toast.error($r('app.string.demo_cancel_account_failed'), this.getUIContext());
      });
  }

  build() {
    Column() {
      PageNavBar({
        title: $r('app.string.demo_about_cancel_account'),
        onBack: () => {
          this.onClose?.();
        }
      })

      Column() {
        Stack() {
          Circle()
            .width(80)
            .height(80)
            .fill('#FDE8E8')
          Image($rawfile('settings_cancel_badge.svg')).width(36).height(36)
        }
        .margin({ top: 40 })

        Text($r('app.string.demo_cancel_account_tip', this.currentUserId()))
          .fontSize(14)
          .lineHeight(24)
          .fontColor(this.themeState.colors.textColorSecondary)
          .textAlign(TextAlign.Center)
          .margin({ top: 32, left: 24, right: 24 })
      }
      .width('100%')
      .layoutWeight(1)

      Button($r('app.string.demo_cancel_account_action'), { type: ButtonType.Normal })
        .width(184)
        .height(48)
        .borderRadius(8)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorError)
        .backgroundColor(this.themeState.colors.bgColorEntryCard)
        .margin({ bottom: 48 })
        .onClick(() => {
          this.confirmCancel();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
