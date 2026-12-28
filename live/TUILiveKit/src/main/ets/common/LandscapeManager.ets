import { window } from '@kit.ArkUI'

/**
 * Physical window orientation of the audience player. `landscape` rotates the
 * window, so the system lays out every component again, including the video view.
 */
export enum PlayerOrientation {
  portrait,
  landscape,
}


/**
 * Applies the physical window orientation. The system lays out every component
 * again, including AtomicLiveView, barrage/gift panels and like animations.
 */
export class LandscapeManager {
  static apply(orientation: PlayerOrientation): void {
    window.getLastWindow(getContext()).then((target: window.Window) => {
      const value = orientation === PlayerOrientation.landscape ?
        window.Orientation.LANDSCAPE : window.Orientation.PORTRAIT
      target.setPreferredOrientation(value)
    }).catch(() => {})
  }
}
