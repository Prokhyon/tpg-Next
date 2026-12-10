//
//  SIRISX.swift
//  tpgNextFunc
//
//  Le flux national des perturbations, SIRI-SX (VDV 736), en deux accès qu'il faut fusionner :
//  `la/siri-sx` ne donne que les perturbations annoncées (travaux, toutes `Planned`), et
//  `la/siri-sx-unplanned` les incidents. Aucun numéro n'est commun aux deux (vu le 23.11.2026).
//
//  Le flux annoncé pèse environ 140 Mo de XML (5 Mo compressés), à 90 % les courses touchées
//  et leurs arrêts (148 000 courses, 525 000 arrêts desservis) : avant la lecture XML, elles
//  sont résumées octet par octet (`digest`). Seules les perturbations retenues par `keep` sont
//  gardées.
//
//  Les réponses OJP embarquent les mêmes perturbations (`PtSituation`, éléments `siri:`) : le
//  même lecteur les lit (`situations(inOJP:)`).
//

import Foundation

public enum SIRISX {
    public struct Delivery: Sendable {
        /// L'heure de la réponse (`ServiceDelivery/ResponseTimestamp`).
        public var responseTime: Date?
        /// Les perturbations gardées.
        public var situations: [TrafficSituation]
        /// Toutes celles du flux, gardées ou non (closes exceptées).
        public var totalCount: Int
    }

    public enum Failure: Error {
        case unreadable
        case invalidXML(String)
    }

    public static func parse(_ data: Data, keep: @escaping (TrafficSituation) -> Bool = { _ in true }) throws -> Delivery {
        try run(XMLParser(data: digest(data)), keep: keep)
    }

    /// Lit une réponse enregistrée dans un fichier, projeté en mémoire plutôt que chargé.
    public static func parse(contentsOf url: URL, keep: @escaping (TrafficSituation) -> Bool = { _ in true }) throws -> Delivery {
        guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { throw Failure.unreadable }
        let digested = digest(data)
        // Sans bloc à résumer (format changé ?), XMLParser(data:) peinait sur 140 Mo : lecture au fil du fichier.
        if digested.count == data.count, data.count > 20_000_000, let stream = InputStream(url: url) {
            return try run(XMLParser(stream: stream), keep: keep)
        }
        return try run(XMLParser(data: digested), keep: keep)
    }

    /// Les perturbations d'une réponse OJP (`…ResponseContext/Situations/PtSituation`), dans la
    /// langue demandée (`OJPLanguage`). Vide si la réponse n'en a pas : la recherche d'octets
    /// évite alors une seconde lecture XML.
    public static func situations(inOJP data: Data) -> [TrafficSituation] {
        guard data.range(of: Data("<PtSituation>".utf8)) != nil else { return [] }
        let reader = Reader(keep: { _ in true })
        let parser = XMLParser(data: digest(data, prefix: "siri:"))
        parser.delegate = reader
        parser.shouldProcessNamespaces = false
        _ = parser.parse()
        return reader.situations
    }

