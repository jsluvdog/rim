import Foundation
import CoreFoundation
import AppKit

public struct MTPoint {
    public var x: Float
    public var y: Float
    public init(x: Float, y: Float) {
        self.x = x
        self.y = y
    }
}

public struct MTVector {
    public var position: MTPoint
    public var velocity: MTPoint
    public init(position: MTPoint, velocity: MTPoint) {
        self.position = position
        self.velocity = velocity
    }
}

public struct MTTouch {
    public var frame: Int32
    public var timestamp: Double
    public var identifier: Int32
    public var state: Int32         // 2 = TouchBegan, 3 = MakeTouch, 4 = Touching/Moving, 5 = BreakTouch
    public var fingerID: Int32
    public var handID: Int32
    public var normalized: MTVector // position.x: 0.0 (left) ... 1.0 (right); position.y: 0.0 (bottom) ... 1.0 (top)
    public var size: Float
    public var zero1: Int32
    public var angle: Float
    public var majorAxis: Float
    public var minorAxis: Float
    public var unknown: MTVector
    public var zero2_0: Int32
    public var zero2_1: Int32
    public var density: Float
}

/// Dynamic bridge for Apple's private MultitouchSupport.framework.
public final class MultitouchSupportBridge {
    public typealias FrameHandler = ([MTTouch]) -> Void

    private typealias MTDeviceRef = UnsafeMutableRawPointer
    private typealias MTActuatorRef = UnsafeMutableRawPointer

    private typealias MTContactCallbackWithRefcon = @convention(c) (
        UnsafeMutableRawPointer,
        UnsafeRawPointer,
        Int32,
        Double,
        Int32,
        UnsafeMutableRawPointer?
    ) -> Int32

    private typealias MTDeviceCreateDefaultFunc = @convention(c) () -> MTDeviceRef?
    private typealias MTRegisterContactFrameCallbackWithRefconFunc = @convention(c) (
        MTDeviceRef,
        MTContactCallbackWithRefcon,
        UnsafeMutableRawPointer?
    ) -> Void
    private typealias MTDeviceStartFunc = @convention(c) (MTDeviceRef, Int32) -> Void
    private typealias MTDeviceStopFunc = @convention(c) (MTDeviceRef) -> Void
    private typealias MTDeviceGetDeviceIDFunc = @convention(c) (MTDeviceRef, UnsafeMutablePointer<UInt64>) -> Int32
    private typealias MTActuatorCreateFromDeviceIDFunc = @convention(c) (UInt64) -> MTActuatorRef?
    private typealias MTActuatorOpenFunc = @convention(c) (MTActuatorRef) -> Int32
    private typealias MTActuatorCloseFunc = @convention(c) (MTActuatorRef) -> Int32
    private typealias MTActuatorActuateFunc = @convention(c) (MTActuatorRef, Int32, UInt32, Float, Float) -> Int32

    private var handle: UnsafeMutableRawPointer?
    private var mtDeviceCreateDefault: MTDeviceCreateDefaultFunc?
    private var mtRegisterContactCallback: MTRegisterContactFrameCallbackWithRefconFunc?
    private var mtDeviceStart: MTDeviceStartFunc?
    private var mtDeviceStop: MTDeviceStopFunc?
    private var mtDeviceGetDeviceID: MTDeviceGetDeviceIDFunc?
    private var mtActuatorCreateFromDeviceID: MTActuatorCreateFromDeviceIDFunc?
    private var mtActuatorOpen: MTActuatorOpenFunc?
    private var mtActuatorClose: MTActuatorCloseFunc?
    private var mtActuatorActuate: MTActuatorActuateFunc?

    private var activeDevice: MTDeviceRef?
    private let hapticQueue = DispatchQueue(label: "rim.haptics", qos: .userInteractive)
    private var activeActuator: MTActuatorRef? // confined to hapticQueue
    private var frameHandler: FrameHandler?
    private var isRunning: Bool = false

    public init() {
        loadFramework()
    }

    deinit {
        stop()
        if let handle {
            dlclose(handle)
        }
    }

    private func loadFramework() {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY) else {
            NSLog("[Rim] Failed to dlopen MultitouchSupport.framework")
            return
        }
        self.handle = lib

