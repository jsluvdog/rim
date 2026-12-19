import Foundation
import ObjectiveC

/// Controls macOS built-in keyboard backlight brightness via CoreBrightness framework.
public final class KeyboardBrightnessController {
    public static let shared = KeyboardBrightnessController()

    private typealias GetBrightnessFunc = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetBrightnessFunc = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private var client: AnyObject?
    private var getBrightnessFn: GetBrightnessFunc?
    private var setBrightnessFn: SetBrightnessFunc?
    private var getSel: Selector?
    private var setSel: Selector?
    private var keyboardIDs: [UInt64] = []

    private init() {
        loadCoreBrightness()
    }

    private func loadCoreBrightness() {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY) != nil else {
            return
        }
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            return
        }
        let inst = cls.init()
        self.client = inst

        let gSel = NSSelectorFromString("brightnessForKeyboard:")
        let sSel = NSSelectorFromString("setBrightness:forKeyboard:")
        self.getSel = gSel
        self.setSel = sSel

        if let getMethod = class_getInstanceMethod(cls, gSel) {
            getBrightnessFn = unsafeBitCast(method_getImplementation(getMethod), to: GetBrightnessFunc.self)
        }
        if let setMethod = class_getInstanceMethod(cls, sSel) {
            setBrightnessFn = unsafeBitCast(method_getImplementation(setMethod), to: SetBrightnessFunc.self)
        }

        refreshKeyboardIDs()
    }

    public func refreshKeyboardIDs() {
        guard let client else { return }
        let copySel = NSSelectorFromString("copyKeyboardBacklightIDs")
        if let ids = (client as AnyObject).perform(copySel)?.takeRetainedValue() as? [Any] {
            keyboardIDs = ids.compactMap { item in
                if let num = item as? NSNumber { return num.uint64Value }
                if let u = item as? UInt64 { return u }
                return nil
            }
        }
    }

    public var isSupported: Bool {
        client != nil && !keyboardIDs.isEmpty
    }

    /// Reads current keyboard backlight brightness (0.0 ... 1.0).
    public func currentBrightness() -> Float {
        guard let client, let getFn = getBrightnessFn, let getSel, let firstID = keyboardIDs.first else {
            return 0.5
        }
        return max(0.0, min(1.0, getFn(client, getSel, firstID)))
    }

    /// Sets keyboard backlight brightness (0.0 ... 1.0).
    @discardableResult
    public func setBrightness(_ value: Float) -> Float {
        let clamped = max(0.0, min(1.0, value))
        guard let client, let setFn = setBrightnessFn, let setSel else {
            return clamped
        }
        if keyboardIDs.isEmpty {
            refreshKeyboardIDs()
        }
        for kbID in keyboardIDs {
            _ = setFn(client, setSel, clamped, kbID)
        }
        return clamped
    }

    /// Adjusts keyboard backlight brightness by relative delta.
    @discardableResult
    public func adjustBrightness(by delta: Float) -> Float {
        let current = currentBrightness()
        return setBrightness(current + delta)
    }
}
