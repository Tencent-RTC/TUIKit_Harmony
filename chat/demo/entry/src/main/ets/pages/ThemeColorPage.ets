import { PageNavBar, ThemeState, ThemeColorPresets, ThemeColorPreset } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index';

class PresetColor {
  hex: string;
  name: Resource;

  constructor(hex: string, name: Resource) {
    this.hex = hex;
    this.name = name;
  }
}

const GREEN_INDEX: number = 3;
const CUSTOM_INDEX: number = 6;
const DEFAULT_GREEN: string = ThemeColorPresets.DEFAULT_PRIMARY_HEX;

function presetName(nameKey: string): Resource {
  switch (nameKey) {
    case 'red':
      return $r('app.string.demo_theme_color_red');
    case 'orange':
      return $r('app.string.demo_theme_color_orange');
    case 'yellow':
      return $r('app.string.demo_theme_color_yellow');
    case 'blue':
      return $r('app.string.demo_theme_color_blue');
    case 'purple':
      return $r('app.string.demo_theme_color_purple');
    default:
      return $r('app.string.demo_theme_color_green');
  }
}

class StopImpl implements ColorStop {
  color: ResourceColor;
  offset: Length;

  constructor(color: ResourceColor, offset: Length) {
    this.color = color;
    this.offset = offset;
  }
}

function stop(color: ResourceColor, offset: number): ColorStop {
  return new StopImpl(color, offset);
}

function hsbToHex(h: number, s: number, b: number): string {
  const sat = s / 100;
  const val = b / 100;
  const c = val * sat;
  const hh = (h % 360) / 60;
  const x = c * (1 - Math.abs((hh % 2) - 1));
  let r = 0;
  let g = 0;
  let bl = 0;
  if (hh < 1) {
    r = c;
    g = x;
  } else if (hh < 2) {
    r = x;
    g = c;
  } else if (hh < 3) {
    g = c;
    bl = x;
  } else if (hh < 4) {
    g = x;
    bl = c;
  } else if (hh < 5) {
    r = x;
    bl = c;
  } else {
    r = c;
    bl = x;
  }
  const m = val - c;
  const toHex = (v: number): string => {
    const n = Math.round((v + m) * 255);
    return (n < 16 ? '0' : '') + n.toString(16).toUpperCase();
  };
  return '#' + toHex(r) + toHex(g) + toHex(bl);
}

function hexToHsb(hex: string): number[] {
  const r = Number.parseInt(hex.substring(1, 3), 16) / 255;
  const g = Number.parseInt(hex.substring(3, 5), 16) / 255;
  const b = Number.parseInt(hex.substring(5, 7), 16) / 255;
  const max = Math.max(r, g, b);
  const min = Math.min(r, g, b);
  const d = max - min;
  let h = 0;
  if (d !== 0) {
    if (max === r) {
      h = ((g - b) / d) % 6;
    } else if (max === g) {
      h = (b - r) / d + 2;
    } else {
      h = (r - g) / d + 4;
    }
    h = h * 60;
    if (h < 0) {
      h += 360;
    }
  }
  const s = max === 0 ? 0 : d / max;
  return [Math.round(h), Math.round(s * 100), Math.round(max * 100)];
}

