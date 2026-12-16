import { ChatRoomModule } from 'chatuikit';
import { MMKV } from '@tencent/mmkv';
import { AllowType, LoginStore, UserProfile, Gender, LoginState } from '@tencentcloud/atomicxcore';
import { ImageSizeUtil, ThemeState, Log, Toast, TextUtils, ToastType, Avatar, AvatarSize , AvatarContentType,AvatarShape, AppBuilderConfig, BackButton, PageNavBar, ActionSheet, ActionItem, Switch, SwitchSize, LanguageState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import router from '@ohos.router';
import DemoConstants from '../utils/DemoConstants';
import { i18n } from '@kit.LocalizationKit';
import systemDateTime from '@ohos.systemDateTime';
import { Configuration, LengthMetrics, ImmersiveMode, LevelMode } from '@kit.ArkUI';
import { Want, common } from '@kit.AbilityKit';
import { ThemeMode } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import { AvatarSelector } from '@tencentcloud/atomicx/src/main/ets/chatsetting/Index';
import { TIMPushInterfaces, clearPendingOfflinePush } from '../push/TIMPushInterfaces';

// Brand-colored (WeChat green) entry icons follow the custom primary color.
const BRAND_TINTED_SETTING_ICONS: string[] = ['settings_palette.svg', 'settings_read.svg', 'settings_voice.svg'];

interface ProfileDetailRouteParams {
  onProfileUpdated?: () => void;
}

interface DetailItemParams {
  title: Resource;
  value: string | Resource;
  clickable: boolean;
  onClick?: () => void;
  showDivider?: boolean;
}

export class LanguageListItem {
  id: string = '';
  name: string = '';
  selected: boolean = false;

  constructor(id: string, name: string, selected: boolean) {
    this.id = id;
    this.name = name;
    this.selected = selected;
  }
}

export interface LanguageListRouteParams {
  title: ResourceStr;
  items: LanguageListItem[];
  onSelect: (id: string) => void;
}

enum SettingsCompletionAction {
  LOGOUT,
  UPDATE_ALLOW_TYPE,
  UPDATE_NICKNAME,
  UPDATE_SIGNATURE,
  UPDATE_GENDER,
  UPDATE_BIRTHDAY,
  UPDATE_AVATAR
}

class SettingsCompletionHandler {
  private settingsPage?: SettingsPage;
  private settingItemView?: SettingItemView;
  private profileDialog?: ProfileDetailPage;
  private action: SettingsCompletionAction = SettingsCompletionAction.LOGOUT;
  private allowType: AllowType = AllowType.ALLOW_ANY;
  private nickname: string = '';
  private signature: string = '';
  private gender: Gender = Gender.UNKNOWN;
  private birthday: number = 0;
  private avatarURL: string = '';

  constructor(action: SettingsCompletionAction) {
    this.action = action;
  }

  setSettingsPage(page: SettingsPage): SettingsCompletionHandler {
    this.settingsPage = page;
    return this;
  }

  setSettingItemView(view: SettingItemView): SettingsCompletionHandler {
    this.settingItemView = view;
    return this;
  }

  setProfileDialog(dialog: ProfileDetailPage): SettingsCompletionHandler {
    this.profileDialog = dialog;
    return this;
  }

  setAllowType(allowType: AllowType): SettingsCompletionHandler {
    this.allowType = allowType;
    return this;
  }

  setNickname(nickname: string): SettingsCompletionHandler {
    this.nickname = nickname;
    return this;
  }

  setSignature(signature: string): SettingsCompletionHandler {
    this.signature = signature;
    return this;
  }

  setGender(gender: Gender): SettingsCompletionHandler {
    this.gender = gender;
    return this;
  }

  setBirthday(birthday: number): SettingsCompletionHandler {
    this.birthday = birthday;
    return this;
  }

  setAvatarURL(avatarURL: string): SettingsCompletionHandler {
    this.avatarURL = avatarURL;
    return this;
  }

  onSuccess(): void {
    switch (this.action) {
      case SettingsCompletionAction.LOGOUT:
        this.settingsPage?.onLogoutSuccess();
        break;
      case SettingsCompletionAction.UPDATE_ALLOW_TYPE:
        this.settingItemView?.onUpdateAllowTypeSuccess(this.allowType);
        break;
      case SettingsCompletionAction.UPDATE_NICKNAME:
        this.profileDialog?.onUpdateNicknameSuccess(this.nickname);
        break;
      case SettingsCompletionAction.UPDATE_SIGNATURE:
        this.profileDialog?.onUpdateSignatureSuccess(this.signature);
        break;
      case SettingsCompletionAction.UPDATE_GENDER:
        this.profileDialog?.onUpdateGenderSuccess(this.gender);
        break;
      case SettingsCompletionAction.UPDATE_BIRTHDAY:
        this.profileDialog?.onUpdateBirthdaySuccess(this.birthday);
        break;
      case SettingsCompletionAction.UPDATE_AVATAR:
        this.profileDialog?.onUpdateAvatarSuccess(this.avatarURL);
        break;
    }
  }

  onFailure(code: number, desc: string): void {
    switch (this.action) {
      case SettingsCompletionAction.LOGOUT:
        this.settingsPage?.onLogoutFailure(code, desc);
        break;
      case SettingsCompletionAction.UPDATE_ALLOW_TYPE:
        this.settingItemView?.onUpdateAllowTypeFailure(code, desc);
        break;
      default:
        this.profileDialog?.onUpdateProfileFailure(code, desc);
        break;
    }
  }
}

class LanguageModel {
  languageID: string = "";
  languageName: string = "";
  selected: boolean = false;

  constructor(languageID: string, languageName: string, selected: boolean = false) {
    this.languageID = languageID;
    this.languageName = languageName;
    this.selected = selected;
  }
}

class TranslateLanguageModel {
  languageCode: string = "";
  languageName: string = "";
  selected: boolean = false;

  constructor(languageCode: string, languageName: string, selected: boolean = false) {
    this.languageCode = languageCode;
    this.languageName = languageName;
    this.selected = selected;
  }
}

@Component
@Preview
@Entry
export struct SettingsPage {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State loginState: LoginState = LoginStore.shared().state;
  @State loginUserInfo?: UserProfile = LoginStore.shared().state.loginUserInfo;
  navPathStack?: NavPathStack;
  private logoutConfirmController?: CustomDialogController;

  aboutToAppear() {
    this.refreshSelfInfo();
  }

  private refreshSelfInfo(): void {
    this.loginUserInfo = LoginStore.shared().state.loginUserInfo;
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          SelfInfoView({
            loginUserInfo: this.loginUserInfo,
            onProfileClick: () => {
              this.showProfileDetailDialog();
            }
          })
          SettingItemView({
            loginState: this.loginState,
            navPathStack: this.navPathStack
          })
          Text($r("app.string.demo_logout_button_name"))
            .fontColor(this.themeState.colors.textColorError)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .textAlign(TextAlign.Center)
            .backgroundColor(this.themeState.colors.bgColorOperate)
            .width('100%')
            .height(50)
            .margin({ top: 8, bottom: 8 })
            .onClick(() => {
              this.showLogoutConfirmSheet();
            })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
  }

  // 06-14: logout asks for confirmation with the same bottom action sheet as 04-03 (leave group).
  // Cancel / mask tap / back key only close the sheet.
  private showLogoutConfirmSheet(): void {
    const options: ActionItem[] = [
      { text: $r('app.string.demo_logout_button_name'), value: 'logout', isDestructive: true }
    ];
    this.logoutConfirmController = new CustomDialogController({
      builder: ActionSheet({
        title: $r('app.string.demo_logout_confirm_message'),
        options: options,
        controller: this.logoutConfirmController,
        showCancel: true,
        cancelText: $r('app.string.cancel'),
        onActionSelected: (item: ActionItem) => {
          if (item.value === 'logout') {
            this.performLogout();
          }
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      autoCancel: true,
      maskColor: this.themeState.colors.bgColorMask,
      levelMode: LevelMode.EMBEDDED,
      immersiveMode: ImmersiveMode.EXTEND
    });
    this.logoutConfirmController.open();
  }

  private async performLogout(): Promise<void> {
    if (!await ChatRoomModule.prepareForLogout()) {
      return;
    }
    const handler = new SettingsCompletionHandler(SettingsCompletionAction.LOGOUT).setSettingsPage(this);
    LoginStore.shared().logout()
      .then(() => { ChatRoomModule.resetAccount(); handler.onSuccess(); })
      .catch((reason: Object) => {
        let code = 0;
        let desc = String(reason);
        if (reason instanceof Error) { desc = reason.message; }
        handler.onFailure(code, desc);
      });
  }

  onLogoutSuccess(): void {
    let mmkv = MMKV.defaultMMKV();
    mmkv.removeValueForKey(DemoConstants.AUTO_LOGIN);
    mmkv.removeValueForKey(DemoConstants.LOGIN_USER_SIG);
    clearPendingOfflinePush();
    TIMPushInterfaces.unRegisterPush();
    router.clear();
    router.replaceUrl({ url: "pages/LoginPage" });
  }

  onLogoutFailure(code: number, desc: string): void {
    Log.e("Profile", "logout failed, " + code + ", " + desc);
  }

  private showProfileDetailDialog() {
    if (this.navPathStack) {
      const params: ProfileDetailRouteParams = {
        onProfileUpdated: () => {
          this.refreshSelfInfo();
        }
      };
      this.navPathStack.pushPathByName('profileDetail', params, true);
    }
  }
}

@Component
struct SelfInfoView {
  @Prop loginUserInfo?: UserProfile;
  onProfileClick?: () => void;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();

  build() {
    Row() {
      Avatar({
        content: {
          type: AvatarContentType.Image,
          url: this.loginUserInfo?.avatarURL,
          name: TextUtils.getAvatarLetter(this.loginUserInfo?.nickname || this.loginUserInfo?.userID) || '',
        },
        avatarSize: AvatarSize.XL,
        shape: AvatarShape.RoundedRectangle
      })

      Column() {
        Text(this.loginUserInfo?.nickname || this.loginUserInfo?.userID)
          .fontSize(22)
          .fontColor(this.themeState.colors.textColorPrimary)
          .fontWeight(600)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(`ID：${this.loginUserInfo?.userID || ''}`)
          .fontColor(this.themeState.colors.textColorSecondary)
          .fontSize(15)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 6 })

        Row() {
          Text($r("app.string.demo_profile_signature_label"))
            .fontColor(this.themeState.colors.textColorSecondary)
            .fontSize(14)

          Text(this.loginUserInfo?.selfSignature ||
            TextUtils.getResourceString($r('app.string.no_self_signature')))
            .fontColor(this.themeState.colors.textColorSecondary)
            .fontSize(14)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: 6 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 16 })

      Image($rawfile("settings_chevron.svg"))
        .width(16)
        .height(16)
    }
    .width('100%')
    .padding({ top: 44, bottom: 24, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.themeState.colors.bgColorOperate)
    .margin({ bottom: 8 })
    .onClick(() => {
      this.onProfileClick?.();
    })
  }
}

@Component
struct SettingItemView {
  @State themeSelectVisible: boolean = false;
  @State friendRequestVisible: boolean = false;
  @State currentAllowType: AllowType = AllowType.ALLOW_ANY;
  @State currentAllowTypeText: string | Resource = '';
  @State currentThemeText: string | Resource= '';
  @State currentLanguageText: string | Resource = '';
  @State currentTranslateLanguageText: string = '';
  @Prop @Watch('onLoginStateChange') loginState: LoginState;
  navPathStack?: NavPathStack;
  @StorageLink('themeVersion') themeVersion: number = 0;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State enableReadReceipt: boolean = AppBuilderConfig.getInstance().enableReadReceipt;
  
  // Language models array
  @State languageModels: LanguageModel[] = [];
  // Translate language models array
  @State translateLanguageModels: TranslateLanguageModel[] = [];
  dialogController?: CustomDialogController;

  private ensureThemeDialog(): CustomDialogController {
    if (!this.dialogController) {
      this.dialogController = new CustomDialogController({
        builder: ActionSheet({
          title: $r('app.string.demo_theme_button_name'),
          controller: this.dialogController,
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
              case 'system':
                this.themeState.setThemeMode(ThemeMode.system);
                break;
            }
            this.themeSelectVisible = false;
            this.currentThemeText = this.getThemeText(this.themeState.currentMode);
          },
          onDismiss: () => {
            this.themeSelectVisible = false;
          }
        }),
        cancel: () => {
          this.themeSelectVisible = false;
        },
        autoCancel: true,
        alignment: DialogAlignment.Bottom,
        customStyle: true,
        maskColor: 'rgba(0, 0, 0, 0.6)'
      });
    }
    return this.dialogController as CustomDialogController;
  }

  friendRequestDialogController?: CustomDialogController;

  private ensureFriendRequestDialog(): CustomDialogController {
    if (!this.friendRequestDialogController) {
      this.friendRequestDialogController = new CustomDialogController({
        builder: ActionSheet({
          controller: this.friendRequestDialogController,
          options: [
            { text: $r('app.string.friend_request_allow_any'), value: AllowType.ALLOW_ANY },
            { text: $r('app.string.friend_request_deny_any'), value: AllowType.DENY_ANY },
            { text: $r('app.string.friend_request_need_confirm'), value: AllowType.NEED_CONFIRM }
          ],
          cancelText: $r('app.string.cancel'),
          onActionSelected: (item: ActionItem) => {
            this.updateAllowType(item.value as AllowType);
            this.friendRequestVisible = false;
          },
          onDismiss: () => {
            this.friendRequestVisible = false;
          }
        }),
        cancel: () => {
          this.friendRequestVisible = false;
        },
        autoCancel: true,
        alignment: DialogAlignment.Bottom,
        customStyle: true,
        maskColor: 'rgba(0, 0, 0, 0.6)'
      });
    }
    return this.friendRequestDialogController as CustomDialogController;
  }

  private openLanguageList() {
    this.updateLanguageSelection();
    const params: LanguageListRouteParams = {
      title: $r('app.string.demo_switch_language_button_name'),
      items: this.languageModels.map((model: LanguageModel): LanguageListItem =>
      new LanguageListItem(model.languageID, model.languageName, model.selected)),
      onSelect: (id: string) => {
        this.updateLanguage(id);
      }
    };
    this.navPathStack?.pushPathByName('languageList', params, true);
  }

  private translateLanguageDialogController?: CustomDialogController;

  private openTranslateLanguageDialog() {
    this.updateTranslateLanguageSelection();
    this.translateLanguageDialogController = new CustomDialogController({
      builder: ActionSheet({
        controller: this.translateLanguageDialogController,
        options: this.translateLanguageModels.map((model: TranslateLanguageModel): ActionItem => {
          return { text: model.languageName, value: model.languageCode, isSelected: model.selected };
        }),
        cancelText: $r('app.string.cancel'),
        onActionSelected: (item: ActionItem) => {
          this.updateTranslateLanguage(item.value as string);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)'
    });
    this.translateLanguageDialogController.open();
  }

  aboutToAppear() {
    this.initializeLanguageModels();
    this.initializeTranslateLanguageModels();
    this.updateStatusTexts();
  }


  private initializeLanguageModels() {
    this.languageModels = [
      new LanguageModel("zh-CN", "简体中文"),
      new LanguageModel("zh-Hant", "繁體中文"),
      new LanguageModel("en-US", "English"),
      new LanguageModel("ar-SA", "العربية")
    ];
    this.updateLanguageSelection();
  }

  private initializeTranslateLanguageModels() {
    this.translateLanguageModels = [
      new TranslateLanguageModel("zh", "简体中文"),
      new TranslateLanguageModel("zh-TW", "繁體中文"),
      new TranslateLanguageModel("en", "English"),
      new TranslateLanguageModel("ja", "日本語"),
      new TranslateLanguageModel("ko", "한국어"),
      new TranslateLanguageModel("fr", "Français"),
      new TranslateLanguageModel("es", "Español"),
      new TranslateLanguageModel("it", "Italiano"),
      new TranslateLanguageModel("de", "Deutsch"),
      new TranslateLanguageModel("tr", "Türkçe"),
      new TranslateLanguageModel("ru", "Русский"),
      new TranslateLanguageModel("pt", "Português"),
      new TranslateLanguageModel("vi", "Tiếng Việt"),
      new TranslateLanguageModel("id", "Bahasa Indonesia"),
      new TranslateLanguageModel("th", "ภาษาไทย"),
      new TranslateLanguageModel("ms", "Bahasa Melayu"),
      new TranslateLanguageModel("hi", "हिन्दी")
    ];
    this.updateTranslateLanguageSelection();
  }

  private updateLanguageSelection() {
    const currentLang = this.getCurrentLanguage().toLowerCase();
    this.languageModels.forEach(model => {
      const languageID = model.languageID.toLowerCase();
      if (languageID === 'zh-hant') {
        model.selected = currentLang.includes('hant') || currentLang === 'zh-tw' || currentLang === 'zh-hk' || currentLang === 'zh-mo';
      } else if (languageID === 'zh-cn') {
        model.selected = currentLang === 'zh' || (currentLang.startsWith('zh') && !currentLang.includes('hant') && currentLang !== 'zh-tw' && currentLang !== 'zh-hk' && currentLang !== 'zh-mo');
      } else {
        model.selected = currentLang === languageID || currentLang.startsWith(languageID.split('-')[0]);
      }
    });
  }

  private updateTranslateLanguageSelection() {
    const currentLang = this.getCurrentTranslateLanguage();
    this.translateLanguageModels.forEach(model => {
      model.selected = (model.languageCode === currentLang);
    });
  }

  onLoginStateChange() {
    // This will be called when loginState changes
    this.updateStatusTexts();
  }

  private getCurrentAllowType(): AllowType {
    return this.loginState.loginUserInfo?.allowType ?? AllowType.ALLOW_ANY;
  }

  private updateStatusTexts() {
    // Update allow type text
    const allowType = this.getCurrentAllowType();
    this.currentAllowType = allowType;
    this.currentAllowTypeText = this.getAllowTypeText(allowType);
    // Update theme text
    this.currentThemeText = this.getThemeText(this.themeState.currentMode);
    // Update language text
    this.currentLanguageText = this.getLanguageText(this.getCurrentLanguage());
    // Update translate language text
    this.currentTranslateLanguageText = this.getTranslateLanguageText(this.getCurrentTranslateLanguage());
  }

  build() {
    Column() {
      Column() {
        SettingItem({
          icon: 'settings_theme.svg',
          text: $r("app.string.demo_theme_button_name"),
          status: this.currentThemeText
        })
          .onClick(() => {
            this.ensureThemeDialog().open();
            this.themeSelectVisible = true;
          })

        SettingItem({
          icon: 'settings_language.svg',
          text: $r("app.string.demo_switch_language_button_name"),
          status: this.currentLanguageText
        })
          .onClick(() => {
            this.openLanguageList();
          })

        SettingItem({
          icon: 'settings_palette.svg',
          text: $r("app.string.demo_theme_color_item"),
          dotColor: this.themeVersion >= 0 ? (this.themeState.currentPrimaryColor ?? '#07C160') : '#07C160',
          showDivider: false
        })
          .onClick(() => {
            this.navPathStack?.pushPathByName('themeColor', null, true);
          })
      }
      .width('100%')
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .margin({ bottom: 8 })

      Column() {
        SettingItem({
          icon: 'settings_friend.svg',
          text: $r("app.string.friend_request_setting"),
          status: this.currentAllowTypeText
        })
          .onClick(() => {
            this.ensureFriendRequestDialog().open();
            this.friendRequestVisible = true;
          })

        SettingSwitchItem({
          icon: 'settings_read.svg',
          text: $r("app.string.setting_message_read_receipt"),
          description: this.enableReadReceipt ?
            $r('app.string.MeMessageReadStatusOpenDesc') : $r('app.string.MeMessageReadStatusCloseDesc'),
          isOn: this.enableReadReceipt,
          onToggle: (isOn: boolean) => {
            this.enableReadReceipt = isOn;
            AppBuilderConfig.getInstance().setEnableReadReceipt(isOn);
          }
        })

        SettingItem({
          icon: 'settings_translate.svg',
          text: $r("app.string.translate_target_language_setting"),
          status: this.currentTranslateLanguageText,
          showDivider: false
        })
          .onClick(() => {
            this.openTranslateLanguageDialog();
          })
      }
      .width('100%')
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .margin({ bottom: 8 })

      Column() {
        SettingItem({ icon: 'settings_about.svg', text: $r("app.string.demo_about_button_name"), showDivider: false })
          .onClick(() => {
            this.navPathStack?.pushPathByName('about', null, true);
          })
      }
      .width('100%')
      .backgroundColor(this.themeState.colors.bgColorOperate)
    }
    .width('100%')
  }

  private restartApplication() {
    try {
      const context = getContext() as common.UIAbilityContext;


      setTimeout(() => {

        context.terminateSelf().then(() => {
          console.info('Application terminated successfully');

          context.startAbility({
            bundleName: context.applicationInfo.name,
            abilityName: 'EntryAbility'
          }).then(() => {
            console.info('Application restarted successfully');
          }).catch((error: Error) => {
            console.error('Failed to restart application:', error);
          });
        }).catch((error: Error) => {
          console.error('Failed to terminate application:', error);
          this.fallbackRestart();
        });
      }, 500);

    } catch (error) {
      console.error('Error during application restart:', error);
      this.fallbackRestart();
    }
  }

  private fallbackRestart() {
    try {

      router.clear();


      router.replaceUrl({
        url: 'pages/SplashScreenPage'
      }).then(() => {
        console.info('Page reloaded successfully');
      }).catch((error: Error) => {
        console.error('Failed to reload page:', error);
      });

    } catch (error) {
      console.error('Fallback restart failed:', error);
    }
  }

  private updateAllowType(allowType: AllowType) {
    if (this.loginState.loginUserInfo) {
      const updatedUserInfo = new UserProfile();
      updatedUserInfo.allowType = allowType;

      LoginStore.shared().setSelfInfo(updatedUserInfo)
        .then(() => {
          const handler = new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_ALLOW_TYPE)
            .setSettingItemView(this)
            .setAllowType(allowType);
          handler.onSuccess();
        })
        .catch((reason: Object) => {
          let code = 0;
          let desc = String(reason);
          if (reason instanceof Error) { desc = reason.message; }
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_ALLOW_TYPE)
            .setSettingItemView(this)
            .setAllowType(allowType)
            .onFailure(code, desc);
        });
    }
  }

  onUpdateAllowTypeSuccess(allowType: AllowType): void {
    const allowTypeText = this.getAllowTypeText(allowType);
    this.currentAllowType = allowType;
    this.currentAllowTypeText = allowTypeText;
    Toast.success(allowTypeText, this.getUIContext());
  }

  onUpdateAllowTypeFailure(code: number, desc: string): void {
    console.error('Failed to update allowType:', code, desc);
    Toast.error($r('app.string.friend_request_update_failed'), this.getUIContext());
  }

  private getAllowTypeText(allowType: AllowType): Resource {
    switch (allowType) {
      case AllowType.ALLOW_ANY:
        return $r('app.string.friend_request_allow_any');
      case AllowType.NEED_CONFIRM:
        return $r('app.string.friend_request_need_confirm');
      case AllowType.DENY_ANY:
        return $r('app.string.friend_request_deny_any');
      default:
        return $r('app.string.friend_request_need_confirm');
    }
  }

  private getThemeText(themeMode: ThemeMode): string | Resource {
    switch (themeMode) {
      case ThemeMode.light:
        return $r('app.string.theme_light');
      case ThemeMode.dark:
        return $r('app.string.theme_dark');
      case ThemeMode.system:
        return $r('app.string.theme_system');
      default:
        return $r('app.string.theme_system');
    }
  }

  private getCurrentLanguage(): string {
    let mmkv = MMKV.defaultMMKV();
    let currentLanguage = mmkv.decodeString("currentLanguage") ?? Configuration.getLocale().language;
    let preferredLanguage = i18n.System.getAppPreferredLanguage();
    if (preferredLanguage && preferredLanguage.length > 0) {
      currentLanguage = preferredLanguage;
    } else {
      currentLanguage = Configuration.getLocale().language;
    }
    return currentLanguage;
  }

  private getLanguageModel(language: string): LanguageModel | undefined {
    const normalizedLanguage: string = language.toLowerCase();
    if (normalizedLanguage.includes('hant') || normalizedLanguage === 'zh-tw' ||
      normalizedLanguage === 'zh-hk' || normalizedLanguage === 'zh-mo') {
      return this.languageModels.find((model: LanguageModel): boolean => model.languageID === 'zh-Hant');
    }
    if (normalizedLanguage === 'zh' || normalizedLanguage.startsWith('zh-')) {
      return this.languageModels.find((model: LanguageModel): boolean => model.languageID === 'zh-CN');
    }
    return this.languageModels.find((model: LanguageModel): boolean =>
      normalizedLanguage === model.languageID.toLowerCase() ||
      normalizedLanguage.startsWith(`${model.languageID.split('-')[0].toLowerCase()}-`)
    );
  }

  private getLanguageResource(model: LanguageModel | undefined): Resource {
    switch (model?.languageID) {
      case 'zh-CN':
        return $r('app.string.language_chinese');
      case 'zh-Hant':
        return $r('app.string.language_traditional');
      case 'en-US':
        return $r('app.string.language_english');
      case 'ar-SA':
        return $r('app.string.language_arabic');
      default:
        return $r('app.string.language_chinese');
    }
  }

  private getDisplayLanguageText(language: string): Resource {
    return this.getLanguageResource(this.getLanguageModel(language));
  }

  private getLanguageText(language: string): Resource {
    return this.getLanguageResource(this.getLanguageModel(language));
  }

  private updateLanguage(language: string) {
    let appContext = getContext().getApplicationContext();
    let mmkv = MMKV.defaultMMKV();

    mmkv.encodeString("currentLanguage", language);

    try {
      appContext.setLanguage(language);
      i18n.System.setAppPreferredLanguage(language);
      console.info("Configuration.getLocale().language ", Configuration.getLocale().language);
      console.info(`App preferred language set to: ${language}`);

      // Notify LanguageState to update layout direction
      LanguageState.getInstance().updateLanguage(language);

      // Update language selection and text immediately for UI display
      this.updateLanguageSelection();
      this.currentLanguageText = this.getDisplayLanguageText(language);

      // this.restartApplication();

    } catch (error) {
      console.error('Failed to set app preferred language:', error);
    }
  }

  private getCurrentTranslateLanguage(): string {
    return AppBuilderConfig.getInstance().getTranslateTargetLanguage();
  }

  private getTranslateLanguageText(languageCode: string): string {
    const model = this.translateLanguageModels.find(m => m.languageCode === languageCode);
    return model ? model.languageName : '';
  }

  private updateTranslateLanguage(languageCode: string) {
    AppBuilderConfig.getInstance().setTranslateTargetLanguage(languageCode);
    this.updateTranslateLanguageSelection();
    this.currentTranslateLanguageText = this.getTranslateLanguageText(languageCode);
    console.log(`[SettingsPage] Translate target language updated to: ${languageCode}`);
  }


}

@Component
struct SettingSwitchItem {
  icon: string = '';
  text: string | Resource = "";
  description?: string | Resource = undefined;
  @Prop isOn: boolean = false;
  showDivider: boolean = true;
  onToggle?: (isOn: boolean) => void;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();

  build() {
    Column() {
      Row() {
        if (BRAND_TINTED_SETTING_ICONS.indexOf(this.icon) >= 0) {
          Image($rawfile(this.icon))
            .width(22)
            .height(22)
            .margin({ left: 16, right: 14 })
            .fillColor(this.themeState.colors.buttonColorPrimaryDefault)
        } else {
          Image($rawfile(this.icon))
            .width(22)
            .height(22)
            .margin({ left: 16, right: 14 })
        }

        Text(this.text)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .layoutWeight(1)

        Row() {
          Switch({
            checked: this.isOn,
            size: SwitchSize.XL,
            onCheckedChange: (isOn: boolean) => {
              this.onToggle?.(isOn);
            }
          })
        }
        .margin({ right: 16 })
      }
      .width('100%')
      .height(50)

      if (this.description) {
        Text(this.description)
          .fontSize(13)
          .fontColor(this.themeState.colors.textColorTertiary)
          .padding({ left: 52, right: 16, bottom: 12 })
          .width('100%')
      }

      if (this.showDivider) {
        Divider()
          .strokeWidth(0.5)
          .color(this.themeState.colors.strokeColorSecondary)
          .margin({ left: 52 })
      }
    }
  }
}

@Component
struct SettingItem {
  icon: string = '';
  text: string | Resource = "";
  @Prop status?: string | Resource = undefined;
  @Prop dotColor?: string = undefined;
  showDivider: boolean = true;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();

  build() {
    Column() {
      Row() {
        if (BRAND_TINTED_SETTING_ICONS.indexOf(this.icon) >= 0) {
          Image($rawfile(this.icon))
            .width(22)
            .height(22)
            .margin({ left: 16, right: 14 })
            .fillColor(this.themeState.colors.buttonColorPrimaryDefault)
        } else {
          Image($rawfile(this.icon))
            .width(22)
            .height(22)
            .margin({ left: 16, right: 14 })
        }

        Text(this.text)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .layoutWeight(1)

        if (this.dotColor) {
          Circle()
            .width(20)
            .height(20)
            .fill(this.dotColor)
            .margin({ right: 8 })
        }

        Text(this.status)
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorSecondary)
          .margin({ right: 4 })
          .textAlign(TextAlign.End)

        Image($rawfile("settings_chevron.svg"))
          .width(16)
          .height(16)
          .margin({ right: 16 })
      }
      .width('100%')
      .height(50)

      if (this.showDivider) {
        Divider()
          .strokeWidth(0.5)
          .color(this.themeState.colors.strokeColorSecondary)
          .margin({ left: 52 })
      }
    }
  }
}

