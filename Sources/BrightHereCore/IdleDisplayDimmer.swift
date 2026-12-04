import CoreGraphics
import Foundation
import IOKit.pwr_mgt

/// Blacks out displays by brightness after the user goes idle, so macOS never sleeps the display (which can lock the Mac).
@MainActor
public final class IdleDisplayDimmer {
    public typealias Target = (displayID: DisplayID, brightness: BrightnessControlling)

    private let targets: () -> [Target]
    private let idleSeconds: () -> TimeInterval
    private let isVideoPlaying: () -> Bool
    private var saved: [(target: Target, value: Float)] = []
    public private(set) var isDimmed = false

    public init(
        targets: @escaping () -> [Target],
        idleSeconds: @escaping () -> TimeInterval = SystemActivity.secondsSinceLastInput,
        isVideoPlaying: @escaping () -> Bool = SystemActivity.otherProcessKeepsDisplayAwake
    ) {
        self.targets = targets
        self.idleSeconds = idleSeconds
        self.isVideoPlaying = isVideoPlaying
    }

    public func update(timeout: TimeInterval) {
        let idle = idleSeconds()
        if isDimmed {
            if idle < timeout {
                restore()
            }
        } else if idle >= timeout, !isVideoPlaying() {
            dim()
        }
    }

    public func restore() {
        for (target, value) in saved {
            target.brightness.setBrightness(value, for: target.displayID)
        }
        saved.removeAll()
        isDimmed = false
    }

    private func dim() {
        saved = targets().compactMap { target in
            guard let value = target.brightness.brightness(for: target.displayID),
                  target.brightness.setBrightness(0, for: target.displayID) else {
                return nil
            }
            return (target, value)
        }
        isDimmed = true
    }
}

public enum SystemActivity {
    public static func secondsSinceLastInput() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Video players hold a display-sleep assertion while playing; ours is excluded.
    public static func otherProcessKeepsDisplayAwake() -> Bool {
        var unmanaged: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&unmanaged) == kIOReturnSuccess,
              let byProcess = unmanaged?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else {
            return false
        }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        return byProcess.contains { pid, assertions in
            pid.int32Value != ownPID && assertions.contains { assertion in
                let type = assertion[kIOPMAssertionTypeKey] as? String
                return type == kIOPMAssertionTypePreventUserIdleDisplaySleep || type == kIOPMAssertionTypeNoDisplaySleep
            }
        }
    }
}

/// Keeps macOS from sleeping the display (and locking) while held.
public final class DisplaySleepAssertion {
    private var id = IOPMAssertionID(0)
    public private(set) var isHeld = false

    public init() {}

    deinit {
        release()
    }

    public func hold(reason: String) {
        guard !isHeld else {
            return
        }
        isHeld = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &id
        ) == kIOReturnSuccess
    }

    public func release() {
        guard isHeld else {
            return
        }
        IOPMAssertionRelease(id)
        isHeld = false
    }
}
