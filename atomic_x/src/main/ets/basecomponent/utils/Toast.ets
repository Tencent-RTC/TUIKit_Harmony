import { ThemeState } from '../theme/ThemeState'
import { MetricsScheme } from '../theme/Metrics'
import Prompt from '@system.prompt'
import { BusinessError } from '@kit.BasicServicesKit'
import { ComponentContent, promptAction } from '@kit.ArkUI'
import { UIContext } from '@ohos.arkui.UIContext'

const TOAST_MAX_WIDTH: number = 340
const TOAST_MIN_HEIGHT: number = 40
const TOAST_HORIZONTAL_PADDING: number = 16
const TOAST_VERTICAL_PADDING: number = 10
const TOAST_ICON_SIZE: number = 16
const TOAST_ICON_TEXT_SPACE: number = 4

export enum ToastType {
  Text = 'Text',
  Info = 'Info',
  Help = 'Help',
  Loading = 'Loading',
  Success = 'Success',
  Warning = 'Warning',
  Error = 'Error'
}

@Component
struct ToastIcon {
  @Prop type: ToastType
  @Prop iconSize: number = 16
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()
  @State private isAnimating: boolean = false

  aboutToAppear() {
    if (this.type === ToastType.Loading) {
      this.isAnimating = true
    }
  }

  aboutToDisappear() {
    this.isAnimating = false
  }

  build() {
    if (this.type === ToastType.Loading) {

      LoadingProgress()
        .width(this.iconSize)
        .height(this.iconSize)
        .color(this.themeState.colors.textColorFloating)
    } else if (this.type === ToastType.Error) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(this.iconSize)
          .height(this.iconSize)
          .fill(this.themeState.colors.textColorError)
        Column({ space: this.iconSize * 0.08 }) {
          Rect()
            .width(this.iconSize * 0.125)
            .height(this.iconSize * 0.36)
            .radius(this.iconSize * 0.0625)
            .fill(this.themeState.colors.textColorButton)
          Circle()
            .width(this.iconSize * 0.14)
            .height(this.iconSize * 0.14)
            .fill(this.themeState.colors.textColorButton)
        }
        .alignItems(HorizontalAlign.Center)
      }
      .width(this.iconSize)
      .height(this.iconSize)
    } else if (this.type !== ToastType.Text) {

      Image(this.getIconResource())
        .width(this.iconSize)
        .height(this.iconSize)
        .fillColor(this.getIconColor())
    }
  }

  private getIconResource(): Resource {
    switch (this.type) {
      case ToastType.Info:
        return $rawfile('basecomponent/info_circle_filled.svg')
      case ToastType.Help:
        return $rawfile('basecomponent/help_circle_filled.svg')
      case ToastType.Success:
        return $rawfile('basecomponent/check_circle_filled.svg')
      case ToastType.Warning:
        return $rawfile('basecomponent/warning_circle_filled.svg')
      case ToastType.Error:
        return $rawfile('basecomponent/error_circle_filled.svg')
      default:
        return $rawfile('basecomponent/check_circle_filled.svg')
    }
  }

  private getIconColor(): ResourceColor {
    switch (this.type) {
      case ToastType.Info:
      case ToastType.Help:
      case ToastType.Success:
        return this.themeState.colors.textColorFloating
      case ToastType.Warning:
        return this.themeState.colors.textColorWarning
      case ToastType.Error:
        return this.themeState.colors.textColorError
      default:
        return this.themeState.colors.textColorFloating
    }
  }
}

@Component
struct ToastContent {
  @Prop message: string | Resource
  @Prop type: ToastType
  @StorageLink('ThemeState') themeState: ThemeState = ThemeState.getInstance()

  private getTextMaxWidth(): number {
    const iconOccupiedWidth = this.type !== ToastType.Text ? (TOAST_ICON_SIZE + TOAST_ICON_TEXT_SPACE) : 0
    return TOAST_MAX_WIDTH - TOAST_HORIZONTAL_PADDING * 2 - iconOccupiedWidth
  }

  build() {
    Row({ space: TOAST_ICON_TEXT_SPACE }) {
      if (this.type !== ToastType.Text) {
        ToastIcon({
          type: this.type,
          iconSize: TOAST_ICON_SIZE
        })
          .flexShrink(0)
      }
      Text(this.message)
        .fontSize(this.themeState.fonts.fontAction.size)
        .fontWeight(this.themeState.fonts.fontAction.weight)
        .fontColor(this.themeState.colors.textColorFloating)
        .lineHeight(20)
        .textAlign(TextAlign.Start)
        .maxLines(10)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1)
        .constraintSize({ maxWidth: this.getTextMaxWidth() })
    }
    .padding({
      left: TOAST_HORIZONTAL_PADDING,
      right: TOAST_HORIZONTAL_PADDING,
      top: TOAST_VERTICAL_PADDING,
      bottom: TOAST_VERTICAL_PADDING
    })
    .backgroundColor(this.themeState.colors.floatingColorDefault)
    .borderRadius(MetricsScheme.buttonRadius)
    .constraintSize({
      minHeight: TOAST_MIN_HEIGHT,
      maxWidth: TOAST_MAX_WIDTH
    })
    .justifyContent(FlexAlign.Start)
    .alignItems(VerticalAlign.Center)
  }
}