@Component
export struct LanguageListPage {
  title: ResourceStr = '';
  items: LanguageListItem[] = [];
  onSelect?: (id: string) => void;
  onClose?: () => void;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();

  build() {
    Column() {
      PageNavBar({
        title: this.title,
        onBack: () => {
          this.onClose?.();
        }
      })

      Scroll() {
        Column() {
          ForEach(this.items, (item: LanguageListItem, index: number) => {
            Column() {
              Row() {
                Text(item.name)
                  .fontSize(17)
                  .fontColor(this.themeState.colors.textColorPrimary)
                  .direction(this.languageState.getLayoutDirection() === LayoutDirection.RTL ? Direction.Rtl :
                  Direction.Ltr)
                  .layoutWeight(1)

                if (item.selected) {
                  Image($rawfile('settings_check.svg'))
                    .width(20)
                    .height(20)
                }
              }
              .width('100%')
              .height(52)
              .padding({ left: 16, right: 16 })
              .onClick(() => {
                this.onSelect?.(item.id);
                this.onClose?.();
              })

              if (index < this.items.length - 1) {
                Divider()
                  .strokeWidth(0.5)
                  .color(this.themeState.colors.strokeColorSecondary)
                  .margin({ left: 16 })
              }
            }
          }, (item: LanguageListItem) => item.id)
        }
        .width('100%')
        .backgroundColor(this.themeState.colors.bgColorOperate)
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
export struct ProfileDetailPage {
  @State nickname: string = '';
  @State avatarURL: string = '';
  @State selfSignature: string = '';
  @State gender: Gender = Gender.UNKNOWN;
  @State birthday: number = 0;
  @State showNicknameDialog: boolean = false;
  @State showSignatureDialog: boolean = false;
  @State showGenderDialog: boolean = false;
  @State showBirthdayPicker: boolean = false;
  @State showAvatarSelector: boolean = false;
  // Reactive display texts
  @State displaySignature: string = '';
  @State displayGender: string | Resource = '';
  @State displayBirthday: string = '';
  onClose?: () => void;
  onProfileUpdated?: () => void;
  @State loginStore: LoginStore = LoginStore.shared();
  @State @Watch('onLoginStateChange') loginState?: LoginState = this.loginStore.state;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();

  private nicknameDialogController?: CustomDialogController;
  private signatureDialogController?: CustomDialogController;
  private genderDialogController?: CustomDialogController;
  private birthdayDialogController?: CustomDialogController;

  aboutToAppear() {
    // Initialize with current user info
    const loginUserInfo = this.loginState?.loginUserInfo;
    if (loginUserInfo) {
      this.nickname = loginUserInfo.nickname || '';
      this.avatarURL = loginUserInfo.avatarURL || '';
      this.selfSignature = loginUserInfo.selfSignature || '';
      this.gender = loginUserInfo.gender || Gender.UNKNOWN;
      this.birthday = loginUserInfo.birthday || 0;
    }
    this.updateDisplayTexts();
  }

  onLoginStateChange() {
    // Called when loginState changes - update display texts
    console.log('[ProfileDetailDialog] loginState changed, updating display texts');
    const loginUserInfo = this.loginState?.loginUserInfo;
    
    // Sync local state with new loginState
    if (loginUserInfo) {
      this.nickname = loginUserInfo.nickname || '';
      this.avatarURL = loginUserInfo.avatarURL || '';
      this.selfSignature = loginUserInfo.selfSignature || '';
      this.gender = loginUserInfo.gender || Gender.UNKNOWN;
      this.birthday = loginUserInfo.birthday || 0;
    }
    
    this.updateDisplayTexts();
  }

  private updateDisplayTexts() {
    // Update reactive display texts using loginState data directly
    const loginUserInfo = this.loginState?.loginUserInfo;
    
    // Force update each display text separately to ensure reactivity
    const newSignature = loginUserInfo?.selfSignature || '';
    const newGender = this.getGenderTextFromValue(loginUserInfo?.gender || Gender.UNKNOWN);
    const newBirthday = this.getBirthdayTextFromValue(loginUserInfo?.birthday || 0);
    
    // Only update if values actually changed
    if (this.displaySignature !== newSignature) {
      this.displaySignature = newSignature;
      console.log('[ProfileDetailDialog] Signature updated to:', newSignature);
    }
    
    if (this.displayGender !== newGender) {
      this.displayGender = newGender;
      console.log('[ProfileDetailDialog] Gender updated to:', newGender);
    }
    
    if (this.displayBirthday !== newBirthday) {
      this.displayBirthday = newBirthday;
      console.log('[ProfileDetailDialog] Birthday updated to:', newBirthday);
    }
    
    console.log('[ProfileDetailDialog] Display texts state:', {
      signature: this.displaySignature,
      gender: this.displayGender,
      birthday: this.displayBirthday,
      rawData: loginUserInfo
    });
  }

  aboutToDisappear() {
    // Clean up dialog controllers
    this.nicknameDialogController = undefined;
    this.signatureDialogController = undefined;
    this.genderDialogController = undefined;
    this.birthdayDialogController = undefined;
  }

  build() {
    Column() {
      PageNavBar({
        title: $r('app.string.profile_details'),
        onBack: () => {
          this.onClose?.();
        }
      })

      Column() {
        this.buildAvatarItem()
        this.buildDetailItem({
          title: $r('app.string.profile_nickname'),
          value: this.nickname,
          clickable: true,
          onClick: () => {
            this.showNicknameEditDialog();
          }
        })
        this.buildDetailItem({
          title: $r('app.string.profile_account'),
          value: this.loginState?.loginUserInfo?.userID || '',
          clickable: false
        })
        this.buildDetailItem({
          title: $r('app.string.profile_signature'),
          value: this.displaySignature,
          clickable: true,
          onClick: () => {
            this.showSignatureEditDialog();
          }
        })
        this.buildDetailItem({
          title: $r('app.string.profile_gender'),
          value: this.displayGender,
          clickable: true,
          onClick: () => {
            this.showGenderSelectDialog();
          }
        })
        this.buildDetailItem({
          title: $r('app.string.profile_birthday'),
          value: this.displayBirthday || $r('app.string.unsetted'),
          clickable: true,
          onClick: () => {
            this.showBirthdayPickerDialog();
          },
          showDivider: false
        })
      }
      .width('100%')
      .backgroundColor(this.themeState.colors.bgColorOperate)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  private buildAvatarItem() {
    Column() {
      Row() {
        Text($r('app.string.profile_avatar'))
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)
          .layoutWeight(1)

        Avatar({
          content: {
            type: AvatarContentType.Image,
            url: this.avatarURL,
            name: TextUtils.getAvatarLetter(this.getNickName()) || '',
          },
          avatarSize: 56 as AvatarSize,
          shape: AvatarShape.RoundedRectangle
        })

        Image($rawfile("settings_chevron.svg"))
          .width(16)
          .height(16)
          .margin({ left: 4 })
      }
      .width('100%')
      .height(80)
      .padding({ left: 16, right: 16 })
      .onClick(() => {
        this.showAvatarPickerDialog();
      })

      Divider()
        .strokeWidth(0.5)
        .color(this.themeState.colors.strokeColorSecondary)
        .margin({ left: 16, right: 16 })
    }
  }

  @Builder
  private buildDetailItem(params: DetailItemParams) {
    Column() {
      Row() {
        Text(params.title)
          .fontSize(17)
          .fontColor(this.themeState.colors.textColorPrimary)

        Text(params.value)
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .textAlign(TextAlign.End)
          .margin({ left: 16 })

        if (params.clickable) {
          Image($rawfile("settings_chevron.svg"))
            .width(16)
            .height(16)
            .margin({ left: 4 })
        }
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .onClick(() => {
        if (params.clickable && params.onClick) {
          params.onClick();
        }
      })

      if (params.showDivider !== false) {
        Divider()
          .strokeWidth(0.5)
          .color(this.themeState.colors.strokeColorSecondary)
          .margin({ left: 16, right: 16 })
      }
    }
  }

  private getNickName(): string {
    if (this.nickname && this.nickname.length > 0) {
      return this.nickname;
    }
    return this.loginState?.loginUserInfo?.userID || '';
  }

  private getGenderTextFromValue(gender: Gender): string | Resource{
    switch (gender) {
      case Gender.MALE:
        return $r('app.string.gender_male')
      case Gender.FEMALE:
        return $r('app.string.gender_female');
      default:
        return $r('app.string.gender_unknown');
    }
  }

  private getBirthdayTextFromValue(birthday: number): string {
    if (birthday <= 0) {
      return '1970-01-01';
    }
    const date = new Date(birthday * 1000);
    return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
  }

  private showNicknameEditDialog() {
    this.nicknameDialogController = new CustomDialogController({
      builder: TextEditDialog({
        title: $r('app.string.profile_edit_name'),
        currentText: this.nickname,
        placeholder: $r('app.string.profile_edit_name'),
        helpText: $r('app.string.profile_edit_name_desc'),
        onSave: (newText: string) => {
          this.updateNickname(newText);
        },
        onCancel: () => {
          this.showNicknameDialog = false;
        }
      }),
      alignment: DialogAlignment.Center,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)'
    });
    this.nicknameDialogController.open();
    this.showNicknameDialog = true;
  }

  private showSignatureEditDialog() {
    this.signatureDialogController = new CustomDialogController({
      builder: TextEditDialog({
        title: $r('app.string.profile_edit_signature'),
        currentText: this.selfSignature,
        placeholder: $r('app.string.profile_edit_signature'),
        onSave: (newText: string) => {
          this.updateSignature(newText);
        },
        onCancel: () => {
          this.showSignatureDialog = false;
        }
      }),
      alignment: DialogAlignment.Center,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)'
    });
    this.signatureDialogController.open();
    this.showSignatureDialog = true;
  }

  private showGenderSelectDialog() {
    this.genderDialogController = new CustomDialogController({
      builder: GenderSelectDialog({
        currentGender: this.gender,
        onSelect: (gender: Gender) => {
          this.updateGender(gender);
        },
        onCancel: () => {
          this.showGenderDialog = false;
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)'
    });
    this.genderDialogController.open();
    this.showGenderDialog = true;
  }

  private updateNickname(newNickname: string) {
    const userID = this.loginState?.loginUserInfo?.userID;
    if (userID) {
      const user = new UserProfile();
      user.userID = userID;
      user.nickname = newNickname;
      
      LoginStore.shared().setSelfInfo(user)
        .then(() => {
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_NICKNAME)
            .setProfileDialog(this)
            .setNickname(newNickname)
            .onSuccess();
        })
        .catch((reason: Object) => {
          let desc = String(reason);
          if (reason instanceof Error) { desc = reason.message; }
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_NICKNAME)
            .setProfileDialog(this)
            .setNickname(newNickname)
            .onFailure(0, desc);
        });
    }
    this.showNicknameDialog = false;
  }

  private updateSignature(newSignature: string) {
    const userID = this.loginState?.loginUserInfo?.userID;
    if (userID) {
      const user = new UserProfile();
      user.userID = userID;
      user.selfSignature = newSignature;
      
      LoginStore.shared().setSelfInfo(user)
        .then(() => {
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_SIGNATURE)
            .setProfileDialog(this)
            .setSignature(newSignature)
            .onSuccess();
        })
        .catch((reason: Object) => {
          let desc = String(reason);
          if (reason instanceof Error) { desc = reason.message; }
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_SIGNATURE)
            .setProfileDialog(this)
            .setSignature(newSignature)
            .onFailure(0, desc);
        });
    }
    this.showSignatureDialog = false;
  }

  private updateGender(newGender: Gender) {
    const userID = this.loginState?.loginUserInfo?.userID;
    if (userID) {
      const user = new UserProfile();
      user.userID = userID;
      user.gender = newGender;
      
      LoginStore.shared().setSelfInfo(user)
        .then(() => {
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_GENDER)
            .setProfileDialog(this)
            .setGender(newGender)
            .onSuccess();
        })
        .catch((reason: Object) => {
          let desc = String(reason);
          if (reason instanceof Error) { desc = reason.message; }
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_GENDER)
            .setProfileDialog(this)
            .setGender(newGender)
            .onFailure(0, desc);
        });
    }
    this.showGenderDialog = false;
  }

