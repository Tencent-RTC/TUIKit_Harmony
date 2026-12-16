import { ChatRoomModule } from 'chatuikit';
// Vendor configuration: https://cloud.tencent.com/document/product/269/108856
// Quick integration: https://cloud.tencent.com/document/product/269/108892

import common from "@ohos.app.ability.common";
import { Want } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { MMKV } from '@tencent/mmkv';
import { LoginStatus, LoginStore } from '@tencentcloud/atomicxcore';
import { TIMPushListener, TIMPushManager, TIMPushMessage, TIMPushResult } from '@tencentcloud/timpush';
import { Log } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import { PushConfig } from '../signature/PushConfig';
import DemoConstants from '../utils/DemoConstants';
import { LoginSession } from '../utils/LoginSession';

let pushListener: TIMPushListener = {
  onMessageReceived: (data) => {
    const message = data as TIMPushMessage;
    Log.i("TIMPush","onReceiveMessage:" + message.toString());
  },
  onNotificationClicked: (data) => {
    const dataStr = data as string;
    Log.i("TIMPush","onNotificationClicked: " + dataStr);
    handleNotificationClick(dataStr);
  },
  onRevokePushMessage: (data) => {
    Log.i("TIMPush","onRevokePushMessage"+ data);
  }
}

export class TIMPushInterfaces {
  static registerPush(context: common.Context) {
    const sdkAppId = LoginSession.resolveSdkAppId();
    if (sdkAppId <= 0 || PushConfig.appKey.length === 0) {
      Log.w("TIMPush", `registerPush skipped: sdkAppId=${sdkAppId}, appKey=${PushConfig.appKey.length === 0 ? 'empty' : 'configured'}`);
      return;
    }
    TIMPushManager.getInstance()
      .registerPush(context, sdkAppId, PushConfig.appKey, PushConfig.businessID)
      .then((result) => {
        Log.i("TIMPush","registerPush success：" + result.message);
      })
      .catch((error: TIMPushResult) => {
        Log.i("TIMPush","registerPush failed" + error.code + error.message);
      })
  }

  static unRegisterPush() {
    TIMPushManager.getInstance()
      .unRegisterPush()
      .then((result) => {
        Log.i("TIMPush","unRegisterPush success："+ result.message);
      })
      .catch((error: TIMPushResult) => {
        Log.i("TIMPush","unRegisterPush failed" + error.code + error.message);
      })
  }

  static getRegistrationID() {
    TIMPushManager.getInstance()
      .getRegistrationID()
      .then((result) => {
        Log.i("TIMPush","getRegistrationID success："+ result.message);
      })
      .catch((error: TIMPushResult) => {
        Log.i("TIMPush","getRegistrationID failed" + error.code + error.message);
      })
  }

  static setRegistrationID(registrationID: string) {
    TIMPushManager.getInstance()
      .setRegistrationID(registrationID)
      .then((result) => {
        Log.i("TIMPush","setRegistrationID success：" + result.message);
      })
      .catch((error: TIMPushResult) => {
        Log.i("TIMPush","setRegistrationID failed" + error.code + error.message);
      })
  }

  static addPushListener() {
    TIMPushManager.getInstance().addPushListener(pushListener);
  }

  static handleWant(want?: Want): void {
    const rawExt = want?.parameters?.['ext'];
    if (typeof rawExt === 'string' && rawExt.trim().length > 0) {
      Log.i("TIMPush", `handleWant ext: ${rawExt}`);
      handleNotificationClick(rawExt);
    }
  }

  static removePushListener() {
    TIMPushManager.getInstance().removePushListener(pushListener);
  }

  static disablePostNotificationInForeground() {
    TIMPushManager.getInstance().disablePostNotificationInForeground(true);
  }

  static callExperimentalAPI() {
    TIMPushManager.getInstance()
      .callExperimentalAPI("setPushConfig", JSON.stringify({ "runningPlatform": 1 }))
      .then((result) => {
        Log.i("TIMPush","callExperimentalAPI success：" + result.message);
      })
      .catch((error: TIMPushResult) => {
        Log.i("TIMPush","callExperimentalAPI failed" + error.code + error.message);
      });
  }
}

const SUPPORTED_PUSH_VERSION: number = 1;
const REDIRECT_ACTION_CHAT: number = 1;
const REDIRECT_ACTION_CALL: number = 2;
const CHAT_TYPE_C2C: number = 1;
const CHAT_TYPE_GROUP: number = 2;
const DUPLICATE_CLICK_WINDOW_MS: number = 2000;