interface ToastParams {
  message: string | Resource
  type: ToastType
}

// Toast Dialog Builder
@CustomDialog
struct ToastDialogBuilder {
  @Prop message: string
  @Prop type: ToastType
  controller: CustomDialogController

  build() {
    Column() {
      ToastContent({
        message: this.message,
        type: this.type
      })
    }
    .backgroundColor(Color.Transparent)
  }
}

@Builder
function ToastBuilder(params: ToastParams) {
  ToastContent({
    message: params.message,
    type: params.type
  })
}

export class Toast {
  private static ctx: UIContext
  private static currentContentNode: ComponentContent<ToastParams> | null = null
  private static currentTimer: number | null = null

  static show(text: string | Resource, type: ToastType, context: UIContext, duration: number = 3000) {
    Toast.ctx = context


    if (Toast.currentTimer) {
      clearTimeout(Toast.currentTimer)
      Toast.currentTimer = null
    }

    Toast.closeDialogSync().then(() => {

      const params: ToastParams = {
        message: text,
        type: type
      }


      Toast.currentContentNode = new ComponentContent(Toast.ctx, wrapBuilder(ToastBuilder), params)

      const options: promptAction.BaseDialogOptions = {
        alignment: DialogAlignment.Center,
        autoCancel: false,
        maskColor: Color.Transparent,
        isModal: false
      }

      Toast.ctx.getPromptAction()
        .openCustomDialog(Toast.currentContentNode, options)
        .then(() => {
          console.info('Toast openCustomDialog complete.')

          if (duration > 0) {
            Toast.currentTimer = setTimeout(() => {
              Toast.closeDialog()
            }, duration)
          }
        })
        .catch((error: BusinessError) => {
          let message = (error as BusinessError).message
          let code = (error as BusinessError).code
          console.error(`Toast openCustomDialog error code is ${code}, message is ${message}`)
        })
    })
  }

  static closeDialog() {

    if (Toast.currentTimer) {
      clearTimeout(Toast.currentTimer)
      Toast.currentTimer = null
    }

    if (Toast.currentContentNode && Toast.ctx) {
      Toast.ctx.getPromptAction()
        .closeCustomDialog(Toast.currentContentNode)
        .then(() => {
          console.info('Toast closeCustomDialog complete.')
          Toast.currentContentNode = null
        })
        .catch((error: BusinessError) => {
          let message = (error as BusinessError).message
          let code = (error as BusinessError).code
          console.error(`Toast closeCustomDialog error code is ${code}, message is ${message}`)
        })
    }
  }

  static info(message: string | Resource, context: UIContext, duration?: number) {
    Toast.show(message, ToastType.Info, context, duration)
  }

  static help(message: string | Resource, context: UIContext, duration?: number) {
    Toast.show(message, ToastType.Help, context, duration)
  }

  static success(message: string | Resource, context: UIContext, duration?: number) {
    Toast.show(message, ToastType.Success, context, duration)
  }

  static warning(message: string | Resource, context: UIContext, duration?: number) {
    Toast.show(message, ToastType.Warning, context, duration)
  }

  static error(message: string | Resource, context: UIContext, duration?: number) {
    Toast.show(message, ToastType.Error, context, duration)
  }

  static loading(message: string | Resource, context: UIContext, duration?: number) {
    Toast.show(message, ToastType.Loading, context, duration)
  }

  static simple(message: string | Resource, context: UIContext, duration?: number) {
    Toast.show(message, ToastType.Info, context, duration)
  }

  private static closeDialogSync(): Promise<void> {
    return new Promise((resolve) => {

      if (Toast.currentTimer) {
        clearTimeout(Toast.currentTimer)
        Toast.currentTimer = null
      }

      if (Toast.currentContentNode && Toast.ctx) {
        Toast.ctx.getPromptAction()
          .closeCustomDialog(Toast.currentContentNode)
          .then(() => {
            console.info('Toast closeCustomDialog complete.')
            Toast.currentContentNode = null
            resolve()
          })
          .catch((error: BusinessError) => {
            let message = (error as BusinessError).message
            let code = (error as BusinessError).code
            console.error(`Toast closeCustomDialog error code is ${code}, message is ${message}`)
            Toast.currentContentNode = null
            resolve()
          })
      } else {
        resolve()
      }
    })
  }
}

export default Toast