import Foundation
import ObjectiveC

/// Controls macOS Night Shift warmth / color temperature via CoreBrightness framework.
public final class NightShiftController {
    public static let shared = NightShiftController()

    private typealias GetStrengthFunc = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<Float>) -> Bool
    private typealias SetStrengthFunc = @convention(c) (AnyObject, Selector, Float, Bool) -> Bool
    private typealias SetActiveFunc = @convention(c) (AnyObject, Selector, Bool) -> Bool
    private typealias SetEnabledFunc = @convention(c) (AnyObject, Selector, Bool) -> Bool
    private typealias GetStatusFunc = @convention(c) (AnyObject, Selector, UnsafeMutableRawPointer) -> Bool

    private var client: AnyObject?
    private var getStrengthFn: GetStrengthFunc?
    private var setStrengthFn: SetStrengthFunc?
    private var setActiveFn: SetActiveFunc?
    private var setEnabledFn: SetEnabledFunc?
    private var getStatusFn: GetStatusFunc?

    private var getStrengthSel: Selector?
    private var setStrengthSel: Selector?
    private var setActiveSel: Selector?
    private var setEnabledSel: Selector?
    private var getStatusSel: Selector?

    private var currentLevel: Float = 0.5
    private var isNightShiftActive: Bool = false
    private var lastActiveWarmth: Float = 0.5

    private init() {
        let saved = UserDefaults.standard.float(forKey: "glide_last_night_shift_warmth")
        if saved > 0.05 {
            self.lastActiveWarmth = saved
        }
        loadCoreBrightness()
        syncInitialState()
    }

    private func loadCoreBrightness() {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil else {
            return
        }
        guard let cls = NSClassFromString("CBBlueLightClient") as? NSObject.Type else {
            return
        }
        let inst = cls.init()
        self.client = inst

        let gSel = NSSelectorFromString("getStrength:")
        let sSel = NSSelectorFromString("setStrength:commit:")
        let aSel = NSSelectorFromString("setActive:")
        let eSel = NSSelectorFromString("setEnabled:")
        let stSel = NSSelectorFromString("getBlueLightStatus:")

        self.getStrengthSel = gSel
        self.setStrengthSel = sSel
        self.setActiveSel = aSel
        self.setEnabledSel = eSel
        self.getStatusSel = stSel

        if let m = class_getInstanceMethod(cls, gSel) {
            getStrengthFn = unsafeBitCast(method_getImplementation(m), to: GetStrengthFunc.self)
        }
        if let m = class_getInstanceMethod(cls, sSel) {
            setStrengthFn = unsafeBitCast(method_getImplementation(m), to: SetStrengthFunc.self)
        }
        if let m = class_getInstanceMethod(cls, aSel) {
            setActiveFn = unsafeBitCast(method_getImplementation(m), to: SetActiveFunc.self)
        }
        if let m = class_getInstanceMethod(cls, eSel) {
            setEnabledFn = unsafeBitCast(method_getImplementation(m), to: SetEnabledFunc.self)
        }
        if let m = class_getInstanceMethod(cls, stSel) {
            getStatusFn = unsafeBitCast(method_getImplementation(m), to: GetStatusFunc.self)
        }
    }

    private func syncInitialState() {
        guard let client, let getFn = getStrengthFn, let getSel = getStrengthSel else { return }
        var strength: Float = 0
        if getFn(client, getSel, &strength) {
            currentLevel = max(0.0, min(1.0, strength))
        }
        if let fn = getStatusFn, let sel = getStatusSel {
            var buf = [UInt8](repeating: 0, count: 64)
            if fn(client, sel, &buf) {
                isNightShiftActive = (buf[0] != 0)
            }
        }
        if !isNightShiftActive {
            currentLevel = 0.0
        } else if currentLevel > 0.05 {
            lastActiveWarmth = currentLevel
        }
    }

    public var isSupported: Bool {
        client != nil && getStrengthFn != nil && setStrengthFn != nil && setActiveFn != nil
    }

    /// Reads current Night Shift warmth level (0.0 ... 1.0).
    public func currentWarmth() -> Float {
        return currentLevel
    }

    /// Toggles Night Shift between Off (0.0) and the user's previously set warmth.
    @discardableResult
    public func toggle() -> Float {
        if currentLevel > 0.01 {
            lastActiveWarmth = currentLevel
            UserDefaults.standard.set(lastActiveWarmth, forKey: "glide_last_night_shift_warmth")
            return setWarmth(0.0)
        } else {
            let restore = max(0.15, lastActiveWarmth)
            return setWarmth(restore)
        }
    }

    /// Sets Night Shift warmth (0.0 ... 1.0).
    @discardableResult
    public func setWarmth(_ value: Float) -> Float {
        let clamped = max(0.0, min(1.0, value))
        currentLevel = clamped

        if clamped > 0.05 {
            lastActiveWarmth = clamped
            UserDefaults.standard.set(lastActiveWarmth, forKey: "glide_last_night_shift_warmth")
        }

        guard let client, let setFn = setStrengthFn, let setSel = setStrengthSel else {
            return clamped
        }

        if clamped <= 0.0001 {
            if let aFn = setActiveFn, let aSel = setActiveSel {
                _ = aFn(client, aSel, false)
            }
            if let eFn = setEnabledFn, let eSel = setEnabledSel {
                _ = eFn(client, eSel, false)
            }
            _ = setFn(client, setSel, 0.0, true)
            isNightShiftActive = false
            currentLevel = 0.0
            return 0.0
        } else {
            if let eFn = setEnabledFn, let eSel = setEnabledSel {
                _ = eFn(client, eSel, true)
            }
            if let aFn = setActiveFn, let aSel = setActiveSel {
                _ = aFn(client, aSel, true)
            }
            _ = setFn(client, setSel, clamped, true)
            isNightShiftActive = true
            return clamped
        }
    }

    /// Adjusts Night Shift warmth by relative delta.
    @discardableResult
    public func adjustWarmth(by delta: Float) -> Float {
        let target = currentLevel + delta
        return setWarmth(target)
    }

    /// Flushes and commits current warmth setting to persistent preferences.
    public func commit() {
        guard let client, let setFn = setStrengthFn, let setSel = setStrengthSel else { return }
        _ = setFn(client, setSel, currentLevel, true)
    }
}
