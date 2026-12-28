import { AnimatorResult, curves } from '@kit.ArkUI'
import { LikeListener, LikeStore, LiveUserInfo } from '@tencentcloud/atomicxcore'
import { LiveKitResources } from '../LiveKitResources'
import { LiveKitLog } from '../log/LiveKitLog'

const screenClickIconSize: number = 40
const screenClickDuration: number = 660
const receiveLikeIconSize: number = 24
const buttonClickIconSize: number = 36
const maximumIconCount: number = 14
const likeDrawables: string[] = ['livekit_like_thumb', 'livekit_like_thumb', 'livekit_like_heart',
  'livekit_like_heart', 'livekit_like_double_heart', 'livekit_like_fire', 'livekit_like_sparkle']

enum LikeIconKind {
  screenClick,
  receiveLike,
  buttonClick,
}

class Frame {
  duration: number
  curve: Curve | ICurve
  x: number
  y: number
  scale: number
  rotation: number
  opacity: number

  constructor(duration: number, x: number, y: number, scale: number, rotation: number, opacity: number,
    curve: Curve | ICurve = Curve.Linear) {
    this.duration = duration
    this.x = x
    this.y = y
    this.scale = scale
    this.rotation = rotation
    this.opacity = opacity
    this.curve = curve
  }
}

let reactionSeed: number = 0

function random(lower: number, upper: number): number {
  return lower + Math.random() * (upper - lower)
}

@Observed
class Reaction {
  id: number = ++reactionSeed
  kind: LikeIconKind
  assetName: string
  left: number
  top: number
  size: number
  x: number = 0
  y: number = 0
  scale: number = 1
  rotation: number = 0
  opacity: number = 1
  frames: Frame[]

  constructor(kind: LikeIconKind, assetName: string, left: number, top: number, size: number, initial: Frame,
    frames: Frame[]) {
    this.kind = kind
    this.assetName = assetName
    this.left = left
    this.top = top
    this.size = size
    this.frames = frames
    this.apply(initial)
  }

  apply(frame: Frame): void {
    this.x = frame.x
    this.y = frame.y
    this.scale = frame.scale
    this.rotation = frame.rotation
    this.opacity = frame.opacity
  }

  get duration(): number {
    return this.frames.reduce((total: number, frame: Frame) => total + frame.duration, 0)
  }
}

@Observed
class PlayingLikeIcon {
  reaction: Reaction

  constructor(reaction: Reaction) {
    this.reaction = reaction
  }
}

@Observed
export class LikeAnimationController {
  reactions: Reaction[] = []
  screenClickIconList: PlayingLikeIcon[] = []
  receiveLikeIconList: PlayingLikeIcon[] = []
  buttonClickIconList: PlayingLikeIcon[] = []
  pendingLikePopList: number[] = []
  private likeStore?: LikeStore
  private likeListener?: LikeListener
  private currentLiveID?: string
  private sendAction?: (count: number) => void
  private pendingLikeCount: number = 0
  private lastLikeSendTime?: number
  private flushTask: number = -1
  private generation: number = 0
  private popGeneration: number = 0
  private stageTapEnabled: boolean = false
  private lastTapAt: number = 0
  private isAttached: boolean = false
  private viewWidth: number = 0
  private viewHeight: number = 0

  attach(): void {
    this.isAttached = true
  }

  detach(): void {
    this.isAttached = false
    this.unbind()
  }

  setViewSize(width: number, height: number): void {
    this.viewWidth = width
    this.viewHeight = height
  }

  bind(liveID: string): void {
    if (liveID.length === 0) {
      this.unbind()
      return
    }
    if (liveID === this.currentLiveID) {
      return
    }
    this.resetSender()
    if (this.likeListener !== undefined) {
      this.likeStore?.removeLikeListener(this.likeListener)
      this.likeListener = undefined
    }
    this.currentLiveID = liveID
    const store = LikeStore.create(liveID)
    this.likeStore = store
    const listener = new LikeListener()
    listener.onReceiveLikesMessage = (eventLiveID: string, totalLikesReceived: number, sender: LiveUserInfo) => {
      if (this.likeListener === listener && eventLiveID === this.currentLiveID) {
        this.handleReceiveLikesMessage(Math.min(Math.max(totalLikesReceived, 1), 6))
      }
    }
    this.likeListener = listener
    store.addLikeListener(listener)
    this.sendAction = (count: number) => {
      store.sendLike(count).catch(() => {
        LiveKitLog.error(`sendLike failed, liveID:${liveID}, count:${count}`)
      })
    }
  }

  unbind(): void {
    this.resetSender()
    if (this.likeListener !== undefined) {
      this.likeStore?.removeLikeListener(this.likeListener)
      this.likeListener = undefined
    }
    this.likeStore = undefined
    this.currentLiveID = undefined
    this.lastTapAt = 0
    this.removeAllAnimations()
  }

