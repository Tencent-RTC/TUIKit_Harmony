import Prompt from '@system.prompt'
import bundleManager from '@ohos.bundle.bundleManager'
import HttpManager from '../network/HttpManager'
import { ImageSizeUtil, ThemeState, Log, Toast, TextUtils, ContextProvider } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import { MMKV } from '@tencent/mmkv';
import router from '@ohos.router';
import web_webview from '@ohos.web.webview'
import DemoConstants from '../utils/DemoConstants';
import { LoginSession } from '../utils/LoginSession';
import { WelcomeMessageSender } from '../utils/WelcomeMessageSender';
import { TIMPushInterfaces } from '../push/TIMPushInterfaces';
import { LoginStore } from '@tencentcloud/atomicxcore';
import { common } from '@kit.AbilityKit';
import { Configuration } from '@kit.ArkUI';
import { i18n } from '@kit.LocalizationKit';
import { util } from '@kit.ArkTS';
import { ActionSheet, ActionItem, ThemeMode, LanguageState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import { DemoUrls, openUrl } from '../utils/UrlOpener';

const APP_LANGUAGE_KEY: string = 'currentLanguage';

class AreaCodeModel {
  name: string = '';
  chineseName: string = '';
  arabicName: string = '';
  codeName: string = '';
  code: string = '';

  displayName(language: string): string {
    const normalized = language.toLowerCase();
    if (normalized.startsWith('ar')) {
      return this.arabicName || this.name;
    }
    if (normalized.startsWith('zh')) {
      return this.chineseName || this.name;
    }
    return this.name;
  }
}

class LoginCompletionHandler {
  private page: LoginPage;
  private sdkAppId: number = 0;
  private userId: string = '';
  private userSig: string = '';

  constructor(page: LoginPage, sdkAppId: number, userId: string, userSig: string) {
    this.page = page;
    this.sdkAppId = sdkAppId;
    this.userId = userId;
    this.userSig = userSig;
  }

  onSuccess(): void {
    Log.i("LoginPage", "login success");
    this.page.onLoginSuccess(this.sdkAppId, this.userId, this.userSig);
  }

  onFailure(code: number, desc: string): void {
    this.page.onLoginFailed(code, desc);
  }
}

@Observed
class ImageVerificationJsBridge {
  ticket?: string = undefined;
  captchaAppID?: string = undefined;
  sessionID?: string = undefined;
  randStr?: string = undefined;
  phoneNumber?: string = undefined;
  verifyCode?: string = undefined;
  showWeb: boolean = false;
  onSmsRequested?: () => void;
  onSmsFailed?: () => void;

  verifySuccess(ticket: string, randStr: string): void {
    this.ticket = ticket;
    this.randStr = randStr;

    HttpManager.getSms(this.captchaAppID, this.ticket, this.randStr, this.phoneNumber)
      .then((sessionResponse) => {
        this.sessionID = sessionResponse?.data.data.sessionId;
        this.onSmsRequested?.();
      })
      .catch((reason: Object) => {
        Log.e("LoginPage", "failed, " + reason);
        this.onSmsFailed?.();
      });
    this.showWeb = false;
  }

  verifyError(errorCode: number, errorMsg: string): void {
    this.showWeb = false;
  }

  getLanguage(): string {
    const mmkv = MMKV.defaultMMKV();
    const preferred = mmkv.decodeString('currentLanguage', '') || i18n.System.getAppPreferredLanguage() ||
      Configuration.getLocale().language;
    return preferred.toLowerCase().startsWith('zh') ? 'zh' : preferred.toLowerCase().split('-')[0];
  }

  getCaptchaAppID(): string | undefined {
    return this.captchaAppID;
  }
}

@Component
struct LoginFormRow {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  label: ResourceStr = '';
  onRowClick?: () => void;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      Row() {
        Text(this.label)
          .width(88)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
        this.content()
      }
      .width('100%')
      .height(55.5)
      .alignItems(VerticalAlign.Center)
      Divider().strokeWidth(0.5).color(this.themeState.colors.strokeColorSecondary)
    }
    .onClick(() => {
      this.onRowClick?.();
    })
  }
}

