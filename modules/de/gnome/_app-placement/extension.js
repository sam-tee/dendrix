import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import Meta from 'gi://Meta';
import Shell from 'gi://Shell';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

// gnome-shell's own touch gestures take exactly three fingers, so four stays
// clear of them.
const CLOSE_FINGERS = 4;
const CLOSE_TRAVEL_FRACTION = 0.15;

const isAppWindow = window =>
    window.get_window_type() === Meta.WindowType.NORMAL &&
    !window.get_transient_for() &&
    !window.is_skip_taskbar();

// Wayland clients usually set their app ID after the window exists, so pins
// can only be matched once it arrives (or the window maps without one).
const whenIdentified = (window, callback) => {
    if (window.get_wm_class()) {
        callback();
        return;
    }
    const ids = [];
    const identified = () => {
        ids.forEach(id => window.disconnect(id));
        callback();
    };
    ids.push(
        window.connect('notify::wm-class', identified),
        window.connect('shown', identified));
};

export default class OneAppPerWorkspace extends Extension {
    enable() {
        const [, contents] = Gio.File.new_for_path(`${this.path}/pins.json`).load_contents(null);
        this._pins = JSON.parse(new TextDecoder().decode(contents)).map(({appId, workspace}) => ({
            pattern: new RegExp(`^(?:${appId})$`),
            index: workspace - 1,
        }));
        this._windowCreatedId = global.display.connect('window-created', (_display, window) => {
            if (isAppWindow(window))
                whenIdentified(window, () => this._place(window));
        });
        this._closeGesture = this._createCloseGesture();
        global.stage.add_action_full('Close window swipe', Clutter.EventPhase.CAPTURE, this._closeGesture);
    }

    disable() {
        global.display.disconnect(this._windowCreatedId);
        this._windowCreatedId = 0;
        this._pins = null;
        global.stage.remove_action(this._closeGesture);
        this._closeGesture = null;
    }

    _createCloseGesture() {
        const gesture = new Clutter.PanGesture({
            min_n_points: CLOSE_FINGERS,
            max_n_points: CLOSE_FINGERS,
            pan_axis: Clutter.PanAxis.Y,
        });
        let travel = 0;
        gesture.connect('may-recognize', () => Main.actionMode === Shell.ActionMode.NORMAL);
        gesture.connect('recognize', () => {
            travel = 0;
        });
        gesture.connect('pan-update', () => {
            travel += gesture.get_delta_abs().get_y();
        });
        gesture.connect('end', () => {
            if (travel > global.screen_height * CLOSE_TRAVEL_FRACTION)
                global.display.focus_window?.delete(global.get_current_time());
        });
        return gesture;
    }

    _place(window) {
        if (window.can_maximize())
            window.maximize();

        const manager = global.workspace_manager;
        const appId = window.get_wm_class() ?? '';
        const pin = this._pins.find(({pattern, index}) =>
            pattern.test(appId) && index < manager.get_n_workspaces());
        if (!pin || pin.index === window.get_workspace()?.index())
            return;
        window.change_workspace_by_index(pin.index, false);
        manager.get_workspace_by_index(pin.index).activate(global.get_current_time());
    }
}
