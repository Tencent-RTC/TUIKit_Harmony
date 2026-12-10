import { abilityAccessCtrl, ApplicationStateChangeCallback, common, Permissions } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AlertDialog, AtomicxNavigator, ThemeState, Toast } from '../../basecomponent/Index';
import { AICallController, AICallControllerCallbacks } from './AICallController';
import { AICallState, TranscriptEntry } from './AICallState';
import { TranscriptView } from './ui/TranscriptView';
import { VoiceOrbLevel, VoiceOrbView } from './ui/VoiceOrbView';

interface AICallPageArgs {
  robotUserId: string;
  robotName: string;
}

@Builder
function AICallPageBuilder(args: Object) {
  AICallPage({
    robotUserId: (args as AICallPageArgs).robotUserId,
    robotName: (args as AICallPageArgs).robotName,
    onClose: () => {
      AtomicxNavigator.pop();
    }
  })
}

export function pushAICallPage(robotUserId: string, robotName: string = ''): boolean {
  const args: AICallPageArgs = { robotUserId: robotUserId, robotName: robotName };
  return AtomicxNavigator.push(wrapBuilder(AICallPageBuilder), args);
}

@CustomDialog
export struct AICallActivity {
  dialogController: CustomDialogController;
  robotUserId: string = '';
  robotName: string = '';

  build() {
    AICallPage({
      robotUserId: this.robotUserId,
      robotName: this.robotName,
      onClose: () => {
        this.dialogController.close();
      }
    })
  }
}

@Component
struct AICallPage {
  private static readonly ORB_SIZE: number = 275;
  private static readonly BACKGROUND: string = '#121417';
  private static readonly BUTTON_BACKGROUND: string = '#1FFFFFFF';
  private static readonly HANGUP_BACKGROUND: string = '#FF5A5F';
  robotUserId: string = '';
  robotName: string = '';
  onClose?: () => void;
  @State private orbState: AICallState = AICallState.IDLE;
  @State private statusText: Resource = $r('app.string.uikit_ai_call_listening');
  @State private isMuted: boolean = false;
  @State private latestEntries: TranscriptEntry[] = [];
  private orbLevel: VoiceOrbLevel = new VoiceOrbLevel();
  private controller?: AICallController;
  private currentState: AICallState = AICallState.IDLE;
  private listeningFailed: boolean = false;
  private visible: boolean = true;
  private closed: boolean = false;
  private asrUnavailableDialogShown: boolean = false;
  private appStateCallback?: ApplicationStateChangeCallback;

  aboutToAppear(): void {
    this.setKeepScreenOn(true);
    this.registerAppStateCallback();
    this.renderState(AICallState.IDLE);
    this.ensureMicrophonePermission();
  }

  aboutToDisappear(): void {
    this.closed = true;
    this.unregisterAppStateCallback();
    this.setKeepScreenOn(false);
    this.controller?.release();
    this.controller = undefined;
  }

  private showAsrServiceUnavailableDialog(): void {
    if (this.closed || this.asrUnavailableDialogShown) {
      return;
    }
    this.asrUnavailableDialogShown = true;
    const resourceManager = getContext(this).resourceManager;
    let message: string;
    let exitText: string;
    try {
      message = `${resourceManager.getStringSync($r('app.string.uikit_ai_call_asr_unavailable_title').id)}\n` +
        `${resourceManager.getStringSync($r('app.string.uikit_ai_call_asr_unavailable_content').id)}`;
      exitText = resourceManager.getStringSync($r('app.string.uikit_ai_call_asr_unavailable_exit').id);
    } catch (e) {
      message = '';
      exitText = '';
    }
    AlertDialog.show(message, exitText, undefined, () => {
      this.finish();
    }, this.getUIContext());
  }

  private onAudioInterrupted(resumed: boolean): void {
    if (resumed) {
      if (this.visible) {
        this.controller?.resume();
      }
    } else {
      this.controller?.pause();
    }
  }