@Entry
@Component
struct LoginPage {
  private static readonly PRIVACY_AGREED_KEY: string = 'PrivacyAgreed';
  private static readonly RESEND_COUNTDOWN_SECONDS: number = 60;
  private static readonly ENABLE_DEBUG_LOGIN: boolean = true;
  @State showDebugLogin: boolean = false;
  @State inLogin: boolean = false;
  @State phoneText: string = '';
  @State codeText: string = '';
  @State @Watch('refreshSystemBar') showPrivacy: boolean = false;
  @State imageVerificationJsBridge: ImageVerificationJsBridge = new ImageVerificationJsBridge();
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State zone: string = '86';
  @State areaName: string = '';
  @State verifyCodeCountdown: number = 0;
  private countdownTimer?: number;
  private areaCodes: AreaCodeModel[] = [];
  private controller: web_webview.WebviewController = new web_webview.WebviewController();

  private languageDialogController?: CustomDialogController;
  private themeDialogController?: CustomDialogController;
  private areaDialogController?: CustomDialogController;

  private ensureLanguageDialog(): CustomDialogController {
    if (!this.languageDialogController) {
      this.languageDialogController = new CustomDialogController({
        builder: ActionSheet({
          title: $r('app.string.demo_switch_language_button_name'),
          controller: this.languageDialogController,
          options: [
            { text: $r('app.string.language_chinese'), value: 'zh-CN' },
            { text: $r('app.string.language_traditional'), value: 'zh-Hant' },
            { text: $r('app.string.language_english'), value: 'en-US' },
            { text: $r('app.string.language_arabic'), value: 'ar-SA' }
          ],
          cancelText: $r('app.string.cancel'),
          onActionSelected: (item: ActionItem) => {
            this.updateLanguage(item.value as string);
          }
        }),
        autoCancel: true,
        alignment: DialogAlignment.Bottom,
        customStyle: true,
        maskColor: 'rgba(0, 0, 0, 0.6)'
      });
    }
    return this.languageDialogController as CustomDialogController;
  }

  private ensureThemeDialog(): CustomDialogController {
    if (!this.themeDialogController) {
      this.themeDialogController = new CustomDialogController({
        builder: ActionSheet({
          title: $r('app.string.demo_theme_button_name'),
          controller: this.themeDialogController,
          options: [
            { text: $r('app.string.theme_system'), value: 'system' },
            { text: $r('app.string.theme_light'), value: 'light' },
            { text: $r('app.string.theme_dark'), value: 'dark' }
          ],
          cancelText: $r('app.string.cancel'),
          onActionSelected: (item: ActionItem) => {
            switch (item.value) {
              case 'light':
                this.themeState.setThemeMode(ThemeMode.light);
                break;
              case 'dark':
                this.themeState.setThemeMode(ThemeMode.dark);
                break;
              default:
                this.themeState.setThemeMode(ThemeMode.system);
                break;
            }
          }
        }),
        autoCancel: true,
        alignment: DialogAlignment.Bottom,
        customStyle: true,
        maskColor: 'rgba(0, 0, 0, 0.6)'
      });
    }
    return this.themeDialogController as CustomDialogController;
  }

  private ensureAreaDialog(): CustomDialogController {
    if (!this.areaDialogController) {
      this.areaDialogController = new CustomDialogController({
        builder: AreaCodePickerDialog({
          controller: this.areaDialogController,
          itemsProvider: () => this.areaCodes,
          onSelect: (item: AreaCodeModel) => {
            this.zone = item.code;
            this.areaName = item.displayName(this.getCurrentLanguage());
            this.imageVerificationJsBridge.phoneNumber = item.code + this.phoneText;
            MMKV.defaultMMKV().encodeString(DemoConstants.LOGIN_PHONE_REGION_CODE, item.code);
          }
        }),
        autoCancel: true,
        alignment: DialogAlignment.Bottom,
        customStyle: true,
        maskColor: 'rgba(0, 0, 0, 0.6)'
      });
    }
    return this.areaDialogController as CustomDialogController;
  }

