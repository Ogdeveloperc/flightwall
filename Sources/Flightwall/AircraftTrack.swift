import Foundation

struct AircraftTrack {
    static func playbackDuration(pollInterval: TimeInterval) -> TimeInterval {
        // Leave room for the poll timer and the next response to arrive while the aircraft is moving.
        pollInterval + 2
    }

    private(set) var observation: AircraftObservation
    private(set) var points: [AircraftObservation]
    private var movementStarts: Date
    private var start: FlightOffset
    private var startCourse: Double?
    private var startObservedAt: Date
    private var duration: TimeInterval = 0

    init(_ observation: AircraftObservation, at now: Date) {
        self.observation = observation
        points = [observation]
        start = observation.position
        startCourse = observation.course
        startObservedAt = observation.observedAt
        movementStarts = now
    }

    mutating func append(_ next: AircraftObservation, at now: Date, duration: TimeInterval) {
        let interval = next.observedAt.timeIntervalSince(observation.observedAt)
        guard interval >= 0 else { return }
        if interval == 0 {
            observation = next
            points[points.count - 1] = next
            return
        }
        if interval > 45 {
            self = Self(next, at: now)
            return
        }
        let current = position(at: now)
        start = current
        startCourse = course(at: now)
        startObservedAt = visibleObservationTime(at: now)
        movementStarts = now
        self.duration = current != next.position || startCourse != next.course ? duration : 0
        observation = next
        points.removeAll { next.observedAt.timeIntervalSince($0.observedAt) > 70 }
        points.append(next)
    }

    func isMoving(at now: Date) -> Bool { fraction(at: now) < 1 }

    func position(at now: Date) -> FlightOffset {
        start.interpolated(to: observation.position, fraction: fraction(at: now))
    }

    func course(at now: Date) -> Double? {
        guard let target = observation.course else { return nil }
        guard let startCourse else { return target }
        let turn = (target - startCourse).remainder(dividingBy: 360)
        return startCourse + turn * fraction(at: now)
    }

    func trail(at now: Date) -> [FlightOffset] {
        guard isMoving(at: now) else { return points.map(\.position) }
        let visibleAt = visibleObservationTime(at: now)
        return points.filter { $0.observedAt < visibleAt }.map(\.position) + [position(at: now)]
    }

    private func visibleObservationTime(at now: Date) -> Date {
        startObservedAt.addingTimeInterval(observation.observedAt.timeIntervalSince(startObservedAt) * fraction(at: now))
    }

    private func fraction(at now: Date) -> Double {
        guard duration > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(movementStarts) / duration))
    }
}
