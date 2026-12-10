//
//  OJPSituationTests.swift
//  tpgNextFuncTests
//
//  Les perturbations des réponses OJP (en français) et la langue des requêtes. Réponses
//  enregistrées le 25.11.2026 : travaux entre Lausanne et Genève-Aéroport du 27 au 30.11.2026.
//

import Foundation
import Testing
@testable import tpgNextFunc

@Suite("Perturbations OJP")
struct OJPSituationTests {
    static let worksSummary = "Le trafic ferroviaire est restreint entre Lausanne et Genève-Aéroport."
    /// Pendant les travaux.
    static let during = OJPDate.date(from: "2026-11-28T10:00:00Z")!

    @Test func departuresPointToTheirSituation() throws {
        let data = try Fixture.data("stopEvents-lausanne-situation")
        let result = parseStopEventsSync(from: data, stopCode: "ch:1:sloid:1120")
        #expect(result.error == nil)
        let touched = result.events.filter { $0.situationIDs?.isEmpty == false }
        #expect(touched.count == 20)

        let situations = OJPSituations.shared.situations(for: touched.map(\.situationIDs), at: Self.during)
        #expect(situations.count == 1)
        let works = try #require(situations.first)
        #expect(works.summary.text(preferring: ["fr"]) == Self.worksSummary)
        #expect(works.summary.translations.keys.sorted() == ["fr"])
        #expect(works.isPlanned == true)
        #expect(works.cause == "constructionWork")
        #expect(!works.reason.isEmpty)
        #expect(!works.duration.isEmpty)
        #expect(works.validity.first?.start == OJPDate.date(from: "2026-11-27T19:30:00Z"))
        #expect(works.isActive(at: Self.during))
    }

    @Test func legsPointToTheirSituation() throws {
        let trips = try parseTripEvents(from: Fixture.data("trip-lausanne-aeroport-situation"),
                                        startCoordinate: Coordinates(lon: 6.629, lat: 46.517),
                                        endCoordinates: Coordinates(lon: 6.112, lat: 46.232),
                                        startName: "Lausanne", endName: "Genève-Aéroport",
                                        startCode: "8501120", endCode: "8501026",
                                        geoDeparture: false, geoArrival: false)
        let legs = trips.flatMap(\.legs).filter { $0.situationIDs?.isEmpty == false }
        #expect(!legs.isEmpty)
        let situations = OJPSituations.shared.situations(for: legs.map(\.situationIDs), at: Self.during)
        #expect(situations.map { $0.summary.text(preferring: ["fr"]) } == [Self.worksSummary])
        // Les courses touchées sont comptées, pas gardées.
        #expect(situations.first?.journeyCount == 3)

        // Du départ tiré d'une étape (page de la ligne), les mêmes perturbations.
        let leg = try #require(legs.first)
        #expect(createStopEventFromTripLeg(tripLeg: leg).situationIDs == leg.situationIDs)
    }

    @Test func endedSituationsAreNotShown() throws {
        _ = parseStopEventsSync(from: try Fixture.data("stopEvents-lausanne-situation"), stopCode: "ch:1:sloid:1120")
        let ids = parseStopEventsSync(from: try Fixture.data("stopEvents-lausanne-situation"), stopCode: "ch:1:sloid:1120")
            .events.compactMap(\.situationIDs)
        let later = OJPDate.date(from: "2026-12-05T10:00:00Z")!
        #expect(OJPSituations.shared.situations(for: ids, at: later).isEmpty)
    }

    /// Les terminées sont écartées à l'heure de la réponse, pas de l'horloge : sans ça, ces tests
    /// échouaient dès la fin des travaux enregistrés (30.11.2026).
    @Test func pruningFollowsTheResponseTime() throws {
        let data = try Fixture.data("stopEvents-lausanne-situation")
        let time = try #require(OJPSituations.responseTime(of: data))
        #expect(abs(time.timeIntervalSince(OJPDate.date(from: "2026-11-25T08:18:04Z")!)) < 1)
        #expect(OJPSituations.responseTime(of: Data("<a/>".utf8)) == nil)
    }

    @Test func responsesWithoutSituationsGiveNone() throws {
        #expect(SIRISX.situations(inOJP: try Fixture.data("stopEvents-rive")).isEmpty)
        #expect(OJPSituations.shared.situations(for: nil).isEmpty)
        #expect(OJPSituations.shared.situations(for: ["inconnue"]).isEmpty)
    }
}

@Suite("Langue des requêtes OJP")
struct OJPLanguageTests {
    @Test func requestsCarryTheLanguageBeforeTheirTimestamp() {
        let date = OJPDate.date(from: "2026-11-27T19:40:00Z")!
        let xml = stopEventRequestXML(stopName: "Lausanne", stopSloid: "ch:1:sloid:1120", count: 20, at: date)
        let context = OJPLanguage.contextXML()
        #expect(xml.contains(context))
        // L'ordre du schéma SIRI : le contexte précède l'heure de la requête.
        let contextStart = try! #require(xml.range(of: context)).lowerBound
        let timestamp = try! #require(xml.range(of: "<siri:RequestTimestamp>")).lowerBound
        #expect(contextStart < timestamp)
        #expect(OJPLanguage.supported.contains(OJPLanguage.code))
        #expect(OJPLanguage.contextXML(language: "de")
                == "<siri:ServiceRequestContext><siri:Language>de</siri:Language></siri:ServiceRequestContext>")
    }

    #if DEBUG
    @Test func captureKeysIgnoreTheLanguage() {
        let date = OJPDate.date(from: "2026-10-13T12:20:00Z")!
        let xml = stopEventRequestXML(stopName: "Genève, Rive", stopSloid: "ch:1:sloid:87061", count: 30, at: date)
        let withoutLanguage = xml.replacing(OJPLanguage.contextXML(), with: "")
        let otherLanguage = xml.replacing(OJPLanguage.contextXML(), with: OJPLanguage.contextXML(language: "xx"))
        #expect(OJPCapture.key(for: xml) == OJPCapture.key(for: withoutLanguage))
        #expect(OJPCapture.key(for: xml) == OJPCapture.key(for: otherLanguage))
    }
    #endif
}
