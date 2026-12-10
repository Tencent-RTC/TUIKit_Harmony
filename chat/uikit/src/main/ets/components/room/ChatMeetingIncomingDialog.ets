import { ThemeState } from '@tencentcloud/atomicx/src/main/ets/basecomponent/Index'
import { ChatMeetingCoordinator } from './ChatMeetingCoordinator'

@Builder
export function ChatMeetingIncomingDialog() {
  ChatMeetingIncomingView()
}

@Component
struct ChatMeetingIncomingView {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()
  @StorageLink('ChatMeetingIncomingTitle') private title: string = ''
  @StorageLink('ChatMeetingIncomingCaller') private caller: string = ''
  @StorageLink('ChatMeetingIncomingOwner') private owner: string = ''
  @StorageLink('ChatMeetingIncomingCount') private count: number = 0
  @StorageLink('ChatMeetingIncomingResponding') responding: boolean = false
  @State private offsetX: number = 0
  @State private dragging: boolean = false
  private static readonly THUMB: number = 64
  private static readonly INSET: number = 4
  private static readonly SLIDER_WIDTH: number = 216
  private static readonly SLIDER_HEIGHT: number = 72

  private visible(): boolean {
    return this.title.length > 0
  }

  private travel(): number {
    return Math.max(ChatMeetingIncomingView.SLIDER_WIDTH - ChatMeetingIncomingView.THUMB -
      ChatMeetingIncomingView.INSET * 2, 0)
  }

  private details(): string {
    const parts: string[] = []
    if (this.owner.length > 0) {
      parts.push(this.stringWith($r('app.string.demo_meeting_call_host_format'), this.owner))
    }
    if (this.count > 0) {
      parts.push(this.stringWith($r('app.string.demo_meeting_count_format'), `${this.count}`))
    }
    return parts.join('  ·  ')
  }

  private inviter(): string {
    if (this.caller.length === 0) {
      return this.stringOf($r('app.string.demo_meeting_call_incoming'))
    }
    return this.stringWith($r('app.string.demo_meeting_call_inviter_format'), this.caller)
  }

  private stringOf(resource: Resource): string {
    try {
      return getContext(this).resourceManager.getStringSync(resource.id)
    } catch (error) {
      return ''
    }
  }

  private stringWith(resource: Resource, value: string): string {
    try {
      return getContext(this).resourceManager.getStringSync(resource.id, value)
    } catch (error) {
      return ''
    }
  }

  build() {
    if (this.visible()) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {

          Text(this.inviter())
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorSecondary)
            .maxLines(2)
            .textAlign(TextAlign.Center)
            .width('100%')

          Text(this.title)
            .fontSize(24)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.themeState.colors.textColorPrimary)
            .maxLines(2)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 84 })

          if (this.details().length > 0) {
            Text(this.details())
              .fontSize(14)
              .fontColor(this.themeState.colors.textColorPrimary)
              .maxLines(2)
              .textAlign(TextAlign.Center)
              .width('100%')
              .margin({ top: 8 })
          }

        }
        .width('100%')
        .height('100%')
        .padding({ left: 24, right: 24, top: 56, bottom: 56 })
        .alignItems(HorizontalAlign.Center)

        Column() {
          Stack({ alignContent: Alignment.Start }) {
            Row()
              .width('100%')
              .height(ChatMeetingIncomingView.SLIDER_HEIGHT)
              .borderRadius(36)
              .backgroundColor(this.themeState.colors.bgColorBubbleReciprocal)

            Text(this.responding ? $r('app.string.demo_meeting_joining') :
              $r('app.string.demo_meeting_call_slide'))
              .fontSize(14)
              .fontColor(this.themeState.colors.textColorButton)
              .maxLines(2)
              .textAlign(TextAlign.Center)
              .padding({ left: this.responding ? ChatMeetingIncomingView.INSET : 76, right: 4 })
              .width(ChatMeetingIncomingView.SLIDER_WIDTH)
              .opacity(this.responding ? 1 : 1 - this.offsetX / Math.max(this.travel(), 1))

            if (!this.responding) {
              Text('➜')
                .fontSize(24)
                .fontColor(this.themeState.colors.textColorButton)
                .width(ChatMeetingIncomingView.THUMB)
                .height(ChatMeetingIncomingView.THUMB)
                .textAlign(TextAlign.Center)
                .borderRadius(ChatMeetingIncomingView.THUMB / 2)
                .backgroundColor(this.themeState.colors.buttonColorAccept)
                .position({ x: ChatMeetingIncomingView.INSET + this.offsetX,
                  y: (ChatMeetingIncomingView.SLIDER_HEIGHT - ChatMeetingIncomingView.THUMB) / 2 })
            }
          }
          .width(ChatMeetingIncomingView.SLIDER_WIDTH)
          .height(ChatMeetingIncomingView.SLIDER_HEIGHT)
          .gesture(
            PanGesture({ direction: PanDirection.Horizontal })
                .onActionStart((event: GestureEvent) => {
                  if (event.fingerList.length === 0) {
                    return
                  }
                  const start = event.fingerList[0].localX - event.offsetX
                  this.dragging = start >= ChatMeetingIncomingView.INSET &&
                    start <= ChatMeetingIncomingView.INSET + ChatMeetingIncomingView.THUMB
                })
                .onActionUpdate((event: GestureEvent) => {
                  if (!this.dragging || event.fingerList.length === 0) {
                    return
                  }
                  const delta = event.offsetX
                  this.offsetX = Math.min(Math.max(delta, 0), this.travel())
                })
                .onActionEnd(() => {
                  if (!this.dragging) {
                    return
                  }
                  this.dragging = false
                  const accepted = this.offsetX >= this.travel() * 0.8
                  this.offsetX = accepted ? this.travel() : 0
                  if (accepted) {
                    this.accept()
                  }
                })
                .onActionCancel(() => { this.dragging = false; this.offsetX = 0 })
          )
          .enabled(!this.responding)
          .accessibilityText($r('app.string.demo_meeting_call_slide'))

          Text($r('app.string.demo_meeting_call_decline'))
            .fontSize(14)
            .fontColor(this.themeState.colors.textColorPrimary)
            .width('100%')
            .height(44)
            .textAlign(TextAlign.Center)
            .margin({ top: 32 })
            .enabled(!this.responding)
            .onClick(() => this.decline())
        }
        .width('100%')
        .padding({ left: 24, right: 24, bottom: 56 })
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.themeState.colors.bgColorOperate)
      .hitTestBehavior(HitTestMode.Default)
    }
  }

  private accept(): void {
    if (this.responding) {
      return
    }
    ChatMeetingCoordinator.acceptIncomingInvitation()
  }

  private decline(): void {
    if (this.responding) {
      return
    }
    ChatMeetingCoordinator.declineIncomingInvitation()
  }
}