        if let createDef = dlsym(lib, "MTDeviceCreateDefault") {
            mtDeviceCreateDefault = unsafeBitCast(createDef, to: MTDeviceCreateDefaultFunc.self)
        }
        if let reg = dlsym(lib, "MTRegisterContactFrameCallbackWithRefcon") {
            mtRegisterContactCallback = unsafeBitCast(reg, to: MTRegisterContactFrameCallbackWithRefconFunc.self)
        }
        if let start = dlsym(lib, "MTDeviceStart") {
            mtDeviceStart = unsafeBitCast(start, to: MTDeviceStartFunc.self)
        }
        if let stop = dlsym(lib, "MTDeviceStop") {
            mtDeviceStop = unsafeBitCast(stop, to: MTDeviceStopFunc.self)
        }
        if let getDevID = dlsym(lib, "MTDeviceGetDeviceID") {
            mtDeviceGetDeviceID = unsafeBitCast(getDevID, to: MTDeviceGetDeviceIDFunc.self)
        }
        if let createAct = dlsym(lib, "MTActuatorCreateFromDeviceID") {
            mtActuatorCreateFromDeviceID = unsafeBitCast(createAct, to: MTActuatorCreateFromDeviceIDFunc.self)
        }
        if let openAct = dlsym(lib, "MTActuatorOpen") {
            mtActuatorOpen = unsafeBitCast(openAct, to: MTActuatorOpenFunc.self)
        }
        if let closeAct = dlsym(lib, "MTActuatorClose") {
            mtActuatorClose = unsafeBitCast(closeAct, to: MTActuatorCloseFunc.self)
        }
        if let actuate = dlsym(lib, "MTActuatorActuate") {
            mtActuatorActuate = unsafeBitCast(actuate, to: MTActuatorActuateFunc.self)
        }
    }

    public var isAvailable: Bool {
        mtDeviceCreateDefault != nil && mtRegisterContactCallback != nil && mtDeviceStart != nil
    }

    public func start(onFrame: @escaping FrameHandler) -> Bool {
        guard isAvailable, !isRunning else { return isRunning }
        guard let createDef = mtDeviceCreateDefault, let device = createDef() else {
            NSLog("[Rim] MTDeviceCreateDefault returned nil.")
            return false
        }
        guard let registerCallback = mtRegisterContactCallback, let startFunc = mtDeviceStart else { return false }

        self.frameHandler = onFrame
        self.activeDevice = device

        // Setup hardware Force Touch actuator
        var deviceID: UInt64 = 0
        if let getDevID = mtDeviceGetDeviceID, getDevID(device, &deviceID) == 0 {
            if let createAct = mtActuatorCreateFromDeviceID, let actuator = createAct(deviceID) {
                if let openAct = mtActuatorOpen, openAct(actuator) == 0 {
                    hapticQueue.sync { self.activeActuator = actuator }
                }
            }
        }

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        registerCallback(device, cContactCallback, selfPtr)
        startFunc(device, 0)
        self.isRunning = true
        NSLog("[Rim] MultitouchSupportBridge started. Actuator active: \(hapticQueue.sync { self.activeActuator != nil })")
        return true
    }

    public func stop() {
        guard isRunning else { return }
        hapticQueue.sync {
            if let act = activeActuator, let closeAct = mtActuatorClose {
                _ = closeAct(act)
                activeActuator = nil
            }
        }
        if let dev = activeDevice, let stopFunc = mtDeviceStop {
            stopFunc(dev)
            activeDevice = nil
        }
        frameHandler = nil
        isRunning = false
        NSLog("[Rim] MultitouchSupportBridge stopped.")
    }

    /// Plays one crisp click on the trackpad.
    public func performHaptic(strength: Double) {
        hapticQueue.async { [weak self] in self?.actuate(strength: Float(strength)) }
    }

    private func actuate(strength: Float) {
        if let actuator = activeActuator, let actuate = mtActuatorActuate {
            // Actuation ID 6 is the crisp click; it requires durationScale = 0 on Apple Silicon
            if actuate(actuator, 6, 0, strength, 0.0) == 0 { return }
        }

        // Fallback without direct actuator access; AppKit offers no control over strength
        DispatchQueue.main.async {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    fileprivate func handleTouches(rawTouches: UnsafeRawPointer, count: Int32) {
        guard let handler = frameHandler, count > 0 else { return }
        let touches = rawTouches.assumingMemoryBound(to: MTTouch.self)
        let buffer = UnsafeBufferPointer(start: touches, count: Int(count))
        let array = Array(buffer)
        handler(array)
    }
}

private func cContactCallback(
    device: UnsafeMutableRawPointer,
    touches: UnsafeRawPointer,
    numTouches: Int32,
    timestamp: Double,
    frame: Int32,
    refcon: UnsafeMutableRawPointer?
) -> Int32 {
    guard let refcon else { return 0 }
    let bridge = Unmanaged<MultitouchSupportBridge>.fromOpaque(refcon).takeUnretainedValue()
    bridge.handleTouches(rawTouches: touches, count: numTouches)
    return 0
}

