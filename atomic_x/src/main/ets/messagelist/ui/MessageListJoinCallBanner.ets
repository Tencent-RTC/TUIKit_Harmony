import {
  GroupMember,
  GroupMemberStore,
  LoginStore
} from '@tencentcloud/atomicxcore';
import { V2TIMGroupListener, V2TIMManager } from '@tencentcloud/imsdk';
import {
  Avatar,
  AvatarContentType,
  AvatarSize,
  EventBus,
  LanguageState,
  ThemeState
} from '../../basecomponent/Index';
import { GetMemberInfoCompletionHandlerAdapter } from '../../basecomponent/utils/CompletionHandlers';
import { AtomicCallEventPublisher } from '../../common/AtomicCallEventPublisher';

const GROUP_CONVERSATION_PREFIX: string = 'group_';
const KEY_GROUP_ATTRIBUTE: string = 'inner_attr_kit_info';
const GROUP_ATTRIBUTES_REFRESH_DEBOUNCE_MS: number = 500;
const KEY_BUSINESS_TYPE: string = 'business_type';
const KEY_CALL_ID: string = 'call_id';
const KEY_CALL_MEDIA_TYPE: string = 'call_media_type';
const KEY_USER_LIST: string = 'user_list';
const KEY_USER_ID: string = 'userid';
const KEY_USER_ID_ALT: string = 'userID';
const KEY_NICKNAME: string = 'nickname';
const KEY_NAME: string = 'name';
const KEY_AVATAR_URL: string = 'avatar_url';
const KEY_FACE_URL: string = 'faceUrl';
const VALUE_BUSINESS_TYPE: string = 'callkit';

const CARD_TOP_MARGIN: number = 6;
const CARD_BOTTOM_MARGIN: number = 8;
const CARD_HORIZONTAL_MARGIN: number = 10;
const CARD_CORNER_RADIUS: number = 12;
const AVATAR_SIZE_VP: number = 52;
const AVATAR_SPACING_VP: number = 14;
const CHEVRON_SIZE_VP: number = 20;
const EXPAND_ANIMATION_DURATION_MS: number = 220;

export class MessageListJoinCallBannerUser {
  id: string;
  displayName: string;
  avatarUrl?: string;

  constructor(id: string, displayName: string, avatarUrl?: string) {
    this.id = id;
    this.displayName = displayName;
    this.avatarUrl = avatarUrl;
  }
}

export class MessageListJoinCallBannerState {
  callId: string;
  mediaType: string;
  users: MessageListJoinCallBannerUser[];
  isCurrentUserJoined: boolean;

  constructor(
    callId: string,
    mediaType: string,
    users: MessageListJoinCallBannerUser[],
    isCurrentUserJoined: boolean
  ) {
    this.callId = callId;
    this.mediaType = mediaType;
    this.users = users;
    this.isCurrentUserJoined = isCurrentUserJoined;
  }

  get shouldShowJoinButton(): boolean {
    return !this.isCurrentUserJoined;
  }
}

export class MessageListJoinCallBannerStateParser {
  static readonly GROUP_ATTRIBUTE_KEY: string = KEY_GROUP_ATTRIBUTE;

  static parse(raw?: string, currentUserId?: string): MessageListJoinCallBannerState | undefined {
    if (!raw || raw.length === 0) {
      return undefined;
    }
    try {
      const parsed = JSON.parse(raw) as Record<string, Object>;
      if (!parsed || typeof parsed !== 'object') {
        return undefined;
      }
      const businessType = parsed[KEY_BUSINESS_TYPE];
      const callId = parsed[KEY_CALL_ID];
      const mediaType = parsed[KEY_CALL_MEDIA_TYPE];
      if (businessType !== VALUE_BUSINESS_TYPE ||
        typeof callId !== 'string' || callId.length === 0 ||
        typeof mediaType !== 'string' || mediaType.length === 0) {
        return undefined;
      }
      const users = MessageListJoinCallBannerStateParser.parseUsers(parsed[KEY_USER_LIST]);
      if (users.length <= 1) {
        return undefined;
      }
      const normalizedCurrentUserId = currentUserId ?? '';
      const isCurrentUserJoined = normalizedCurrentUserId.length > 0 &&
        users.some((user: MessageListJoinCallBannerUser): boolean => user.id === normalizedCurrentUserId);
      return new MessageListJoinCallBannerState(callId, mediaType, users, isCurrentUserJoined);
    } catch (_e) {
      return undefined;
    }
  }

