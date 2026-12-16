import { MessageInfo, MessageType, MessageStatus, TextMessagePayload, AudioMessagePayload, CustomMessagePayload, StreamMessagePayload, TipsMessagePayload, GroupTipsInfo, JoinGroup, InviteToGroup, QuitGroup, KickedFromGroup, SetGroupAdmin, CancelGroupAdmin, ChangeGroupName, ChangeGroupAvatar, ChangeGroupNotification, ChangeGroupIntroduction, ChangeGroupOwner, ChangeGroupMuteAll, ChangeJoinGroupApproval, ChangeInviteToGroupApproval, MuteGroupMember, PinGroupMessage, UnpinGroupMessage } from '@tencentcloud/atomicxcore';
import { ConversationType, LoginStore } from '@tencentcloud/atomicxcore';
import { GroupJoinOption, GroupInviteOption } from '@tencentcloud/atomicxcore';
import { GroupMember } from '@tencentcloud/atomicxcore';
import {
  CallingMessageDataProvider,
  CallProtocolType,
  CallStreamMediaType
} from './CallingMessageDataProvider';
import { CustomMessageRendererRegistry } from '../config/CustomMessageRendererRegistry';
import { ChatbotMessageSummaryPolicy } from '../../chatbot/ChatbotMessageListSupport';
import { TypingMessageProtocol } from '../typing/TypingIndicatorController';
import TextUtils from '../../basecomponent/utils/TextUtils';

interface GroupTipsLike {
  opUser?: GroupMember;
  joinMember?: GroupMember;
  inviter?: GroupMember;
  invitees?: GroupMember[];
  quitMember?: GroupMember;
  kickedMembers?: GroupMember[];
  setAdminMembers?: GroupMember[];
  cancelAdminMembers?: GroupMember[];
  groupName?: string;
  groupAvatar?: string;
  groupNotification?: string;
  groupIntroduction?: string;
  groupOwner?: string;
  isMuteAll?: boolean;
  groupJoinOption?: GroupJoinOption;
  groupInviteOption?: GroupInviteOption;
  mutedGroupMembers?: GroupMember[];
  isSelfMuted?: boolean;
  muteTime?: number;
}

export class ReadReceiptLabelInfo {
  text: string;
  isHighlight: boolean;

  constructor(text: string, isHighlight: boolean) {
    this.text = text;
    this.isHighlight = isHighlight;
  }
}

export class MessageUtils {
  static shouldDisplayInMessageList(message: MessageInfo): boolean {
    if (MessageUtils.isMentionMirrorMessage(message)) {
      return false;
    }
    if (MessageUtils.isEmptyStreamMessage(message)) {
      return false;
    }
    return !TypingMessageProtocol.isTypingMessage(message);
  }

  static isEmptyStreamMessage(message: MessageInfo): boolean {
    if (message.messageType !== MessageType.STREAM) {
      return false;
    }
    const payload = message.messagePayload as StreamMessagePayload | undefined;
    return (payload?.markdown ?? '').length === 0;
  }

  // TODO(harmony): IM SDK Harmony leaks GroupSystemMessage (V2TIM_ELEM_TYPE_NONE -> MessageType.UNKNOWN,
  // sender ending with @TIM#SYSTEM) into onRecvNewMessage when mixed with C API. Narrow to UNKNOWN
  // so valid @TIM#SYSTEM messages (e.g. group call timeout CUSTOM hangup) are not dropped.
  static isMentionMirrorMessage(message: MessageInfo): boolean {
    if (message.messageType !== MessageType.UNKNOWN) {
      return false;
    }
    const senderID = message.from?.userID ?? '';
    return senderID.endsWith('@TIM#SYSTEM');
  }

  static getRecallDisplayString(message: MessageInfo): string | Resource {
    const revokeReason = message.revokeReason ?? '';
    let recallResource: Resource;
    if (MessageUtils.isRevokedBySelf(message)) {
      recallResource = $r('app.string.message_tips_you_recall');
    } else if (message.conversationType === ConversationType.GROUP) {
      const revokerName = MessageUtils.revokerDisplayName(message);
      recallResource = revokerName.length > 0
        ? $r('app.string.message_tips_recall_format', revokerName)
        : $r('app.string.message_tips_normal_recall');
    } else {
      recallResource = $r('app.string.message_tips_others_recall');
    }
    if (revokeReason.length > 0) {
      return `${MessageUtils.resourceToString(recallResource)}: ${revokeReason}`;
    }
    return recallResource;
  }