  onUpdateNicknameSuccess(newNickname: string): void {
    this.nickname = newNickname;
    this.notifyProfileUpdated();
    Toast.show($r('app.string.update_profile_success'), ToastType.Success, this.getUIContext(), 2000);
  }

  onUpdateSignatureSuccess(newSignature: string): void {
    this.selfSignature = newSignature;
    this.notifyProfileUpdated();
    this.displaySignature = newSignature;
    Toast.show($r('app.string.update_profile_success'), ToastType.Success, this.getUIContext(), 2000);
  }

  onUpdateGenderSuccess(newGender: Gender): void {
    this.gender = newGender;
    this.notifyProfileUpdated();
    this.displayGender = this.getGenderTextFromValue(newGender);
    Toast.show($r('app.string.update_profile_success'), ToastType.Success, this.getUIContext(), 2000);
  }

  onUpdateBirthdaySuccess(newBirthday: number): void {
    this.birthday = newBirthday;
    this.notifyProfileUpdated();
    this.displayBirthday = this.getBirthdayTextFromValue(newBirthday);
    Toast.show($r('app.string.update_profile_success'), ToastType.Success, this.getUIContext(), 2000);
  }

  onUpdateAvatarSuccess(newAvatarURL: string): void {
    this.avatarURL = newAvatarURL;
    this.notifyProfileUpdated();
    Toast.show($r('app.string.update_profile_success'), ToastType.Success, this.getUIContext(), 2000);
  }