  private static parseUsers(value?: Object): MessageListJoinCallBannerUser[] {
    if (!Array.isArray(value)) {
      return [];
    }
    const rawList = value as Object[];
    const users: MessageListJoinCallBannerUser[] = [];
    for (let i = 0; i < rawList.length; i++) {
      const item = rawList[i] as Record<string, Object>;
      if (!item || typeof item !== 'object') {
        continue;
      }
      const rawId = item[KEY_USER_ID] ?? item[KEY_USER_ID_ALT];
      if (typeof rawId !== 'string' || rawId.length === 0) {
        continue;
      }
      const rawNickname = item[KEY_NICKNAME];
      const rawName = item[KEY_NAME];
      const displayName = (typeof rawNickname === 'string' && rawNickname.length > 0)
        ? rawNickname
        : ((typeof rawName === 'string' && rawName.length > 0) ? rawName : rawId);
      const rawAvatar = item[KEY_AVATAR_URL];
      const rawFace = item[KEY_FACE_URL];
      let avatarUrl: string | undefined = undefined;
      if (typeof rawAvatar === 'string' && rawAvatar.length > 0) {
        avatarUrl = rawAvatar;
      } else if (typeof rawFace === 'string' && rawFace.length > 0) {
        avatarUrl = rawFace;
      }
      users.push(new MessageListJoinCallBannerUser(rawId, displayName, avatarUrl));
    }
    return users;
  }
}

function extractGroupId(conversationID: string): string {
  if (!conversationID || !conversationID.startsWith(GROUP_CONVERSATION_PREFIX)) {
    return '';
  }
  return conversationID.substring(GROUP_CONVERSATION_PREFIX.length);
}

function nonBlank(value?: string): string | undefined {
  if (value && value.trim().length > 0) {
    return value;
  }
  return undefined;
}

@Component
export struct MessageListJoinCallBanner {
  @Prop @Watch('onConversationChanged') conversationID: string = '';
  @Prop @Watch('onRefreshSignalChanged') refreshSignal: number = 0;
  onCollapsedHeightChanged?: (height: number) => void;

  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @StorageLink('LanguageState') languageState: LanguageState = LanguageState.getInstance();

  @State private bannerState?: MessageListJoinCallBannerState = undefined;
  @State private isExpanded: boolean = false;

  private currentGroupId: string = '';
  private currentCallId: string = '';
  private currentRawState?: MessageListJoinCallBannerState = undefined;
  private groupMemberStore?: GroupMemberStore = undefined;
  private memberCache: Map<string, GroupMember> = new Map<string, GroupMember>();
  private groupListener?: V2TIMGroupListener = undefined;
  private refreshDebounceTimer?: number = undefined;
  private renderGeneration: number = 0;
  private lastReportedCollapsedHeight: number = 0;

  aboutToAppear(): void {
    this.bindConversation();
  }

  aboutToDisappear(): void {
    this.release();
  }

  private onConversationChanged(): void {
    this.bindConversation();
  }

  private onRefreshSignalChanged(): void {
    if (this.refreshSignal <= 0 || this.currentGroupId.length === 0) {
      return;
    }
    this.scheduleRefreshGroupAttributes(this.currentGroupId);
  }