  static getSystemInfoDisplayString(tips?: GroupTipsInfo): string | Resource {
    if (!tips) {
      return '';
    }

    const t = tips as GroupTipsLike;
    if (t.joinMember !== undefined) {
      return $r('app.string.message_tips_join_group',
        MessageUtils.memberDisplayName(t.joinMember));
    } else if (t.invitees !== undefined && t.inviter !== undefined) {
      return $r('app.string.message_tips_invite_join_group',
        MessageUtils.memberDisplayName(t.inviter),
        MessageUtils.joinMemberNames(t.invitees));
    } else if (t.quitMember !== undefined) {
      return $r('app.string.message_tips_leave_group',
        MessageUtils.memberDisplayName(t.quitMember));
    } else if (t.kickedMembers !== undefined && t.opUser !== undefined) {
      return $r('app.string.message_tips_kickoff_group',
        MessageUtils.memberDisplayName(t.opUser),
        MessageUtils.joinMemberNames(t.kickedMembers));
    } else if (t.setAdminMembers !== undefined) {
      return $r('app.string.message_tips_set_admin',
        MessageUtils.joinMemberNames(t.setAdminMembers));
    } else if (t.cancelAdminMembers !== undefined) {
      return $r('app.string.message_tips_cancel_admin',
        MessageUtils.joinMemberNames(t.cancelAdminMembers));
    } else if (t.groupName !== undefined && t.opUser !== undefined) {
      return $r('app.string.message_tips_edit_group_name',
        MessageUtils.memberDisplayName(t.opUser), t.groupName);
    } else if (t.groupAvatar !== undefined && t.opUser !== undefined) {
      return $r('app.string.message_tips_edit_group_avatar',
        MessageUtils.memberDisplayName(t.opUser));
    } else if (t.groupNotification !== undefined && t.opUser !== undefined) {
      return $r('app.string.message_tips_edit_group_announce',
        MessageUtils.memberDisplayName(t.opUser), t.groupNotification);
    } else if (t.groupIntroduction !== undefined && t.opUser !== undefined) {
      return $r('app.string.message_tips_edit_group_intro',
        MessageUtils.memberDisplayName(t.opUser), t.groupIntroduction);
    } else if (t.groupOwner !== undefined && t.opUser !== undefined) {
      return $r('app.string.message_tips_edit_group_owner',
        MessageUtils.memberDisplayName(t.opUser), t.groupOwner);
    } else if (t.isMuteAll !== undefined && t.opUser !== undefined) {
      const op = MessageUtils.memberDisplayName(t.opUser);
      return t.isMuteAll ?
        $r('app.string.message_tips_shutup_all', op) :
        $r('app.string.message_tips_cancel_shutup_all', op);
    } else if (t.groupJoinOption !== undefined && t.opUser !== undefined) {
      return $r('app.string.message_tips_edit_group_join',
        MessageUtils.memberDisplayName(t.opUser),
        MessageUtils.getJoinApprovalDescription(t.groupJoinOption));
    } else if (t.groupInviteOption !== undefined && t.opUser !== undefined) {
      return $r('app.string.message_tips_edit_group_invite',
        MessageUtils.memberDisplayName(t.opUser),
        MessageUtils.getInviteApprovalDescription(t.groupInviteOption));
    } else if (t.mutedGroupMembers !== undefined) {
      const memberShowName = MessageUtils.joinMemberNames(t.mutedGroupMembers);
      const isSelfMuted = t.isSelfMuted ?? false;
      const muteTime = t.muteTime ?? 0;
      if (muteTime === 0) {
        if (isSelfMuted) {
          return $r('app.string.message_tips_self_unmute');
        }
        return $r('app.string.message_tips_member_unmute', memberShowName);
      }
      const duration = MessageUtils.formatMuteTime(muteTime);
      if (isSelfMuted) {
        return $r('app.string.message_tips_self_mute', duration);
      }
      return $r('app.string.message_tips_member_mute', memberShowName, duration);
    } else if (tips instanceof PinGroupMessage && t.opUser !== undefined) {
      return $r('app.string.message_tips_group_pin',
        MessageUtils.memberDisplayName(t.opUser));
    } else if (tips instanceof UnpinGroupMessage && t.opUser !== undefined) {
      return $r('app.string.message_tips_group_unpin',
        MessageUtils.memberDisplayName(t.opUser));
    } else {
      return '';
    }
  }

