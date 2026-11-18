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
    state.set('sensorTurns', this.sensorTurns());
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
}