  showButtonLike(origin: Position): void {
    this.showButtonClickAnimator(origin, this.randomDrawable())
    this.sendLike()
  }

  enableTouchInteraction(enabled: boolean = true): void {
    this.stageTapEnabled = enabled
    this.lastTapAt = 0
  }

  resetStageTap(): void {
    this.lastTapAt = 0
  }

  handleStageTap(point: Position): void {
    if (!this.stageTapEnabled) {
      return
    }
    const now = Date.now()
    const isContinuous = now - this.lastTapAt <= 420
    this.lastTapAt = now
    if (!isContinuous) {
      return
    }
    this.showStageLike(point)
  }

  showStageLike(point: Position): void {
    const assetName = this.randomDrawable()
    this.sendLike()
    this.showScreenClickAnimator(point, assetName, screenClickIconSize)
    this.showReceiveLikeAnimator(this.defaultAuxiliaryOrigin(), assetName)
  }

  handleReceiveLikesMessage(count: number): void {
    const generation = this.popGeneration
    const animationCount = Math.min(6, Math.max(1, count))
    const origin = this.defaultAuxiliaryOrigin()
    for (let index = 0; index < animationCount; index++) {
      let task: number = -1
      task = setTimeout(() => {
        this.pendingLikePopList = this.pendingLikePopList.filter((pending: number) => pending !== task)
        if (this.isAttached && this.popGeneration === generation) {
          this.showReceiveLikeAnimator(origin, this.randomDrawable())
        }
      }, index * 120)
      this.pendingLikePopList.push(task)
    }
  }

  removeAllAnimations(): void {
    this.popGeneration += 1
    this.pendingLikePopList.forEach((task: number) => clearTimeout(task))
    this.pendingLikePopList = []
    this.screenClickIconList = []
    this.receiveLikeIconList = []
    this.buttonClickIconList = []
    this.reactions = []
  }

  remove(reaction: Reaction): void {
    this.screenClickIconList = this.screenClickIconList.filter((icon: PlayingLikeIcon) => icon.reaction !== reaction)
    this.receiveLikeIconList = this.receiveLikeIconList.filter((icon: PlayingLikeIcon) => icon.reaction !== reaction)
    this.buttonClickIconList = this.buttonClickIconList.filter((icon: PlayingLikeIcon) => icon.reaction !== reaction)
    this.refreshReactions()
  }

  private sendLike(): void {
    if (this.sendAction === undefined) {
      return
    }
    this.pendingLikeCount += 1
    const elapsed = this.lastLikeSendTime === undefined ? 6000 : this.now() - this.lastLikeSendTime
    if (elapsed >= 6000) {
      this.flushLikes()
    } else if (this.flushTask < 0) {
      const currentGeneration = this.generation
      this.flushTask = setTimeout(() => {
        if (this.generation === currentGeneration) {
          this.flushLikes()
        }
      }, 6000 - elapsed)
    }
  }

  private flushLikes(): void {
    this.generation += 1
    clearTimeout(this.flushTask)
    this.flushTask = -1
    if (this.pendingLikeCount === 0) {
      return
    }
    const count = this.pendingLikeCount
    this.pendingLikeCount = 0
    this.lastLikeSendTime = this.now()
    this.sendAction?.(count)
  }

  private resetSender(): void {
    this.generation += 1
    clearTimeout(this.flushTask)
    this.flushTask = -1
    this.sendAction = undefined
    this.pendingLikeCount = 0
    this.lastLikeSendTime = undefined
  }

  private now(): number {
    return Date.now()
  }

  private defaultAuxiliaryOrigin(): Position {
    const halfIcon = receiveLikeIconSize * 0.5
    return { x: this.viewWidth - 28 - halfIcon, y: this.viewHeight - 96 - halfIcon } as Position
  }

  private iconList(kind: LikeIconKind): PlayingLikeIcon[] {
    if (kind === LikeIconKind.screenClick) {
      return this.screenClickIconList
    }
    if (kind === LikeIconKind.receiveLike) {
      return this.receiveLikeIconList
    }
    return this.buttonClickIconList
  }

  private updateIconList(kind: LikeIconKind, icons: PlayingLikeIcon[]): void {
    if (kind === LikeIconKind.screenClick) {
      this.screenClickIconList = icons
    } else if (kind === LikeIconKind.receiveLike) {
      this.receiveLikeIconList = icons
    } else {
      this.buttonClickIconList = icons
    }
  }

  private refreshReactions(): void {
    this.reactions = this.screenClickIconList.concat(this.receiveLikeIconList, this.buttonClickIconList)
      .map((icon: PlayingLikeIcon) => icon.reaction)
  }