  static isCommunityCreateGroup(customInfo?: Record<string, string | number | boolean | object>): boolean {
    const rawGroupType = customInfo?.['groupType'];
    if (typeof rawGroupType === 'string' && rawGroupType.toLowerCase() === 'community') {
      return true;
    }
    const rawCmd = customInfo?.['cmd'];
    const cmd: number = typeof rawCmd === 'number' ? rawCmd : (typeof rawCmd === 'string' ? Number(rawCmd) : 0);
    return cmd === 1;
  }

  static getCreateGroupDisplayString(message?: MessageInfo): string | Resource {
    const customPayload = message?.messagePayload as CustomMessagePayload | undefined;
    const customData = customPayload?.customData;
    let customInfo: Record<string, string | number | boolean | object> | undefined = undefined;
    if (customData) {
      try {
        customInfo = JSON.parse(customData) as Record<string, string | number | boolean | object>;
      } catch (error) {
        customInfo = undefined;
      }
    }
    const isCommunity = MessageUtils.isCommunityCreateGroup(customInfo);
    const creatorName = message && message.isSentBySelf !== true ? MessageUtils.senderDisplayName(message) : '';
    if (creatorName.length === 0) {
      return isCommunity ?
        $r('app.string.community_create_tips_message') :
        $r('app.string.group_create_tips_message');
    }
    return isCommunity ?
      $r('app.string.community_create_tips_format', creatorName) :
      $r('app.string.group_create_tips_format', creatorName);
  }

  static getCallStreamMediaType(messageInfo?: MessageInfo): CallStreamMediaType | undefined {
    if (!messageInfo) {
      return undefined;
    }
    if (messageInfo.messageType !== MessageType.CUSTOM) {
      return undefined;
    }
    if (messageInfo.status === MessageStatus.REVOKED || messageInfo.status === MessageStatus.VIOLATION) {
      return undefined;
    }
    const customPayload = messageInfo.messagePayload as CustomMessagePayload | undefined;
    const dataStr = customPayload?.customData;
    if (!dataStr) {
      return undefined;
    }
    try {
      const customInfo = JSON.parse(dataStr) as Record<string, string | number | boolean | object>;
      const callingProvider = new CallingMessageDataProvider(messageInfo);
      if (!callingProvider.isCallingSignal || callingProvider.protocolType === CallProtocolType.unknown) {
        return undefined;
      }
      if (callingProvider.content.length === 0) {
        return undefined;
      }
      if (callingProvider.streamMediaType === CallStreamMediaType.unknown) {
        return undefined;
      }
      if (customInfo) {
        const businessID = customInfo['businessID'];
        if (typeof businessID === 'string' && CustomMessageRendererRegistry.getSummary(businessID) !== undefined) {
          return undefined;
        }
      }
      return callingProvider.streamMediaType;
    } catch (e) {
      return undefined;
    }
  }

