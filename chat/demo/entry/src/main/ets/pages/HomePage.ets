import { EnterRoomParams, MeetingView, RoomBehavior, RoomConnectConfig } from 'tuiroomkit';
import { ProfileDetailPage, SettingsPage, LanguageListPage, LanguageListRouteParams } from './SettingsPage'
import { AboutPage, CancelAccountPage } from './AboutPage'
import { ThemeColorPage } from './ThemeColorPage'
import { ContactsPage, ChatNavDestination, ChatDestinationParams, AIAssistantPageView, ConversationsPage, ConversationUnreadClearer } from 'chatuikit'
import { AlertDialog as AtomicAlertDialog, ImageSizeUtil, ThemeState, LanguageState, BadgeControl, BadgeType, Toast, AtomicxNavigator, AtomicxPageParams, ATOMICX_PAGE_ROUTE } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';
import { UserInteractionHelper, GroupChatSetting, C2CChatSetting, GroupMemberListPage, GroupManagementView, GroupAnnouncementView } from '@tencentcloud/atomicx/src/main/ets/chatsetting/Index';
import { BlackListView, GroupListView, FriendApplicationListView, GroupApplicationListView } from '@tencentcloud/atomicx/src/main/ets/contactlist/Index';
import {
  ContactInfo,
  ContactState,
  ContactStore
} from '@tencentcloud/atomicxcore'
import {
  ConversationInfo,
  ConversationListStore,
  ConversationListState
} from '@tencentcloud/atomicxcore'
import {
  GroupState,
  GroupStore
} from '@tencentcloud/atomicxcore'
import {
  LoginEvent,
  LoginStore
} from '@tencentcloud/atomicxcore'
import { MessageInfo } from '@tencentcloud/atomicxcore'
import { UIContext } from '@ohos.arkui.UIContext'
import { promptAction, router, window, ImmersiveMode } from '@kit.ArkUI'
import { common, Want } from '@kit.AbilityKit'
import { setNotificationClickCallback, clearNotificationClickCallback, clearPendingOfflinePush } from '../push/TIMPushInterfaces';
import { TUICallKit, CallMediaType as CallKitMediaType, CallParams as CallKitParams } from '@tencentcloud/tuicallkit';
import { PublishParams, TUIEventBus, TUIObserver, NotifyParams } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index'
import { CompletionHandlerAdapter } from '@tencentcloud/atomicx/src/main/ets/basecomponent/utils/CompletionHandlers'
import { CallMediaType } from '@tencentcloud/atomicx/src/main/ets/call/common/CallStore'
import { CallMessageClickContext, ChatMessageListConfig } from '@tencentcloud/atomicx/src/main/ets/messagelist/Index'
import { ChatbotConversationControllers, ChatbotConversationPolicy } from '@tencentcloud/atomicx/src/main/ets/chatbot/Index'
import { AIAssistantAgent, AIAssistantControlMessages, AIAssistantHandoffStatus } from '@tencentcloud/atomicx/src/main/ets/aiassistant/Index'
import { SupportAgentCatalog } from '../ai/SupportAgentCatalog'
import { ChatTitleResolver } from '../chat/ChatTitleResolver'
import { ChatMeetingOverlay, ChatRoomModule, ChatRoomViewRequest } from 'chatuikit';
import { AudioRoute, CreateRoomOptions, DeviceStore } from '@tencentcloud/atomicxcore';

interface GroupSettingRouteParams {
  groupID: string;
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onGroupDelete?: () => void;
}

interface C2CSettingRouteParams {
  userID: string;
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onContactDelete?: () => void;
}

interface GroupMemberListRouteParams {
  groupID: string;
  groupName: string;
  onSendMessageClick?: (newConversationID?: string, title?: string, avatarUrl?: string) => void;
  onAddMember?: () => void;
}

interface GroupManagementRouteParams {
  groupID: string;
}

interface GroupAnnouncementRouteParams {
  groupID: string;
  onSave?: (announcement: string) => void;
}

interface ContactManagementRouteParams {
  onShowProfile?: (item: ContactInfo) => void;
}

interface ProfileDetailRouteParams {
  onProfileUpdated?: () => void;
}

class CallStartObserver implements TUIObserver {
  onNotify(event: string, _key: string | null, params: NotifyParams | null): void {
    if (event === 'call.startCall' && params?.data) {
      const data = params.data;
      const participantIds: string[] = (data['participantIds'] as string[]) ?? [];
      const mediaType: CallMediaType = (data['mediaType'] as CallMediaType) ?? CallMediaType.audio;
      if (participantIds.length === 0) {
        return;
      }
      const callKitMediaType: CallKitMediaType =
        mediaType === CallMediaType.video ? CallKitMediaType.video : CallKitMediaType.audio;
      const chatGroupId: string = (data['chatGroupId'] as string) ?? '';
      const timeout: number = (data['timeout'] as number) ?? 30;
      let callParams: CallKitParams | undefined = undefined;
      if (chatGroupId.length > 0) {
        callParams = new CallKitParams('', timeout, '', chatGroupId);
      }
      TUICallKit.createInstance(getContext()).calls(participantIds, callKitMediaType, callParams);
    } else if (event === 'call.startJoin' && params?.data) {
      const callId: string = (params.data['callId'] as string) ?? '';
      if (callId.length === 0) {
        return;
      }
      TUICallKit.createInstance(getContext()).join(callId);
    }
  }
}

@Observed
class TabItem {
  index: number;
  title: Resource;
  selectedIcon: Resource;
  normalIcon: Resource;
  badgeCount?: number;

  constructor(index: number, title: Resource, selectedIcon: Resource, normalIcon: Resource, badgeCount?: number) {
    this.index = index;
    this.title = title;
    this.selectedIcon = selectedIcon;
    this.normalIcon = normalIcon;
    this.badgeCount = badgeCount;
  }
}

@Component
struct DraggableTabUnreadBadge {
  static readonly TOUCH_AREA_SIZE: number = 44;
  private static readonly CLEAR_DRAG_THRESHOLD: number = 48;
  private static readonly PRESS_SCALE: number = 1.08;
  private static readonly MAX_DRAG_SCALE: number = 1.2;
  private static readonly CLEAR_END_SCALE: number = 0.6;
  private static readonly CLEAR_FLY_FACTOR: number = 1.5;
  private static readonly PRESS_DURATION_MS: number = 120;
  private static readonly ANIMATION_DURATION_MS: number = 180;
  private static readonly TAP_SLOP: number = 12;