  private startAnimator(reaction: Reaction): void {
    let icons = this.iconList(reaction.kind)
    if (icons.length >= maximumIconCount) {
      icons.shift()
    }
    icons = icons.concat([new PlayingLikeIcon(reaction)])
    this.updateIconList(reaction.kind, icons)
    this.refreshReactions()
  }

  private showScreenClickAnimator(point: Position, assetName: string, iconSize: number): void {
    const total = screenClickDuration
    this.startAnimator(new Reaction(LikeIconKind.screenClick, assetName,
      (point.x as number) - iconSize * 0.5, (point.y as number) - iconSize,
      iconSize, new Frame(0, 0, 0, 0.04, -28, 1), [
        new Frame(total * 0.30303, 0, 0, 1, -28, 1, curves.cubicBezierCurve(0.2, 0.82, 0.32, 1)),
        new Frame(total * (0.51515 - 0.30303), 0, 0, 1, 8, 1, curves.cubicBezierCurve(0.18, 0.72, 0.24, 1)),
        new Frame(total * (0.65152 - 0.51515), 0, 0, 1, -4, 1, curves.cubicBezierCurve(0.24, 0.76, 0.3, 1)),
        new Frame(total * (1 - 0.65152), 0, -6, 1.18, -4, 0, Curve.EaseOut),
      ]))
  }

  private showReceiveLikeAnimator(origin: Position, assetName: string): void {
    const rise = random(120, 140)
    const duration = random(1800, 2050)
    this.startAnimator(new Reaction(LikeIconKind.receiveLike, assetName,
      (origin.x as number) + random(-8, 8) - receiveLikeIconSize * 0.5,
      (origin.y as number) - receiveLikeIconSize * 0.5, receiveLikeIconSize, new Frame(0, 0, 0, 1, 0, 0.38), [
        new Frame(duration * 0.34, -random(4, 6), -rise * 0.34, 1, 0, 0.38),
        new Frame(duration * 0.32, -random(1, 3), -rise * 0.66, 1, 0, 0.38),
        new Frame(duration * 0.12, -random(5, 7), -rise * 0.78, 1, 0, 0.38),
        new Frame(duration * 0.22, -random(3, 5), -rise, 1, 0, 0),
      ]))
  }

  private showButtonClickAnimator(origin: Position, assetName: string): void {
    const rise = random(120, 150)
    const duration = random(1500, 1700)
    this.startAnimator(new Reaction(LikeIconKind.buttonClick, assetName,
      (origin.x as number) + random(-5, 5) - buttonClickIconSize * 0.5,
      (origin.y as number) - buttonClickIconSize * 0.5, buttonClickIconSize, new Frame(0, 0, 0, 0.2, 0, 1), [
        new Frame(duration * 0.125, 0, -70, 1, 0, 1, curves.cubicBezierCurve(0.16, 0.78, 0.24, 1)),
        new Frame(duration * 0.2975, -random(4, 6), -(70 + rise * 0.34), 1, 0, 0.66),
        new Frame(duration * 0.28, -random(1, 3), -(70 + rise * 0.66), 1, 0, 0.34),
        new Frame(duration * 0.105, -random(5, 7), -(70 + rise * 0.78), 1, 0, 0.22),
        new Frame(duration * 0.1925, -random(3, 5), -(70 + rise), 1, 0, 0),
      ]))
  }

  private randomDrawable(): string {
    return likeDrawables[Math.floor(Math.random() * likeDrawables.length)]
  }
}

@Component
struct ReactionView {
  @ObjectLink reaction: Reaction
  onFinished?: () => void
  @State private buttonFrame: Frame = new Frame(0, 0, 0, 0.2, 0, 1)
  @State private isImageReady: boolean = false
  private startTask: number = -1
  private finishTask: number = -1
  private hasStarted: boolean = false
  private hasAppeared: boolean = false
  private isDisposed: boolean = false
  private buttonAnimator?: AnimatorResult

  aboutToDisappear(): void {
    this.isDisposed = true
    this.hasAppeared = false
    clearTimeout(this.startTask)
    clearTimeout(this.finishTask)
    const animation = this.buttonAnimator
    this.buttonAnimator = undefined
    animation?.cancel()
  }

  private startAnimation(): void {
    if (this.hasStarted || this.isDisposed || !this.hasAppeared || !this.isImageReady) {
      return
    }
    this.hasStarted = true
    this.startTask = setTimeout(() => {
      if (this.isDisposed) {
        return
      }
      if (this.reaction.kind === LikeIconKind.buttonClick) {
        this.startButtonAnimation()
        return
      }
      const keyframes: KeyframeState[] = this.reaction.frames.map((frame: Frame): KeyframeState => {
        const state: KeyframeState =
          { duration: frame.duration, curve: frame.curve, event: () => this.reaction.apply(frame) }
        return state
      })
      this.getUIContext().keyframeAnimateTo({ iterations: 1 }, keyframes)
      this.finishTask = setTimeout(() => this.onFinished?.(), this.reaction.duration)
    }, 0)
  }