  static getMessageAbstract(messageInfo?: MessageInfo): string | Resource {
    if (!messageInfo) {
      return '';
    }
    if (messageInfo.status === MessageStatus.REVOKED) {
      return MessageUtils.getRecallDisplayString(messageInfo);
    }
    if (messageInfo.status === MessageStatus.VIOLATION) {
      return $r('app.string.message_list_violation_message');
    }

    switch (messageInfo.messageType) {
      case MessageType.TEXT: {
        const textPayload = messageInfo.messagePayload as TextMessagePayload | undefined;
        return textPayload?.text || '';
      }
      case MessageType.IMAGE:
        return $r('app.string.message_type_image');
      case MessageType.AUDIO: {
        const audioPayload = messageInfo.messagePayload as AudioMessagePayload | undefined;
        const duration = audioPayload?.audioDuration ?? 0;
        if (duration > 0) {
          return `${TextUtils.getResourceString($r('app.string.message_type_voice'))} ${duration}"`;
        }
        return $r('app.string.message_type_voice');
      }
      case MessageType.FILE:
        return $r('app.string.message_type_file');
      case MessageType.VIDEO:
        return $r('app.string.message_type_video');
      case MessageType.FACE:
        return $r('app.string.message_type_animate_emoji');
      case MessageType.MERGED:
        return $r('app.string.message_type_merged');
      case MessageType.STREAM: {
        const streamPayload = messageInfo.messagePayload as StreamMessagePayload | undefined;
        return MessageUtils.flattenPreviewText(streamPayload?.markdown ?? '');
      }
      case MessageType.CUSTOM: {
        const chatbotSummary = ChatbotMessageSummaryPolicy.getSummary(messageInfo);
        if (chatbotSummary !== undefined) {
          return MessageUtils.flattenPreviewText(chatbotSummary);
        }
        const customPayload = messageInfo.messagePayload as CustomMessagePayload | undefined;
        const dataStr = customPayload?.customData;
        if (!dataStr) {
          return $r('app.string.message_tips_unsupport_custom');
        }
        try {
          const customInfo = JSON.parse(dataStr) as Record<string, string | number | boolean | object>;
          const callingProvider = new CallingMessageDataProvider(messageInfo);
          if (callingProvider.isCallingSignal) {
            return callingProvider.content;
          }
          if (customInfo && customInfo['businessID'] === 'group_create') {
            return MessageUtils.getCreateGroupDisplayString(messageInfo);
          }
          if (customInfo && customInfo['businessID'] === 'text_link') {
            const text = customInfo['text'];
            if (typeof text === 'string' && text.length > 0) {
              return text;
            }
            return $r('app.string.message_tips_unsupport_custom');
          }
          const businessID = customInfo['businessID'];
          if (typeof businessID === 'string') {
            const summary = CustomMessageRendererRegistry.getSummary(businessID);
            if (summary !== undefined) {
              return summary(dataStr);
            }
          }
          return $r('app.string.message_tips_unsupport_custom');
        } catch (e) {
          return $r('app.string.message_tips_unsupport_custom');
        }
      }
      case MessageType.TIPS: {
        const tipsPayload = messageInfo.messagePayload as TipsMessagePayload | undefined;
        const tipsList = tipsPayload?.groupTips;
        if (tipsList && tipsList.length > 0) {
          return MessageUtils.getSystemInfoDisplayString(tipsList[0]);
        }
        return '';
      }
      default:
        return '';
    }
  }

  // 会话列表是单行，流式回复里的换行和缩进要压平，对齐 Android。
  private static flattenPreviewText(text: string): string {
    return text.replace(/\s+/g, ' ').trim();
  }

  static formatMuteTime(seconds: number): string {
    if (seconds <= 0) {
      return '';
    }

    let timeStr = `${seconds} second${seconds > 1 ? 's' : ''}`;

    if (seconds > 60) {
      const second = seconds % 60;
      let min = Math.floor(seconds / 60);
      timeStr = `${min} min ${second} sec`;

      if (min > 60) {
        min = Math.floor(seconds / 60) % 60;
        const hour = Math.floor(Math.floor(seconds / 60) / 60);
        timeStr = `${hour} hour ${min} min ${second} sec`;

        if (hour % 24 === 0) {
          const day = Math.floor(Math.floor(Math.floor(seconds / 60) / 60) / 24);
          timeStr = `${day} day${day > 1 ? 's' : ''}`;
        } else if (hour > 24) {
          const newHour = Math.floor(Math.floor(seconds / 60) / 60) % 24;
          const day = Math.floor(Math.floor(Math.floor(seconds / 60) / 60) / 24);
          timeStr = `${day} day ${newHour} hour ${min} min ${second} sec`;
        }
      }
    }

    return timeStr;
  }

  static convertDateToHMStr(timeStamp?: number): string {
    if (!timeStamp) {
      return '';
    }
    if (timeStamp === 0) {
      return '';
    }
    const date = new Date(timeStamp * 1000);
    const hours = date.getHours().toString().padStart(2, '0');
    const minutes = date.getMinutes().toString().padStart(2, '0');
    return `${hours}:${minutes}`;
  }

  private static getJoinApprovalDescription(option?: GroupJoinOption): string | Resource {
    switch (option) {
      case GroupJoinOption.FORBID:
        return $r('app.string.group_join_disable');
      case GroupJoinOption.AUTH:
        return $r('app.string.group_admin_approve');
      case GroupJoinOption.ANY:
        return $r('app.string.group_auto_approval');
      default:
        return $r('app.string.group_admin_approve');
    }
  }

