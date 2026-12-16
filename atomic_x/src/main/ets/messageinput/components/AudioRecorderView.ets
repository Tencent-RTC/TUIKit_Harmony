import { ThemeState } from '../../basecomponent/Index';

const TRANSCRIPT_MAX_HEIGHT: number = 220;
const ACTION_ROW_TOP: string = '64%';
const TRANSCRIPT_ACTION_GAP: number = 42;

export type VoiceRecordReleaseAction = 'send' | 'cancel' | 'transcribe';

interface VoiceTouchPoint {
  x: number;
  y: number;
}

@Component
export struct AudioRecorderView {
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance();
  
  @Prop recordingDuration: number = 0;
  @Prop realtimeText: string = '';
  @Prop realtimeAsrActive: boolean = false;
  @Link shouldCancelRecording: boolean;
  @Link shouldTranscribeRecording: boolean;
  @Prop primaryColor: string = '#4A90E2';
  @Prop fullScreen: boolean = false;
  @Prop allowReleaseToSendVoice: boolean = true;
  @Prop extendToBottom: boolean = false;
  
  onTimeLimitReached?: () => void;
  onActionTargetAreaChange?: (action: VoiceRecordReleaseAction, x: number, y: number, width: number, height: number) => void;
  onPointerUpdate?: (x: number, y: number) => void;
  onPointerEnd?: (x: number, y: number, forceCancel?: boolean) => void;

  // Animation state for waveform
  @State private animationValues: number[] = Array(24).fill(0);
  private readonly transcriptScroller: Scroller = new Scroller();
  private animationTimer?: number;
  private recordingCheckTimer?: number;
  private readonly maxRecordingDuration: number = 60;
  private readonly wavePhases: number[] = (() => {
    const rng = (seed: number) => {
      let s = seed;
      return () => { s = (s * 1664525 + 1013904223) & 0xFFFFFFFF; return (s >>> 0) / 0xFFFFFFFF; };
    };
    const rand = rng(20260421);
    return Array(24).fill(0).map(() => rand() * Math.PI * 2);
  })();
  private readonly waveFreqs: number[] = (() => {
    const rng = (seed: number) => {
      let s = seed ^ 0xDEADBEEF;
      return () => { s = (s * 1664525 + 1013904223) & 0xFFFFFFFF; return (s >>> 0) / 0xFFFFFFFF; };
    };
    const rand = rng(20260421);
    return Array(24).fill(0).map(() => 2.4 + rand() * 3.2);
  })();
  private readonly waveBarIndexes: number[] = Array.from({ length: 20 }, (_unused: number, i: number): number => i);
  private waveStartTimeMs: number = 0;
  @State private currentPowerLevel: number = 0;
  @Prop bottomInset: number = 0;
  private systemBarOverlayId: number = -1;

  aboutToAppear() {
    this.systemBarOverlayId = this.themeState.pushStatusBarOverlay(
      () => this.panelSystemBarColor(), () => this.panelSystemBarColor());
    this.waveStartTimeMs = Date.now();
    this.startWaveformAnimation();
    this.startRecordingTimeCheck();
  }

  aboutToDisappear() {
    if (this.systemBarOverlayId >= 0) {
      this.themeState.popStatusBarOverlay(this.systemBarOverlayId);
      this.systemBarOverlayId = -1;
    }
    this.stopWaveformAnimation();
    this.stopRecordingTimeCheck();
  }

