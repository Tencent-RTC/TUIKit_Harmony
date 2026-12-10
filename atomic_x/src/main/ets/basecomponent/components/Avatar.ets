import { ThemeState, Colors, AppBuilderConfig } from '../Index';
import { GlobalAvatarShape } from '../utils/AppBuilderHelper';
import TextUtils from '../utils/TextUtils';

// Add all enum definitions, aligned with Swift version

export enum AvatarType {
  Image = 'image',
  Text = 'text',
  Symbol = 'symbol',
  Local = 'local'
}

export enum AvatarSize {
  XS = 24,
  S = 32,
  M = 40,
  L = 48,
  XL = 64,
  XXL = 96
}

export enum AvatarShape {
  Round = 'round',
  RoundedRectangle = 'roundedRectangle',
  Rectangle = 'rectangle'
}

export enum AvatarBadgePosition {
  Up = 'up',
  Bottom = 'bottom'
}

export enum AvatarStatus {
  None = 'none',
  Online = 'online',
  Offline = 'offline'
}

export enum AvatarBadge {
  None = 'none',
  Dot = 'dot',
  Text = 'text',
  Count = 'count'
}

// Avatar content types - aligned with Swift AvatarContent enum
export enum AvatarContentType {
  Image = 'image',
  Text = 'text',
  Symbol = 'symbol',
  Local = 'local'
}

export interface AvatarContent {
  type: AvatarContentType;
  url?: string;
  name?: string;
  isGroup?: boolean;
}

// Badge configuration interface
export interface AvatarBadgeConfig {
  type: AvatarBadge;
  text?: string;
  count?: number;
  position?: AvatarBadgePosition;
}

@Component
export struct Avatar {
  private static readonly LETTER_PALETTE: string[] =
    ['#5B8FF9', '#5AD8A6', '#F6903D', '#E8684A', '#9270CA', '#6DC8EC', '#269A99', '#FF99C3'];
  @Prop content?: AvatarContent;
  @Prop avatarSize: AvatarSize = AvatarSize.M;
  @Prop status?: AvatarStatus;
  @Prop badge?: AvatarBadgeConfig;
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  @State private imageLoaded: boolean = false;
  @State private imageError: boolean = false;
  @State private config: AppBuilderConfig = AppBuilderConfig.getInstance();
  @Prop shape?: AvatarShape = this.convertShape(this.config.avatarShape);

  aboutToAppear() {
    this.imageLoaded = false;
    this.imageError = false;
  }

  build() {
    Stack() {
      // Main avatar content
      this.AvatarContentBuilder()

      // Status indicator
      if (this.status && this.status !== AvatarStatus.None) {
        this.StatusDotBuilder()
      }

      // Badge
      if (this.badge && this.badge.type !== AvatarBadge.None) {
        this.BadgeBuilder()
      }
    }
    .width(this.avatarSize)
    .height(this.avatarSize)
  }

  @Builder
  AvatarContentBuilder() {
    Stack() {
      // Render by content type or traditional way
      if (this.content) {
        this.renderByContentType()
      }
    }
  }

  @Builder
  renderByContentType() {
    if (this.content) {
      if (this.content.type === AvatarContentType.Image) {
        if (this.content.url && this.imageLoaded && !this.imageError) {
          Image(this.content.url)
            .width(this.avatarSize)
            .height(this.avatarSize)
            .objectFit(ImageFit.Cover)
            .borderRadius(this.computedBorderRadius())
        } else {
          this.DefaultAvatarBuilder(this.content.name)
        }

        // Hidden image for loading detection
        if (this.content.url) {
          Image(this.content.url)
            .width(0)
            .height(0)
            .visibility(Visibility.Hidden)
            .onComplete(() => {
              this.imageLoaded = true;
              this.imageError = false;
            })
            .onError(() => {
              this.imageLoaded = false;
              this.imageError = true;
            })
        }
      } else if (this.content.type === AvatarContentType.Text) {
        this.DefaultAvatarBuilder(this.content.name)
      } else if (this.content.type === AvatarContentType.Symbol) {
        this.SymbolAvatarBuilder()
      } else if (this.content.type === AvatarContentType.Local) {
        this.LocalAvatarBuilder(this.content.isGroup)
      }
    }
  }

  @Builder
  DefaultAvatarBuilder(name?: string) {
    Stack() {
      Column()
        .width(this.avatarSize)
        .height(this.avatarSize)
        .backgroundColor(this.hasValidName(name || this.content?.name) ?
        Avatar.LETTER_PALETTE[this.paletteIndex(name || this.content?.name)] : this.themeState.colors.bgColorAvatar)
        .borderRadius(this.computedBorderRadius())

      if (this.hasValidName(name || this.content?.name)) {
        Text(TextUtils.getAvatarLetter(name || this.content?.name))
          .fontSize(this.avatarFontSize())
          .fontWeight(500)
          .fontColor(Colors.White1)
      } else {
        Image($rawfile('basecomponent/avatar_person.svg'))
          .width(this.avatarSize * 0.6)
          .height(this.avatarSize * 0.6)
          .objectFit(ImageFit.Contain)
          .fillColor(this.themeState.colors.textColorPrimary)
      }
    }
  }