  private static getInviteApprovalDescription(option?: GroupInviteOption): string | Resource {
    switch (option) {
      case GroupInviteOption.FORBID:
        return $r('app.string.group_invite_disable');
      case GroupInviteOption.AUTH:
        return $r('app.string.group_admin_approve');
      case GroupInviteOption.ANY:
        return $r('app.string.group_auto_approval');
      default:
        return $r('app.string.group_admin_approve');
    }
  }

  private static memberDisplayName(member: GroupMember): string {
    if (member.nameCard && member.nameCard.length > 0) {
      return member.nameCard;
    }
    if (member.friendRemark && member.friendRemark.length > 0) {
      return member.friendRemark;
    }
    if (member.nickname && member.nickname.length > 0) {
      return member.nickname;
    }
    return member.userID;
  }

  private static isRevokedBySelf(message: MessageInfo): boolean {
    const revokerUserID = (message.revokerInfo?.userID ?? '').trim();
    const loginUserID = (LoginStore.shared().state.loginUserInfo?.userID ?? '').trim();
    if (revokerUserID.length > 0 && loginUserID.length > 0) {
      return revokerUserID === loginUserID;
    }
    return message.isSentBySelf === true;
  }

  private static revokerDisplayName(message: MessageInfo): string {
    const revoker = message.revokerInfo;
    if (!revoker) {
      return '';
    }
    if (revoker.nickname && revoker.nickname.trim().length > 0) {
      return revoker.nickname;
    }
    return (revoker.userID ?? '').trim();
  }

  private static resourceToString(resource: Resource): string {
    try {
      return TextUtils.getResourceString(resource);
    } catch (e) {
      return '';
    }
  }

  private static joinMemberNames(members: GroupMember[]): string {
    return members.map((m: GroupMember) => MessageUtils.memberDisplayName(m)).join(', ');
  }

  static senderDisplayName(message: MessageInfo): string {
    const sender = message.from;
    if (!sender) {
      return '';
    }
    if (sender.nameCard && sender.nameCard.length > 0) {
      return sender.nameCard;
    }
    if (sender.friendRemark && sender.friendRemark.length > 0) {
      return sender.friendRemark;
    }
    if (sender.nickname && sender.nickname.length > 0) {
      return sender.nickname;
    }
    return sender.userID ?? '';
  }

  static getMessageAbstractString(messageInfo?: MessageInfo): string {
    const abstract = MessageUtils.getMessageAbstract(messageInfo);
    if (typeof abstract === 'string') {
      return abstract;
    }
    try {
      return TextUtils.getResourceString(abstract);
    } catch (e) {
      return '';
    }
  }

  static shouldShowReadReceipt(message: MessageInfo, enableReadReceipt: boolean,
    isInMergedDetailView: boolean = false): boolean {
    return !isInMergedDetailView &&
      enableReadReceipt === true &&
      message.isSentBySelf === true &&
      !!message.needReadReceipt &&
      message.status === MessageStatus.SEND_SUCCESS &&
      message.messageType !== MessageType.TIPS;
  }

  static getReadReceiptLabelInfo(message: MessageInfo): ReadReceiptLabelInfo | null {
    const isGroup = message.conversationType === ConversationType.GROUP;

    if (!isGroup) {
      const peerRead = message.readReceiptInfo?.isPeerRead === true;
      if (peerRead) {
        return new ReadReceiptLabelInfo(
          getContext().resourceManager.getStringSync($r('app.string.read_receipt_read_by').id), false);
      }
      return new ReadReceiptLabelInfo(
        getContext().resourceManager.getStringSync($r('app.string.read_receipt_delivered_to').id), true);
    }

    const readCount = message.readReceiptInfo?.readCount ?? 0;
    const unreadCount = message.readReceiptInfo?.unreadCount ?? 0;
    const totalCount = readCount + unreadCount;

    if (totalCount > 0 && readCount === totalCount) {
      return new ReadReceiptLabelInfo(
        getContext().resourceManager.getStringSync($r('app.string.read_receipt_all_read').id), false);
    }
    if (readCount > 0) {
      try {
        const template = getContext().resourceManager.getStringSync($r('app.string.read_receipt_n_person_read').id);
        return new ReadReceiptLabelInfo(template.replace('%d', readCount.toString()), false);
      } catch (e) {
        return new ReadReceiptLabelInfo(`${readCount}`, false);
      }
    }
    return new ReadReceiptLabelInfo(
      getContext().resourceManager.getStringSync($r('app.string.read_receipt_delivered_to').id), true);
  }

