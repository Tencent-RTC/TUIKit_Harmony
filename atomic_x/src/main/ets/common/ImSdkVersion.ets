import { V2TIMManager } from '@tencentcloud/imsdk';

export function getImSdkVersion(): string {
  return V2TIMManager.getInstance().getVersion();
}