  private notifyProfileUpdated(): void {
    this.updateDisplayTexts();
    this.onProfileUpdated?.();
  }

  onUpdateProfileFailure(code: number, desc: string): void {
    Log.e("ProfileDetailDialog", "update profile failed, " + code + ", " + desc);
    Toast.show($r('app.string.update_profile_failed'), ToastType.Error, this.getUIContext(), 3000);
  }

  private showBirthdayPickerDialog() {
    // Use DatePickerDialog for birthday selection
    DatePickerDialog.show({
      start: new Date('1900-1-1'),
      end: new Date(),
      selected: this.birthday > 0 ? new Date(this.birthday * 1000) : new Date(),
      onAccept: (value: DatePickerResult) => {
        const selectedDate = new Date(value.year, value.month, value.day);
        const timestamp = Math.floor(selectedDate.getTime() / 1000);
        this.updateBirthday(timestamp);
      }
    });
  }

  private updateBirthday(newBirthday: number) {
    const userID = this.loginState?.loginUserInfo?.userID;
    if (userID) {
      const user = new UserProfile();
      user.userID = userID;
      user.birthday = newBirthday;
      
      LoginStore.shared().setSelfInfo(user)
        .then(() => {
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_BIRTHDAY)
            .setProfileDialog(this)
            .setBirthday(newBirthday)
            .onSuccess();
        })
        .catch((reason: Object) => {
          let desc = String(reason);
          if (reason instanceof Error) { desc = reason.message; }
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_BIRTHDAY)
            .setProfileDialog(this)
            .setBirthday(newBirthday)
            .onFailure(0, desc);
        });
    }
  }

  private showAvatarPickerDialog() {
    // Create user avatar URL list (1-26)
    const avatarUrls: string[] = Array.from<undefined, string>({ length: 26 }, (_: undefined, index: number): string =>
      `https://im.sdk.qcloud.com/download/tuikit-resource/avatar/avatar_${index + 1}.png`
    );

    // Create AvatarPickerDialog
    let avatarPickerController: CustomDialogController | undefined = undefined;
    
    avatarPickerController = new CustomDialogController({
      builder: AvatarPickerDialog({
        title: $r('app.string.profile_select_avatar'),
        urlList: avatarUrls,
        onConfirm: (selectedUrl: string, selectedIndex: number) => {
          this.updateAvatar(selectedUrl);
        },
        onCancel: () => {
          console.log('[ProfileDetailDialog] Avatar picker cancelled');
        },
        onClose: () => {
          // 由外部关闭对话框
          if (avatarPickerController) {
            avatarPickerController.close();
            avatarPickerController = undefined;
          }
        }
      }),
      alignment: DialogAlignment.Bottom,
      customStyle: true,
      maskColor: 'rgba(0, 0, 0, 0.6)',
      autoCancel: true,
      immersiveMode: ImmersiveMode.EXTEND,
      cancel: () => {
        console.log('[ProfileDetailDialog] Avatar picker dialog cancelled');
        avatarPickerController = undefined;
      }
    });
    
    avatarPickerController.open();
  }

  private updateAvatar(newAvatarURL: string) {
    const userID = this.loginState?.loginUserInfo?.userID;
    if (userID) {
      const user = new UserProfile();
      user.userID = userID;
      user.avatarURL = newAvatarURL;
      
      LoginStore.shared().setSelfInfo(user)
        .then(() => {
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_AVATAR)
            .setProfileDialog(this)
            .setAvatarURL(newAvatarURL)
            .onSuccess();
        })
        .catch((reason: Object) => {
          let desc = String(reason);
          if (reason instanceof Error) { desc = reason.message; }
          new SettingsCompletionHandler(SettingsCompletionAction.UPDATE_AVATAR)
            .setProfileDialog(this)
            .setAvatarURL(newAvatarURL)
            .onFailure(0, desc);
        });
    }
  }
}

