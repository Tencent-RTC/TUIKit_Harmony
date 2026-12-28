import { LiveInfo } from '@tencentcloud/atomicxcore'
import { PagerView } from './viewpager/PagerView'

@Component
export struct LiveListView {
  liveID: string = ''
  autoEnterRoom: boolean = false
  @Prop isPageActive: boolean = true
  @Prop liveList: LiveInfo[] = []
  onLoadMore?: () => void
  onClose?: () => void

  build() {
    PagerView({ initialLiveID: this.liveID, autoEnterRoom: this.autoEnterRoom,
      isPageActive: this.isPageActive,
      liveList: this.liveList, onLoadMore: () => this.onLoadMore?.(), onClose: () => this.onClose?.() })
  }
}
