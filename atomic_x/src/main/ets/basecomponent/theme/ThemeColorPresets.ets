/**
 * A preset primary color offered by the theme color picker (WeChat palette, design 06-05).
 * Each preset carries hand-tuned own-message bubble colors; any other primary color derives
 * them with OwnBubbleColorDeriver.
 */
export class ThemeColorPreset {
  nameKey: string;
  primaryHex: string;
  ownBubbleLightHex: string;
  ownBubbleDarkHex: string;

  constructor(nameKey: string, primaryHex: string, ownBubbleLightHex: string, ownBubbleDarkHex: string) {
    this.nameKey = nameKey;
    this.primaryHex = primaryHex;
    this.ownBubbleLightHex = ownBubbleLightHex;
    this.ownBubbleDarkHex = ownBubbleDarkHex;
  }
}

export class ThemeColorPresets {
  /** WeChat brand green. Choosing it means "not customized": the built-in WeChat scheme is used. */
  static readonly DEFAULT_PRIMARY_HEX: string = '#07C160';

  static readonly ALL: ThemeColorPreset[] = [
    new ThemeColorPreset('red', '#FA5151', '#FFC2BD', '#EE6964'),
    new ThemeColorPreset('orange', '#FA9D3B', '#FFC896', '#E58A2E'),
    new ThemeColorPreset('yellow', '#FFC300', '#FFDD6B', '#D6A71A'),
    new ThemeColorPreset('green', ThemeColorPresets.DEFAULT_PRIMARY_HEX, '#97EC68', '#2CB562'),
    new ThemeColorPreset('blue', '#2782D7', '#B3D7FF', '#3D9BF5'),
    new ThemeColorPreset('purple', '#9270CA', '#D9C8FF', '#AA7EEF')
  ];

  static presetFor(primaryHex: string | undefined): ThemeColorPreset | undefined {
    if (!primaryHex) {
      return undefined;
    }
    const upper = primaryHex.trim().toUpperCase();
    return ThemeColorPresets.ALL.find((preset: ThemeColorPreset): boolean => preset.primaryHex === upper);
  }

  /** Own-message bubble color for a custom primary color: the preset value, or a derived one. */
  static ownBubbleHex(primaryHex: string, isLight: boolean): string {
    const preset = ThemeColorPresets.presetFor(primaryHex);
    if (preset) {
      return isLight ? preset.ownBubbleLightHex : preset.ownBubbleDarkHex;
    }
    return OwnBubbleColorDeriver.derive(primaryHex, isLight);
  }
}

/**
 * Derives a WeChat-like own-message bubble from any primary color: keeps the lightness and
 * colorfulness of the WeChat bubble (#97EC68 / #2CB562) and takes the hue of the primary color,
 * in OKLCH. Yellows are softened (light) / lifted (dark) so they do not turn muddy, cyans are
 * softened, and low-chroma primaries give a proportionally neutral bubble.
 * Same algorithm and constants on every platform; keep them in sync.
 */
export class OwnBubbleColorDeriver {
  private static readonly LIGHT_LIGHTNESS: number = 0.861;
  private static readonly LIGHT_CHROMA: number = 0.186;
  private static readonly DARK_LIGHTNESS: number = 0.683;
  private static readonly DARK_CHROMA: number = 0.166;

  static derive(primaryHex: string, isLight: boolean): string {
    const lch = OwnBubbleColorDeriver.oklch(primaryHex);
    const chroma = lch[1];
    const hue = lch[2];
    const saturation = Math.min(1, chroma / 0.12);
    const yellowWeight = Math.max(0, 1 - OwnBubbleColorDeriver.hueDistance(hue, 95) / 45);
    const cyanWeight = Math.max(0, 1 - OwnBubbleColorDeriver.hueDistance(hue, 195) / 30);
    let lightness: number;
    let targetChroma: number;
    if (isLight) {
      lightness = OwnBubbleColorDeriver.LIGHT_LIGHTNESS;
      targetChroma = Math.min(
        OwnBubbleColorDeriver.LIGHT_CHROMA * (1 - 0.35 * yellowWeight) * (1 - 0.45 * cyanWeight),
        0.9 * OwnBubbleColorDeriver.maxChroma(lightness, hue)
      ) * saturation;
    } else {
      lightness = OwnBubbleColorDeriver.DARK_LIGHTNESS + 0.06 * yellowWeight;
      targetChroma = Math.min(OwnBubbleColorDeriver.DARK_CHROMA,
        0.85 * OwnBubbleColorDeriver.maxChroma(lightness, hue)) * saturation;
    }
    const rgb = OwnBubbleColorDeriver.linearSrgb(lightness, targetChroma, hue);
    const toHex = (v: number): string => OwnBubbleColorDeriver.encode(v).toString(16).padStart(2, '0').toUpperCase();
    return '#' + toHex(rgb[0]) + toHex(rgb[1]) + toHex(rgb[2]);
  }

  private static hueDistance(a: number, b: number): number {
    const d = Math.abs(a - b) % 360;
    return Math.min(d, 360 - d);
  }

  private static oklch(hex: string): number[] {
    const parsed = parseInt(hex.trim().replace('#', ''), 16);
    const value = isNaN(parsed) ? 0 : parsed;
    const r = OwnBubbleColorDeriver.decode((value >> 16) & 0xFF);
    const g = OwnBubbleColorDeriver.decode((value >> 8) & 0xFF);
    const b = OwnBubbleColorDeriver.decode(value & 0xFF);
    const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    const lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
    const a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
    const bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
    let hue = Math.atan2(bb, a) * 180 / Math.PI;
    if (hue < 0) {
      hue += 360;
    }
    return [lightness, Math.sqrt(a * a + bb * bb), hue];
  }

  private static linearSrgb(lightness: number, chroma: number, hue: number): number[] {
    const a = chroma * Math.cos(hue * Math.PI / 180);
    const b = chroma * Math.sin(hue * Math.PI / 180);
    const l = Math.pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3);
    const m = Math.pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3);
    const s = Math.pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3);
    return [
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    ];
  }

  private static maxChroma(lightness: number, hue: number): number {
    let low = 0;
    let high = 0.4;
    for (let i = 0; i < 24; i++) {
      const mid = (low + high) / 2;
      const inGamut = OwnBubbleColorDeriver.linearSrgb(lightness, mid, hue)
        .every((c: number): boolean => c >= -0.0001 && c <= 1.0001);
      if (inGamut) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return low;
  }

  private static decode(channel: number): number {
    const c = channel / 255;
    return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
  }

  private static encode(linear: number): number {
    const c = Math.max(0, Math.min(1, linear));
    const srgb = c <= 0.0031308 ? 12.92 * c : 1.055 * Math.pow(c, 1 / 2.4) - 0.055;
    return Math.round(srgb * 255);
  }
}