@CustomDialog
struct AvatarPickerDialog {
  controller?: CustomDialogController;
  title: string | Resource = $r('app.string.profile_select_avatar');
  urlList: string[] = [];
  onConfirm?: (selectedUrl: string, selectedIndex: number) => void;
  onCancel?: () => void;
  onClose?: () => void;

  build() {
    AvatarSelector({
      title: this.title,
      urlList: this.urlList,
      onConfirm: (selectedUrl: string, selectedIndex: number) => {
        if (this.onConfirm) {
          this.onConfirm(selectedUrl, selectedIndex);
        }
        if (this.onClose) {
          this.onClose();
        }
      },
      onBack: () => {
        if (this.onClose) {
          this.onClose();
        }
        if (this.onCancel) {
          this.onCancel();
        }
      }
    })
  }
}

@CustomDialog
struct TextEditDialog {
  title: Resource = $r('app.string.edit');
  currentText: string = '';
  placeholder: Resource = $r('app.string.please_input');
  helpText?: Resource;
  onSave?: (text: string) => void;
  onCancel?: () => void;
  controller?: CustomDialogController;
  @State inputText: string = '';
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();

  aboutToAppear() {
    this.inputText = this.currentText;
  }

  build() {
    Column({ space: 20 }) {
      // Title
      Text(this.title)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.themeState.colors.textColorPrimary)

      // Input
      TextInput({ text: this.inputText, placeholder: this.placeholder })
        .width('100%')
        .height(48)
        .fontSize(16)
        .fontColor(this.themeState.colors.textColorPrimary)
        .backgroundColor(this.themeState.colors.bgColorOperate)
        .borderRadius(8)
        .padding({ left: 12, right: 12 })
        .onChange((value: string) => {
          this.inputText = value;
        })

      // Help text
      if (this.helpText) {
        Text(this.helpText)
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorSecondary)
          .width('100%')
          .textAlign(TextAlign.Start)
      }