  @Watch('onUnreadCountChanged')
  @Prop unreadCount: number = 0;
  onTap?: () => void;
  onClearUnread?: (onComplete: (success: boolean) => void) => void;

  @State private badgeOffsetX: number = 0;
  @State private badgeOffsetY: number = 0;
  @State private badgeScale: number = 1;
  @State private badgeOpacity: number = 1;
  @State private isDragging: boolean = false;
  @State private isClearing: boolean = false;
  @State private isFlyOutAnimating: boolean = false;
  @State private isHiddenAfterFlyOut: boolean = false;
  @State private lockedBadgeText: string = '';

  private activeTouchId: number = -1;
  private dragStartX: number = 0;
  private dragStartY: number = 0;
  private maxDragDistance: number = 0;
  private hasEnteredDragMove: boolean = false;
  private animationToken: number = 0;

  aboutToDisappear(): void {
    this.isDragging = false;
    this.activeTouchId = -1;
    this.animationToken++;
  }

  private onUnreadCountChanged(): void {
    if (this.unreadCount <= 0) {
      if (!this.isClearing && !this.isFlyOutAnimating) {
        this.isHiddenAfterFlyOut = false;
      }
      return;
    }
    if (!this.isDragging && !this.isClearing && !this.isFlyOutAnimating) {
      this.isHiddenAfterFlyOut = false;
      this.badgeOffsetX = 0;
      this.badgeOffsetY = 0;
      this.badgeScale = 1;
      this.badgeOpacity = 1;
    }
  }

  private shouldRenderBadge(): boolean {
    return this.isDragging || this.isFlyOutAnimating || (this.unreadCount > 0 && !this.isHiddenAfterFlyOut);
  }

  private formatUnreadCount(count: number): string {
    return count > 99 ? '99+' : count.toString();
  }

  private getDisplayText(): string {
    if (this.isFlyOutAnimating || this.isClearing) {
      return this.lockedBadgeText;
    }
    if (this.unreadCount > 0) {
      return this.formatUnreadCount(this.unreadCount);
    }
    return this.lockedBadgeText;
  }

  private findActiveTouch(event: TouchEvent): TouchObject | undefined {
    const primaryList = (event.type === TouchType.Up || event.type === TouchType.Cancel)
      ? event.changedTouches
      : event.touches;
    if (primaryList) {
      for (let i = 0; i < primaryList.length; i++) {
        if (primaryList[i].id === this.activeTouchId) {
          return primaryList[i];
        }
      }
    }
    if (event.type === TouchType.Move && event.changedTouches) {
      for (let i = 0; i < event.changedTouches.length; i++) {
        if (event.changedTouches[i].id === this.activeTouchId) {
          return event.changedTouches[i];
        }
      }
    }
    return undefined;
  }

  private handleTouch(event: TouchEvent): void {
    if (this.isClearing || this.isFlyOutAnimating) {
      return;
    }
    if (event.type === TouchType.Down) {
      if (!this.shouldRenderBadge() || this.isDragging) {
        return;
      }
      const touch = event.touches?.[0];
      if (!touch) {
        return;
      }
      event.stopPropagation();
      this.isDragging = true;
      this.activeTouchId = touch.id;
      this.dragStartX = Number(touch.windowX);
      this.dragStartY = Number(touch.windowY);
      this.maxDragDistance = 0;
      this.hasEnteredDragMove = false;
      this.lockedBadgeText = this.formatUnreadCount(this.unreadCount);
      this.animationToken++;
      this.getUIContext().animateTo({
        duration: DraggableTabUnreadBadge.PRESS_DURATION_MS,
        curve: Curve.EaseOut
      }, () => {
        this.badgeScale = DraggableTabUnreadBadge.PRESS_SCALE;
      });
      return;
    }

    if (!this.isDragging) {
      return;
    }
    const touch = this.findActiveTouch(event);
    if (!touch) {
      if (event.type === TouchType.Cancel) {
        this.finishCancelledDrag();
      }
      return;
    }

    event.stopPropagation();
    const currentX = Number(touch.windowX);
    const currentY = Number(touch.windowY);

    if (event.type === TouchType.Move) {
      const deltaX = currentX - this.dragStartX;
      const deltaY = currentY - this.dragStartY;
      const distance = Math.sqrt(deltaX * deltaX + deltaY * deltaY);
      if (distance > this.maxDragDistance) {
        this.maxDragDistance = distance;
      }
      if (!this.hasEnteredDragMove && distance < 2) {
        return;
      }
      const dragUpDistance = Math.max(0, this.dragStartY - currentY);
      const progress = Math.min(dragUpDistance / DraggableTabUnreadBadge.CLEAR_DRAG_THRESHOLD, 1);
      const nextScale = DraggableTabUnreadBadge.PRESS_SCALE +
        progress * (DraggableTabUnreadBadge.MAX_DRAG_SCALE - DraggableTabUnreadBadge.PRESS_SCALE);
      if (!this.hasEnteredDragMove) {
        this.hasEnteredDragMove = true;
        this.getUIContext().animateTo({ duration: 0 }, () => {
          this.badgeOffsetX = deltaX;
          this.badgeOffsetY = -dragUpDistance;
          this.badgeScale = nextScale;
        });
      } else {
        this.badgeOffsetX = deltaX;
        this.badgeOffsetY = -dragUpDistance;
        this.badgeScale = nextScale;
      }
      return;
    }

    if (event.type === TouchType.Up) {
      const shouldClear = (this.dragStartY - currentY) >= DraggableTabUnreadBadge.CLEAR_DRAG_THRESHOLD;
      const isTap = !shouldClear && this.maxDragDistance < DraggableTabUnreadBadge.TAP_SLOP;
      this.isDragging = false;
      this.activeTouchId = -1;
      if (shouldClear) {
        this.triggerClearAllUnread();
      } else {
        this.resetBadgeDrag();
        if (isTap) {
          this.onTap?.();
        }
      }
      return;
    }

    if (event.type === TouchType.Cancel) {
      this.finishCancelledDrag();
    }
  }

