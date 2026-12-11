import { RoomResources } from '../util/RoomResources'

export enum RoomThemeMode {
  SYSTEM = 0,
  LIGHT = 1,
  DARK = 2,
}

export function themeDisplayName(mode: RoomThemeMode): string {
  switch (mode) {
    case RoomThemeMode.LIGHT:
      return RoomResources.string('roomkit_settings_theme_light')
    case RoomThemeMode.DARK:
      return RoomResources.string('roomkit_settings_theme_dark')
    default:
      return RoomResources.string('roomkit_settings_theme_system')
  }
}

export class RoomTheme {
  static readonly revisionKey: string = 'roomkit.internal.theme.revision'
  static readonly applicationColorModeKey: string = 'roomkit.internal.theme.colorMode'
  static readonly systemColorModeKey: string = 'colorMode'
  private static currentMode: RoomThemeMode = RoomThemeMode.SYSTEM

  static get mode(): RoomThemeMode {
    return RoomTheme.currentMode
  }

  static get colorMode(): ThemeColorMode {
    switch (RoomTheme.mode) {
      case RoomThemeMode.LIGHT:
        return ThemeColorMode.LIGHT
      case RoomThemeMode.DARK:
        return ThemeColorMode.DARK
      default:
        return ThemeColorMode.SYSTEM
    }
  }

  static resolveColorMode(systemColorMode: ColorMode, colorMode: ThemeColorMode): ThemeColorMode {
    if (colorMode !== ThemeColorMode.SYSTEM) {
      return colorMode
    }
    return systemColorMode === ColorMode.DARK ? ThemeColorMode.DARK : ThemeColorMode.LIGHT
  }

  static setMode(mode: RoomThemeMode): void {
    if (RoomTheme.mode === mode) {
      return
    }
    RoomTheme.currentMode = mode
    const revision = AppStorage.get<number>(RoomTheme.revisionKey) ?? 0
    AppStorage.setOrCreate(RoomTheme.revisionKey, revision + 1)
    AppStorage.setOrCreate(RoomTheme.applicationColorModeKey, RoomTheme.colorMode)
  }
}

AppStorage.setOrCreate(RoomTheme.applicationColorModeKey, RoomTheme.colorMode)
Environment.envProp(RoomTheme.systemColorModeKey, ColorMode.LIGHT)