    /// Résume chaque bloc `<VehicleJourneys>` en
    /// `<VehicleJourneys><JourneyCount>n</JourneyCount><OperatorRef>…</OperatorRef>…<JourneyStops>sloid sloid…</JourneyStops></VehicleJourneys>` :
    /// le nombre de courses, leurs transporteurs et leurs arrêts suisses, sans doublon. Le reste
    /// est recopié tel quel. Lire le flux complet prenait 14 à 22 s sur un Mac M1 Pro, presque
    /// tout dans ces blocs.
    /// `prefix` : celui des éléments SIRI, « siri: » dans une réponse OJP.
    static func digest(_ data: Data, prefix: String = "") -> Data {
        let open = Array("<\(prefix)VehicleJourneys>".utf8), close = Array("</\(prefix)VehicleJourneys>".utf8)
        let journey = Array("<\(prefix)AffectedVehicleJourney>".utf8)
        let operatorOpen = Array("<\(prefix)OperatorRef>".utf8)
        let sloid = Array("ch:1:sloid:".utf8)
        return data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> Data in
            guard let base = raw.baseAddress, raw.count > 0 else { return data }
            let count = raw.count
            /// La position de `needle` dans `[from, to)`.
            func find(_ needle: [UInt8], from: Int, to: Int) -> Int? {
                guard from < to else { return nil }
                return needle.withUnsafeBytes { pattern -> Int? in
                    guard let found = memmem(base + from, to - from, pattern.baseAddress, pattern.count) else { return nil }
                    return base.distance(to: UnsafeRawPointer(found))
                }
            }
            /// Le texte de `from` jusqu'au premier octet qui ne vérifie pas `accepts`.
            func token(from: Int, to: Int, while accepts: (UInt8) -> Bool) -> (String, Int) {
                var end = from
                while end < to, accepts(raw[end]) { end += 1 }
                return (String(decoding: UnsafeRawBufferPointer(rebasing: raw[from..<end]), as: UTF8.self), end)
            }

            var output = Data()
            output.reserveCapacity(count / 8)
            var cursor = 0
            while let start = find(open, from: cursor, to: count),
                  let end = find(close, from: start + open.count, to: count) {
                output.append(base.assumingMemoryBound(to: UInt8.self) + cursor, count: start - cursor)
                let blockStart = start + open.count

                var journeys = 0
                var position = blockStart
                while let found = find(journey, from: position, to: end) {
                    journeys += 1
                    position = found + journey.count
                }
                var operators: [String] = []
                position = blockStart
                while let found = find(operatorOpen, from: position, to: end) {
                    let (value, after) = token(from: found + operatorOpen.count, to: end) { $0 != UInt8(ascii: "<") }
                    if !operators.contains(value) { operators.append(value) }
                    position = after
                }
                var stops: [String] = []
                var seen = Set<String>()
                position = blockStart
                while let found = find(sloid, from: position, to: end) {
                    // Le numéro seul : un quai (« ch:1:sloid:1008:0:3 ») compte pour son arrêt.
                    let (number, after) = token(from: found + sloid.count, to: end) { $0 >= 48 && $0 <= 57 }
                    if !number.isEmpty, seen.insert(number).inserted { stops.append("ch:1:sloid:" + number) }
                    position = after
                }

                var summary = "<\(prefix)VehicleJourneys><JourneyCount>\(journeys)</JourneyCount>"
                for ref in operators { summary += "<OperatorRef>\(ref)</OperatorRef>" }
                summary += "<JourneyStops>\(stops.joined(separator: " "))</JourneyStops></\(prefix)VehicleJourneys>"
                output.append(contentsOf: Array(summary.utf8))
                cursor = end + close.count
            }
            guard cursor > 0 else { return data }
            output.append(base.assumingMemoryBound(to: UInt8.self) + cursor, count: count - cursor)
            return output
        }
    }

    private static func run(_ parser: XMLParser, keep: @escaping (TrafficSituation) -> Bool) throws -> Delivery {
        let reader = Reader(keep: keep)
        parser.delegate = reader
        parser.shouldProcessNamespaces = false
        guard parser.parse() else {
            throw Failure.invalidXML(parser.parserError?.localizedDescription ?? "")
        }
        return Delivery(responseTime: reader.responseTime, situations: reader.situations, totalCount: reader.totalCount)
    }

    /// Les perturbations des deux accès, une par numéro : la version la plus haute, et à version
    /// égale celle de `unplanned`, la plus fraîche. Dans l'ordre d'arrivée.
    public static func merge(planned: [TrafficSituation], unplanned: [TrafficSituation]) -> [TrafficSituation] {
        var merged: [TrafficSituation] = []
        var index: [String: Int] = [:]
        for situation in planned + unplanned {
            if let position = index[situation.id] {
                if situation.version >= merged[position].version { merged[position] = situation }
            } else {
                index[situation.id] = merged.count
                merged.append(situation)
            }
        }
        return merged
    }

    /// Les heures du flux : « 2026-11-23T09:10:47.783276Z », « 2027-06-02T22:45:00+02:00 ».
    /// Le formateur ISO 8601 refuse plus de trois décimales : elles sont tronquées.
    static func date(from string: String) -> Date? {
        if let date = OJPDate.date(from: string) { return date }
        guard let dot = string.firstIndex(of: ".") else { return nil }
        let digits = string[string.index(after: dot)...].prefix { $0.isNumber }
        guard digits.count > 3 else { return nil }
        let trimmed = string[..<dot] + "." + digits.prefix(3) + string[digits.endIndex...]
        return OJPDate.date(from: String(trimmed))
    }

    /// SIRI a sept niveaux de gravité ; GTFS, et donc le modèle, quatre.
    static func severity(_ value: String?) -> TrafficSituation.Severity {
        switch value {
        case "noImpact", "verySlight", "slight": .info
        case "normal": .warning
        case "severe", "verySevere": .severe
        default: .unknown
        }
    }
}

// MARK: - Lecture

private final class Reader: NSObject, XMLParserDelegate {
    let keep: (TrafficSituation) -> Bool
    private(set) var situations: [TrafficSituation] = []
    private(set) var totalCount = 0
    private(set) var responseTime: Date?

