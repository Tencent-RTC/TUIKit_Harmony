export const HIGHLIGHT_MAX_ALPHA: number = 72 / 255;
export const HIGHLIGHT_DARK_BUBBLE_MAX_ALPHA: number = 128 / 255;
export const HIGHLIGHT_DARK_BUBBLE_LUMINANCE_THRESHOLD: number = 0.5;
export const HIGHLIGHT_DARK_BUBBLE_LIGHTEN_RATIO: number = 0.4;
export const HIGHLIGHT_FLASH_COUNT: number = 3;
export const HIGHLIGHT_FLASH_DURATION_MS: number = 260;
export const HIGHLIGHT_TOTAL_SEGMENTS: number = HIGHLIGHT_FLASH_COUNT * 2;
export const HIGHLIGHT_TOTAL_DURATION_MS: number = HIGHLIGHT_FLASH_DURATION_MS * HIGHLIGHT_TOTAL_SEGMENTS;
export const HIGHLIGHT_MEDIA_CORNER_RADIUS_VP: number = 12;
export const HIGHLIGHT_CUSTOM_CARD_CORNER_RADIUS_VP: number = 8;

const HIGHLIGHT_ARM_TIMEOUT_MS: number = 2000;
const FALLBACK_WARNING_COLOR_HEX: string = '#FFFA9D3B';

interface RgbaColor {
  a: number;
  r: number;
  g: number;
  b: number;
}

export interface BubbleHighlightSpec {
  color: string;
  maxAlpha: number;
}

export interface MessageHighlightListener {
  onHighlightRequested(messageID: string, token: number): void;

  onHighlightCleared(): void;
}

function parseHexColor(color: ResourceColor | undefined): RgbaColor | undefined {
  if (typeof color !== 'string') {
    return undefined;
  }
  let hex = color.trim();
  if (hex.startsWith('#')) {
    hex = hex.substring(1);
  }
  if (hex.length === 6) {
    hex = 'FF' + hex;
  }
  if (hex.length !== 8) {
    return undefined;
  }
  const a = parseInt(hex.substring(0, 2), 16);
  const r = parseInt(hex.substring(2, 4), 16);
  const g = parseInt(hex.substring(4, 6), 16);
  const b = parseInt(hex.substring(6, 8), 16);
  if (Number.isNaN(a) || Number.isNaN(r) || Number.isNaN(g) || Number.isNaN(b)) {
    return undefined;
  }
  return { a, r, g, b };
}

function srgbChannelToLinear(channel255: number): number {
  const normalized = channel255 / 255.0;
  return normalized <= 0.04045
    ? normalized / 12.92
    : Math.pow((normalized + 0.055) / 1.055, 2.4);
}