@Component
export struct ThemeColorPage {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State selectedIndex: number = GREEN_INDEX;
  @State hue: number = 142;
  @State saturation: number = 93;
  @State brightnessValue: number = 76;
  private wheelSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private wheelCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.wheelSettings);
  onClose?: () => void;
  // Shared with every platform (ThemeColorPresets); each preset carries hand-tuned own-bubble colors.
  private presets: PresetColor[] = ThemeColorPresets.ALL.map((preset: ThemeColorPreset): PresetColor =>
    new PresetColor(preset.primaryHex, presetName(preset.nameKey)));

  aboutToAppear(): void {
    const current = this.themeState.currentPrimaryColor;
    if (!current) {
      this.applyHex(DEFAULT_GREEN);
      this.selectedIndex = GREEN_INDEX;
      return;
    }
    const upper = current.toUpperCase();
    const index = this.presets.findIndex((preset: PresetColor): boolean => preset.hex === upper);
    this.applyHex(upper);
    this.selectedIndex = index >= 0 ? index : CUSTOM_INDEX;
  }

  private applyHex(hex: string): void {
    const hsb = hexToHsb(hex);
    this.hue = hsb[0];
    this.saturation = hsb[1];
    this.brightnessValue = hsb[2];
  }

  private currentHex(): string {
    if (this.selectedIndex >= 0 && this.selectedIndex < this.presets.length) {
      return this.presets[this.selectedIndex].hex;
    }
    return hsbToHex(this.hue, this.saturation, this.brightnessValue);
  }

  private drawWheel(): void {
    const gradient = this.wheelCtx.createConicGradient(Math.PI * 1.75, 24, 24);
    gradient.addColorStop(0, '#FF0000');
    gradient.addColorStop(0.17, '#FFFF00');
    gradient.addColorStop(0.33, '#00FF00');
    gradient.addColorStop(0.5, '#00FFFF');
    gradient.addColorStop(0.67, '#0000FF');
    gradient.addColorStop(0.83, '#FF00FF');
    gradient.addColorStop(1, '#FF0000');
    this.wheelCtx.fillStyle = gradient;
    this.wheelCtx.beginPath();
    this.wheelCtx.arc(24, 24, 24, 0, Math.PI * 2);
    this.wheelCtx.fill();
  }

  private commit(): void {
    if (this.selectedIndex === GREEN_INDEX) {
      this.themeState.clearPrimaryColor();
    } else {
      this.themeState.setPrimaryColor(this.currentHex());
    }
    this.onClose?.();
  }

  private reset(): void {
    this.selectedIndex = GREEN_INDEX;
    this.applyHex(DEFAULT_GREEN);
  }

  private onSliderChanged(): void {
    this.selectedIndex = CUSTOM_INDEX;
  }

  private hueTrack(): LinearGradient {
    return new LinearGradient([
      stop('#FF0000', 0), stop('#FFFF00', 0.17), stop('#00FF00', 0.33), stop('#00FFFF', 0.5),
      stop('#0000FF', 0.67), stop('#FF00FF', 0.83), stop('#FF0000', 1)
    ]);
  }

  private saturationTrack(): LinearGradient {
    return new LinearGradient([
      stop(hsbToHex(this.hue, 0, this.brightnessValue), 0), stop(hsbToHex(this.hue, 100, this.brightnessValue), 1)
    ]);
  }

  private brightnessTrack(): LinearGradient {
    return new LinearGradient([
      stop('#000000', 0), stop(hsbToHex(this.hue, this.saturation, 100), 1)
    ]);
  }

  @Builder
  SwatchItem(index: number) {
    Column() {
      Stack() {
        Circle()
          .width(48)
          .height(48)
          .fill(this.presets[index].hex)
        if (this.selectedIndex === index) {
          Image($rawfile('theme_color_check.svg')).width(22).height(22)
        }
      }
      .width(48)
      .height(48)

      Text(this.presets[index].name)
        .fontSize(13)
        .lineHeight(18)
        .fontColor(this.themeState.colors.textColorSecondary)
        .margin({ top: 8 })
    }
    .width('25%')
    .height(94)
    .justifyContent(FlexAlign.Start)
    .onClick(() => {
      this.selectedIndex = index;
      this.applyHex(this.presets[index].hex);
    })
  }

  @Builder
  CustomSwatch() {
    Column() {
      Stack() {
        Canvas(this.wheelCtx)
          .width(48)
          .height(48)
          .onReady(() => {
            this.drawWheel();
          })
        if (this.selectedIndex === CUSTOM_INDEX) {
          Image($rawfile('theme_color_check.svg')).width(22).height(22)
        }
      }
      .width(48)
      .height(48)

      Text($r('app.string.demo_theme_color_custom'))
        .fontSize(13)
        .lineHeight(18)
        .fontColor(this.themeState.colors.textColorSecondary)
        .margin({ top: 8 })
    }
    .width('25%')
    .height(94)
    .justifyContent(FlexAlign.Start)
    .onClick(() => {
      this.selectedIndex = CUSTOM_INDEX;
    })
  }

  @Builder
  SliderRow(kind: number) {
    Column() {
      Row() {
        Text(kind === 0 ? $r('app.string.demo_theme_color_hue') : (kind === 1 ?
        $r('app.string.demo_theme_color_saturation') : $r('app.string.demo_theme_color_brightness')))
          .fontSize(16)
          .fontColor(this.themeState.colors.textColorPrimary)
          .layoutWeight(1)
        Text(kind === 0 ? this.hue + '°' : (kind === 1 ? this.saturation + '%' : this.brightnessValue + '%'))
          .fontSize(14)
          .fontColor(this.themeState.colors.textColorSecondary)
      }
      .width('100%')

      Slider({
        value: kind === 0 ? this.hue : (kind === 1 ? this.saturation : this.brightnessValue),
        min: 0,
        max: kind === 0 ? 360 : 100,
        step: 1,
        style: SliderStyle.OutSet
      })
        .trackThickness(6)
        .trackColor(kind === 0 ? this.hueTrack() : (kind === 1 ? this.saturationTrack() : this.brightnessTrack()))
        .selectedColor(Color.Transparent)
        .blockColor(Color.White)
        .blockSize({ width: 22, height: 22 })
        .blockBorderColor('#1A000000')
        .blockBorderWidth(0.5)
        .height(31)
        .onChange((v: number) => {
          const rounded = Math.round(v);
          if (kind === 0) {
            this.hue = rounded;
          } else if (kind === 1) {
            this.saturation = rounded;
          } else {
            this.brightnessValue = rounded;
          }
          this.onSliderChanged();
        })
    }
    .width('100%')
    .height(65)
    .padding({ left: 16, right: 16, top: 12 })
    .backgroundColor(this.themeState.colors.bgColorOperate)
  }

  build() {
    Column() {
      PageNavBar({
        title: $r('app.string.demo_theme_color_title'),
        rightText: $r('app.string.demo_theme_color_done'),
        onRightClick: () => {
          this.commit();
        },
        onBack: () => {
          this.onClose?.();
        }
      })

      Scroll() {
        Column() {
          Flex({ wrap: FlexWrap.Wrap }) {
            this.SwatchItem(0)
            this.SwatchItem(1)
            this.SwatchItem(2)
            this.SwatchItem(3)
            this.SwatchItem(4)
            this.SwatchItem(5)
            this.CustomSwatch()
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 28, bottom: 4 })
          .backgroundColor(this.themeState.colors.bgColorOperate)

          Text($r('app.string.demo_theme_color_custom_section'))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .width('100%')
            .padding({ left: 16, top: 16, bottom: 10 })

          this.SliderRow(0)
          this.SliderRow(1)
          this.SliderRow(2)

          Button($r('app.string.demo_theme_color_reset'), { type: ButtonType.Normal })
            .width(184)
            .height(48)
            .borderRadius(8)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeState.colors.textColorPrimary)
            .backgroundColor(this.themeState.colors.bgColorEntryCard)
            .margin({ top: 33, bottom: 32 })
            .onClick(() => {
              this.reset();
            })
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.themeState.colors.bgColorTopBar)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}