  private startButtonAnimation(): void {
    const context = this.getUIContext()
    const animation = context.createAnimator({
      duration: Math.round(this.reaction.duration),
      easing: 'linear',
      delay: 0,
      fill: 'forwards',
      direction: 'normal',
      iterations: 1,
      begin: 0,
      end: 1,
    })
    this.buttonAnimator = animation
    animation.onFrame = (progress: number) => {
      context.runScopedTask(() => {
        if (!this.isDisposed && this.buttonAnimator === animation) {
          this.applyButtonProgress(progress)
        }
      })
    }
    animation.onFinish = () => {
      context.runScopedTask(() => {
        if (this.isDisposed || this.buttonAnimator !== animation) {
          return
        }
        this.applyButtonProgress(1)
        this.buttonAnimator = undefined
        this.onFinished?.()
      })
    }
    this.applyButtonProgress(0)
    animation.play()
  }

  private applyButtonProgress(progress: number): void {
    const elapsed = Math.min(Math.max(progress, 0), 1) * this.reaction.duration
    let startedAt = 0
    let previous = new Frame(0, 0, 0, 0.2, 0, 1)
    const frames = this.reaction.frames
    for (let index = 0; index < frames.length; index++) {
      const frame = frames[index]
      if (elapsed <= startedAt + frame.duration || index === frames.length - 1) {
        const fraction = Math.min(Math.max((elapsed - startedAt) / frame.duration, 0), 1)
        const motion = index === 0 ? (frame.curve as ICurve).interpolate(fraction) : fraction
        this.buttonFrame = new Frame(0,
          previous.x + (frame.x - previous.x) * motion,
          previous.y + (frame.y - previous.y) * motion,
          previous.scale + (frame.scale - previous.scale) * motion,
          previous.rotation + (frame.rotation - previous.rotation) * motion,
          previous.opacity + (frame.opacity - previous.opacity) * fraction)
        return
      }
      startedAt += frame.duration
      previous = frame
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Image(LiveKitResources.image(this.reaction.assetName))
        .width(this.reaction.size)
        .height(this.reaction.size)
        .objectFit(ImageFit.Contain)
        .rotate({ angle: this.reaction.kind === LikeIconKind.buttonClick ? this.buttonFrame.rotation : this.reaction.rotation,
          centerX: '50%', centerY: this.reaction.kind === LikeIconKind.screenClick ? '62%' : '50%' })
        .scale({
          x: this.reaction.kind === LikeIconKind.buttonClick ? this.buttonFrame.scale : this.reaction.scale,
          y: this.reaction.kind === LikeIconKind.buttonClick ? this.buttonFrame.scale : this.reaction.scale,
          centerX: '50%',
          centerY: this.reaction.kind === LikeIconKind.screenClick ? '62%' : '50%'
        })
        .opacity(this.isImageReady ? (this.reaction.kind === LikeIconKind.buttonClick ? this.buttonFrame.opacity : this.reaction.opacity) : 0)
        .onComplete((event) => {
          if (!this.isDisposed && event?.loadingStatus === 1) {
            this.isImageReady = true
            this.startAnimation()
          }
        })
        .onError(() => {
          if (!this.isDisposed) {
            this.onFinished?.()
          }
        })
    }
    .width(this.reaction.size)
    .height(this.reaction.size)
    .translate({
      x: this.reaction.kind === LikeIconKind.buttonClick ? this.buttonFrame.x : this.reaction.x,
      y: this.reaction.kind === LikeIconKind.buttonClick ? this.buttonFrame.y : this.reaction.y,
    })
    .onAppear(() => {
      this.hasAppeared = true
      this.startAnimation()
    })
  }
}

@Component
export struct LikeAnimationView {
  @ObjectLink controller: LikeAnimationController

  aboutToAppear(): void {
    this.controller.attach()
  }

  aboutToDisappear(): void {
    this.controller.detach()
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(this.controller.reactions, (reaction: Reaction) => {
        ReactionView({ reaction: reaction, onFinished: () => this.controller.remove(reaction) })
          .width(reaction.size)
          .height(reaction.size)
          .position({ x: reaction.left, y: reaction.top })
      }, (reaction: Reaction) => `${reaction.id}`)
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .hitTestBehavior(HitTestMode.BLOCK_DESCENDANTS)
    .onAreaChange((_: Area, area: Area) => this.controller.setViewSize(area.width as number, area.height as number))
  }
}
