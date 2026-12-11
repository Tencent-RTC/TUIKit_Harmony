import {
  AITranscriberStore,
  TranscriberMessage,
  TranscriberState,
} from '@tencentcloud/atomicxcore'
import { RoomAvatar } from '../../../base/avatar/RoomAvatar'
import { RoomLoadingDotsView } from '../../../base/theme/RoomLoadingDotsView'
import { RoomResources } from '../../../base/util/RoomResources'
import { translatedText } from '../../../base/util/TranscriptText'

@Observed
class CaptionRowState {
  readonly slotId: number
  speakerUserId: string = ''
  speakerName: string = ''
  sourceText: string = ''
  translation: string = ''
  isCompleted: boolean = false
  signature: string = ''
  messageTimestamp: number = 0
  isVisible: boolean = false
  timeoutId: number = -1

  constructor(slotId: number) {
    this.slotId = slotId
  }
}

@Component
struct CaptionRowView {
  @ObjectLink row: CaptionRowState

  build() {
    if (this.row.isVisible) {
      Column({ space: 3 }) {
        Row({ space: 6 }) {
          RoomAvatar({
            text: this.row.speakerName,
            avatarSize: 20,
          })
          Text(this.row.speakerName)
            .fontSize(12.75)
            .fontWeight(600)
            .fontColor($r('app.color.roomkit_caption_name'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (!this.row.isCompleted) {
            RoomLoadingDotsView({ dotColor: $r('app.color.roomkit_caption_transcribing') })
          }
        }
        .width('100%')
        .height(16)
        .padding({ right: 28 })
        Text(this.row.sourceText)
          .width('100%')
          .fontSize(15)
          .lineHeight(22)
          .fontColor($r('app.color.roomkit_fg_on_accent'))
          .maxLines(5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.row.translation.trim().length > 0) {
          Text(this.row.translation)
            .width('100%')
            .fontSize(12.75)
            .lineHeight(18)
            .fontColor($r('app.color.roomkit_caption_translation'))
            .maxLines(5)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }
}

@Component
export struct CaptionOverlay {
  @Prop roomID: string = ''
  @State private transcriberState?: TranscriberState = undefined
  onShowTranscriptList?: () => void
  onClose?: () => void

  aboutToAppear(): void {
    this.transcriberState = AITranscriberStore.create(this.roomID).transcriberState as TranscriberState
  }

  build() {
    if (this.transcriberState !== undefined) {
      CaptionOverlayContent({
        roomID: this.roomID,
        transcriberState: this.transcriberState as TranscriberState,
        onShowTranscriptList: () => this.onShowTranscriptList?.(),
        onClose: () => this.onClose?.(),
      })
    }
  }
}

@Component
struct CaptionOverlayContent {
  @Prop roomID: string = ''
  @ObjectLink @Watch('onTranscriberStateChanged') transcriberState: TranscriberState
  @State private captionRows: CaptionRowState[] = [new CaptionRowState(0), new CaptionRowState(1)]
  @State private cardHeight: number = 0
  @State private containerWidth: number = 0
  private stateSignature: string = ''
  onShowTranscriptList?: () => void
  onClose?: () => void

  aboutToAppear(): void {
    this.stateSignature = this.currentStateSignature()
    this.updateRows()
  }

  aboutToDisappear(): void {
    this.captionRows.forEach((row: CaptionRowState) => clearTimeout(row.timeoutId))
  }

  onTranscriberStateChanged(): void {
    const signature = this.currentStateSignature()
    if (signature === this.stateSignature) {
      return
    }
    this.stateSignature = signature
    this.updateRows()
  }

  private currentStateSignature(): string {
    return `${this.transcriberState.isTranscriptionRunning}|` +
      this.transcriberState.realtimeMessageList.map((message: TranscriberMessage) =>
        this.messageSignature(message)).join('|')
  }

  private updateRows(): void {
    const messages = this.transcriberState.realtimeMessageList
    const latestMessages: TranscriberMessage[] = []
    const seenUserIds = new Set<string>()
    for (let index = messages.length - 1; index >= 0 && latestMessages.length < 2; index--) {
      const message = messages[index]
      if (seenUserIds.has(message.speakerUserId)) {
        continue
      }
      seenUserIds.add(message.speakerUserId)
      latestMessages.push(message)
    }
    const nextRows = [...this.captionRows]
    latestMessages.forEach((message: TranscriberMessage) => {
      let rowIndex = nextRows.findIndex((row: CaptionRowState) => row.speakerUserId === message.speakerUserId)
      if (rowIndex < 0) {
        rowIndex = nextRows.findIndex((row: CaptionRowState) => !row.isVisible)
      }
      if (rowIndex < 0) {
        rowIndex = 0
        for (let index = 1; index < nextRows.length; index++) {
          if (nextRows[index].messageTimestamp < nextRows[rowIndex].messageTimestamp) {
            rowIndex = index
          }
        }
      }
      nextRows[rowIndex] = this.updatedRow(nextRows[rowIndex], message)
    })
    this.captionRows = nextRows
  }

  private updatedRow(row: CaptionRowState, message: TranscriberMessage): CaptionRowState {
    const signature = this.messageSignature(message)
    if (row.signature === signature) {
      return row
    }
    clearTimeout(row.timeoutId)
    const nextRow = new CaptionRowState(row.slotId)
    nextRow.speakerUserId = message.speakerUserId
    nextRow.speakerName = message.speakerUserName.length > 0 ? message.speakerUserName : message.speakerUserId
    nextRow.sourceText = message.sourceText
    nextRow.translation = translatedText(message, this.roomID)
    nextRow.isCompleted = message.isCompleted
    nextRow.messageTimestamp = message.timestamp
    nextRow.signature = signature
    nextRow.isVisible = true
    nextRow.timeoutId = setTimeout(() => this.hideRow(row.slotId, signature), 5000)
    return nextRow
  }

  private hideRow(slotId: number, signature: string): void {
    const rowIndex = this.captionRows.findIndex((row: CaptionRowState) => row.slotId === slotId)
    if (rowIndex < 0 || this.captionRows[rowIndex].signature !== signature) {
      return
    }
    const nextRows = [...this.captionRows]
    nextRows[rowIndex] = new CaptionRowState(slotId)
    this.captionRows = nextRows
  }

  private clearRows(): void {
    this.captionRows.forEach((row: CaptionRowState) => clearTimeout(row.timeoutId))
    this.captionRows = [new CaptionRowState(0), new CaptionRowState(1)]
  }

  private messageSignature(message: TranscriberMessage): string {
    return `${message.segmentId}_${message.speakerUserId}_${message.speakerUserName}_${message.sourceText}_` +
      `${translatedText(message, this.roomID)}_${message.timestamp}_${message.isCompleted}`
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack()
        .width(this.containerWidth)
        .height(14)
        .position({ x: 0, y: 0 })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['#00000000', 0], ['#1A000000', 1]],
        })
      Stack()
        .width(this.containerWidth)
        .height(this.cardHeight + 12)
        .position({ x: 0, y: 14 })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [['#1A000000', 0], ['#17000000', 1]],
        })
      Stack()
        .width(this.containerWidth)
        .height(this.cardHeight + 12)
        .position({ x: 0, y: 14 })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['#00000000', 0],
            ['#00000000', this.cardHeight > 0 ? (this.cardHeight - 12) / (this.cardHeight + 12) : 0.5],
            ['#0F000000', this.cardHeight > 0 ? this.cardHeight / (this.cardHeight + 12) : 0.5],
            ['#00000000', 1],
          ],
        })
      Stack({ alignContent: Alignment.TopEnd }) {
        Column({ space: 7 }) {
          CaptionRowView({ row: this.captionRows[0] })
          CaptionRowView({ row: this.captionRows[1] })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 11 })
        .onClick(() => this.onShowTranscriptList?.())
        Stack() {
          Image(RoomResources.image('roomkit_icon_close'))
            .width(14)
            .height(14)
            .fillColor($r('app.color.roomkit_fg_on_media_muted'))
        }
        .width(44)
        .height(44)
        .offset({ x: 4, y: -4 })
        .onClick(() => {
          this.clearRows()
          this.onClose?.()
        })
      }
      .width(this.containerWidth - 18)
      .position({ x: 9, y: 14 })
      .onAreaChange((_, area) => {
        this.cardHeight = area.height as number
      })
      .backgroundColor($r('app.color.roomkit_caption_overlay_bg'))
      .borderRadius(12)
      .border({ width: 1, color: $r('app.color.roomkit_caption_overlay_border') })
    }
    .width('100%')
    .height(this.cardHeight + 26)
    .clip(true)
    .onAreaChange((_, area) => {
      this.containerWidth = area.width as number
    })
    .visibility(this.transcriberState.isTranscriptionRunning && this.captionRows.some(row => row.isVisible) ?
      Visibility.Visible : Visibility.None)
  }
}
