import { common } from '@kit.AbilityKit';
import { Log } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';

export class DemoUrls {
  static readonly PRIVACY: string = 'https://privacy.qq.com/document/preview/1cfe904fb7004b8ab1193a55857f7272';
  static readonly USER_AGREEMENT: string = 'https://web.sdk.qcloud.com/document/Tencent-IM-User-Agreement.html';
  static readonly PERSONAL_INFO_COLLECTION: string =
    'https://privacy.qq.com/document/preview/45ba982a1ce6493597a00f8c86b52a1e';
  static readonly THIRD_PARTY_SHARING: string =
    'https://privacy.qq.com/document/preview/dea84ac4bb88454794928b77126e9246';
  static readonly CONTACT_US: string = 'https://cloud.tencent.com/product/im';
}

export function openUrl(context: Context, url: string): void {
  (context as common.UIAbilityContext).startAbility({
    action: 'ohos.want.action.viewData',
    entities: ['entity.system.browsable'],
    uri: url
  }).catch((reason: Object) => {
    Log.e('UrlOpener', 'open url failed, ' + reason);
  });
}