  private finishCancelledDrag(): void {
    this.isDragging = false;
    this.activeTouchId = -1;
    this.resetBadgeDrag();
  }

  private resetBadgeDrag(): void {
    this.animationToken++;
    this.getUIContext().animateTo({
      duration: DraggableTabUnreadBadge.ANIMATION_DURATION_MS,
      curve: Curve.EaseOut
    }, () => {
      this.badgeOffsetX = 0;
      this.badgeOffsetY = 0;
      this.badgeScale = 1;
      this.badgeOpacity = 1;
    });
  }

  private triggerClearAllUnread(): void {
    this.isClearing = true;
    this.isFlyOutAnimating = true;
    this.isHiddenAfterFlyOut = false;
    this.lockedBadgeText = this.formatUnreadCount(this.unreadCount);
    const token = ++this.animationToken;
    this.getUIContext().animateTo({
      duration: DraggableTabUnreadBadge.ANIMATION_DURATION_MS,
      curve: Curve.EaseOut,
      onFinish: () => {
        if (token !== this.animationToken) {
          return;
        }
        this.isFlyOutAnimating = false;
        if (this.isClearing) {
          this.isHiddenAfterFlyOut = true;
        }
        this.badgeOffsetX = 0;
        this.badgeOffsetY = 0;
        this.badgeScale = 1;
        this.badgeOpacity = 1;
      }
    }, () => {
      this.badgeOffsetX = 0;
      this.badgeOffsetY = -DraggableTabUnreadBadge.CLEAR_DRAG_THRESHOLD * DraggableTabUnreadBadge.CLEAR_FLY_FACTOR;
      this.badgeScale = DraggableTabUnreadBadge.CLEAR_END_SCALE;
      this.badgeOpacity = 0;
    });

    if (this.onClearUnread) {
      this.onClearUnread((success: boolean) => {
        if (token !== this.animationToken) {
          return;
        }
        this.isClearing = false;
        if (success) {
          if (this.unreadCount <= 0) {
            this.isHiddenAfterFlyOut = false;
          }
        } else {
          this.isFlyOutAnimating = false;
          this.isHiddenAfterFlyOut = false;
          this.resetBadgeDrag();
        }
      });
    } else {
      this.isClearing = false;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.shouldRenderBadge()) {
        BadgeControl({
          text: this.getDisplayText(),
          type: BadgeType.Text
        })
          .translate({
            x: this.badgeOffsetX,
            y: this.badgeOffsetY
          })
          .scale({
            x: this.badgeScale,
            y: this.badgeScale
          })
          .opacity(this.badgeOpacity)
      }
    }
    .width(this.shouldRenderBadge() ? DraggableTabUnreadBadge.TOUCH_AREA_SIZE : 0)
    .height(this.shouldRenderBadge() ? DraggableTabUnreadBadge.TOUCH_AREA_SIZE : 0)
    .clip(false)
    .hitTestBehavior(this.shouldRenderBadge() ? HitTestMode.Default : HitTestMode.None)
    .onTouch((event: TouchEvent) => {
      this.handleTouch(event);
    })
  }
}

@Entry
@Component
struct HomePage {
  private static readonly TAB_BAR_HEIGHT: number = 49;
  // Bottom gap kept under the tab bar when the system reports no bottom inset (gesture bar hidden).
  private static readonly TAB_BAR_MIN_BOTTOM_GAP: number = 5;
  private static readonly ICON_SIZE: number = 28;
  private static readonly BADGE_VERTICAL_OFFSET: number = 6;
  private static readonly INDICATOR_WIDTH: number = 16;
  private static readonly INDICATOR_HEIGHT: number = 3;
  private static readonly TAB_AI: number = 0;
  private static readonly TAB_MESSAGE: number = 1;
  private static readonly TAB_CONTACT: number = 2;
  private static readonly TAB_PROFILE: number = 3;
  @State currentIndex: number = HomePage.TAB_MESSAGE;
  @State private tabBarBottomGap: number = 0;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();
  @State tabItems: TabItem[] = [];
  @State private messageUnreadCount: number = 0;
  @State private rootGlobalX: number = 0;
  @State private rootGlobalY: number = 0;
  @State private rootWidth: number = 0;
  @State private rootHeight: number = 0;
  @State private rootAreaReady: boolean = false;
  @State private messageIconGlobalX: number = 0;
  @State private messageIconGlobalY: number = 0;
  @State private messageIconWidth: number = 0;
  @State private messageIconReady: boolean = false;
  private tabsController: TabsController = new TabsController();
  @State private contactStore: ContactStore = ContactStore.shared;
  @Watch('onApplicationUnreadCountChanged')
  @State private contactState: ContactState = this.contactStore.state as ContactState;
  @State private groupStore: GroupStore = GroupStore.shared;
  @Watch('onApplicationUnreadCountChanged')
  @State private groupState: GroupState = this.groupStore.state as GroupState;
  @State private conversationListStore: ConversationListStore = ConversationListStore.create();
  @Watch('onConversationUnreadCountChanged')
  @State private conversationListState: ConversationListState = this.conversationListStore.state;
  private pathStack: NavPathStack = new NavPathStack();
  private userInteractionHelper: UserInteractionHelper = new UserInteractionHelper();
  private unsubscribeLoginEvent?: () => void;
  private callEventObserver?: TUIObserver;
  private isCheckingHandoffStatus: boolean = false;
  private isPageActive: boolean = false;
  private isTabsAttached: boolean = false;