    init(keep: @escaping (TrafficSituation) -> Bool) {
        self.keep = keep
    }

    /// Les éléments ouverts, sans préfixe d'espace de noms.
    private var stack: [String] = []
    private var text = ""
    private var capturing = false
    private var language: String?

    /// Les feuilles dont le texte est lu ; les autres (des centaines de milliers dans les
    /// courses touchées) sont ignorées.
    private static let leaves: Set<String> = [
        "ResponseTimestamp", "SituationNumber", "Version", "VersionedAtTime", "CreationTime", "Progress",
        "Planned", "AlertCause", "Severity", "StartTime", "EndTime", "Summary", "Description",
        "OperatorRef", "LineRef", "PublishedLineName", "StopPlaceRef", "PlaceName", "Perspective",
        "TextualContentSize", "SummaryText", "ReasonText", "DescriptionText", "ConsequenceText",
        "RecommendationText", "DurationText", "JourneyCount", "JourneyStops", "Uri",
    ]

    // La perturbation en cours de lecture.
    private var inSituation = false
    private var number = ""
    private var version = 0
    private var versionedAt: Date?
    private var created: Date?
    private var progress: String?
    private var planned: Bool?
    private var cause: String?
    private var severity: String?
    private var consequenceSeverity: String?
    private var validity: [DateInterval] = []
    private var periodStart: Date?
    private var periodEnd: Date?
    private var operators: [TrafficOperator] = []
    private var lines: [TrafficLine] = []
    private var stops: [TrafficStop] = []
    private var journeyCount = 0
    private var journeyStops: Set<String> = []
    private var topSummary = TrafficText()
    private var topDescription = TrafficText()
    private var link: URL?

    private var inLine = false
    private var lineOperator: String?
    private var lineRef: String?
    private var lineName: String?

    private var inStopPlace = false
    private var stopRef: String?
    private var stopName: String?

    private var inJourney = false

    /// Les textes d'une action d'information : par taille (S, M, L), puis par sorte.
    private typealias Texts = [String: [String: TrafficText]]
    private var perspectives: [String] = []
    private var actionTexts: Texts = [:]
    private var textSize = ""
    /// Les textes retenus : ceux de la première action « general », sinon de la première.
    private var chosenTexts: Texts?
    private var chosenIsGeneral = false