  @Builder
  SymbolAvatarBuilder() {
    Stack() {
      Column()
        .width(this.avatarSize)
        .height(this.avatarSize)
        .backgroundColor(this.themeState.colors.bgColorAvatar)
        .borderRadius(this.computedBorderRadius())

      Image($rawfile('basecomponent/avatar_person.svg'))
        .width(this.avatarSize * 0.6)
        .height(this.avatarSize * 0.6)
        .objectFit(ImageFit.Contain)
        .fillColor(this.themeState.colors.textColorPrimary)
    }
  }

  @Builder
  LocalAvatarBuilder(isGroup?: boolean) {
    Image($rawfile(isGroup ? 'basecomponent/avatar_group.svg' : 'basecomponent/avatar_person.svg'))
      .width(this.avatarSize * 0.6)
      .height(this.avatarSize * 0.6)
      .objectFit(ImageFit.Contain)
      .fillColor(this.themeState.colors.textColorPrimary)
  }

  @Builder
  StatusDotBuilder() {
    if (this.status && this.status !== AvatarStatus.None) {
      Circle()
        .width(8)
        .height(8)
        .fill(this.statusColor())
        .stroke(this.themeState.colors.bgColorDefault)
        .strokeWidth(1)
        .position({
          x: this.avatarSize - 8,
          y: this.avatarSize - 8
        })
    }
  }

  @Builder
  BadgeBuilder() {
    if (this.badge && this.badge.type !== AvatarBadge.None) {
      if (this.badge.type === AvatarBadge.Dot) {
        Circle()
          .width(10)
          .height(10)
          .fill(this.themeState.colors.buttonColorHangupDefault)
          .position({ x: this.avatarSize - 6, y: -4 })
      } else if (this.badge.type === AvatarBadge.Text && this.badge.text) {
        Text(this.badge.text)
          .fontSize(12)
          .fontColor(this.themeState.colors.textColorButton)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .height(18)
          .constraintSize({ minWidth: 18 })
          .padding({ left: 5, right: 5 })
          .backgroundColor(this.themeState.colors.buttonColorHangupDefault)
          .borderRadius(9)
          .position({ x: '100%', y: 0 })
          .translate({ x: '-50%', y: '-50%' })
      } else if (this.badge.type === AvatarBadge.Count && this.badge.count !== undefined) {
        Text(this.badge.count > 99 ? "99+" : this.badge.count.toString())
          .fontSize(12)
          .fontColor(this.themeState.colors.textColorButton)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .height(18)
          .constraintSize({ minWidth: 18 })
          .padding({ left: 5, right: 5 })
          .backgroundColor(this.themeState.colors.buttonColorHangupDefault)
          .borderRadius(9)
          .position({ x: '100%', y: 0 })
          .translate({ x: '-50%', y: '-50%' })
      }
    }
  }

  private paletteIndex(name?: string): number {
    const text = (name ?? '').trim();
    let hash = 0;
    for (let i = 0; i < text.length; i++) {
      hash = (hash * 31 + text.charCodeAt(i)) % 997;
    }
    return hash % Avatar.LETTER_PALETTE.length;
  }

  private avatarFontSize(): number {
    return Math.max(10, this.avatarSize * 0.425);
  }

  private hasValidName(name?: string): boolean {
    return !!name && name.trim().length > 0;
  }

  private computedBorderRadius(): number {
    const shape = this.shape;
    const size = this.avatarSize;

    switch (shape) {
      case AvatarShape.Round:
        return size / 2;
      case AvatarShape.RoundedRectangle:
        if (size <= AvatarSize.M) {
          return 4;
        }
        if (size <= 56) {
          return 5;
        }
        if (size <= 72) {
          return Math.round(size / 10);
        }
        return 12;
      case AvatarShape.Rectangle:
        return 0;
      default:
        return size / 2;
    }
  }

  private statusColor(): string {
    switch (this.status) {
      case AvatarStatus.Online:
        return this.themeState.colors.textColorSuccess;
      case AvatarStatus.Offline:
        return Colors.GrayLight7;
      default:
        return 'transparent';
    }
  }

  private convertShape(shape: GlobalAvatarShape): AvatarShape {
    switch (shape) {
      case GlobalAvatarShape.CIRCULAR:
        return AvatarShape.Round;
      case GlobalAvatarShape.SQUARE:
        return AvatarShape.Rectangle;
      case GlobalAvatarShape.ROUNDED:
        return AvatarShape.RoundedRectangle;
      default:
        return AvatarShape.RoundedRectangle;
    }
  }
} 