  private bindConversation(): void {
    const groupId = extractGroupId(this.conversationID);
    if (groupId === this.currentGroupId && (groupId.length === 0 || this.groupListener !== undefined)) {
      return;
    }
    this.release();
    if (groupId.length === 0) {
      return;
    }
    this.currentGroupId = groupId;
    this.groupMemberStore = GroupMemberStore.create(groupId);

    const listener: V2TIMGroupListener = {
      onGroupAttributeChanged: (changedGroupId: string, groupAttributeMap: Map<string, string>): void => {
        if (changedGroupId !== this.currentGroupId) {
          return;
        }
        const raw = groupAttributeMap?.get(KEY_GROUP_ATTRIBUTE);
        this.applyRawAttribute(raw);
      }
    };
    this.groupListener = listener;
    try {
      V2TIMManager.getInstance().addGroupListener(listener);
    } catch (_e) {
    }
    this.fetchGroupAttributes(groupId);
  }

  private release(): void {
    this.renderGeneration++;
    if (this.refreshDebounceTimer !== undefined) {
      clearTimeout(this.refreshDebounceTimer);
      this.refreshDebounceTimer = undefined;
    }
    if (this.groupListener) {
      try {
        V2TIMManager.getInstance().removeGroupListener(this.groupListener);
      } catch (_e) {
      }
      this.groupListener = undefined;
    }
    this.currentGroupId = '';
    this.currentCallId = '';
    this.currentRawState = undefined;
    this.groupMemberStore = undefined;
    this.memberCache.clear();
    this.hide();
  }

  private scheduleRefreshGroupAttributes(groupId: string): void {
    if (this.refreshDebounceTimer !== undefined) {
      clearTimeout(this.refreshDebounceTimer);
    }
    this.refreshDebounceTimer = setTimeout(() => {
      this.refreshDebounceTimer = undefined;
      if (this.currentGroupId === groupId) {
        this.fetchGroupAttributes(groupId);
      }
    }, GROUP_ATTRIBUTES_REFRESH_DEBOUNCE_MS);
  }

  private fetchGroupAttributes(groupId: string): void {
    if (groupId.length === 0) {
      return;
    }
    const generation = this.renderGeneration;
    try {
      V2TIMManager.getGroupManager()
        .getGroupAttributes(groupId, [KEY_GROUP_ATTRIBUTE])
        .then((attributes: Map<string, string>) => {
          if (groupId !== this.currentGroupId || generation !== this.renderGeneration) {
            return;
          }
          const raw = attributes?.get(KEY_GROUP_ATTRIBUTE);
          this.applyRawAttribute(raw);
        })
        .catch(() => {
          if (groupId !== this.currentGroupId || generation !== this.renderGeneration) {
            return;
          }
          if (!this.currentRawState) {
            this.hide();
          }
        });
    } catch (_e) {
      if (!this.currentRawState) {
        this.hide();
      }
    }
  }

  private applyRawAttribute(raw?: string): void {
    const currentUserId = LoginStore.shared().state.loginUserInfo?.userID
      || V2TIMManager.getInstance().getLoginUser()
      || '';
    const parsed = MessageListJoinCallBannerStateParser.parse(raw, currentUserId);
    if (!parsed || parsed.callId.length === 0) {
      this.currentRawState = undefined;
      this.hide();
      return;
    }
    const isNewCall = parsed.callId !== this.currentCallId;
    if (isNewCall) {
      this.isExpanded = false;
    }
    this.currentCallId = parsed.callId;
    this.currentRawState = parsed;
    this.bannerState = this.enrichWithCachedMembers(parsed);
    this.fetchMemberProfiles(parsed);
  }

  private hide(): void {
    this.currentCallId = '';
    this.isExpanded = false;
    this.bannerState = undefined;
    this.reportCollapsedHeight(0);
  }

