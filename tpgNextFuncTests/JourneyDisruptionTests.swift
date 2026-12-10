//
//  JourneyDisruptionTests.swift
//  tpgNextFuncTests
//
//  Quand la page d'une ligne tpg propose leur info trafic : retard au prochain arrêt, arrêts
//  sautés, course supprimée ou déviée.
//

import Foundation
import Testing
@testable import tpgNextFunc

@Suite("Course perturbée")
struct JourneyDisruptionTests {
    static let now = OJPDate.date(from: "2026-12-08T10:00:00Z")!

    static func event(_ name: String, planned: String, estimated: String = "", passed: Bool = false,
                      cancelled: Bool? = nil) -> LineEvent {
        LineEvent(stopPointName: name, plannedQuay: "", timetabledTime: "2026-12-08T\(planned):00Z",
                  estimatedTime: estimated.isEmpty ? "" : "2026-12-08T\(estimated):00Z",
                  stopPlaceRef: name, sloid: "ch:1:sloid:\(name)", previousCall: passed,
                  longitude: "", latitude: "", isCancelled: cancelled)
    }

    static func departure(cancelled: Bool? = nil, attributes: [String]? = nil) -> StopEvent {
        StopEvent(stopPointName: "Rive", stopId: "ch:1:sloid:1", plannedQuay: "", timetabledTime: "2026-12-08T09:50:00Z",
                  estimatedTime: "", lineName: "12", origin: "", destination: "Moillesulaz", transportType: "",
                  operatorName: "Transports Publics Genevois", journeyRef: "j", operatingDayRef: "2026-12-08",
                  isCancelled: cancelled, attributeCodes: attributes)
    }

    @Test func theDelayIsTheOneAtTheNextStop() {
        let events = [
            Self.event("A", planned: "09:50", estimated: "09:58", passed: true),
            Self.event("B", planned: "09:58", estimated: "09:59"), // déjà passé, sans PreviousCall
            Self.event("C", planned: "10:02", estimated: "10:06"),
            Self.event("D", planned: "10:05", estimated: "10:12"),
        ]
        #expect(JourneyDisruption.currentDelay(of: events, now: Self.now) == 240)
        #expect(!JourneyDisruption.isDisrupted(departure: Self.departure(), events: events, now: Self.now))
    }

    @Test func fiveMinutesLateIsDisrupted() {
        let events = [Self.event("C", planned: "10:02", estimated: "10:07")]
        #expect(JourneyDisruption.isDisrupted(departure: Self.departure(), events: events, now: Self.now))
    }

    @Test func withoutRealTimeNothingIsKnown() {
        let events = [Self.event("C", planned: "10:02"), Self.event("D", planned: "10:05")]
        #expect(JourneyDisruption.currentDelay(of: events, now: Self.now) == nil)
        #expect(!JourneyDisruption.isDisrupted(departure: Self.departure(), events: events, now: Self.now))
        // Course terminée : plus de prochain arrêt.
        let over = [Self.event("A", planned: "09:40", estimated: "09:50", passed: true)]
        #expect(JourneyDisruption.currentDelay(of: over, now: Self.now) == nil)
    }

    @Test func skippedStopsAndCancelledOrRedirectedCourses() {
        let skipped = [Self.event("C", planned: "10:02", cancelled: true), Self.event("D", planned: "10:05")]
        #expect(JourneyDisruption.isDisrupted(departure: Self.departure(), events: skipped, now: Self.now))
        // L'arrêt sauté ne compte pas comme prochain arrêt.
        let late = [Self.event("C", planned: "10:02", estimated: "10:20", cancelled: true),
                    Self.event("D", planned: "10:05", estimated: "10:06")]
        #expect(JourneyDisruption.currentDelay(of: late, now: Self.now) == 60)
        #expect(JourneyDisruption.isDisrupted(departure: Self.departure(cancelled: true), events: [], now: Self.now))
        #expect(JourneyDisruption.isDisrupted(departure: Self.departure(attributes: ["A__IncidentTrip"]), events: [], now: Self.now))
    }
}
