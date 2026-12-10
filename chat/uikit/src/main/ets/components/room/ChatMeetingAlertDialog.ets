import { ThemeState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index'
import { ChatMeetingCoordinator } from './ChatMeetingCoordinator'

@Builder
export function ChatMeetingAnnouncementFailureDialog() {
  ChatMeetingAnnouncementFailureView()
}

@Component
struct ChatMeetingAnnouncementFailureView {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()
  @StorageLink('ChatMeetingAnnouncementFailure') private message: string = ''

  private content(): string {
    if (this.message.length === 0) {
      return ''
    }
    const inviter = ChatMeetingCoordinator.stringOf($r('app.string.demo_meeting_invitation_failed'))
    const lines = this.message.split('\n')
    const code = lines.length > 0 ? lines[0] : ''
    const description = lines.length > 1 ? lines[1] : ''
    const head = `${inviter} (${code})`
    return description.length > 0 ? `${head}\n${description}` : head
  }

  build() {
    if (this.message.length > 0) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => {})

        Column() {
          Text(this.content())
            .fontSize(15)
            .fontColor(this.themeState.colors.textColorPrimary)
            .width('100%')
            .textAlign(TextAlign.Center)
            .maxLines(4)
            .padding({ left: 20, right: 20, top: 20, bottom: 8 })

          Text($r('app.string.demo_meeting_meeting_created'))
            .fontSize(13)
            .fontColor(this.themeState.colors.textColorSecondary)
            .width('100%')
            .textAlign(TextAlign.Center)
            .maxLines(3)
            .padding({ left: 20, right: 20, bottom: 16 })

          Divider().color(this.themeState.colors.strokeColorPrimary).strokeWidth(0.5)

          Row() {
            Text($r('app.string.demo_meeting_cancel'))
              .fontSize(16)
              .fontColor(this.themeState.colors.textColorPrimary)
              .layoutWeight(1)
              .height(48)
              .textAlign(TextAlign.Center)
              .onClick(() => ChatMeetingCoordinator.cancelFailedStart())

            Divider().vertical(true).color(this.themeState.colors.strokeColorPrimary).strokeWidth(0.5).height(48)

            Text($r('app.string.demo_meeting_retry'))
              .fontSize(16)
              .fontColor(this.themeState.colors.textColorLink)
              .layoutWeight(1)
              .height(48)
              .textAlign(TextAlign.Center)
              .onClick(() => ChatMeetingCoordinator.retryInvitation())
          }
          .width('100%')
        }
        .width('86%')
        .constraintSize({ maxWidth: 320 })
        .borderRadius(12)
        .backgroundColor(this.themeState.colors.bgColorDialog)
        .clip(true)
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Default)
    }
  }
}