  aboutToAppear() {
    this.isPageActive = true;
    this.applyTabStatusBarColor(this.currentIndex);
    this.updateTabBarBottomGap();
    AtomicxNavigator.bind(this.pathStack);
    this.tabItems = [
      new TabItem(
        HomePage.TAB_AI,
        $r("app.string.demo_tab_ai"),
        $r('app.media.tab_ai'),
        $r('app.media.tab_ai_normal'),
        0
      ),
      new TabItem(
        HomePage.TAB_MESSAGE,
        $r("app.string.demo_conversation_tab_name"),
        $r('app.media.tab_message_selected'),
        $r('app.media.tab_message_normal'),
        0
      ),
      new TabItem(
        HomePage.TAB_CONTACT,
        $r("app.string.demo_contact_tab_name"),
        $r('app.media.tab_contact_selected'),
        $r('app.media.tab_contact_normal'),
        0
      ),
      new TabItem(
        HomePage.TAB_PROFILE,
        $r("app.string.demo_profile_tab_name"),
        $r('app.media.tab_profile_selected'),
        $r('app.media.tab_profile_normal'),
        0
      )
    ];

    this.initCallKit();
    this.initContactBadge();
    this.updateTabBadge(HomePage.TAB_MESSAGE, this.conversationListState.totalUnreadCount);
    this.subscribeLoginEvent();
    this.registerPushNotificationCallback();
  }

  aboutToDisappear() {
    this.isPageActive = false;
    this.isTabsAttached = false;
    AtomicxNavigator.unbind(this.pathStack);
    if (this.unsubscribeLoginEvent) {
      this.unsubscribeLoginEvent();
      this.unsubscribeLoginEvent = undefined;
    }
    clearNotificationClickCallback();
    if (this.callEventObserver) {
      TUIEventBus.getInstance().unsubscribe('call.startCall', null, this.callEventObserver);
      TUIEventBus.getInstance().unsubscribe('call.startJoin', null, this.callEventObserver);
    }
  }

  private initCallKit(): void {
    const callKit = TUICallKit.createInstance(getContext());
    callKit.enableIncomingBanner(true);
    this.callEventObserver = new CallStartObserver();
    TUIEventBus.getInstance().subscribe('call.startCall', null, this.callEventObserver);
    TUIEventBus.getInstance().subscribe('call.startJoin', null, this.callEventObserver);
  }

  private registerPushNotificationCallback() {
    setNotificationClickCallback({
      onChat: (conversationID: string, title: string, avatarUrl: string) => {
        console.info(`[HomePage] Push notification clicked, navigating to: ${conversationID}`);
        this.openChatFromPush(conversationID, title, avatarUrl);
      },
      onCall: () => {
        console.info('[HomePage] Call push notification clicked, returning to home');
        this.pathStack.clear();
      }
    });
  }

  private openChatFromPush(conversationID: string, title: string, avatarUrl: string): void {
    this.currentIndex = HomePage.TAB_MESSAGE;
    this.applyTabStatusBarColor(HomePage.TAB_MESSAGE);
    if (this.isTabsAttached) {
      this.tabsController.changeIndex(HomePage.TAB_MESSAGE);
    }
    if (this.pathStack.size() > 0) {
      this.pathStack.clear(false);
    }

    let resolvedTitle = title;
    let resolvedAvatarUrl = avatarUrl;
    const conversations = this.conversationListState.conversationList;
    const count = conversations.totalCount();
    for (let i = 0; i < count; i++) {
      const conversation = conversations.getData(i);
      if (conversation && conversation.conversationID === conversationID) {
        if (conversation.title && conversation.title.trim().length > 0) {
          resolvedTitle = conversation.title;
        }
        if (conversation.avatarURL && conversation.avatarURL.trim().length > 0) {
          resolvedAvatarUrl = conversation.avatarURL;
        }
        break;
      }
    }

    this.showChatDialog(conversationID, resolvedTitle, resolvedAvatarUrl, undefined, false);
  }

  private subscribeLoginEvent(): void {
    this.unsubscribeLoginEvent = LoginStore.shared().loginEventEmitter.subscribe(this, (event: LoginEvent) => {
      if (event === LoginEvent.KICKED_OFFLINE) {
        this.handleKickedOffline();
      } else if (event === LoginEvent.LOGIN_EXPIRED) {
        this.handleUserSigExpired();
      }
    });
    console.info('[HomePage] ✅ LoginEvent subscribed');
  }

  private handleKickedOffline() {
    console.warn('[HomePage] 🚫 Kicked offline - User logged in from another device');
    clearPendingOfflinePush();
    ChatRoomModule.resetAccount();
    this.pathStack.clear();

    // Show alert dialog
    AlertDialog.show({
      immersiveMode: ImmersiveMode.EXTEND,
      title: $r('app.string.kicked_offline_title'),
      message: $r('app.string.kicked_offline_message'),
      autoCancel: false,
      alignment: DialogAlignment.Center,
      confirm: {
        value: $r('app.string.relogin_button'),
        action: () => {
          router.back();
        }
      }
    });
  }

  private handleUserSigExpired() {
    console.warn('[HomePage] ⏰ UserSig expired - Need to re-login');
    clearPendingOfflinePush();
    ChatRoomModule.resetAccount();
    this.pathStack.clear();

    // Show alert dialog
    AlertDialog.show({
      immersiveMode: ImmersiveMode.EXTEND,
      title: $r('app.string.login_expired_title'),
      message: $r('app.string.login_expired_message'),
      autoCancel: false,
      alignment: DialogAlignment.Center,
      confirm: {
        value: $r('app.string.relogin_button'),
        action: () => {
          router.back();
        }
      }
    });
  }

  onApplicationUnreadCountChanged() {
    console.info(`HomePage.TAB_CONTACT: ${this.contactState.friendApplicationUnreadCount + this.groupState.unreadApplicationCount}，friendApplicationUnreadCount：${this.contactState.friendApplicationUnreadCount} groupApplicationUnreadCount：${this.groupState.unreadApplicationCount}`);
    this.updateTabBadge(HomePage.TAB_CONTACT,
      this.contactState.friendApplicationUnreadCount + this.groupState.unreadApplicationCount);
  }

  onConversationUnreadCountChanged() {
    console.info(`HomePage.TAB_MESSAGE: ${this.conversationListState.totalUnreadCount}`);
    this.updateTabBadge(HomePage.TAB_MESSAGE, this.conversationListState.totalUnreadCount);
  }

