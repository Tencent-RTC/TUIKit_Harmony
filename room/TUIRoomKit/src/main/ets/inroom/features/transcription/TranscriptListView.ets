import {
  AITranscriberStore,
  TranscriberMessage,
  TranscriberState,
} from '@tencentcloud/atomicxcore'
import { pasteboard } from '@kit.BasicServicesKit'
import { RoomAvatar } from '../../../base/avatar/RoomAvatar'
import { RoomLoadingDotsView } from '../../../base/theme/RoomLoadingDotsView'
import { translatedText } from '../../../base/util/TranscriptText'
import { RoomPopup, RoomPopupContentHeight } from '../../../base/popup/RoomPopup'
import { RoomResources } from '../../../base/util/RoomResources'
import { RoomToast } from '../../../base/toast/RoomToast'
import { TranscriptSettingsView } from './TranscriptSettingsView'

interface HighlightPart {
  text: string
  matched: boolean
}

@Component
export struct TranscriptListView {
  @Prop roomID: string = ''
  @State private transcriberState?: TranscriberState = undefined
  onRequestDismiss?: () => void

  aboutToAppear(): void {
    this.transcriberState = AITranscriberStore.create(this.roomID).transcriberState as TranscriberState
  }

  build() {
    if (this.transcriberState !== undefined) {
      TranscriptListContent({
        roomID: this.roomID,
        transcriberState: this.transcriberState as TranscriberState,
        onRequestDismiss: () => this.onRequestDismiss?.(),
      })
    }
  }
}

@Component
struct TranscriptListContent {
  @Prop roomID: string = ''
  @ObjectLink @Watch('onTranscriberStateChanged') transcriberState: TranscriberState
  @State private messages: TranscriberMessage[] = []
  @State private searchWords: string = ''
  @State private isAtBottom: boolean = true
  @State private isFollowingLatest: boolean = true
  @State private isSettingsPresented: boolean = false
  private scroller: Scroller = new Scroller()
  private messageSignature: string = ''
  private lastVisibleIndex: number = -1
  private bottomScrollRevision: number = 0
  onRequestDismiss?: () => void

  aboutToAppear(): void {
    this.messages = [...this.transcriberState.realtimeMessageList]
    this.messageSignature = this.messagesSignature(this.messages)
    this.isFollowingLatest = true
    this.isAtBottom = this.messages.length === 0
    this.scheduleScrollToBottom(false)
  }

  aboutToDisappear(): void {
    this.bottomScrollRevision++
  }

  onTranscriberStateChanged(): void {
    const messages = [...this.transcriberState.realtimeMessageList]
    const signature = this.messagesSignature(messages)
    if (signature === this.messageSignature) {
      return
    }
    this.messageSignature = signature
    this.messages = messages
    this.bottomScrollRevision++
    if (this.searchWords.trim().length > 0) {
      this.scheduleScrollToTop()
    } else if (messages.length > 0) {
      this.isAtBottom = false
      if (this.isFollowingLatest) {
        this.scheduleScrollToBottom(false)
      }
    }
  }

  private messagesSignature(messages: TranscriberMessage[]): string {
    return messages.map((message: TranscriberMessage) =>
      `${message.segmentId}_${message.sourceText}_${translatedText(message, this.roomID)}_${message.isCompleted}`).join('|')
  }

  private updateSearchWords(value: string): void {
    this.searchWords = value
    this.bottomScrollRevision++
    if (value.trim().length > 0) {
      this.isFollowingLatest = false
      this.isAtBottom = false
      this.scheduleScrollToTop()
    }
  }

  private scheduleScrollToTop(): void {
    const revision = ++this.bottomScrollRevision
    setTimeout(() => {
      if (revision === this.bottomScrollRevision && this.displayedMessages().length > 0) {
        this.scroller.scrollToIndex(0, false, ScrollAlign.START)
      }
    }, 0)
  }

  private scheduleScrollToBottom(animated: boolean): void {
    const revision = ++this.bottomScrollRevision
    setTimeout(() => this.scrollToBottomWithRetry(animated, revision, 0), 0)
  }

  private scrollToBottomWithRetry(animated: boolean, revision: number, attempt: number): void {
    const messages = this.displayedMessages()
    if (messages.length === 0 || revision !== this.bottomScrollRevision) {
      return
    }
    this.scroller.scrollToIndex(messages.length - 1, animated, ScrollAlign.END)
    setTimeout(() => {
      if (revision !== this.bottomScrollRevision) {
        return
      }
      this.scroller.scrollEdge(Edge.Bottom)
      if (!this.isAtBottom && attempt < 4) {
        this.scrollToBottomWithRetry(false, revision, attempt + 1)
      }
    }, 32)
  }