  private reportCollapsedHeight(height: number): void {
    const normalized = Number.isFinite(height) && height > 0 ? height : 0;
    if (Math.abs(normalized - this.lastReportedCollapsedHeight) <= 0.5 &&
      !(normalized === 0 && this.lastReportedCollapsedHeight !== 0)) {
      return;
    }
    this.lastReportedCollapsedHeight = normalized;
    this.onCollapsedHeightChanged?.(normalized);
  }

  private enrichWithCachedMembers(state: MessageListJoinCallBannerState): MessageListJoinCallBannerState {
    if (this.memberCache.size === 0) {
      return state;
    }
    const enrichedUsers = state.users.map((user: MessageListJoinCallBannerUser): MessageListJoinCallBannerUser => {
      const member = this.memberCache.get(user.id);
      if (!member) {
        return user;
      }
      const displayName = nonBlank(member.friendRemark)
        ?? nonBlank(member.nameCard)
        ?? nonBlank(member.nickname)
        ?? user.displayName;
      const avatarUrl = nonBlank(member.avatarURL) ?? user.avatarUrl;
      return new MessageListJoinCallBannerUser(user.id, displayName, avatarUrl);
    });
    return new MessageListJoinCallBannerState(
      state.callId,
      state.mediaType,
      enrichedUsers,
      state.isCurrentUserJoined
    );
  }

  private fetchMemberProfiles(state: MessageListJoinCallBannerState): void {
    const groupId = this.currentGroupId;
    const memberStore = this.groupMemberStore;
    if (groupId.length === 0 || !memberStore) {
      return;
    }
    const userIds = state.users
      .map((user: MessageListJoinCallBannerUser): string => user.id)
      .filter((id: string): boolean => id.length > 0);
    if (userIds.length === 0) {
      return;
    }
    const generation = this.renderGeneration;
    memberStore.getMemberInfo(userIds, new GetMemberInfoCompletionHandlerAdapter(
      (memberInfoList: GroupMember[]): void => {
        if (this.currentGroupId !== groupId ||
          this.currentCallId !== state.callId ||
          generation !== this.renderGeneration) {
          return;
        }
        if (!memberInfoList || memberInfoList.length === 0) {
          return;
        }
        for (let i = 0; i < memberInfoList.length; i++) {
          const member = memberInfoList[i];
          if (member && member.userID && member.userID.length > 0) {
            this.memberCache.set(member.userID, member);
          }
        }
        if (this.currentRawState) {
          this.bannerState = this.enrichWithCachedMembers(this.currentRawState);
        }
      },
      (_code: number, _desc: string): void => {
      }
    ));
  }

  private toggleExpanded(): void {
    this.getUIContext().animateTo(
      { duration: EXPAND_ANIMATION_DURATION_MS, curve: Curve.EaseOut },
      () => {
        this.isExpanded = !this.isExpanded;
      }
    );
  }

  private handleJoinClick(): void {
    const callId = this.bannerState?.callId ?? '';
    if (callId.length === 0) {
      return;
    }
    const eventData: Record<string, Object> = {};
    eventData['source'] = 'MessageList';
    eventData['event'] = 'onBlankAreaClick';
    EventBus.getInstance().post('onBlankAreaClick', eventData);
    AtomicCallEventPublisher.publishStartJoin(callId);
  }

  private isAudioCall(mediaType: string): boolean {
    const lowercased = mediaType.toLowerCase();
    return lowercased.includes('audio') || lowercased.includes('voice');
  }

  private formatUsersHint(count: number): string {
    this.languageState.getLanguage();
    try {
      const hostContext = this.getUIContext().getHostContext();
      if (!hostContext) {
        return `${count}`;
      }
      const template = hostContext.resourceManager.getStringSync(
        $r('app.string.message_list_join_group_call_users').id
      );
      return template.replace('%d', count.toString());
    } catch (_e) {
      return `${count}`;
    }
  }

