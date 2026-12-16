import { MessageInfo, MessageType } from '@tencentcloud/atomicxcore';
import { LengthMetrics } from '@kit.ArkUI';
import { SemanticColorScheme } from '../../basecomponent/Index';
import { MessageItemDisplayPolicy } from './MessageItemDisplayPolicy';

const BUBBLE_CORNER_RADIUS: number = 4;
const BUBBLE_POINTED_CORNER_RADIUS: number = 4;
const BUBBLE_BORDER_WIDTH: number = 1;

export class MessageBubbleBackgroundFactory {
  static shouldHideBubbleBackground(message: MessageInfo, isInMergedDetailView: boolean = false): boolean {
    if (message.messageType === MessageType.CUSTOM) {
      // In the merged detail page custom cards are rendered as regular bubbles (green for self),
      // aligned with Android/iOS merged detail list.
      return isInMergedDetailView ? false : MessageItemDisplayPolicy.isRegisteredCustomCard(message);
    }
    return message.messageType === MessageType.IMAGE || message.messageType === MessageType.VIDEO ||
      message.messageType === MessageType.FACE;
  }

  static resolveBackgroundColor(message: MessageInfo, isSelf: boolean,
    colors: SemanticColorScheme, isInMergedDetailView: boolean = false): ResourceColor {
    if (MessageBubbleBackgroundFactory.shouldHideBubbleBackground(message, isInMergedDetailView)) {
      return Color.Transparent;
    }
    // File and merged-record cards stay white on both sides (02-02 #268:97, aligned with WeChat).
    // In the merged detail page whose light background is also white (bgColorOperate), fall back to bgColorDefault.
    if (message.messageType === MessageType.FILE || message.messageType === MessageType.MERGED) {
      if (isInMergedDetailView && colors.bgColorBubbleReciprocal === colors.bgColorOperate) {
        return colors.bgColorDefault;
      }
      return colors.bgColorBubbleReciprocal;
    }
    return isSelf ? colors.bgColorBubbleOwn : colors.bgColorBubbleReciprocal;
  }

  static resolveBorderColor(message: MessageInfo, isSelf: boolean, colors: SemanticColorScheme,
    isInMergedDetailView: boolean = false): ResourceColor {
    if (MessageBubbleBackgroundFactory.shouldHideBubbleBackground(message, isInMergedDetailView)) {
      return Color.Transparent;
    }
    return MessageBubbleBackgroundFactory.resolveBackgroundColor(message, isSelf, colors, isInMergedDetailView);
  }

  static resolveBorderWidth(message: MessageInfo): number {
    return MessageBubbleBackgroundFactory.shouldHideBubbleBackground(message) ? 0 : BUBBLE_BORDER_WIDTH;
  }

  static resolveBorderRadiuses(message: MessageInfo, isRightSide: boolean): LocalizedBorderRadiuses {
    const radius = MessageBubbleBackgroundFactory.shouldHideBubbleBackground(message) ? 0 : BUBBLE_CORNER_RADIUS;
    const roundedRadius = LengthMetrics.vp(radius);
    const pointedRadius = LengthMetrics.vp(BUBBLE_POINTED_CORNER_RADIUS);

    return {
      topStart: isRightSide ? roundedRadius : pointedRadius,
      topEnd: isRightSide ? pointedRadius : roundedRadius,
      bottomStart: roundedRadius,
      bottomEnd: roundedRadius
    } as LocalizedBorderRadiuses;
  }
}