  private static getStringHash(value: string): string {
    let hash = 0;
    for (let index = 0; index < value.length; index++) {
      hash = ((hash << 5) - hash) + value.charCodeAt(index);
      hash |= 0;
    }
    return hash.toString();
  }

  static getMessageStateHash(message: MessageInfo): string {
    try {
      const stateObj: Map<string, Object | undefined> = new Map();
      stateObj.set('msgID', message.msgID);
      stateObj.set('status', message.status);
      stateObj.set('timestamp', message.timestamp);
      stateObj.set('isSentBySelf', message.isSentBySelf);
      stateObj.set('messageType', message.messageType);
      stateObj.set('receiptIsPeerRead', message.readReceiptInfo?.isPeerRead);
      stateObj.set('receiptReadCount', message.readReceiptInfo?.readCount);
      stateObj.set('receiptUnreadCount', message.readReceiptInfo?.unreadCount);
      stateObj.set('uploadProgress', message.uploadMediaProgress);
      stateObj.set('downloadProgress', message.downloadMediaProgress);
      stateObj.set('extensionListLength', message.extensionList?.length);
      stateObj.set('reactionListLength', message.reactionList?.length);
      if (message.status === MessageStatus.REVOKED) {
        stateObj.set('revokerUserID', message.revokerInfo?.userID);
        stateObj.set('revokerNickname', message.revokerInfo?.nickname);
        stateObj.set('revokeReason', message.revokeReason);
      }
      if (message.quoteInfo) {
        stateObj.set('quoteMsgID', message.quoteInfo.msgID);
        stateObj.set('quoteStatus', message.quoteInfo.status);
        stateObj.set('quoteMessageType', message.quoteInfo.messageType);
        if (message.quoteInfo.messagePayload instanceof TextMessagePayload) {
          stateObj.set('quoteTextLength', message.quoteInfo.messagePayload.text?.length);
        }
      }
      const reactionList = message.reactionList;
      if (reactionList && reactionList.length > 0) {
        const reactionSignature = reactionList
          .map((r) => {
            const users = (r.partialUserList ?? [])
              .map((u) => `${u.userID ?? ''}:${u.nickname ?? ''}`)
              .join(',');
            return `${r.reactionID}:${r.totalUserCount ?? 0}:${r.reactedByMyself ? 1 : 0}:${users}`;
          })
          .join('|');
        stateObj.set('reactionSignature', reactionSignature);
      }

      if (message.messageType === MessageType.TEXT) {
        const textPayload = message.messagePayload as TextMessagePayload | undefined;
        stateObj.set('translatedSize', textPayload?.translatedText?.size);
        stateObj.set('translateLanguage', textPayload?.translateLanguage);
      } else if (message.messageType === MessageType.AUDIO) {
        const audioPayload = message.messagePayload as AudioMessagePayload | undefined;
        stateObj.set('asrTextLength', audioPayload?.asrText?.length);
      } else if (message.messageType === MessageType.CUSTOM) {
        const customPayload = message.messagePayload as CustomMessagePayload | undefined;
        const customData = customPayload?.customData ?? '';
        stateObj.set('customDataHash', MessageUtils.getStringHash(customData));
      } else if (message.messageType === MessageType.STREAM) {
        const streamPayload = message.messagePayload as StreamMessagePayload | undefined;
        stateObj.set('streamMarkdownHash', MessageUtils.getStringHash(streamPayload?.markdown ?? ''));
        stateObj.set('streamEnded', streamPayload?.isStreamEnded);
      }

      const entries: Array<[string, Object | undefined]> = [];
      stateObj.forEach((value: Object | undefined, key: string) => {
        entries.push([key, value]);
      });
      const jsonStr = JSON.stringify(entries);
      let hash = 0;
      for (let i = 0; i < jsonStr.length; i++) {
        const char = jsonStr.charCodeAt(i);
        hash = ((hash << 5) - hash) + char;
      }
      return hash.toString();
    } catch (e) {
      return message.msgID;
    }
  }
}