  @Builder
  TabIcon(index: number) {
    Stack() {
      if (this.currentIndex === index && index === HomePage.TAB_PROFILE) {
        Column()
          .width(20)
          .height(20)
          .borderRadius(5)
          .backgroundColor(this.themeState.colors.tabColorSelected)
        Image($r('app.media.tab_profile_glyph'))
          .width(HomePage.ICON_SIZE)
          .height(HomePage.ICON_SIZE)
          .objectFit(ImageFit.Contain)
      } else if (index === HomePage.TAB_AI && this.currentIndex !== index) {
        // The AI tab's normal icon is a stroked outline; applying fillColor would fill the star.
        // Its light/dark variants are provided by the base/dark media resource qualifiers.
        Image(this.getTabItem(index).normalIcon)
          .width(HomePage.ICON_SIZE)
          .height(HomePage.ICON_SIZE)
          .objectFit(ImageFit.Contain)
      } else {
        Image(this.currentIndex === index ?
        this.getTabItem(index).selectedIcon :
        this.getTabItem(index).normalIcon)
          .width(HomePage.ICON_SIZE)
          .height(HomePage.ICON_SIZE)
          .objectFit(ImageFit.Contain)
          .fillColor(this.currentIndex === index ?
          this.themeState.colors.tabColorSelected :
          this.themeState.colors.tabColorUnselected)
      }

      if (index !== HomePage.TAB_MESSAGE && this.getTabItem(index).badgeCount && this.getTabItem(index).badgeCount! > 0) {
        BadgeControl({
          text: this.getTabItem(index).badgeCount! > 99 ? '99+' : this.getTabItem(index).badgeCount!.toString(),
          type: BadgeType.Text
        })
          .position({
            x: 20,
            y: -3
          })
      }
    }
    .width(HomePage.ICON_SIZE)
    .height(HomePage.ICON_SIZE)
    .margin({ bottom: 3 })
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      if (index === HomePage.TAB_MESSAGE) {
        this.updateMessageTabIconArea(newValue);
      }
    })
  }

  @Builder
  TabBuilder(index: number) {
    Column() {

      this.TabIcon(index)

      Text(this.getTabItem(index).title)
        .fontSize(10)
        .fontColor(this.currentIndex === index ?
        this.themeState.colors.tabColorSelected :
        this.themeState.colors.tabColorUnselected)
    }
    .width('100%')
    .height(HomePage.TAB_BAR_HEIGHT + this.tabBarBottomGap)
    .padding({ top: 6, bottom: this.tabBarBottomGap })
    .justifyContent(FlexAlign.Start)
    .backgroundColor(this.themeState.colors.bgColorBottomBar)
    .border({ width: { top: 0.5 }, color: this.themeState.colors.strokeColorPrimary })
    .onClick(() => {
      this.currentIndex = index;
      this.tabsController.changeIndex(index);
    })
  }

  private handleAtomicxPageBack(params: AtomicxPageParams): boolean {
    if (params.onBackPressed && params.onBackPressed()) {
      return true;
    }
    this.pathStack.pop();
    return true;
  }

  @Builder
  pageMap(name: string, params: Object) {
    if (name === ATOMICX_PAGE_ROUTE) {
      NavDestination() {
        (params as AtomicxPageParams).builder.builder((params as AtomicxPageParams).args)
      }
      .hideTitleBar(true)
      .onBackPressed(() => this.handleAtomicxPageBack(params as AtomicxPageParams))
    } else if (name === 'chat') {
      ChatNavDestination({
        params: params as ChatDestinationParams,
        pathStack: this.pathStack
      })
    } else if (name === 'groupSetting') {
      NavDestination() {
        GroupChatSetting({
          groupID: (params as GroupSettingRouteParams).groupID,
          navPathStack: this.pathStack,
          onClose: () => {
            this.pathStack.pop();
          },
          onSendMessageClick: (params as GroupSettingRouteParams).onSendMessageClick,
          onGroupDelete: (params as GroupSettingRouteParams).onGroupDelete
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'groupMemberList') {
      NavDestination() {
        GroupMemberListPage({
          groupID: (params as GroupMemberListRouteParams).groupID,
          groupName: (params as GroupMemberListRouteParams).groupName,
          onSendMessageClick: (params as GroupMemberListRouteParams).onSendMessageClick,
          onAddMember: (params as GroupMemberListRouteParams).onAddMember,
          onBack: () => {
            this.pathStack.pop();
          }
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'groupManagement') {
      NavDestination() {
        GroupManagementView({
          groupID: (params as GroupManagementRouteParams).groupID,
          onBack: () => {
            this.pathStack.pop();
          }
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'groupAnnouncement') {
      NavDestination() {
        GroupAnnouncementView({
          groupID: (params as GroupAnnouncementRouteParams).groupID,
          onBack: () => {
            this.pathStack.pop();
          },
          onSave: (params as GroupAnnouncementRouteParams).onSave
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'friendApplications') {
      NavDestination() {
        FriendApplicationListView({
          contactStore: this.contactStore,
          onBack: () => {
            this.pathStack.pop();
          }
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'groupApplications') {
      NavDestination() {
        GroupApplicationListView({
          groupStore: this.groupStore,
          onBack: () => {
            this.pathStack.pop();
          }
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'myGroups') {
      NavDestination() {
        GroupListView({
          groupStore: this.groupStore,
          onBack: () => {
            this.pathStack.pop();
          },
          onShowProfile: (params as ContactManagementRouteParams).onShowProfile
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'blackList') {
      NavDestination() {
        BlackListView({
          contactStore: this.contactStore,
          onBack: () => {
            this.pathStack.pop();
          },
          onShowProfile: (params as ContactManagementRouteParams).onShowProfile
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'profileDetail') {
      NavDestination() {
        ProfileDetailPage({
          onClose: () => {
            this.pathStack.pop();
          },
          onProfileUpdated: (params as ProfileDetailRouteParams).onProfileUpdated
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'about') {
      NavDestination() {
        AboutPage({
          onClose: () => {
            this.pathStack.pop();
          },
          onCancelAccount: () => {
            this.pathStack.pushPathByName('cancelAccount', null, true);
          }
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'cancelAccount') {
      NavDestination() {
        CancelAccountPage({
          onClose: () => {
            this.pathStack.pop();
          }
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'themeColor') {
      NavDestination() {
        ThemeColorPage({
          onClose: () => {
            this.pathStack.pop();
          }
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'languageList') {
      NavDestination() {
        LanguageListPage({
          title: (params as LanguageListRouteParams).title,
          items: (params as LanguageListRouteParams).items,
          onSelect: (params as LanguageListRouteParams).onSelect,
          onClose: () => {
            this.pathStack.pop();
          }
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    } else if (name === 'c2cSetting') {
      NavDestination() {
        C2CChatSetting({
          userID: (params as C2CSettingRouteParams).userID,
          onClose: () => {
            this.pathStack.pop();
          },
          onSendMessageClick: (params as C2CSettingRouteParams).onSendMessageClick,
          onContactDelete: (params as C2CSettingRouteParams).onContactDelete
        })
      }
      .hideTitleBar(true)
      .onBackPressed(() => {
        this.pathStack.pop();
        return true;
      })
    }
  }

  build() {
    Stack() {
      Navigation(this.pathStack) {
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
          Tabs({
            barPosition: BarPosition.End,
            index: this.currentIndex,
            controller: this.tabsController
          }) {
            TabContent() {
              AIAssistantPageView({
                agentLoader: (onResult: (agents: AIAssistantAgent[]) => void) => {
                  SupportAgentCatalog.fetch(onResult);
                },
                handoffStatusLoader: (onResult: (status: AIAssistantHandoffStatus) => void) => {
                  SupportAgentCatalog.fetchHandoffStatus(onResult);
                },
                quickQuestionsProvider: (agent: AIAssistantAgent) => SupportAgentCatalog.quickQuestionsFor(agent),
                showCallButton: false,
                isPageVisible: this.currentIndex === HomePage.TAB_AI
              })
            }.tabBar(this.TabBuilder(HomePage.TAB_AI))

            TabContent() {
              ConversationsPage({
                onConversationClick: (item: ConversationInfo) => {
                  this.handleConversationClick(item);
                },
                onConversationClickWithMessage: (item: ConversationInfo, locateMessage?: MessageInfo) => {
                  this.showChatDialog(item.conversationID, item.title ?? '', item.avatarURL, locateMessage);
                }
              })
            }.tabBar(this.TabBuilder(HomePage.TAB_MESSAGE))

            TabContent() {
              ContactsPage({
                contactStore: this.contactStore,
                groupStore: this.groupStore,
                navPathStack: this.pathStack,
                onContactClick: (contact: ContactInfo) => {
                  this.handleContactClick(contact);
                },
                onGroupClick: (group: ContactInfo) => {
                  this.handleGroupClick(group);
                }
              })
            }.tabBar(this.TabBuilder(HomePage.TAB_CONTACT))

            TabContent() {
              SettingsPage({
                navPathStack: this.pathStack
              })
            }.tabBar(this.TabBuilder(HomePage.TAB_PROFILE))
          }
          .barHeight(HomePage.TAB_BAR_HEIGHT + this.tabBarBottomGap)
          .barMode(BarMode.Fixed)
          .scrollable(false)
          .onAppear(() => {
            this.isTabsAttached = true;
          })
          .onChange((index: number) => {
            this.currentIndex = index;
            this.applyTabStatusBarColor(index);
          })
          .layoutWeight(1)
          .width('100%')
          .backgroundColor(this.themeState.colors.bgColorBottomBar)
        }
        .width('100%')
        .height('100%')

        if (this.rootAreaReady && this.messageIconReady) {
          DraggableTabUnreadBadge({
            unreadCount: this.messageUnreadCount,
            onTap: () => {
              this.currentIndex = HomePage.TAB_MESSAGE;
              this.tabsController.changeIndex(HomePage.TAB_MESSAGE);
            },
            onClearUnread: (onComplete: (success: boolean) => void) => {
              this.clearAllUnreadByBadgeDrag(onComplete);
            }
          })
            .position({
              x: this.computeMessageBadgeLeft(),
              y: this.computeMessageBadgeTop()
            })
        }
      }
      .width('100%')
      .height('100%')
      .onAreaChange((_oldValue: Area, newValue: Area) => {
        this.updateRootArea(newValue);
      })
    }
    .hideTitleBar(true)
    .hideToolBar(true)
    .mode(NavigationMode.Stack)
    .navDestination(this.pageMap)
    .onNavBarStateChange((visible: boolean) => {
      this.applyTabStatusBarColor(visible ? this.currentIndex : -1);
    })
    .width('100%')
    .height('100%')

      ChatMeetingOverlay({ meetingContent: this.meetingContent })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private meetingContent(request: ChatRoomViewRequest) {
    MeetingView({
      roomID: request.roomID,
      behavior: request.createsRoom ? RoomBehavior.createAndJoinRoom(new CreateRoomOptions(request.title)) :
        RoomBehavior.join,
      config: new RoomConnectConfig(!request.restoring, false,
        !request.restoring || DeviceStore.shared().state.currentAudioRoute === AudioRoute.speakerphone),
      onClose: () => ChatRoomModule.onHostClose(request.roomID)
    })
    .width('100%')
    .height('100%')
  }

  onBackPress(): boolean {
    return ChatRoomModule.onBackPress();
  }

  onPageShow() {
    this.applyTabStatusBarColor(this.currentIndex);
    this.updateTabBarBottomGap();
    ChatRoomModule.onPageShow();
  }

  onPageHide() {
    ChatRoomModule.onPageHide();
  }

  // The tab bar is laid out above the system bottom inset; only when there is no inset at all
  // (e.g. gesture bar hidden) keep a small gap so the labels don't touch the screen edge.
  private updateTabBarBottomGap(): void {
    window.getLastWindow(getContext(this)).then((win: window.Window) => {
      const indicatorBottom = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height;
      const systemBottom = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).bottomRect.height;
      this.tabBarBottomGap = Math.max(indicatorBottom, systemBottom) > 0 ? 0 : HomePage.TAB_BAR_MIN_BOTTOM_GAP;
    }).catch((err: Error) => {
      console.warn(`[HomePage] query bottom avoid area failed: ${JSON.stringify(err)}`);
    });
  }

  private applyTabStatusBarColor(index: number): void {
    this.themeState.setNavigationBarColorResolver(undefined);
    this.themeState.setStatusBarColorResolver(
      index === HomePage.TAB_PROFILE ? () => this.themeState.colors.bgColorOperate : undefined);
  }

  updateTabBadge(tabIndex: number, badgeCount: number) {
    if (tabIndex === HomePage.TAB_MESSAGE) {
      this.messageUnreadCount = badgeCount;
    }
    const tabItem = this.getTabItem(tabIndex);
    if (tabItem) {
      tabItem.badgeCount = badgeCount;

      this.tabItems = [...this.tabItems];

    }
  }

  private updateRootArea(area: Area): void {
    const nextX = Number(area.globalPosition.x);
    const nextY = Number(area.globalPosition.y);
    const nextWidth = Number(area.width);
    const nextHeight = Number(area.height);
    if (nextWidth <= 0 || nextHeight <= 0) {
      return;
    }
    if (!this.rootAreaReady ||
      this.rootGlobalX !== nextX ||
      this.rootGlobalY !== nextY ||
      this.rootWidth !== nextWidth ||
      this.rootHeight !== nextHeight) {
      this.rootGlobalX = nextX;
      this.rootGlobalY = nextY;
      this.rootWidth = nextWidth;
      this.rootHeight = nextHeight;
      this.rootAreaReady = true;
    }
  }

  private updateMessageTabIconArea(area: Area): void {
    const nextX = Number(area.globalPosition.x);
    const nextY = Number(area.globalPosition.y);
    const nextWidth = Number(area.width);
    if (nextWidth <= 0) {
      return;
    }
    if (!this.messageIconReady ||
      this.messageIconGlobalX !== nextX ||
      this.messageIconGlobalY !== nextY ||
      this.messageIconWidth !== nextWidth) {
      this.messageIconGlobalX = nextX;
      this.messageIconGlobalY = nextY;
      this.messageIconWidth = nextWidth;
      this.messageIconReady = true;
    }
  }

  private computeMessageBadgeLeft(): number {
    const anchorLeft = this.messageIconGlobalX - this.rootGlobalX;
    const isRtl = this.languageState.getLayoutDirection() === LayoutDirection.RTL;
    const rawCenterX = isRtl ? anchorLeft : anchorLeft + this.messageIconWidth;
    const halfSize = DraggableTabUnreadBadge.TOUCH_AREA_SIZE / 2;
    const maxCenterX = Math.max(this.rootWidth - halfSize, halfSize);
    const clampedCenterX = this.rootWidth > 0
      ? Math.min(Math.max(rawCenterX, halfSize), maxCenterX)
      : rawCenterX;
    return clampedCenterX - halfSize;
  }

  private computeMessageBadgeTop(): number {
    const anchorTop = this.messageIconGlobalY - this.rootGlobalY;
    const rawCenterY = anchorTop + HomePage.BADGE_VERTICAL_OFFSET;
    const halfSize = DraggableTabUnreadBadge.TOUCH_AREA_SIZE / 2;
    const maxCenterY = Math.max(this.rootHeight - halfSize, halfSize);
    const clampedCenterY = this.rootHeight > 0
      ? Math.min(Math.max(rawCenterY, halfSize), maxCenterY)
      : rawCenterY;
    return clampedCenterY - halfSize;
  }

  private clearAllUnreadByBadgeDrag(onComplete: (success: boolean) => void): void {
    ConversationUnreadClearer.clearAllUnread(this.conversationListStore, new CompletionHandlerAdapter(() => {
      this.updateTabBadge(HomePage.TAB_MESSAGE, 0);
      onComplete(true);
      if (this.isPageActive) {
        Toast.success($r('app.string.demo_clear_all_unread_success'), this.getUIContext(), 2000);
      }
    }, (code: number, desc: string) => {
      console.warn(`[HomePage] clear all unread failed, code=${code}, desc=${desc}`);
      onComplete(false);
    }));
  }

  private initContactBadge() {
    this.contactStore.loadFriendApplications();
    this.groupStore.loadApplications();
    this.updateTabBadge(HomePage.TAB_CONTACT,
      this.contactState.friendApplicationUnreadCount + this.groupState.unreadApplicationCount);
  }

  private getTabItem(index: number): TabItem {
    for (let i = 0; i < this.tabItems.length; i++) {
      if (this.tabItems[i].index === index) {
        return this.tabItems[i];
      }
    }
    return this.tabItems[0];
  }

  private handleConversationClick(item: ConversationInfo): void {
    console.info(`[HomePage] Conversation clicked: ${item.conversationID}`);
    this.showChatDialog(item.conversationID, item.title ?? '', item.avatarURL);
  }

  private handleContactClick(contact: ContactInfo): void {
    console.info(`[HomePage] Contact clicked: ${contact.userID}`);
    if (contact.userID) {
      this.showChatDialog(
        `c2c_${contact.userID}`,
        contact.friendRemark || contact.nickname || contact.userID,
        contact.avatarURL
      );
    }
  }

  private handleGroupClick(group: ContactInfo): void {
    console.info(`[HomePage] Group clicked: ${group.userID}`);
    if (group.userID) {
      this.showChatDialog(
        `group_${group.userID}`,
        group.nickname || group.userID,
        group.avatarURL
      );
    }
  }

  private showChatDialog(
    conversationID: string,
    title: string,
    avatarUrl?: string,
    locateMessage?: MessageInfo,
    animated: boolean = true
  ): void {
    const params: ChatDestinationParams = {
      conversationID: conversationID,
      title: ChatTitleResolver.resolve(title, conversationID),
      headerActionIcon: ChatbotConversationPolicy.isChatbotConversation(conversationID) ?
        $rawfile('aiassistant/ic_clear_history.svg') : undefined,
      avatarUrl: avatarUrl || '',
      status: '',
      locateMessage: locateMessage,
      messageListConfig: this.createChatMessageListConfig(conversationID),
      onUserClick: (userID: string) => {
        console.log('[HomePage] User clicked in message list:', userID);
        this.handleUserClick(userID);
      },
      onChatHeaderClick: (clickedConversationID: string, uiContext: UIContext) => {
        console.log('[HomePage] Chat header clicked:', clickedConversationID);
        this.handleChatHeaderClick(clickedConversationID, uiContext);
      },
      onSecurityReportClick: () => {
        console.log('[HomePage] Security report clicked');
        const context = getContext(this) as common.UIAbilityContext;
        const wantInfo: Want = {
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: 'https://cloud.tencent.com/act/event/report-platform'
        };
        context.startAbility(wantInfo);
      }
    };

    const names: string[] = this.pathStack.getAllPathName();
    if (names.length > 0 && names[names.length - 1] === 'chat') {
      this.pathStack.pop(false);
    }
    this.pathStack.pushPathByName('chat', params, animated);
  }

  private createChatMessageListConfig(conversationID: string): ChatMessageListConfig {
    const isChatbotConversation = ChatbotConversationPolicy.isChatbotConversation(conversationID);
    const config = new ChatMessageListConfig().addMessageExclusion((message: MessageInfo): boolean => AIAssistantControlMessages.isControlMessage(message));
    if (isChatbotConversation) {
      config.setCallMessageClickListener((clickContext: CallMessageClickContext): boolean => {
        this.handleChatbotCallMessageClick(clickContext);
        return true;
      });
    }
    return config;
  }

  private handleChatbotCallMessageClick(clickContext: CallMessageClickContext): void {
    if (this.isCheckingHandoffStatus) {
      return;
    }
    this.isCheckingHandoffStatus = true;
    SupportAgentCatalog.fetchHandoffStatus((status: AIAssistantHandoffStatus) => {
      this.isCheckingHandoffStatus = false;
      if (this.pathStack.size() === 0) {
        return;
      }
      if (status.isSeatCallable) {
        clickContext.startCall(status.seatImUserId);
      } else if (status.isWaitingForSeat) {
        Toast.info($r('app.string.uikit_ai_call_handoff_waiting'), this.getUIContext());
      } else {
        Toast.info($r('app.string.uikit_ai_call_handoff_required'), this.getUIContext());
      }
    });
  }

  private handleUserClick(userID: string): void {
    console.info(`[HomePage] Handle user click: ${userID}`);
    // Show user profile based on friendship status
    this.userInteractionHelper.showUserProfileByFriendship(
      userID,
      this.getUIContext(),
      (newConversationID?: string, title?: string, avatarUrl?: string) => {
        if (newConversationID) {
          this.showChatDialog(newConversationID, title || 'Chat', avatarUrl);
        }
      },
      () => {
        console.log('[HomePage] Contact deleted from user interaction');
        this.pathStack.clear();
      },
      (clickedUserID: string) => {
        this.showC2CSettingPage(clickedUserID);
      }
    );
  }

  private handleChatHeaderClick(conversationID: string, uiContext?: UIContext): void {
    if (ChatbotConversationPolicy.isChatbotConversation(conversationID)) {
      this.showClearChatHistoryConfirmation(conversationID, uiContext);
      return;
    }
    console.info(`[HomePage] Handle chat header click: ${conversationID}`);
    const isGroupChat = conversationID.startsWith('group_');
    
    if (isGroupChat) {
      // Show group setting dialog
      const groupID = conversationID.replace('group_', '');
      this.showGroupSettingDialog(groupID);
    } else {
      // Show C2C user profile
      const userID = conversationID.replace('c2c_', '');
      this.userInteractionHelper.showUserProfileByFriendship(
        userID,
        uiContext ?? this.getUIContext(),
        (newConversationID?: string, title?: string, avatarUrl?: string) => {
          if (newConversationID) {
            this.showChatDialog(newConversationID, title || 'Chat', avatarUrl);
          }
        },
        () => {
          console.log('[HomePage] Contact deleted from chat header');
          this.pathStack.clear();
        },
        (clickedUserID: string) => {
          this.showC2CSettingPage(clickedUserID);
        }
      );
    }
  }

  private showClearChatHistoryConfirmation(conversationID: string, uiContext?: UIContext): void {
    const context = uiContext ?? this.getUIContext();
    if (ChatbotConversationControllers.isActive(conversationID)) {
      Toast.info($r('app.string.message_input_chatbot_waiting_tips'), context);
      return;
    }
    AtomicAlertDialog.show(
      undefined,
      $r('app.string.chatsetting_clear_contact_history_confirm'),
      $r('app.string.chatsetting_cancel_clear'),
      $r('app.string.chatsetting_confirm_clear'),
      undefined,
      undefined,
      () => {
        this.clearChatHistory(conversationID);
      },
      context,
      true
    );
  }

  private clearChatHistory(conversationID: string): void {
    if (ChatbotConversationControllers.isActive(conversationID)) {
      Toast.info($r('app.string.message_input_chatbot_waiting_tips'), this.getUIContext());
      return;
    }
    ConversationListStore.create().clearConversationMessages(conversationID, new CompletionHandlerAdapter(() => {
      ChatbotConversationControllers.clear(conversationID);
      const data: Record<string, Object> = {
        'conversationID': conversationID as Object,
      };
      TUIEventBus.getInstance().publish('chat.messageList.chatHistoryCleared', null, new PublishParams(false, data));
      Toast.success($r('app.string.chatsetting_clear_chat_success'), this.getUIContext());
    }, (_code: number, desc: string) => {
      Toast.error(desc.length > 0 ? desc : $r('app.string.chatsetting_clear_chat_fail'), this.getUIContext());
    }));
  }

  private showC2CSettingPage(userID: string): void {
    if (!userID || userID.length === 0) {
      return;
    }
    const params: C2CSettingRouteParams = {
      userID: userID,
      onSendMessageClick: (newConversationID?: string, title?: string, avatarUrl?: string) => {
        if (newConversationID) {
          this.showChatDialog(newConversationID, title || 'Chat', avatarUrl);
        }
      },
      onContactDelete: () => {
        this.pathStack.clear();
      }
    };
    this.pathStack.pushPathByName('c2cSetting', params, true);
  }

  private showGroupSettingDialog(groupID: string): void {
    if (!groupID || groupID.length === 0) {
      return;
    }
    const params: GroupSettingRouteParams = {
      groupID: groupID,
      onSendMessageClick: (newConversationID?: string, title?: string, avatarUrl?: string) => {
        if (newConversationID) {
          this.showChatDialog(newConversationID, title || 'Chat', avatarUrl);
        }
      },
      onGroupDelete: () => {
        console.log('[HomePage] Group deleted, closing pages');
        this.pathStack.clear();
      }
    };
    this.pathStack.pushPathByName('groupSetting', params, true);
  }
}