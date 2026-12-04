import XCTest

final class DeparturePlanTests: XCTestCase {
    private func date(_ value: String) throws -> Date {
        try XCTUnwrap(ISO8601DateFormatter().date(from: value))
    }

    private func calendar(_ zone: String = "UTC") throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return calendar
    }

    func testTomorrowCountsBackAcrossMidnightAndRejectsElapsedAlarm() throws {
        var template = DepartureTemplate(hour: 0, minute: 15)
        let calendar = try calendar()
        let now = try date("2026-12-04T23:10:00Z")
        let plan = try XCTUnwrap(template.tomorrow(after: now, calendar: calendar))
        XCTAssertEqual(plan.deadline, try date("2026-12-05T00:15:00Z"))
        XCTAssertEqual(plan.alarm, try date("2026-12-04T23:40:00Z"))
        XCTAssertNil(template.tomorrow(after: plan.alarm, calendar: calendar))
        template.items.removeAll()
        XCTAssertNil(template.tomorrow(after: now, calendar: calendar))
    }

    func testDSTGapUsesNextValidTimeAndOverlapUsesFirstOccurrence() throws {
        let eastern = try calendar("America/New_York")
        let spring = try XCTUnwrap(DepartureTemplate(hour: 2, minute: 30)
            .tomorrow(after: date("2026-03-07T15:00:00Z"), calendar: eastern))
        XCTAssertEqual(spring.deadline, try date("2026-03-08T07:00:00Z"))
        XCTAssertEqual(spring.alarm, try date("2026-03-08T06:25:00Z"))
        let fall = try XCTUnwrap(DepartureTemplate(hour: 1, minute: 30)
            .tomorrow(after: date("2026-10-31T15:00:00Z"), calendar: eastern))
        XCTAssertEqual(fall.deadline, try date("2026-11-01T05:30:00Z"))
    }

    func testLateReplanKeepsRequiredStepsAndReportsDelay() throws {
        let template = DepartureTemplate()
        let plan = try XCTUnwrap(template.tomorrow(after: date("2026-12-04T22:00:00Z"), calendar: calendar()))
        let onTime = DepartureSession(occurrence: plan, now: plan.alarm)
        XCTAssertEqual(onTime.remaining.map(\.id), template.steps.map(\.id))
        XCTAssertEqual(onTime.lateMinutes(at: plan.alarm), 0)

        let thirteenMinutesLate = plan.alarm.addingTimeInterval(13 * 60)
        let adjusted = DepartureSession(occurrence: plan, now: thirteenMinutesLate)
        XCTAssertEqual(adjusted.skipped, [template.steps[2].id])
        XCTAssertEqual(adjusted.lateMinutes(at: thirteenMinutesLate), 0)

        let late = plan.alarm.addingTimeInterval(20 * 60)
        let tooLate = DepartureSession(occurrence: plan, now: late)
        XCTAssertEqual(tooLate.remaining.map(\.id), template.steps.filter(\.required).map(\.id))
        XCTAssertEqual(tooLate.lateMinutes(at: late), 6)
        XCTAssertEqual(tooLate.lateMinutes(at: late.addingTimeInterval(13 * 60)), 7)
    }

    func testCompletionReplansAndChecklistRequiresEveryItem() throws {
        let template = DepartureTemplate()
        let plan = try XCTUnwrap(template.tomorrow(after: date("2026-12-04T22:00:00Z"), calendar: calendar()))
        var session = DepartureSession(occurrence: plan, now: plan.alarm)
        session.toggle(template.items[0].id, now: plan.alarm)
        session.complete(template.steps[1].id, now: plan.alarm)
        XCTAssertTrue(session.checked.isEmpty)
        XCTAssertTrue(session.completedSeconds.isEmpty)

        let firstDone = plan.alarm.addingTimeInterval(18 * 60)
        session.complete(template.steps[0].id, now: firstDone)
        XCTAssertEqual(session.skipped, [template.steps[2].id])
        let checkTime = firstDone.addingTimeInterval(7 * 60)
        session.complete(template.steps[1].id, now: checkTime)
        session.toggle(template.items[0].id, now: checkTime)
        XCTAssertFalse(session.ready)
        session.toggle(template.items[1].id, now: checkTime)
        XCTAssertTrue(session.ready)
        session.toggle(template.items[0].id, now: checkTime)
        XCTAssertFalse(session.ready)
        XCTAssertEqual(session, try JSONDecoder().decode(DepartureSession.self, from: JSONEncoder().encode(session)))
    }

    func testDurationSamplesKeepFiveCompleteMornings() throws {
        let template = DepartureTemplate()
        let plan = try XCTUnwrap(template.tomorrow(after: date("2026-12-04T22:00:00Z"), calendar: calendar()))
        let id = template.steps[0].id
        var history: [UUID: [Double]] = [:]
        for first in 10...15 {
            var session = DepartureSession(occurrence: plan, now: plan.alarm)
            let firstDone = plan.alarm.addingTimeInterval(Double(first) * 60)
            session.complete(id, now: firstDone)
            session.complete(template.steps[1].id, now: firstDone.addingTimeInterval(7 * 60))
            let final = firstDone.addingTimeInterval(15 * 60)
            session.complete(template.steps[2].id, now: final)
            for item in template.items { session.toggle(item.id, now: final) }
            session.collectSamples(into: &history, allowed: [id])
        }
        XCTAssertEqual(history[id], [660, 720, 780, 840, 900])
    }
}