/**
 * Push notification entity data structure
 * Corresponds to the "entity" field in the notification ext
 */
export interface PushNotificationEntity {
  action?: number | string;
  content?: string;
  sender?: string;
  nickname?: string;
  faceUrl?: string;
  chatType?: number | string; // 1 = C2C (one-to-one chat), 2 = GROUP (group chat)
  version?: number | string;
}

/**
 * Parsed push notification full data structure
 */
export interface ParsedPushNotification {
  entity?: PushNotificationEntity;
}

export enum OfflinePushTargetType {
  CHAT = 'chat',
  CALL = 'call'
}

export interface OfflinePushTarget {
  type: OfflinePushTargetType;
  conversationID?: string;
  title?: string;
  avatarUrl?: string;
}

/**
 * Notification click callback function type
 * @param conversationID Conversation ID (format: c2c_{userID} or group_{groupID})
 * @param title Conversation title (sender nickname)
 * @param avatarUrl Avatar URL
 */
export type NotificationClickCallback = (conversationID: string, title: string, avatarUrl: string) => void;

export interface NotificationClickCallbacks {
  onChat: NotificationClickCallback;
  onCall?: () => void;
}

/**
 * Cached push navigation info (stored when callback is not yet registered during cold start)
 */
interface PendingOfflinePush {
  conversationID: string;
  title: string;
  avatarUrl: string;
  targetUserID: string;
}

let notificationClickCallbacks: NotificationClickCallbacks | null = null;
let pendingOfflinePush: PendingOfflinePush | null = null;
let lastHandledNotificationKey: string = '';
let lastHandledNotificationTime: number = 0;

function resolveStoredUserID(): string {
  try {
    return MMKV.defaultMMKV().decodeString(DemoConstants.LOGIN_USER_ID) ?? '';
  } catch (error) {
    Log.w("TIMPush", `Failed to read stored userID: ${error}`);
    return '';
  }
}

function resolveCurrentUserID(): string {
  const loginUserID = LoginStore.shared().state.loginUserInfo?.userID ?? '';
  if (loginUserID.length > 0) {
    return loginUserID;
  }
  return resolveStoredUserID();
}

function cancelAllNotifications(): void {
  try {
    notificationManager.cancelAll().catch((error: Object) => {
      Log.w("TIMPush", `cancelAll notifications failed: ${error}`);
    });
  } catch (error) {
    Log.w("TIMPush", `cancelAll notifications threw: ${error}`);
  }
}

function parseInteger(value: number | string | undefined | null): number | null {
  if (typeof value === 'number') {
    return Number.isInteger(value) ? value : null;
  }
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (trimmed.length === 0) {
      return null;
    }
    const parsed = Number(trimmed);
    return Number.isInteger(parsed) ? parsed : null;
  }
  return null;
}

/**
 * Set the notification click callbacks for handling offline push navigation.
 * If there is cached cold-start chat navigation info matching the logged-in account,
 * it will be consumed immediately.
 */
export function setNotificationClickCallback(callbacks: NotificationClickCallbacks): void {
  notificationClickCallbacks = callbacks;
  if (pendingOfflinePush) {
    const push = pendingOfflinePush;
    pendingOfflinePush = null;
    const currentUserID = resolveCurrentUserID();
    if (push.targetUserID.length === 0 || (currentUserID.length > 0 && push.targetUserID === currentUserID)) {
      Log.i("TIMPush", `Consuming pending offline push: ${push.conversationID}`);
      callbacks.onChat(push.conversationID, push.title, push.avatarUrl);
    } else {
      Log.w("TIMPush", `Discarding stale pending offline push for user=${push.targetUserID}, current=${currentUserID}`);
    }
  }
}

/**
 * Clear pending offline push cache without detaching listeners.
 */
export function clearPendingOfflinePush(): void {
  pendingOfflinePush = null;
}

/**
 * Clear the notification click callback and cached navigation info.
 * Called on logout / HomePage destruction to avoid stale data causing duplicate navigation.
 */
export function clearNotificationClickCallback(): void {
  Log.i("TIMPush", "Clearing notification click callback and pending navigation");
  notificationClickCallbacks = null;
  pendingOfflinePush = null;
  lastHandledNotificationKey = '';
  lastHandledNotificationTime = 0;
}

/**
 * Parse offline push ext JSON into a validated navigation target, aligned with Android OfflinePushExtInfo rules.
 */
