import { MMKV } from '@tencent/mmkv';
import DemoConstants from './DemoConstants';
import { SDKAPPID } from '../signature/GenerateTestUserSig';

export class LoginSession {
  static saveSdkAppId(sdkAppId: number): void {
    if (sdkAppId > 0) {
      MMKV.defaultMMKV().encodeString(DemoConstants.LOGIN_SDK_APP_ID, `${sdkAppId}`);
    }
  }

  static resolveSdkAppId(): number {
    const stored = Number(MMKV.defaultMMKV().decodeString(DemoConstants.LOGIN_SDK_APP_ID, '0'));
    return stored > 0 ? stored : SDKAPPID;
  }
}