  // Android 参考实现：录音面板背景是透明的白色渐变
  //   stop 0    -> 完全透明
  //   stop 0.42 -> 半透明白
  //   stop 0.67 -> 较白
  //   stop 1    -> 不透明白
  private overlayGradientColors(): Array<[ResourceColor, number]> {
    return [
      ['#00000000', 0.0],
      [this.themeState.colors.bgColorMaskDisappeared, 0.42],
      [this.themeState.colors.bgColorOperate, 0.67],
      [this.themeState.colors.bgColorOperate, 1.0]
    ];
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#B3000000')

      if (this.shouldTranscribeRecording && this.realtimeAsrActive) {
        this.TranscribingBubbleBuilder()
      } else {
        Column() {
          Row({ space: 2.5 }) {
            ForEach(this.waveBarIndexes.slice(0, this.shouldCancelRecording ? 12 : 20), (index: number) => {
              this.WaveBarBuilder(index)
            }, (index: number) => `${index}`)

            Text(this.formatDuration(this.recordingDuration))
              .fontSize(12)
              .fontColor(this.themeState.colors.textColorPrimary)
              .margin({ left: 6 })
          }
          .width('100%')
          .height(56)
          .padding({ left: 12, right: 12 })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .backgroundColor(this.recordingBubbleColor())
          .borderRadius(12)

          Path()
            .width(12)
            .height(8)
            .commands('M0 0 L12 0 L6 8 Z')
            .fill(this.recordingBubbleColor())
            .stroke(Color.Transparent)
        }
        .width(this.shouldCancelRecording ? 120 : 180)
        .alignItems(HorizontalAlign.Center)
        // Aligned with Android/iOS: the compact bubble sits 116vp above the action row,
        // and while cancelling it moves horizontally above the X button (arrow points at it).
        .position({ x: this.shouldCancelRecording ? '98vp' : '50%', y: '50.6%' })
        .markAnchor({ x: this.shouldCancelRecording ? 60 : 90, y: 0 })
      }

      Row() {
        this.ActionTargetBuilder($r('app.string.cancel'), 'cancel')
        this.ActionTargetBuilder($r('app.string.voice_transcription_action'), 'transcribe')
      }
      .width('100%')
      .padding({ left: 56, right: 56 })
      .position({ x: 0, y: ACTION_ROW_TOP })
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(VerticalAlign.Top)

      Text(this.releaseHintText())
        .fontSize(13)
        .fontColor(this.releaseHintColor())
        .textAlign(TextAlign.Center)
        .width(this.shouldCancelRecording ? 84 : '100%')
        .position({
          x: this.shouldCancelRecording ? 56 : 0,
          y: this.shouldCancelRecording ? '61.5%' : '79%'
        })

      Stack({ alignContent: Alignment.TopStart }) {
        Circle()
          .width(1378)
          .height(1378)
          .fill(this.arcFillColor())
          .position({ x: '50%', y: 0 })
          .markAnchor({ x: 689, y: 0 })

        Image($rawfile('messageinput/voice_recorder_mic.svg'))
          .width(30)
          .height(30)
          .fillColor(this.arcIconColor())
          .position({ x: '50%', y: 34 })
          .markAnchor({ x: 15, y: 0 })
      }
      .width('100%')
      .height('16%')
      .clip(true)
      .position({ x: 0, y: '84%' })
    }
    .width('100%')
    .height(this.extendToBottom ? `calc(100% + ${this.bottomInset}vp)` : '100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down || event.type === TouchType.Move) {
        const point = this.getWindowTouchPoint(event);
        if (point) {
          this.onPointerUpdate?.(point.x, point.y);
        }
      } else if (event.type === TouchType.Up) {
        const point = this.getWindowTouchPoint(event, true);
        if (point) {
          this.onPointerEnd?.(point.x, point.y);
        }
      } else if (event.type === TouchType.Cancel) {
        this.onPointerEnd?.(0, 0, true);
      }
    })
  }

  @Builder
  private TranscribingBubbleBuilder() {
    Column() {
      Column() {
        Scroll(this.transcriptScroller) {
          Text(this.realtimeText.length > 0 ? this.realtimeText :
            $r('app.string.message_input_realtime_transcribing'))
            .fontSize(16)
            .lineHeight(22)
            .fontColor(this.themeState.colors.textColorPrimary)
            .opacity(this.realtimeText.length > 0 ? 1 : 0.6)
            .width('100%')
            .onSizeChange(() => {
              // Follow the newest text after the content has wrapped and been laid out.
              this.transcriptScroller.scrollEdge(Edge.Bottom);
            })
        }
        .width('100%')
        .constraintSize({ maxHeight: TRANSCRIPT_MAX_HEIGHT })
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.None)
        .enableScrollInteraction(false)
        .clip(true)

        Row({ space: 2.5 }) {
          ForEach(this.waveBarIndexes.slice(0, 8), (index: number) => {
            this.WaveBarBuilder(index)
          }, (index: number) => `${index}`)
        }
        .width('100%')
        .height(20)
        .justifyContent(FlexAlign.End)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      .backgroundColor(this.themeState.colors.bgColorBubbleOwn)
      .borderRadius(12)

      Row() {
        Blank()
        Polygon()
          .points([[0, 0], [12, 0], [6, 8]])
          .fill(this.themeState.colors.bgColorBubbleOwn)
          .width(12)
          .height(8)
      }
      .width('100%')
      // Arrow points at the center of the "文" button (56 + 84 / 2 from the right edge).
      .padding({ right: 76 })
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .position({ x: 0, y: ACTION_ROW_TOP })
    .markAnchor({ x: 0, y: '100%' })
    .translate({ y: -TRANSCRIPT_ACTION_GAP })
  }

  @Builder
  private WaveBarBuilder(index: number) {
    Rect()
      .width(2.5)
      .height(`${this.animationValues[index]}vp`)
      .fill(this.themeState.colors.textColorPrimary)
      .borderRadius(1.25)
  }

  @Builder
  private ActionTargetBuilder(label: Resource, action: VoiceRecordReleaseAction) {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Row() {
          if (action === 'cancel') {
            Text('✕')
              .fontSize(22)
              .fontColor(this.isActionTargetSelected(action) ? this.themeState.colors.textColorAntiPrimary : '#FFFFFF')
          } else {
            Text('文')
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.isActionTargetSelected(action) ? this.themeState.colors.textColorAntiPrimary : '#FFFFFF')
          }
        }
        .width(this.isActionTargetSelected(action) && action === 'cancel' ? 84 : 72)
        .height(this.isActionTargetSelected(action) && action === 'cancel' ? 84 : 72)
        .borderRadius(this.isActionTargetSelected(action) && action === 'cancel' ? 42 : 36)
        .backgroundColor(this.isActionTargetSelected(action) ? '#FFFFFF' : '#33FFFFFF')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
      }
      .width(84)
      .height(84)
      .onAreaChange((oldValue: Area, newValue: Area) => {
        this.updateActionTargetArea(action, newValue);
      })
    }
    .width(84)
    .alignItems(HorizontalAlign.Center)
  }

  private updateActionTargetArea(action: VoiceRecordReleaseAction, area: Area): void {
    this.onActionTargetAreaChange?.(
      action,
      Number(area.globalPosition.x),
      Number(area.globalPosition.y),
      Number(area.width),
      Number(area.height)
    );
  }

  private isActionTargetSelected(action: VoiceRecordReleaseAction): boolean {
    if (action === 'cancel') {
      return this.shouldCancelRecording;
    }
    if (action === 'transcribe') {
      return this.shouldTranscribeRecording;
    }
    return false;
  }

  // Format duration from seconds to MM:SS
  private formatDuration(seconds: number): string {
    const minutes = Math.floor(seconds / 60);
    const remainingSeconds = seconds % 60;
    return `${minutes.toString().padStart(2, '0')}:${remainingSeconds.toString().padStart(2, '0')}`;
  }

  private startWaveformAnimation(): void {
    // Aligned with Android: the waveform keeps animating in every release state.
    this.animationValues = Array(24).fill(0);
    this.animationTimer = setInterval(() => {
      this.updateWaveformAnimation();
    }, 50);
  }

  private updateWaveformAnimation(): void {
    const t = (Date.now() - this.waveStartTimeMs) / 1000.0;
    // Aligned with Android RecorderWaveformView: bar height derives from a 20vp waveform row.
    const amplitude = (20 / 2) * 0.9 * (0.45 + (this.currentPowerLevel / 100) * 0.55);
    const minH = 3;
    const newValues: number[] = [];
    for (let i = 0; i < 24; i++) {
      const wave = Math.abs(Math.sin(t * this.waveFreqs[i] + this.wavePhases[i]));
      newValues.push(minH + amplitude * wave);
    }
    this.animationValues = newValues;
  }

  // Stop waveform animation
  private stopWaveformAnimation(): void {
    if (this.animationTimer) {
      clearInterval(this.animationTimer);
      this.animationTimer = undefined;
    }
  }

  // Start recording time check
  private startRecordingTimeCheck(): void {
    this.stopRecordingTimeCheck();
    this.recordingCheckTimer = setInterval(() => {
      if (this.recordingDuration >= this.maxRecordingDuration) {
        if (this.onTimeLimitReached) {
          this.onTimeLimitReached();
        }
        this.stopRecordingTimeCheck();
      }
    }, 500);
  }

  private stopRecordingTimeCheck(): void {
    if (this.recordingCheckTimer) {
      clearInterval(this.recordingCheckTimer);
      this.recordingCheckTimer = undefined;
    }
  }

  private getWindowTouchPoint(event: TouchEvent, useChangedTouch: boolean = false): VoiceTouchPoint | undefined {
    const touches = useChangedTouch ? event.changedTouches : event.touches;
    const touch = touches?.[0];
    if (!touch) {
      return undefined;
    }
    return {
      x: Number(touch.windowX),
      y: Number(touch.windowY)
    };
  }

  private releaseHintText(): Resource {
    if (this.shouldCancelRecording) {
      return $r('app.string.voice_release_to_cancel_short');
    }
    if (this.shouldTranscribeRecording) {
      return $r('app.string.voice_release_to_transcribe');
    }
    const remaining: number = this.maxRecordingDuration - this.recordingDuration;
    if (remaining > 0 && remaining <= 10) {
      return $r('app.string.voice_auto_stop_countdown', Math.ceil(remaining).toString());
    }
    if (!this.allowReleaseToSendVoice) {
      return $r('app.string.message_input_slide_to_transcribe_hint');
    }
    return $r('app.string.voice_release_to_end');
  }

  private panelSystemBarColor(): string {
    return this.themeState.isDarkTheme ? '#FF050505' : '#FF474747';
  }

  // 对齐 Android：松手发送时底部为 bgColorBottomBar（浅色近白），滑到「X」或「文」时改为灰色。
  private arcFillColor(): ResourceColor {
    if (this.shouldCancelRecording || this.shouldTranscribeRecording) {
      return this.themeState.colors.floatingColorDefault;
    }
    return this.themeState.colors.bgColorBottomBar;
  }

  private arcIconColor(): ResourceColor {
    if (this.shouldCancelRecording || this.shouldTranscribeRecording) {
      return this.themeState.colors.textColorTertiary;
    }
    return this.themeState.colors.textColorSecondary;
  }

  private releaseHintColor(): ResourceColor {
    return '#CCFFFFFF';
  }

  private recordingBubbleColor(): ResourceColor {
    if (this.shouldCancelRecording) {
      return this.themeState.colors.textColorError;
    }
    return this.themeState.colors.bgColorBubbleOwn;
  }

}