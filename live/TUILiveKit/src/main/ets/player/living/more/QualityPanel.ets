import { AtomicPlayer, VideoStream } from '@tencentcloud/atomicxcore'
import { LiveKitResources, LiveKitSafeArea } from '../../../common/LiveKitResources'
import { LiveKitLog } from '../../../common/log/LiveKitLog'
import { BottomSheetView } from '../../../common/theme/BottomSheetView'
import { LiveTheme, white } from '../../../common/theme/LiveTheme'

const listTop: number = 64
const rowHeight: number = 48
const rowGap: number = 10
const bottomPadding: number = 16

function qualityValue(quality: string): number {
  const digits = quality.replace(/\D/g, '')
  return digits.length > 0 ? Number(digits) : 0
}

export function qualityDisplayName(quality: string): string {
  const value = qualityValue(quality)
  const key = value >= 1080 ? 'tuilivekit.player.more.quality_fhd' :
    (value >= 720 ? 'tuilivekit.player.more.quality_hd' : 'tuilivekit.player.more.quality_sd')
  return LiveKitResources.localizedString(key)
}

class QualitySelection {
  private static activeKey: string = ''
  private static currentQuality: string = ''

  static resolve(liveID: string, qualities: string[]): string {
    if (QualitySelection.activeKey !== liveID) {
      QualitySelection.activeKey = liveID
      QualitySelection.currentQuality = ''
    }
    const current = QualitySelection.currentQuality
    if (current.length === 0 || !qualities.includes(current)) {
      QualitySelection.currentQuality = qualities.length > 0 ? qualities[0] : ''
    }
    return QualitySelection.currentQuality
  }

  static select(liveID: string, quality: string): void {
    QualitySelection.activeKey = liveID
    QualitySelection.currentQuality = quality
  }
}

@Observed
export class QualityController {
  qualities: string[] = []
  currentQuality: string = ''
  private player?: AtomicPlayer
  private liveID: string = ''

  configure(player: AtomicPlayer | undefined, liveID: string): void {
    this.player = player
    this.liveID = liveID
  }

  refresh(): void {
    const player = this.player
    if (player === undefined) {
      this.qualities = []
      this.currentQuality = ''
      return
    }
    const list = QualityController.fetchStreamQualities(player)
    this.qualities = list
    this.currentQuality = QualitySelection.resolve(this.liveID, list)
  }

  select(quality: string): void {
    QualitySelection.select(this.liveID, quality)
    this.currentQuality = quality
    const player = this.player
    if (player === undefined || this.liveID.length === 0) {
      return
    }
    LiveKitLog.info(`[QualityPanel] switchStream liveID=${this.liveID} quality=${quality}`)
    player.switchStream(`livekit://liveid=${this.liveID}?quality=${quality}`).catch((error: Object) => {
      LiveKitLog.error(`[QualityPanel] switchStream failed quality=${quality} error=${error}`)
    })
  }

  private static fetchStreamQualities(player: AtomicPlayer): string[] {
    const seen: Set<string> = new Set<string>()
    const result: string[] = []
    player.getStreamList().forEach((stream: VideoStream) => {
      const quality = stream.quality
      if (quality.length > 0 && !seen.has(quality)) {
        seen.add(quality)
        result.push(quality)
      }
    })
    result.sort((a: string, b: string) => qualityValue(b) - qualityValue(a))
    return result
  }
}

@Component
export struct QualityPanel {
  @Prop isPresented: boolean = false
  @Prop landscape: boolean = false
  @ObjectLink controller: QualityController
  onDismiss?: () => void
  @StorageProp(LiveKitSafeArea.bottomKey) private safeBottom: number = 0

  private handleSelect(quality: string): void {
    this.onDismiss?.()
    this.controller.select(quality)
  }

  @Builder
  qualityRow(quality: string) {
    Stack({ alignContent: Alignment.Start }) {
      if (quality === this.controller.currentQuality) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(12)
          .linearGradient({
            angle: 180,
            colors: [[LiveTheme.Color.brand(0.26), 0.0], [LiveTheme.Color.brand(0.06), 1.0]],
          })
      }
      Text(qualityDisplayName(quality))
        .fontSize(16)
        .fontWeight(quality === this.controller.currentQuality ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(quality === this.controller.currentQuality ? white(1) : white(0.75))
        .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .height(rowHeight)
    .borderRadius(12)
    .borderWidth(quality === this.controller.currentQuality ? 1.5 : 1)
    .borderColor(quality === this.controller.currentQuality ? LiveTheme.Color.brandBlue : white(0.08))
    .backgroundColor(quality === this.controller.currentQuality ? Color.Transparent : white(0.04))
    .onClick(() => this.handleSelect(quality))
  }

  @Builder
  landscapeQualityRow(quality: string) {
    Stack({ alignContent: Alignment.Start }) {
      Text(qualityDisplayName(quality))
        .fontSize(14)
        .fontWeight(quality === this.controller.currentQuality ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(quality === this.controller.currentQuality ? white(1) : white(0.68))
        .margin({ left: 12 })
      if (quality === this.controller.currentQuality) {
        Text('✓')
          .fontSize(14)
          .fontColor(white(1))
          .margin({ right: 12 })
      }
    }
    .width(214)
    .height(46)
    .alignContent(Alignment.End)
    .borderRadius(8)
    .backgroundColor(quality === this.controller.currentQuality ? '#212123' : Color.Transparent)
    .onClick(() => this.handleSelect(quality))
  }

  build() {
    if (this.landscape) {
      Stack({ alignContent: Alignment.TopStart }) {
        Text(LiveKitResources.localizedString('tuilivekit.player.more.quality'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(white(1))
          .position({ x: 30, y: 22 })
        Column({ space: 4 }) {
          ForEach(this.controller.qualities, (quality: string) => {
            this.landscapeQualityRow(quality)
          }, (quality: string) => quality)
        }
        .width(214)
        .position({ x: 18, y: 60 })
      }
      .width(250)
      .height('100%')
      .backgroundColor('#0B0B0D')
      .position({ x: '100%', y: 0 })
      .markAnchor({ x: 250, y: 0 })
    } else {
      BottomSheetView({
        isPresented: this.isPresented,
      sheetHeight: listTop + this.controller.qualities.length * (rowHeight + rowGap) + bottomPadding + this.safeBottom,
      sheetTitle: LiveKitResources.localizedString('tuilivekit.player.more.quality'),
      onDismiss: () => this.onDismiss?.(),
    }) {
      Column({ space: rowGap }) {
        ForEach(this.controller.qualities, (quality: string) => {
          this.qualityRow(quality)
        }, (quality: string) => quality)
      }
        .width('100%')
        .margin({ top: listTop })
        .padding({ left: 16, right: 16 })
      }
    }
  }
}
