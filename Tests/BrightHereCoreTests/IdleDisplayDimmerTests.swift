import Foundation
import Testing
@testable import BrightHereCore

@MainActor
@Suite("Idle display dimmer")
struct IdleDisplayDimmerTests {
    @Test("dims after timeout and restores on input")
    func dimsAndRestores() {
        let controller = FakeBrightness(values: [1: 0.7, 2: 0.4])
        var idle: TimeInterval = 0
        let dimmer = IdleDisplayDimmer(
            targets: { [(DisplayID(1), controller), (DisplayID(2), controller)] },
            idleSeconds: { idle },
            isVideoPlaying: { false }
        )

        dimmer.update(timeout: 60)
        #expect(!dimmer.isDimmed)

        idle = 61
        dimmer.update(timeout: 60)
        #expect(dimmer.isDimmed)
        #expect(controller.values == [1: 0, 2: 0])

        idle = 0.1
        dimmer.update(timeout: 60)
        #expect(!dimmer.isDimmed)
        #expect(controller.values == [1: 0.7, 2: 0.4])
    }

    @Test("does not dim while video plays")
    func skipsWhileVideoPlays() {
        let controller = FakeBrightness(values: [1: 0.7])
        let dimmer = IdleDisplayDimmer(
            targets: { [(DisplayID(1), controller)] },
            idleSeconds: { 600 },
            isVideoPlaying: { true }
        )

        dimmer.update(timeout: 60)

        #expect(!dimmer.isDimmed)
        #expect(controller.values == [1: 0.7])
    }
}

private final class FakeBrightness: BrightnessControlling {
    var values: [DisplayID: Float]

    init(values: [DisplayID: Float]) {
        self.values = values
    }

    func brightness(for displayID: DisplayID) -> Float? {
        values[displayID]
    }

    func setBrightness(_ brightness: Float, for displayID: DisplayID) -> Bool {
        values[displayID] = brightness
        return true
    }
}
