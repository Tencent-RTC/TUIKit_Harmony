import { ThemeState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index'

export class ChatMeetingStartSheet {
  static show(conversationID: string, onConfirm: () => void): void {
    if (ChatMeetingStartSheet.pendingConfirm !== undefined) {
      return
    }
    ChatMeetingStartSheet.pendingConfirm = onConfirm
    AppStorage.setOrCreate('ChatMeetingStartRequest', conversationID)
  }
  static pendingConfirm?: () => void = undefined

  static confirm(): void {
    const action = ChatMeetingStartSheet.pendingConfirm
    ChatMeetingStartSheet.clear()
    if (action !== undefined) {
      action()
    }
  }

  static cancel(): void {
    ChatMeetingStartSheet.clear()
  }

  private static clear(): void {
    ChatMeetingStartSheet.pendingConfirm = undefined
    AppStorage.setOrCreate('ChatMeetingStartRequest', '')
  }
}

@Builder
export function ChatMeetingStartSheetView() {
  ChatMeetingStartSheetBuilder()
}

@Component
struct ChatMeetingStartSheetBuilder {
  @StorageLink('ChatMeetingStartRequest') request: string = ''
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()

  build() {
    if (this.request.length > 0) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => ChatMeetingStartSheet.cancel())
        Column() {
          Text($r('app.string.demo_meeting_confirm_description'))
            .fontSize(13)
            .fontColor(this.themeState.colors.textColorSecondary)
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ left: 24, right: 24, top: 16, bottom: 16 })

          Divider().color(this.themeState.colors.strokeColorPrimary).strokeWidth(0.5)

          Text($r('app.string.demo_meeting_start'))
            .fontSize(16)
            .fontColor(this.themeState.colors.textColorLink)
            .width('100%')
            .height(52)
            .textAlign(TextAlign.Center)
            .onClick(() => ChatMeetingStartSheet.confirm())

          Divider().color(this.themeState.colors.strokeColorPrimary).strokeWidth(0.5)

          Text($r('app.string.demo_meeting_cancel'))
            .fontSize(16)
            .fontColor(this.themeState.colors.textColorPrimary)
            .width('100%')
            .height(52)
            .textAlign(TextAlign.Center)
            .onClick(() => ChatMeetingStartSheet.cancel())
        }
        .width('100%')
        .backgroundColor(this.themeState.colors.bgColorOperate)
        .borderRadius({ topLeft: 12, topRight: 12 })
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Default)
    }
  }
}