    private func reset() {
        number = ""; version = 0; versionedAt = nil; created = nil; progress = nil; planned = nil
        cause = nil; severity = nil; consequenceSeverity = nil; validity = []
        operators = []; lines = []; stops = []; journeyCount = 0; journeyStops = []
        topSummary = TrafficText(); topDescription = TrafficText(); link = nil
        chosenTexts = nil; chosenIsGeneral = false
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = Self.localName(elementName)
        stack.append(name)
        switch name {
        case "PtSituationElement":
            inSituation = true
            reset()
        case "ValidityPeriod":
            periodStart = nil; periodEnd = nil
        case "AffectedLine":
            inLine = true; lineOperator = nil; lineRef = nil; lineName = nil
        case "AffectedStopPlace":
            inStopPlace = true; stopRef = nil; stopName = nil
        case "AffectedVehicleJourney":
            inJourney = true
            journeyCount += 1
        case "PassengerInformationAction":
            perspectives = []; actionTexts = [:]
        case "TextualContent":
            textSize = ""
        default:
            break
        }
        capturing = Self.leaves.contains(name)
        if capturing {
            text = ""
            language = attributeDict["xml:lang"]
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturing { text += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = Self.localName(elementName)
        stack.removeLast()
        let parent = stack.last ?? ""
        let value = capturing ? text.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        capturing = false

        if !inSituation {
            if name == "ResponseTimestamp", parent == "ServiceDelivery" { responseTime = SIRISX.date(from: value) }
            return
        }

        switch name {
        case "SituationNumber" where parent == "PtSituationElement": number = value
        case "Version" where parent == "PtSituationElement": version = Int(value) ?? 0
        case "VersionedAtTime" where parent == "PtSituationElement": versionedAt = SIRISX.date(from: value)
        case "CreationTime" where parent == "PtSituationElement": created = SIRISX.date(from: value)
        case "Progress" where parent == "PtSituationElement": progress = value
        case "Planned" where parent == "PtSituationElement": planned = value == "true"
        case "AlertCause" where parent == "PtSituationElement": cause = value
        case "Severity" where parent == "PtSituationElement": severity = value
        case "Severity" where parent == "Consequence": consequenceSeverity = consequenceSeverity ?? value
        case "StartTime" where parent == "ValidityPeriod": periodStart = SIRISX.date(from: value)
        case "EndTime" where parent == "ValidityPeriod": periodEnd = SIRISX.date(from: value)
        case "ValidityPeriod" where parent == "PtSituationElement":
            if let start = periodStart {
                validity.append(DateInterval(start: start, end: max(start, periodEnd ?? .distantFuture)))
            }
        case "Uri" where parent == "InfoLink": link = link ?? URL(string: value)
        case "Summary" where parent == "PtSituationElement": topSummary.add(value, language: language)
        case "Description" where parent == "PtSituationElement": topDescription.add(value, language: language)

        case "OperatorRef":
            if inLine {
                lineOperator = value
            } else if let ref = TrafficOperator(siriRef: value), !operators.contains(ref) {
                operators.append(ref)
            }
        case "LineRef" where inLine: lineRef = value
        case "PublishedLineName" where inLine: lineName = value
        case "AffectedLine":
            inLine = false
            let line = TrafficLine(siriOperatorRef: lineOperator, lineRef: lineRef, publishedName: lineName)
            if !lines.contains(line) { lines.append(line) }

        case "StopPlaceRef":
            if inJourney {
                // Les arrêts français n'ont qu'un numéro UIC (« 8774549 ») : sans sloid, pas de canton.
                if value.hasPrefix("ch:1:sloid:") { journeyStops.insert(sloidHarmonizer(code: value)) }
            } else if inStopPlace {
                stopRef = value
            }
        case "PlaceName" where inStopPlace: stopName = value
        case "AffectedStopPlace":
            inStopPlace = false
            if let stopRef, !stopRef.isEmpty {
                let stop = TrafficStop(sloid: stopRef, name: stopName)
                if !stops.contains(where: { $0.sloid == stop.sloid }) { stops.append(stop) }
            }
        case "AffectedVehicleJourney":
            inJourney = false
        // Les courses résumées par `digest`.
        case "JourneyCount": journeyCount += Int(value) ?? 0
        case "JourneyStops":
            for stop in value.split(separator: " ") { journeyStops.insert(String(stop)) }

        case "Perspective": perspectives.append(value)
        case "TextualContentSize": textSize = value
        case "SummaryText", "ReasonText", "DescriptionText", "ConsequenceText", "RecommendationText", "DurationText":
            actionTexts[textSize, default: [:]][name, default: TrafficText()].add(value, language: language)
        case "PassengerInformationAction":
            let isGeneral = perspectives.contains("general")
            if chosenTexts == nil || (isGeneral && !chosenIsGeneral) {
                chosenTexts = actionTexts
                chosenIsGeneral = isGeneral
            }

        case "PtSituationElement":
            inSituation = false
            finishSituation()
        default:
            break
        }
    }

    private func finishSituation() {
        guard !number.isEmpty, progress != "closed" else { return }
        totalCount += 1
        let texts = chosenTexts ?? [:]
        /// Le texte d'une sorte, dans la première taille qui l'a.
        func pick(_ kind: String, sizes: [String]) -> TrafficText {
            for size in sizes {
                if let text = texts[size]?[kind], !text.isEmpty { return text }
            }
            return TrafficText()
        }
        let long = ["L", "M", "S", ""]
        var summary = pick("SummaryText", sizes: ["M", "S", "L", ""])
        if summary.isEmpty { summary = topSummary }
        var details = pick("DescriptionText", sizes: long)
        if details.isEmpty { details = topDescription }
        let situation = TrafficSituation(
            id: number, source: .siri, version: version, updated: versionedAt ?? created, isPlanned: planned,
            validity: validity, cause: cause, severity: SIRISX.severity(severity ?? consequenceSeverity),
            operators: operators, lines: lines, stops: stops,
            journeyCount: journeyCount, journeyStops: journeyStops,
            summary: summary, details: details,
            reason: pick("ReasonText", sizes: long), duration: pick("DurationText", sizes: long),
            consequence: pick("ConsequenceText", sizes: long), advice: pick("RecommendationText", sizes: long),
            link: link)
        if keep(situation) { situations.append(situation) }
    }

    /// Le nom sans préfixe ; le `PtSituation` d'OJP se lit comme le `PtSituationElement` de SIRI.
    private static func localName(_ name: String) -> String {
        guard let colon = name.lastIndex(of: ":") else { return name == "PtSituation" ? "PtSituationElement" : name }
        return String(name[name.index(after: colon)...])
    }
}