function calculateRelativeLuminance(color: RgbaColor): number {
  const r = srgbChannelToLinear(color.r);
  const g = srgbChannelToLinear(color.g);
  const b = srgbChannelToLinear(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

function formatRgbHex(r: number, g: number, b: number): string {
  const clamp = (value: number): string => {
    const channel = Math.min(255, Math.max(0, Math.round(value)));
    return channel.toString(16).padStart(2, '0').toUpperCase();
  };
  return `#${clamp(r)}${clamp(g)}${clamp(b)}`;
}

export function resolveBubbleHighlightSpec(
  bubbleColor: ResourceColor | undefined,
  warningColor: string
): BubbleHighlightSpec {
  const parsedBubble = parseHexColor(bubbleColor);
  const isDarkBubble = !parsedBubble ||
    parsedBubble.a === 0 ||
    calculateRelativeLuminance(parsedBubble) < HIGHLIGHT_DARK_BUBBLE_LUMINANCE_THRESHOLD;

  const parsedWarning = parseHexColor(warningColor) ?? parseHexColor(FALLBACK_WARNING_COLOR_HEX)!;
  const lightenRatio = isDarkBubble ? HIGHLIGHT_DARK_BUBBLE_LIGHTEN_RATIO : 0;
  const r = parsedWarning.r + (255 - parsedWarning.r) * lightenRatio;
  const g = parsedWarning.g + (255 - parsedWarning.g) * lightenRatio;
  const b = parsedWarning.b + (255 - parsedWarning.b) * lightenRatio;

  return {
    color: formatRgbHex(r, g, b),
    maxAlpha: isDarkBubble ? HIGHLIGHT_DARK_BUBBLE_MAX_ALPHA : HIGHLIGHT_MAX_ALPHA
  };
}

export function computeHighlightFlashOpacity(phase: number, maxAlpha: number): number {
  if (phase <= 0 || phase >= HIGHLIGHT_TOTAL_SEGMENTS || maxAlpha <= 0) {
    return 0;
  }
  const segment = Math.floor(phase);
  const localT = phase - segment;
  const isFadeIn = segment % 2 === 0;
  const eased = isFadeIn
    ? 0.5 - 0.5 * Math.cos(Math.PI * localT)
    : 0.5 + 0.5 * Math.cos(Math.PI * localT);
  return Math.max(0, Math.min(1, eased)) * maxAlpha;
}

export class MessageHighlightManager {
  private activeMessageID: string = '';
  private activeToken: number = 0;
  private consumedToken: number = 0;
  private armTimer?: number = undefined;
  private listeners: Map<string, Set<MessageHighlightListener>> = new Map();

  register(messageID: string, listener: MessageHighlightListener): void {
    if (!messageID) {
      return;
    }
    let group = this.listeners.get(messageID);
    if (!group) {
      group = new Set<MessageHighlightListener>();
      this.listeners.set(messageID, group);
    }
    group.add(listener);

    if (this.activeMessageID === messageID && this.activeToken > 0 && this.consumedToken !== this.activeToken) {
      listener.onHighlightRequested(messageID, this.activeToken);
    }
  }

  unregister(messageID: string, listener: MessageHighlightListener): void {
    if (!messageID) {
      return;
    }
    const group = this.listeners.get(messageID);
    if (!group) {
      return;
    }
    group.delete(listener);
    if (group.size === 0) {
      this.listeners.delete(messageID);
    }
  }

  triggerHighlight(messageID: string): void {
    if (!messageID) {
      this.clear();
      return;
    }
    this.cancelArmTimer();
    const previousMessageID = this.activeMessageID;
    if (previousMessageID.length > 0 && previousMessageID !== messageID) {
      this.notifyCleared(previousMessageID);
    }

    this.activeMessageID = messageID;
    this.activeToken++;
    const currentToken = this.activeToken;
    this.consumedToken = 0;

    this.armTimer = setTimeout(() => {
      this.armTimer = undefined;
      if (this.activeMessageID === messageID && this.activeToken === currentToken &&
        this.consumedToken !== currentToken) {
        this.activeMessageID = '';
      }
    }, HIGHLIGHT_ARM_TIMEOUT_MS);

    const group = this.listeners.get(messageID);
    if (group && group.size > 0) {
      group.forEach((listener: MessageHighlightListener) => {
        listener.onHighlightRequested(messageID, currentToken);
      });
    }
  }

  markConsumed(messageID: string, token: number): void {
    if (this.activeMessageID === messageID && this.activeToken === token) {
      this.consumedToken = token;
      this.cancelArmTimer();
    }
  }

  completeHighlight(messageID: string, token: number): void {
    if (this.activeMessageID === messageID && this.activeToken === token) {
      this.cancelArmTimer();
      this.activeMessageID = '';
    }
  }

  clear(): void {
    this.cancelArmTimer();
    const previousMessageID = this.activeMessageID;
    this.activeMessageID = '';
    this.consumedToken = 0;
    if (previousMessageID.length > 0) {
      this.notifyCleared(previousMessageID);
    }
  }

  private notifyCleared(messageID: string): void {
    const group = this.listeners.get(messageID);
    if (!group) {
      return;
    }
    group.forEach((listener: MessageHighlightListener) => {
      listener.onHighlightCleared();
    });
  }

  private cancelArmTimer(): void {
    if (this.armTimer !== undefined) {
      clearTimeout(this.armTimer);
      this.armTimer = undefined;
    }
  }
}
