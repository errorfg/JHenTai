// The app's channel jhentai/screen_orientation (rotation_suggestion.dart):
// how the accelerometer's axes lie against the screen's. The app finds the
// way up the device is held from the accelerometer, whose axes are fixed to
// the body, and compares it with the way up the screen shows.
import {
  FlutterPlugin,
  FlutterPluginBinding,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult
} from '@ohos/flutter_ohos';
import { display } from '@kit.ArkUI';

const TAG = 'ScreenOrientationPlugin';
const CHANNEL = 'jhentai/screen_orientation';

export default class ScreenOrientationPlugin implements FlutterPlugin, MethodCallHandler {
  private channel: MethodChannel | null = null;

  getUniqueClassName(): string {
    return TAG;
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.channel = new MethodChannel(binding.getBinaryMessenger(), CHANNEL);
    this.channel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    this.channel?.setMethodCallHandler(null);
    this.channel = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method !== 'get') {
      result.notImplemented();
      return;
    }
    const state = new Map<string, Object>();
    // the screen itself turns; the interface is not turned within the window
    state.set('pad', false);
    const sensorTurns = this.sensorTurns();
    state.set('sensorTurns', sensorTurns);
    const shownTurns = this.shownTurns(sensorTurns !== 0);
    if (shownTurns >= 0) {
      state.set('shownTurns', shownTurns);
    }
    result.success(state);
  }

  // Clockwise quarter turns from the top of the screen (upright, in portrait)
  // to the top of the sensor's axes. A tri-fold fully unfolded keeps the
  // sensor's axes of the folded phone, while the portrait of its unfolded
  // screen lies across them: held with the sensor's top up, the screen is
  // upright in landscape (window.Orientation.LANDSCAPE).
  private sensorTurns(): number {
    try {
      return display.getFoldStatus() === display.FoldStatus.FOLD_STATUS_EXPANDED_WITH_SECOND_EXPANDED ? 1 : 0;
    } catch (e) {
      return 0;
    }
  }

  // Clockwise quarter turns of the device, on the sensor's axes, at which
  // the screen as shown now is upright; -1 when unknown. The display's
  // rotation counts from the way up the system takes for the device's own,
  // which has the sensor's top up in both shapes: the folded phone's
  // portrait, the unfolded tri-fold's landscape. On the unfolded tri-fold it
  // counts the device's clockwise turns (measured on a Mate XT: turned
  // clockwise, x of the accelerometer near -9.8, the system shows rotation
  // 1); on a portrait device the counterclockwise ones, as Android does
  // (window.Orientation.LANDSCAPE, rotation 1, is upright with the device's
  // top to the left).
  private shownTurns(fullyUnfolded: boolean): number {
    try {
      const rotation = display.getDefaultDisplaySync().rotation;
      return fullyUnfolded ? rotation : (4 - rotation) % 4;
    } catch (e) {
      return -1;
    }
  }
}