  aboutToAppear() {
    this.imageVerificationJsBridge.onSmsRequested = () => {
      Toast.info($r('app.string.demo_login_send_verify_code'), this.getUIContext());
      this.startVerifyCodeCountdown();
    };
    this.imageVerificationJsBridge.onSmsFailed = () => {
      this.stopVerifyCodeCountdown();
    };
    this.loadAreaCodes();
    const savedZone = MMKV.defaultMMKV().decodeString(DemoConstants.LOGIN_PHONE_REGION_CODE, '86');
    if (savedZone) {
      this.zone = savedZone;
      const matched = this.areaCodes.find((item: AreaCodeModel) => item.code === savedZone);
      if (matched) {
        this.areaName = matched.displayName(this.getCurrentLanguage());
      }
    }
    this.showPrivacy = !MMKV.defaultMMKV().decodeBool(LoginPage.PRIVACY_AGREED_KEY, false);
    bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION).then((bundleInfo) => {
      let buildType = bundleInfo.appInfo.appProvisionType;
      if (LoginPage.ENABLE_DEBUG_LOGIN && buildType === "debug") {
        this.showDebugLogin = true;
      }
    }).catch((reason: Object) => {
      Log.e("LoginPage", "get buildType failed, " + reason);
    })
  }

  onPageShow() {
    this.themeState.setSystemBarColorResolvers(() => this.systemBarColor());
  }

  private systemBarColor(): string {
    if (this.showPrivacy) {
      return this.themeState.isDarkTheme ? '#FF0F0F0F' : '#FF999999';
    }
    return this.themeState.colors.bgColorOperate;
  }

  private refreshSystemBar(): void {
    this.themeState.setSystemBarColorResolvers(() => this.systemBarColor());
  }

  private loadAreaCodes(): void {
    if (this.areaCodes.length > 0) {
      return;
    }
    try {
      const bytes = getContext().resourceManager.getRawFileContentSync('telephone_area_code.json');
      const text = util.TextDecoder.create('utf-8').decodeToString(bytes);
      const raw = JSON.parse(text) as AreaCodeModel[];
      this.areaCodes = raw.map((item: AreaCodeModel) => {
        const model = new AreaCodeModel();
        model.name = item.name;
        model.chineseName = item.chineseName;
        model.arabicName = item.arabicName;
        model.codeName = item.codeName;
        model.code = item.code;
        return model;
      });
    } catch (error) {
      Log.e("LoginPage", "load area codes failed, " + error);
    }
  }

  private getCurrentLanguage(): string {
    const mmkv = MMKV.defaultMMKV();
    const preferred = i18n.System.getAppPreferredLanguage();
    return mmkv.decodeString(APP_LANGUAGE_KEY, '') || preferred || Configuration.getLocale().language;
  }

  private updateLanguage(language: string): void {
    try {
      MMKV.defaultMMKV().encodeString(APP_LANGUAGE_KEY, language);
      const appContext: common.ApplicationContext = getContext().getApplicationContext();
      appContext.setLanguage(language);
      i18n.System.setAppPreferredLanguage(language);
      LanguageState.getInstance().updateLanguage(language);
      this.areaName = this.areaCodes.find((item: AreaCodeModel) => item.code === this.zone)
        ?.displayName(language) ?? this.areaName;
    } catch (error) {
      Log.e("LoginPage", "set app language failed, " + error);
    }
  }

  onPageHide() {
    this.stopVerifyCodeCountdown();
    this.themeState.setSystemBarColorResolvers(undefined);
  }

  build() {
    Stack() {
      Column() {
        Row({ space: 20 }) {
          Image($rawfile('login_language.svg')).width(22).height(22)
            .fillColor(this.themeState.colors.textColorPrimary)
            .onClick(() => {
              this.ensureLanguageDialog().open();
            })
          Image($rawfile('login_palette.svg')).width(22).height(22)
            .fillColor(this.themeState.colors.textColorPrimary)
            .onClick(() => {
              this.ensureThemeDialog().open();
            })
        }
        .width('100%')
        .height(44)
        .padding({ left: 16, right: 8 })
        .justifyContent(FlexAlign.End)

        Text($r('app.string.demo_login_title'))
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.themeState.colors.textColorPrimary)
          .margin({ top: 32 })
        Text($r('app.string.demo_login_subtitle'))
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorSecondary)
          .margin({ top: 8 })

        Column() {
          Divider().strokeWidth(0.5).color(this.themeState.colors.strokeColorSecondary)
          LoginFormRow({
            label: $r('app.string.demo_login_country'),
            onRowClick: () => {
              this.loadAreaCodes();
              this.ensureAreaDialog().open();
            }
          }) {
            Text(this.areaName.length > 0 ? this.areaName : $r('app.string.demo_login_country_china'))
              .fontSize(17)
              .fontColor(this.themeState.colors.textColorPrimary)
              .layoutWeight(1)
            Image($rawfile('settings_chevron.svg')).width(16).height(16)
          }
          LoginFormRow({ label: $r('app.string.demo_login_phone') }) {
            Text(`+${this.zone}`)
              .fontSize(17)
              .fontColor(this.themeState.colors.textColorPrimary)
              .margin({ right: 6 })
            TextInput({ placeholder: $r('app.string.demo_login_phone_hint') })
              .type(InputType.PhoneNumber)
              .maxLength(11)
              .fontSize(17)
              .fontColor(this.themeState.colors.textColorPrimary)
              .placeholderColor(this.themeState.colors.textColorTertiary)
              .caretColor(this.themeState.colors.textColorLink)
              .backgroundColor(Color.Transparent)
              .padding(0)
              .height(40)
              .layoutWeight(1)
              .onChange((str) => {
                this.imageVerificationJsBridge.phoneNumber = this.zone + str;
                this.phoneText = str;
              })
          }
          LoginFormRow({ label: $r('app.string.demo_login_verify_code') }) {
            TextInput({ placeholder: $r('app.string.demo_login_verify_code_hint') })
              .type(InputType.Number)
              .maxLength(8)
              .fontSize(17)
              .fontColor(this.themeState.colors.textColorPrimary)
              .placeholderColor(this.themeState.colors.textColorTertiary)
              .caretColor(this.themeState.colors.textColorLink)
              .backgroundColor(Color.Transparent)
              .padding(0)
              .height(40)
              .layoutWeight(1)
              .onChange((str) => {
                this.imageVerificationJsBridge.verifyCode = str;
                this.codeText = str;
              })
            Text(this.verifyCodeCountdown > 0
              ? $r('app.string.demo_login_resend_seconds', `${this.verifyCodeCountdown}`)
              : $r('app.string.demo_login_get_verify_code'))
              .fontSize(14)
              .fontColor(this.verifyCodeCountdown > 0
                ? this.themeState.colors.textColorTertiary
                : this.themeState.colors.textColorLink)
              .onClick(() => {
                if (this.canGetCode()) {
                  this.requestVerifyCode();
                }
              })
          }
        }
        .width('100%')
        .margin({ top: 32 })

        Button($r('app.string.demo_login_button_name'), { stateEffect: this.canLogin(), type: ButtonType.Normal })
          .width(184)
          .height(48)
          .borderRadius(8)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.canLogin() ? this.themeState.colors.buttonColorPrimaryDefault :
          '#9FE0BF')
          .margin({ top: 48 })
          .alignSelf(ItemAlign.Center)
          .onClick(() => {
            if (this.canLogin()) {
              this.login();
            }
          })

        Blank()

        Row() {
          if (this.showDebugLogin) {
            Text($r('app.string.demo_login_developer'))
              .fontSize(14)
              .fontColor(this.themeState.colors.textColorLink)
              .onClick(() => {
                router.pushUrl({ url: "pages/DevLoginPage" });
              })
            Divider()
              .vertical(true)
              .height(14)
              .strokeWidth(0.5)
              .color(this.themeState.colors.strokeColorPrimary)
              .margin({ left: 16, right: 16 })
          }
          Text($r('app.string.demo_login_website'))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorLink)
            .onClick(() => {
              this.openWebsite();
            })
        }
        .alignSelf(ItemAlign.Center)
        .margin({ bottom: 56 })
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 24, right: 24 })
      .backgroundColor(this.themeState.colors.bgColorOperate)

      if (this.imageVerificationJsBridge.showWeb) {
        Web({ src: $rawfile("verification.html"), controller: this.controller })
          .javaScriptAccess(true)
          .javaScriptProxy({
            object: this.imageVerificationJsBridge,
            name: "imageVerificationJsBridge",
            methodList: ["verifySuccess", "verifyError", "getCaptchaAppID", "getLanguage"],
            controller: this.controller
          })
      }

      if (this.showPrivacy) {
        this.PrivacyDialog()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  PrivacyDialog() {
    Column() {
      Column() {
        Text() {
          Span($r('app.string.demo_privacy_intro'))
          Span('\n\n')
          Span($r('app.string.demo_privacy_click'))
          Span($r('app.string.demo_privacy_user_agreement')).fontColor(this.themeState.colors.textColorLink)
            .onClick(() => {
              openUrl(getContext(), DemoUrls.USER_AGREEMENT);
            })
          Span('、')
          Span($r('app.string.demo_privacy_summary')).fontColor(this.themeState.colors.textColorLink)
          Span('、')
          Span($r('app.string.demo_privacy_policy')).fontColor(this.themeState.colors.textColorLink)
            .onClick(() => {
              openUrl(getContext(), DemoUrls.PRIVACY);
            })
          Span('、')
          Span($r('app.string.demo_privacy_collection')).fontColor(this.themeState.colors.textColorLink)
            .onClick(() => {
              openUrl(getContext(), DemoUrls.PERSONAL_INFO_COLLECTION);
            })
          Span($r('app.string.demo_privacy_and'))
          Span($r('app.string.demo_privacy_third_party')).fontColor(this.themeState.colors.textColorLink)
            .onClick(() => {
              openUrl(getContext(), DemoUrls.THIRD_PARTY_SHARING);
            })
          Span($r('app.string.demo_privacy_outro'))
        }
        .fontSize(14)
        .lineHeight(22)
        .fontColor(this.themeState.colors.textColorPrimary)

        Button($r('app.string.demo_privacy_agree'), { type: ButtonType.Normal })
          .width('100%')
          .height(44)
          .borderRadius(8)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
          .margin({ top: 24 })
          .onClick(() => {
            MMKV.defaultMMKV().encodeBool(LoginPage.PRIVACY_AGREED_KEY, true);
            this.showPrivacy = false;
          })
        Text($r('app.string.demo_privacy_disagree'))
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorSecondary)
          .height(44)
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: 8 })
          .onClick(() => {
            (getContext() as common.UIAbilityContext).terminateSelf();
          })
      }
      .width('86%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20, top: 20, bottom: 8 })
      .borderRadius(16)
      .backgroundColor(this.themeState.colors.bgColorDialog)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
  }

  canGetCode(): boolean {
    return !this.inLogin && this.verifyCodeCountdown <= 0 && !TextUtils.isEmpty(this.phoneText);
  }

  private startVerifyCodeCountdown(): void {
    this.stopVerifyCodeCountdown();
    this.verifyCodeCountdown = LoginPage.RESEND_COUNTDOWN_SECONDS;
    this.countdownTimer = setInterval(() => {
      if (this.verifyCodeCountdown <= 1) {
        this.stopVerifyCodeCountdown();
        return;
      }
      this.verifyCodeCountdown--;
    }, 1000);
  }

  private stopVerifyCodeCountdown(): void {
    if (this.countdownTimer !== undefined) {
      clearInterval(this.countdownTimer);
      this.countdownTimer = undefined;
    }
    this.verifyCodeCountdown = 0;
  }

  canLogin(): boolean {
    return !this.inLogin && !TextUtils.isEmpty(this.phoneText) && !TextUtils.isEmpty(this.codeText);
  }

  requestVerifyCode(): void {
    HttpManager.getCaptchaAppID()
      .then((captchaAppID) => {
        this.imageVerificationJsBridge.captchaAppID = captchaAppID?.toString();
        this.imageVerificationJsBridge.showWeb = true;
      })
      .catch((reason: Object) => {
        Log.e("LoginPage", "get verify code failed, " + reason);
      })
  }

  openWebsite(): void {
    openUrl(getContext(), DemoUrls.CONTACT_US);
  }

  login(): void {
    if (this.imageVerificationJsBridge.phoneNumber && this.imageVerificationJsBridge.verifyCode &&
    this.imageVerificationJsBridge.sessionID) {
      this.inLogin = true;
      HttpManager.login(this.imageVerificationJsBridge.phoneNumber, this.imageVerificationJsBridge.verifyCode,
        this.imageVerificationJsBridge.sessionID)
        .then((loginInfo) => {
          const mmkv = MMKV.defaultMMKV();
          const sdkAppId: number = loginInfo.data.data.sdkAppId;
          const userId: string = loginInfo.data.data.userId;
          const userSig: string = loginInfo.data.data.userSig;
          mmkv.encodeString(DemoConstants.LOGIN_USER_ID, userId);
          mmkv.encodeString(DemoConstants.LOGIN_USER_SIG, userSig);
          mmkv.encodeString(DemoConstants.LOGIN_TOKEN, loginInfo.data.data.token);
          LoginSession.saveSdkAppId(sdkAppId);
          mmkv.encodeBool(DemoConstants.AUTO_LOGIN, true);
          const handler = new LoginCompletionHandler(this, sdkAppId, userId, userSig);
          LoginStore.shared().login(sdkAppId, userId, userSig, getContext())
            .then(() => {
              handler.onSuccess();
            })
            .catch((reason: Object) => {
              let code = 0;
              let desc = String(reason);
              if (reason instanceof Error) {
                desc = reason.message;
              }
              handler.onFailure(code, desc);
            });
        })
        .catch((reason: Object) => {
          this.inLogin = false;
          Log.i("LoginPage", "login failed, " + reason);
        });
    }
  }

  onLoginSuccess(sdkAppId: number, userId: string, userSig: string): void {
    this.inLogin = false;
    const loginUserID = LoginStore.shared().state.loginUserInfo?.userID || '';
    Toast.success($r('app.string.login_success_message', loginUserID), this.getUIContext());
    try {
      const appContext = ContextProvider.getAppContext();
      if (appContext && (appContext as common.UIAbilityContext).resourceManager) {
        TIMPushInterfaces.registerPush(appContext);
      }
    } catch (reason) {
      Log.i("LoginPage", "register push failed, " + reason);
    }

    WelcomeMessageSender.scheduleWelcomeMessage();
    router.replaceUrl({ url: "pages/HomePage" });
  }

  onLoginFailed(code: number, desc: string): void {
    this.inLogin = false;
    Log.i("LoginPage", "login failed, " + code + ", " + desc);
  }
}