      // Buttons
      Row({ space: 12 }) {
        Button($r('app.string.cancel'))
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorSecondary)
          .backgroundColor(this.themeState.colors.bgColorOperate)
          .borderRadius(8)
          .layoutWeight(1)
          .height(44)
          .onClick(() => {
            this.onCancel?.();
            this.controller?.close();
          })

        Button($r('app.string.confirm'))
          .fontSize(16)
          .fontColor(Color.White)
          .backgroundColor(this.themeState.colors.buttonColorPrimaryDefault)
          .borderRadius(8)
          .layoutWeight(1)
          .height(44)
          .onClick(() => {
            this.onSave?.(this.inputText);
            this.controller?.close();
          })
      }
      .width('100%')
    }
    .width(280)
    .padding(24)
    .backgroundColor(this.themeState.colors.bgColorDefault)
    .borderRadius(12)
  }
}

@CustomDialog
struct GenderSelectDialog {
  currentGender: Gender = Gender.UNKNOWN;
  onSelect?: (gender: Gender) => void;
  onCancel?: () => void;
  controller?: CustomDialogController;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();

  build() {
    Column() {
      Column() {
        this.buildGenderOption($r('app.string.gender_male'), Gender.MALE)

        Divider().height(0.5).color(this.themeState.colors.strokeColorPrimary).width('100%')

        this.buildGenderOption($r('app.string.gender_female'), Gender.FEMALE)

        Divider().height(0.5).color(this.themeState.colors.strokeColorPrimary).width('100%')

        this.buildGenderOption($r('app.string.gender_unknown'), Gender.UNKNOWN)
      }
      .backgroundColor(this.themeState.colors.bgColorDefault)
      .borderRadius(12)

      // Cancel Button
      Button($r('app.string.cancel'))
        .width('100%')
        .height(56)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.themeState.colors.buttonColorPrimaryDefault)
        .backgroundColor(this.themeState.colors.bgColorOperate)
        .borderRadius(12)
        .margin({ top: 12, bottom: 38 })
        .onClick(() => {
          this.onCancel?.();
          this.controller?.close();
        })
    }
    .width('90%')
    .backgroundColor(Color.Transparent)
  }

  @Builder
  private buildGenderOption(title: Resource, gender: Gender) {
    Text(title)
      .fontSize(17)
      .fontColor(this.themeState.colors.textColorPrimary)
      .width('100%')
      .height(56)
      .textAlign(TextAlign.Center)
      .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.onSelect?.(gender);
      this.controller?.close();
    })
  }
}