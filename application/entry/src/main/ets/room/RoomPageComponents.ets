export function roomText(name: string, ...args: (string | number)[]): string {
  return getContext().resourceManager.getStringByNameSync(name, ...args)
}

export class RoomPageTheme {
  static readonly accent: string = '#FF0071E3'
  static readonly accentSoft: string = '#FF3890E9'
  static readonly canvas: string = '#FFF5F4F5'
  static readonly surface: string = '#FFFFFFFF'
  static readonly primary: string = '#FF1C1B1C'
  static readonly secondary: string = '#FF636263'
  static readonly tertiary: string = '#FF8E8D8E'
  static readonly hover: string = '#0F1C1B1C'
}

export enum RoomMediaDevice {
  MICROPHONE,
  SPEAKER,
  CAMERA,
}

@Component
export struct RoomMediaOptions {
  @Prop microphoneOn: boolean = true
  @Prop speakerOn: boolean = true
  @Prop cameraOn: boolean = true
  onChange?: (device: RoomMediaDevice, isOn: boolean) => void

  @Builder
  optionRow(title: string, isOn: boolean, device: RoomMediaDevice) {
    Row() {
      Text(title).fontSize(15).fontColor(RoomPageTheme.primary)
      Blank()
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(RoomPageTheme.accent)
        .onChange((value: boolean) => this.onChange?.(device, value))
    }
    .width('100%')
    .height(56)
  }

  build() {
    Column() {
      this.optionRow(roomText('app_room_pre_mic_on'), this.microphoneOn, RoomMediaDevice.MICROPHONE)
      this.optionRow(roomText('app_room_pre_speaker_on'), this.speakerOn, RoomMediaDevice.SPEAKER)
      this.optionRow(roomText('app_room_pre_camera_on'), this.cameraOn, RoomMediaDevice.CAMERA)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 4 })
    .backgroundColor(RoomPageTheme.surface)
    .borderRadius(12)
    .clip(true)
  }
}
