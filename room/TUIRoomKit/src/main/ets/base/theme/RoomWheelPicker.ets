import { RoomResources } from '../util/RoomResources'

@Component
export struct RoomWheelPicker {
  @Prop visible: boolean = false
  @Prop title: string = ''
  @Prop columns: string[][] = []
  @Prop @Watch('syncSelection') selectedIndexes: number[] = []
  @Prop flexWeights: number[] = []
  onConfirm: (indexes: number[]) => void = () => {}
  onDismiss: () => void = () => {}
  @State private selected: number[] = []

  private syncSelection(): void {
    if (this.visible) { this.selected = [...this.selectedIndexes] }
  }

  aboutToAppear(): void { this.selected = [...this.selectedIndexes] }

  private dismiss(): void { this.onDismiss() }

  private confirm(): void {
    this.onConfirm([...this.selected])
    this.onDismiss()
  }

  private updateSelected(index: number, value: number | number[]): void {
    const next = [...this.selected]
    next[index] = typeof value === 'number' ? value : Number(value[0])
    this.selected = next
  }

  @Builder
  private content() {
    Column() {
      Row() {
        Column().width(36).height(4).borderRadius(2).backgroundColor($r('app.color.roomkit_border_strong'))
      }
      .width('100%').height(12).justifyContent(FlexAlign.Center).padding({ top: 8 })

      Stack({ alignContent: Alignment.Center }) {
        Text(this.title).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontSize(15).fontWeight(600).fontColor($r('app.color.roomkit_fg_primary')).textAlign(TextAlign.Center).padding({ left: 96, right: 96 })
        Row() {
          Text(RoomResources.string('roomkit_common_cancel'))
            .fontSize(13).fontColor($r('app.color.roomkit_fg_secondary')).height(30).padding({ left: 8, right: 8 })
            .onClick(() => this.dismiss())
          Blank()
          Text(RoomResources.string('roomkit_common_confirm'))
            .fontSize(13).fontWeight(600).fontColor($r('app.color.roomkit_accent')).height(30).padding({ left: 8, right: 8 })
            .onClick(() => this.confirm())
        }
        .width('100%').padding({ left: 8, right: 8 })
      }
      .width('100%').height(44)

      Stack({ alignContent: Alignment.Center }) {
        Column().width('100%').height(48).borderRadius(8).backgroundColor($r('app.color.roomkit_bg_canvas')).margin({ left: 12, right: 12 })
        Row() {
          ForEach(this.columns, (column: string[], index: number) => {
            TextPicker({ range: column, selected: this.selected[index] ?? 0 })
              .layoutWeight(this.flexWeights[index] ?? 1)
              .height(240).divider(null)
              .textStyle({ color: $r('app.color.roomkit_fg_tertiary'), font: { size: 15, weight: FontWeight.Normal } })
              .selectedTextStyle({ color: $r('app.color.roomkit_fg_primary'), font: { size: 15, weight: FontWeight.Medium } })
              .onChange((value: string | string[], selected: number | number[]) => this.updateSelected(index, selected))
          }, (column: string[], index: number) => `${index}:${column.length}`)
        }
        .width('100%').height(240)
      }
      .width('100%').height(256).padding({ top: 4, bottom: 12 })
    }
    .width('100%').backgroundColor($r('app.color.roomkit_bg_surface')).borderRadius({ topLeft: 16, topRight: 16 })
  }

  build() {
    Column()
      .bindSheet(this.visible, this.content(), {
        height: SheetSize.FIT_CONTENT,
        dragBar: false,
        showClose: false,
        onDisappear: () => this.onDismiss(),
      })
  }
}