@CustomDialog
struct AreaCodePickerDialog {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  itemsProvider: () => AreaCodeModel[] = () => [];
  onSelect?: (item: AreaCodeModel) => void;
  controller?: CustomDialogController;
  @State keyword: string = '';

  private filteredItems(): AreaCodeModel[] {
    const items = this.itemsProvider();
    const key = this.keyword.trim().toLowerCase();
    if (key.length === 0) {
      return items;
    }
    return items.filter((item: AreaCodeModel) =>
      item.name.toLowerCase().includes(key) ||
      item.chineseName.includes(key) ||
      item.code.includes(key) ||
      item.codeName.toLowerCase().includes(key));
  }

  build() {
    Column() {
      TextInput({ placeholder: $r('app.string.demo_login_phone_hint'), text: this.keyword })
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorPrimary)
        .placeholderColor(this.themeState.colors.textColorTertiary)
        .backgroundColor(this.themeState.colors.bgColorInput)
        .borderRadius(8)
        .height(40)
        .margin({ left: 16, right: 16, top: 16, bottom: 8 })
        .onChange((value: string) => {
          this.keyword = value;
        })

      List() {
        ForEach(this.filteredItems(), (item: AreaCodeModel) => {
          ListItem() {
            Row() {
              Text(item.chineseName.length > 0 ? item.chineseName : item.name)
                .fontSize(17)
                .fontColor(this.themeState.colors.textColorPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text(`+${item.code}`)
                .fontSize(17)
                .fontColor(this.themeState.colors.textColorSecondary)
                .margin({ left: 12 })
            }
            .width('100%')
            .height(52)
            .padding({ left: 16, right: 16 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.onSelect?.(item);
              this.controller?.close();
            })
          }
        }, (item: AreaCodeModel) => `${item.codeName}_${item.code}`)
      }
      .width('100%')
      .height(420)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .borderRadius({ topLeft: 16, topRight: 16 })
  }
}