  private displayedMessages(): TranscriberMessage[] {
    const searchWords = this.searchWords.trim().toLowerCase()
    if (searchWords.length === 0) {
      return this.messages
    }
    return this.messages.filter((message: TranscriberMessage) => {
      const name = message.speakerUserName.length > 0 ? message.speakerUserName : message.speakerUserId
      return name.toLowerCase().includes(searchWords) || message.sourceText.toLowerCase().includes(searchWords) ||
        translatedText(message, this.roomID).toLowerCase().includes(searchWords)
    })
  }

  private formatTime(timestamp: number): string {
    const date = new Date(timestamp)
    const hours = date.getHours().toString().padStart(2, '0')
    const minutes = date.getMinutes().toString().padStart(2, '0')
    return `${hours}:${minutes}`
  }

  private copyTranscript(): void {
    const text = this.displayedMessages().map((message: TranscriberMessage) => {
      const name = message.speakerUserName.length > 0 ? message.speakerUserName : message.speakerUserId
      const translation = translatedText(message, this.roomID)
      return `[${this.formatTime(message.timestamp)}] ${name}：${message.sourceText}` +
        (translation.length > 0 ? `\n${translation}` : '')
    }).join('\n')
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
      pasteboard.getSystemPasteboard().setDataSync(data)
      const key = this.searchWords.trim().length === 0 ? 'roomkit_transcription_copied_all' : 'roomkit_transcription_copied_results'
      RoomToast.show(RoomResources.string(key, this.displayedMessages().length.toString()))
    } catch (error) {
      return
    }
  }

  private highlightParts(value: string): HighlightPart[] {
    const keyword = this.searchWords.trim().toLowerCase()
    if (keyword.length === 0 || value.length === 0) {
      return [{ text: value, matched: false }]
    }
    const parts: HighlightPart[] = []
    const lower = value.toLowerCase()
    let start = 0
    let index = lower.indexOf(keyword, start)
    while (index >= 0) {
      if (index > start) {
        parts.push({ text: value.substring(start, index), matched: false })
      }
      parts.push({ text: value.substring(index, index + keyword.length), matched: true })
      start = index + keyword.length
      index = lower.indexOf(keyword, start)
    }
    if (start < value.length) {
      parts.push({ text: value.substring(start), matched: false })
    }
    return parts
  }

  @Builder
  private highlightedText(value: string, fontSize: number, lineHeight: number, fontColor: ResourceColor) {
    Text() {
      ForEach(this.highlightParts(value), (part: HighlightPart, index: number) => {
        Span(part.text)
          .fontSize(fontSize)
          .fontColor(fontColor)
          .textBackgroundStyle({
            color: part.matched ? $r('app.color.roomkit_accent_border') : Color.Transparent,
          })
      }, (part: HighlightPart, index: number) => `${index}_${part.text}`)
    }
    .constraintSize({ maxWidth: '100%' })
    .textAlign(TextAlign.Start)
    .lineHeight(lineHeight)
  }

  @Builder
  private messageRow(message: TranscriberMessage) {
    Row({ space: 8 }) {
      RoomAvatar({
        text: message.speakerUserName.length > 0 ? message.speakerUserName : message.speakerUserId,
        avatarSize: 24,
      })
        .margin({ top: 2 })
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(message.speakerUserName.length > 0 ? message.speakerUserName : message.speakerUserId)
            .fontSize(11)
            .fontWeight(600)
            .fontColor($r('app.color.roomkit_fg_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '70%' })
          Text(this.formatTime(message.timestamp))
            .fontSize(11)
            .fontColor($r('app.color.roomkit_fg_tertiary'))
        }
        .width('100%')
        Column({ space: 5 }) {
          Row({ space: 4 }) {
            this.highlightedText(message.sourceText, 13, 20.15, $r('app.color.roomkit_fg_primary'))
            if (!message.isCompleted) {
              RoomLoadingDotsView({ dotColor: $r('app.color.roomkit_fg_tertiary') })
            }
          }
          .alignItems(VerticalAlign.Bottom)
          if (translatedText(message, this.roomID).trim().length > 0) {
            Divider().height(1).color($r('app.color.roomkit_border'))
            Row({ space: 4 }) {
              this.highlightedText(translatedText(message, this.roomID), 11, 16.5, $r('app.color.roomkit_fg_secondary'))
              if (!message.isCompleted) {
                RoomLoadingDotsView({ dotColor: $r('app.color.roomkit_fg_tertiary') })
              }
            }
            .alignItems(VerticalAlign.Bottom)
          }
        }
        .constraintSize({ maxWidth: '100%' })
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor($r('app.color.roomkit_bg_hover'))
        .borderRadius({ topLeft: 4, topRight: 12, bottomLeft: 12, bottomRight: 12 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ bottom: 10 })
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Column() {
      Text(RoomResources.string('roomkit_caption_title'))
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 12 })
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.roomkit_fg_primary'))
      Row() {
        Row({ space: 6 }) {
          Image(RoomResources.image('roomkit_icon_search_tertiary'))
            .width(14)
            .height(14)
          TextInput({ placeholder: RoomResources.string('roomkit_caption_search_native') })
            .layoutWeight(1)
            .height(32)
            .padding(0)
            .fontSize(11)
            .fontColor($r('app.color.roomkit_fg_primary'))
            .placeholderFont({ size: 11 })
            .placeholderColor($r('app.color.roomkit_fg_tertiary'))
            .backgroundColor(Color.Transparent)
            .onChange((value: string) => this.updateSearchWords(value))
        }
        .layoutWeight(1)
        .height(32)
        .padding({ left: 12, right: 12 })
        .backgroundColor($r('app.color.roomkit_bg_surface'))
        .borderRadius(16)
        .border({ width: 1, color: $r('app.color.roomkit_border') })
        Stack() {
          Image(RoomResources.image('roomkit_icon_copy'))
            .width(16)
            .height(16)
            .fillColor($r('app.color.roomkit_fg_secondary'))
        }
        .width(32)
        .height(32)
        .margin({ left: 4 })
        .onClick(() => this.copyTranscript())
        Stack() {
          Image(RoomResources.image('roomkit_icon_settings'))
            .width(16)
            .height(16)
            .fillColor($r('app.color.roomkit_fg_secondary'))
        }
        .width(32)
        .height(32)
        .onClick(() => this.isSettingsPresented = true)
      }
      .width('100%')
      .height(44)
      .padding({ left: 16, right: 10 })
      Stack({ alignContent: Alignment.BottomEnd }) {
        List({ scroller: this.scroller }) {
          ForEach(this.displayedMessages(), (message: TranscriberMessage) => {
            ListItem() {
              this.messageRow(message)
            }
          }, (message: TranscriberMessage) => `${message.segmentId}_${message.sourceText}_` +
            `${translatedText(message, this.roomID)}_${message.isCompleted}`)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16 })
        .contentStartOffset(8)
        .contentEndOffset(4)
        .scrollBar(BarState.Off)
        .onReachEnd(() => {
          if (this.displayedMessages().length > 0) {
            this.isAtBottom = true
            this.isFollowingLatest = true
          }
        })
        .onScrollIndex((_: number, end: number) => {
          this.lastVisibleIndex = end
          if (end < this.displayedMessages().length - 1) {
            this.isAtBottom = false
          }
        })
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down || event.type === TouchType.Move) {
            this.bottomScrollRevision++
          }
          if (event.type === TouchType.Move) {
            this.isAtBottom = false
            this.isFollowingLatest = false
          }
        })
        if (this.displayedMessages().length === 0) {
          Column({ space: 8 }) {
            Image(RoomResources.image('roomkit_icon_caption'))
              .width(26)
              .height(26)
              .opacity(0.5)
              .fillColor($r('app.color.roomkit_fg_tertiary'))
            Text(RoomResources.string(this.searchWords.trim().length === 0 ?
              'roomkit_transcription_empty_hint' : 'roomkit_transcription_no_match'))
              .fontSize(11)
              .lineHeight(18.7)
              .fontColor($r('app.color.roomkit_fg_tertiary'))
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height('100%')
          .padding(16)
          .justifyContent(FlexAlign.Center)
        }
        if (this.displayedMessages().length > 0 && !this.isFollowingLatest && !this.isAtBottom) {
          Stack() {
            Image(RoomResources.image('roomkit_icon_collapse'))
              .width(14)
              .height(14)
              .fillColor($r('app.color.roomkit_fg_icon'))
          }
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor($r('app.color.roomkit_bg_surface'))
          .border({ width: 1, color: $r('app.color.roomkit_border') })
          .shadow({ radius: 4, color: $r('app.color.roomkit_transcript_jump_shadow'), offsetY: 2 })
          .margin({ right: 16, bottom: 20 })
          .onClick(() => {
            this.isFollowingLatest = true
            this.isAtBottom = false
            this.scheduleScrollToBottom(true)
          })
        }
      }
      .width('100%')
      .layoutWeight(1)
      RoomPopup({
        isPresented: this.isSettingsPresented,
        contentHeight: RoomPopupContentHeight.FILL,
        heightFraction: 0.60,
        onDismiss: () => this.isSettingsPresented = false,
      }) {
        TranscriptSettingsView({ roomID: this.roomID })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.roomkit_bg_surface'))
  }
}