  private chevronCommands(): string {
    const w = this.getUIContext().vp2px(CHEVRON_SIZE_VP);
    const h = this.getUIContext().vp2px(CHEVRON_SIZE_VP);
    return `M${w * 0.25} ${h * 0.38} L${w * 0.5} ${h * 0.62} L${w * 0.75} ${h * 0.38}`;
  }

  build() {
    if (this.bannerState) {
      Column() {
        Column() {
          Column() {
            Row() {
              Image(this.isAudioCall(this.bannerState.mediaType)
                ? $rawfile('messagelist/call_icon.svg')
                : $rawfile('messagelist/video_icon.svg'))
                .width(22)
                .height(22)
                .objectFit(ImageFit.Contain)
                .fillColor(this.themeState.colors.buttonColorPrimaryDefault)

              Text(this.formatUsersHint(this.bannerState.users.length))
                .layoutWeight(1)
                .margin({ left: 12, right: 12 })
                .fontSize(15)
                .fontColor(this.themeState.colors.textColorPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              Path()
                .width(CHEVRON_SIZE_VP)
                .height(CHEVRON_SIZE_VP)
                .commands(this.chevronCommands())
                .fill(Color.Transparent)
                .stroke(this.themeState.colors.textColorSecondary)
                .strokeWidth(2)
                .strokeLineCap(LineCapStyle.Round)
                .strokeLineJoin(LineJoinStyle.Round)
                .rotate({ angle: this.isExpanded ? 180 : 0 })
                .animation({ duration: 180, curve: Curve.EaseOut })
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .alignItems(VerticalAlign.Center)
            .onAreaChange((_oldArea: Area, newArea: Area): void => {
              const headerHeight = Number(newArea.height);
              if (headerHeight > 0 && this.bannerState) {
                this.reportCollapsedHeight(headerHeight + CARD_TOP_MARGIN + CARD_BOTTOM_MARGIN);
              }
            })
            .onClick(() => {
              this.toggleExpanded();
            })

            if (this.isExpanded) {
              Column() {
                Scroll() {
                  Row({ space: AVATAR_SPACING_VP }) {
                    ForEach(
                      this.bannerState.users,
                      (user: MessageListJoinCallBannerUser) => {
                        Avatar({
                          content: {
                            type: AvatarContentType.Image,
                            url: user.avatarUrl ?? '',
                            name: user.displayName
                          },
                          avatarSize: AVATAR_SIZE_VP as AvatarSize
                        })
                      },
                      (user: MessageListJoinCallBannerUser): string =>
                        `${user.id}_${user.avatarUrl ?? ''}_${user.displayName}`
                    )
                  }
                  .constraintSize({ minWidth: '100%' })
                  .justifyContent(FlexAlign.Center)
                  .padding({ left: 14, right: 14, top: 18, bottom: 30 })
                }
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .width('100%')

                if (this.bannerState.shouldShowJoinButton) {
                  Divider()
                    .width('100%')
                    .strokeWidth(1)
                    .color(this.themeState.colors.strokeColorSecondary)

                  Row() {
                    Text($r('app.string.message_list_join_group_call'))
                      .fontSize(16)
                      .fontColor(this.themeState.colors.textColorPrimary)
                  }
                  .width('100%')
                  .height(48)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.handleJoinClick();
                  })
                }
              }
              .width('100%')
            }
          }
          .width('100%')
          .borderRadius(CARD_CORNER_RADIUS)
          .clip(true)
        }
        .width('100%')
        .backgroundColor(this.themeState.colors.bgColorOperate)
        .borderRadius(CARD_CORNER_RADIUS)
        .shadow({
          radius: 12,
          color: '#1F000000',
          offsetX: 0,
          offsetY: 2
        })
        .onClick(() => {
        })
      }
      .width('100%')
      .padding({
        left: CARD_HORIZONTAL_MARGIN,
        top: CARD_TOP_MARGIN,
        right: CARD_HORIZONTAL_MARGIN,
        bottom: CARD_BOTTOM_MARGIN
      })
    }
  }
}