  build() {
    Stack() {
      Column() {
        Text(this.robotName)
          .fontSize(17)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .height(44)
          .padding({ left: 24, right: 24 })

        Text($r('app.string.uikit_ai_call_mode_free'))
          .fontSize(12)
          .fontColor('#B8BDC4')
          .height(24)
          .padding({ left: 12, right: 12 })
          .borderRadius(12)
          .backgroundColor(AICallPage.BUTTON_BACKGROUND)
          .margin({ top: 8 })

        VoiceOrbView({ state: this.orbState, level: this.orbLevel })
          .width(AICallPage.ORB_SIZE)
          .height(AICallPage.ORB_SIZE)
          .margin({ top: 54 })

        Text(this.statusText)
          .fontSize(17)
          .fontColor('#F2F4F6')
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: -12 })

        TranscriptView({ entries: this.latestEntries })
          .width('100%')
          .layoutWeight(1)
          .margin({ top: 8 })

        Row() {
          this.CallButton(this.isMuted ? $rawfile('aiassistant/ic_call_mic.svg') :
            $rawfile('aiassistant/ic_call_mic_off.svg'),
            this.isMuted ? $r('app.string.uikit_ai_call_unmute') : $r('app.string.uikit_ai_call_mute'),
            AICallPage.BUTTON_BACKGROUND, () => {
              this.onMicClicked();
            })
          this.CallButton($rawfile('aiassistant/ic_call_hangup.svg'), $r('app.string.uikit_ai_call_hangup'),
            AICallPage.HANGUP_BACKGROUND, () => {
              this.finish();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .padding({ left: 56, right: 56 })

        Text($r('app.string.uikit_ai_call_disclaimer'))
          .fontSize(12)
          .fontColor('#6E747C')
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: 20, bottom: 12 })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AICallPage.BACKGROUND)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  CallButton(icon: Resource, label: Resource, background: string, action: () => void) {
    Column() {
      Stack() {
        Image(icon)
          .width(28)
          .height(28)
          .objectFit(ImageFit.Contain)
      }
      .width(68)
      .height(68)
      .borderRadius(34)
      .backgroundColor(background)
      .onClick(action)

      Text(label)
        .fontSize(12)
        .fontColor('#8A9099')
        .margin({ top: 8 })
    }
  }

  private finish(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.controller?.release();
    this.controller = undefined;
    this.onClose?.();
  }

  private async ensureMicrophonePermission(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    const permission: Permissions = 'ohos.permission.MICROPHONE';
    let granted = false;
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(context, [permission]);
      granted = result.authResults.length > 0 &&
        result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (e) {
      granted = false;
    }
    if (this.closed) {
      return;
    }
    if (!granted) {
      Toast.info($r('app.string.uikit_ai_call_permission_denied'), this.getUIContext());
      this.finish();
      return;
    }
    await this.onMicrophoneReady();
  }

  private async onMicrophoneReady(): Promise<void> {
    if (this.robotUserId.trim().length === 0) {
      this.finish();
      return;
    }
    const callbacks: AICallControllerCallbacks = {
      onStateChanged: (state: AICallState): void => {
        if (state !== AICallState.IDLE) {
          this.listeningFailed = false;
        }
        this.renderState(state);
      },
      onTranscriptChanged: (entries: TranscriptEntry[]): void => {
        this.latestEntries = entries;
      },
      onAudioLevel: (level: number): void => {
        this.orbLevel.set(level);
      },
      onError: (message: Resource): void => {
        Toast.info(message, this.getUIContext());
      },
      onListeningFailed: (): void => {
        this.listeningFailed = true;
        this.renderState(this.currentState);
      },
      onAsrServiceUnavailable: (): void => {
        this.showAsrServiceUnavailableDialog();
      },
      onAudioInterrupted: (resumed: boolean): void => {
        this.onAudioInterrupted(resumed);
      }
    };
    const controller = new AICallController(this.robotUserId, callbacks);
    this.controller = controller;
    const started = await controller.start();
    if (this.closed) {
      controller.release();
      return;
    }
    if (!started) {
      this.controller = undefined;
      controller.release();
      this.finish();
    }
  }

  private onMicClicked(): void {
    if (this.listeningFailed && !this.isMuted) {
      this.controller?.retryListening();
      return;
    }
    this.toggleMute();
  }

  private toggleMute(): void {
    this.isMuted = !this.isMuted;
    this.controller?.setMuted(this.isMuted);
    this.renderState(this.currentState);
  }

  private renderState(state: AICallState): void {
    this.currentState = state;
    this.orbState = this.isMuted ? AICallState.LISTENING : state;
    if (this.isMuted) {
      this.statusText = $r('app.string.uikit_ai_call_muted');
    } else if (this.listeningFailed) {
      this.statusText = $r('app.string.uikit_ai_call_start_failed_retry');
    } else if (state === AICallState.THINKING) {
      this.statusText = $r('app.string.uikit_ai_call_thinking');
    } else if (state === AICallState.SPEAKING) {
      this.statusText = $r('app.string.uikit_ai_call_speaking');
    } else {
      this.statusText = $r('app.string.uikit_ai_call_listening');
    }
  }

  private registerAppStateCallback(): void {
    const callback: ApplicationStateChangeCallback = {
      onApplicationForeground: () => {
        this.visible = true;
        this.controller?.resume();
      },
      onApplicationBackground: () => {
        this.visible = false;
        this.controller?.pause();
      }
    };
    this.appStateCallback = callback;
    try {
      getContext(this).getApplicationContext().on('applicationStateChange', callback);
    } catch (e) {
      this.appStateCallback = undefined;
    }
  }

  private unregisterAppStateCallback(): void {
    const callback = this.appStateCallback;
    if (!callback) {
      return;
    }
    this.appStateCallback = undefined;
    try {
      getContext(this).getApplicationContext().off('applicationStateChange', callback);
    } catch (e) {
      return;
    }
  }

  private setKeepScreenOn(keepOn: boolean): void {
    window.getLastWindow(getContext(this)).then((win: window.Window) => {
      win.setWindowKeepScreenOn(keepOn).catch(() => {
      });
      if (keepOn) {
        win.setWindowSystemBarProperties({
          statusBarColor: AICallPage.BACKGROUND,
          statusBarContentColor: '#FFFFFF',
          navigationBarColor: AICallPage.BACKGROUND,
          navigationBarContentColor: '#FFFFFF'
        }).catch(() => {
        });
        win.setWindowBackgroundColor(AICallPage.BACKGROUND);
      } else {
        ThemeState.getInstance().settingStatusBarAuto();
      }
    }).catch(() => {
    });
  }
}