export function parseOfflinePushTarget(ext: string): OfflinePushTarget | null {
  try {
    if (!ext || ext.trim().length === 0) {
      Log.w("TIMPush", "Notification data is empty");
      return null;
    }

    const parsed = JSON.parse(ext) as ParsedPushNotification;
    if (!parsed || !parsed.entity || typeof parsed.entity !== 'object') {
      Log.w("TIMPush", "Invalid notification data structure");
      return null;
    }

    const entity = parsed.entity;
    const version = (entity.version === undefined || entity.version === null)
      ? SUPPORTED_PUSH_VERSION
      : parseInteger(entity.version);
    if (version !== SUPPORTED_PUSH_VERSION) {
      Log.w("TIMPush", `Unsupported offline push version: ${entity.version}`);
      return null;
    }

    const action = (entity.action === undefined || entity.action === null)
      ? REDIRECT_ACTION_CHAT
      : parseInteger(entity.action);

    if (action === REDIRECT_ACTION_CALL) {
      return {
        type: OfflinePushTargetType.CALL
      };
    }

    if (action === REDIRECT_ACTION_CHAT) {
      const sender = typeof entity.sender === 'string' ? entity.sender.trim() : '';
      if (sender.length === 0) {
        Log.w("TIMPush", "Chat notification missing sender");
        return null;
      }

      const chatType = parseInteger(entity.chatType);
      let conversationID: string = '';
      if (chatType === CHAT_TYPE_C2C) {
        conversationID = `c2c_${sender}`;
      } else if (chatType === CHAT_TYPE_GROUP) {
        conversationID = `group_${sender}`;
      } else {
        Log.w("TIMPush", `Unsupported chatType: ${entity.chatType}`);
        return null;
      }

      const nickname = typeof entity.nickname === 'string' ? entity.nickname : '';
      const faceUrl = typeof entity.faceUrl === 'string' ? entity.faceUrl : '';
      Log.i("TIMPush", `Parsed chat notification: conversationID=${conversationID}, title=${nickname || sender}`);
      return {
        type: OfflinePushTargetType.CHAT,
        conversationID: conversationID,
        title: nickname.length > 0 ? nickname : sender,
        avatarUrl: faceUrl
      };
    }

    Log.w("TIMPush", `Unsupported offline push action: ${entity.action}`);
    return null;
  } catch (error) {
    Log.e("TIMPush", `Failed to parse notification: ${error}`);
    return null;
  }
}

/**
 * Handle notification click event and dispatch navigation aligned with Android Application.handleOfflinePush.
 */
function handleNotificationClick(data: string): void {
  if (!data) {
    Log.w("TIMPush", "Notification data is empty");
    return;
  }

  const now = Date.now();
  if (data === lastHandledNotificationKey && (now - lastHandledNotificationTime) < DUPLICATE_CLICK_WINDOW_MS) {
    Log.i("TIMPush", "Duplicate notification click ignored");
    return;
  }
  lastHandledNotificationKey = data;
  lastHandledNotificationTime = now;

  if (ChatRoomModule.handleNotificationClick(data)) {
    pendingOfflinePush = null;
    cancelAllNotifications();
    return;
  }

  const target = parseOfflinePushTarget(data);
  if (!target) {
    Log.w("TIMPush", "Cannot handle notification click: unsupported or invalid payload");
    return;
  }

  cancelAllNotifications();

  if (target.type === OfflinePushTargetType.CALL) {
    pendingOfflinePush = null;
    if (notificationClickCallbacks && LoginStore.shared().state.loginStatus !== LoginStatus.UNLOGIN) {
      Log.i("TIMPush", "Call notification clicked, returning to home");
      notificationClickCallbacks.onCall?.();
    } else {
      Log.i("TIMPush", "Call notification clicked before login ready, cleared pending push");
    }
    return;
  }

  const conversationID = target.conversationID ?? '';
  const title = target.title ?? '';
  const avatarUrl = target.avatarUrl ?? '';
  if (conversationID.length === 0) {
    return;
  }

  if (notificationClickCallbacks && LoginStore.shared().state.loginStatus !== LoginStatus.UNLOGIN) {
    pendingOfflinePush = null;
    Log.i("TIMPush", `Navigating to chat: conversationID=${conversationID}, title=${title}`);
    notificationClickCallbacks.onChat(conversationID, title, avatarUrl);
    return;
  }

  const targetUserID = resolveStoredUserID();
  Log.i("TIMPush", `Callback not registered yet, caching pending offline push: ${conversationID}, user=${targetUserID}`);
  pendingOfflinePush = {
    conversationID: conversationID,
    title: title,
    avatarUrl: avatarUrl,
    targetUserID: targetUserID
  };
}
