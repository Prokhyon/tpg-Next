//
//  TrafficSituation.swift
//  tpgNextFunc
//
//  Une perturbation du réseau (travaux, incident, déviation), telle que SIRI-SX la décrit :
//  dans les réponses OJP (`PtSituation`, voir `OJPSituations`), et plus tard dans le relais
//  de l'info trafic. Le modèle vient de l'essai SIRI-SX / GTFS-RT (Notes-InfoTrafic.md).
//

import Foundation

public struct TrafficSituation: Identifiable, Hashable, Sendable {
    /// Le flux qui a donné la perturbation.
    @frozen public enum Source: String, Hashable, Sendable, CaseIterable {
        case siri, gtfs
    }

    /// La gravité, ramenée aux quatre niveaux de GTFS. SIRI en a davantage (`slight`,
    /// `normal`, `severe`, `verySevere`…), regroupés ici.
    @frozen public enum Severity: Int, Hashable, Sendable, Comparable {
        case unknown, info, warning, severe

        public static func < (lhs: Severity, rhs: Severity) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Le numéro de la perturbation (SIRI `SituationNumber`, GTFS `entity.id`).
    public let id: String
    public var source: Source
    /// SIRI `Version` : à numéro égal, la plus grande l'emporte. 0 si le flux n'en donne pas.
    public var version: Int
    /// La dernière mise à jour connue (SIRI `VersionedAtTime`, sinon `CreationTime`).
    public var updated: Date?
    /// SIRI `Planned` : annoncée à l'avance (travaux) plutôt que survenue (incident).
    public var isPlanned: Bool?
    /// Les périodes où elle vaut. Vide : dès maintenant, sans fin connue.
    public var validity: [DateInterval]
    /// La cause telle que le flux l'écrit (« constructionWork », « ACCIDENT »…).
    public var cause: String?
    public var severity: Severity
    public var operators: [TrafficOperator]
    public var lines: [TrafficLine]
    public var stops: [TrafficStop]
    /// SIRI : les courses touchées (trains supprimés, détournés…), comptées sans être gardées.
    public var journeyCount: Int
    /// Les arrêts desservis par ces courses (sloids), même loin de la perturbation : un IC
    /// pour Genève touché entre Zurich et Winterthour dessert Genève.
    public var journeyStops: Set<String>
    /// Le titre court (SIRI `Summary`, GTFS `header_text`).
    public var summary: TrafficText
    /// Le texte complet (SIRI `Description`, GTFS `description_text`).
    public var details: TrafficText
    /// SIRI : la cause en toutes lettres (« Des travaux en sont la cause. »).
    public var reason: TrafficText
    /// SIRI : les périodes en toutes lettres (« La restriction dure du 13.12.2026… »).
    public var duration: TrafficText
    /// Ce qui change pour le voyageur (SIRI `Consequence`), et ce qu'on lui conseille
    /// (`Recommendation`). GTFS les fond dans `details`.
    public var consequence: TrafficText
    public var advice: TrafficText
    /// Une page du transporteur (SIRI `InfoLink`, GTFS `url`).
    public var link: URL?

    public init(id: String, source: Source, version: Int = 0, updated: Date? = nil, isPlanned: Bool? = nil,
                validity: [DateInterval] = [], cause: String? = nil, severity: Severity = .unknown,
                operators: [TrafficOperator] = [], lines: [TrafficLine] = [], stops: [TrafficStop] = [],
                journeyCount: Int = 0, journeyStops: Set<String> = [],
                summary: TrafficText = TrafficText(), details: TrafficText = TrafficText(),
                reason: TrafficText = TrafficText(), duration: TrafficText = TrafficText(),
                consequence: TrafficText = TrafficText(), advice: TrafficText = TrafficText(), link: URL? = nil) {
        self.id = id
        self.source = source
        self.version = version
        self.updated = updated
        self.isPlanned = isPlanned
        self.validity = validity
        self.cause = cause
        self.severity = severity
        self.operators = operators
        self.lines = lines
        self.stops = stops
        self.journeyCount = journeyCount
        self.journeyStops = journeyStops
        self.summary = summary
        self.details = details
        self.reason = reason
        self.duration = duration
        self.consequence = consequence
        self.advice = advice
        self.link = link
    }

    // MARK: Dans le temps

    /// En cours à `date`.
    public func isActive(at date: Date) -> Bool {
        validity.isEmpty || validity.contains { $0.contains(date) }
    }

    /// Le prochain début après `date`, si elle n'est pas en cours.
    public func nextStart(after date: Date) -> Date? {
        validity.map(\.start).filter { $0 > date }.min()
    }

    /// Terminée : toutes ses périodes sont passées.
    public func isOver(at date: Date) -> Bool {
        !validity.isEmpty && validity.allSatisfy { $0.end <= date }
    }

    // MARK: Ce qu'elle touche

    /// Les transporteurs touchés, nommés directement ou par leurs lignes, sans doublon.
    public var allOperators: [TrafficOperator] {
        var seen = Set<TrafficOperator>()
        return (operators + lines.compactMap(\.operator)).filter { seen.insert($0).inserted }
    }

    /// Les identifiants ATLAS des transporteurs touchés que le registre connaît.
    public var operatorIDs: Set<String> {
        Set(allOperators.compactMap { $0.transitOperator?.id })
    }
}

// MARK: - Transporteurs, lignes, arrêts

/// Un transporteur, sous l'une des deux références suisses.
@frozen public enum TrafficOperator: Hashable, Sendable {
    /// SIRI `OperatorRef` « ch:1:sboid:100602 » : l'identifiant ATLAS (`TransitOperator.id`).
    case sboid(String)
    /// Le numéro d'entreprise (« 881 » pour les tpg) : GTFS `agency_id`, le milieu d'une
    /// `LineRef` SIRI (« 85:881:12 »), et le numéro de `TransitOperator.ojpRef`.
    case organisation(String)

    /// Lit une référence SIRI : sboid complet, ou « 85:881 ».
    public init?(siriRef: String) {
        let parts = siriRef.split(separator: ":").map(String.init)
        if parts.count >= 4, parts[2] == "sboid" {
            self = .sboid(parts[3])
        } else if parts.count >= 2, parts[0] == "85", !parts[1].isEmpty {
            self = .organisation(parts[1])
        } else if parts.count == 1, !parts[0].isEmpty, parts[0].allSatisfy(\.isNumber) {
            self = .organisation(parts[0])
        } else {
            return nil
        }
    }

    /// Le transporteur du registre embarqué, s'il le connaît.
    public var transitOperator: TransitOperator? {
        switch self {
        case .sboid(let id): LineDirectory.operator(id: id)
        case .organisation(let number): LineDirectory.operator(ojpRef: "ojp:\(number)")
        }
    }
}

/// Une ligne touchée.
public struct TrafficLine: Hashable, Sendable {
    public var `operator`: TrafficOperator?
    /// SIRI `LineRef` (« 85:801:1867 ») ou GTFS `route_id` (« 96-186-7-j23-1 ») : deux formats
    /// sans correspondance connue.
    public var ref: String?
    /// Le numéro affiché (SIRI `PublishedLineName`). GTFS ne le donne pas.
    public var name: String?

    public init(operator: TrafficOperator? = nil, ref: String? = nil, name: String? = nil) {
        self.operator = `operator`
        self.ref = ref
        self.name = name
    }

    /// Une ligne SIRI : sans `OperatorRef`, le transporteur se lit dans la `LineRef`.
    public init(siriOperatorRef: String?, lineRef: String?, publishedName: String?) {
        let fromLine = lineRef.flatMap { ref -> TrafficOperator? in
            let parts = ref.split(separator: ":")
            guard parts.count >= 3, parts[0] == "85" else { return nil }
            return .organisation(String(parts[1]))
        }
        self.init(operator: siriOperatorRef.flatMap(TrafficOperator.init(siriRef:)) ?? fromLine,
                  ref: lineRef, name: publishedName)
    }

    /// La ligne du registre : même transporteur, même numéro.
    public var transitLine: TransitLine? {
        guard let name, let id = `operator`?.transitOperator?.id else { return nil }
        return LineDirectory.lines(of: [id]).first { $0.number == name }
    }
}

/// Un arrêt touché.
public struct TrafficStop: Hashable, Sendable {
    /// L'arrêt (« ch:1:sloid:8587057 »), jamais le quai : les quais sont ramenés à leur arrêt.
    public var sloid: String
    public var name: String?

    public init(sloid: String, name: String? = nil) {
        self.sloid = sloidHarmonizer(code: sloid)
        self.name = name
    }
}

// MARK: - Textes

/// Un texte en plusieurs langues.
public struct TrafficText: Hashable, Sendable {
    /// Par code de langue en minuscules (« fr », « de »…). « » : langue non précisée.
    public var translations: [String: String]

    public init(_ translations: [String: String] = [:]) {
        self.translations = translations.filter { !$0.value.isEmpty }
    }

    public var isEmpty: Bool { translations.isEmpty }

    /// La première langue voulue qui existe, puis le français, l'allemand, l'anglais, l'italien,
    /// puis n'importe laquelle.
    public func text(preferring languages: [String] = Locale.preferredLanguages) -> String? {
        let wanted = languages.map { String($0.prefix(2)).lowercased() } + ["fr", "de", "en", "it", ""]
        for language in wanted {
            if let text = translations[language] { return text }
        }
        return translations.sorted { $0.key < $1.key }.first?.value
    }

    /// Ajoute une traduction ; une même langue rencontrée deux fois garde la première.
    public mutating func add(_ text: String, language: String?) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let key = (language ?? "").prefix(2).lowercased()
        if translations[key] == nil { translations[key] = text }
    }
}

// MARK: - Filtre

/// Les perturbations qui intéressent l'utilisateur : celles de ses transporteurs, ou qui
/// touchent un arrêt de sa région.
public struct TrafficFilter: Sendable {
    /// Les transporteurs choisis (`TransitOperator.id`).
    public var operatorIDs: Set<String>
    /// Les arrêts de la région (sloids), calculés une fois : le filtre sert pendant la lecture
    /// du flux, hors du fil principal.
    public var regionStops: Set<String>
    /// Compter aussi les arrêts des courses touchées (`journeyStops`). Sans cela, seuls les
    /// arrêts nommés par la perturbation comptent : un IC pour Genève touché entre Zurich et
    /// Winterthour n'est pas une perturbation genevoise.
    public var includesJourneys: Bool

    public init(operatorIDs: Set<String>, regionStops: Set<String> = [], includesJourneys: Bool = false) {
        self.operatorIDs = operatorIDs
        self.regionStops = regionStops
        self.includesJourneys = includesJourneys
    }

    public func matches(_ situation: TrafficSituation) -> Bool {
        if !situation.operatorIDs.isDisjoint(with: operatorIDs) { return true }
        if situation.stops.contains(where: { regionStops.contains($0.sloid) }) { return true }
        return includesJourneys && !situation.journeyStops.isDisjoint(with: regionStops)
    }

    /// Celles qui intéressent l'utilisateur et ne sont pas terminées : en cours d'abord (les plus
    /// graves en tête, puis les plus récentes), puis à venir, par date de début.
    public func apply(to situations: [TrafficSituation], at date: Date) -> [TrafficSituation] {
        situations.filter(matches).sortedForDisplay(at: date)
    }
}

extension Array where Element == TrafficSituation {
    /// Sans les terminées : en cours d'abord (les plus graves en tête, puis les plus récentes),
    /// puis à venir, par date de début.
    public func sortedForDisplay(at date: Date) -> [TrafficSituation] {
        let kept = filter { !$0.isOver(at: date) }
        let active = kept.filter { $0.isActive(at: date) }.sorted {
            if $0.severity != $1.severity { return $0.severity > $1.severity }
            return ($0.updated ?? .distantPast) > ($1.updated ?? .distantPast)
        }
        let upcoming = kept.filter { !$0.isActive(at: date) }.sorted {
            ($0.nextStart(after: date) ?? .distantFuture) < ($1.nextStart(after: date) ?? .distantFuture)
        }
        return active + upcoming
    }
}

extension TrafficFilter {
    /// Les transporteurs choisis, et les arrêts des cantons donnés (« Genève », « Vaud »), tels
    /// que la base des arrêts les écrit. La base doit être chargée.
    public static func region(operatorIDs: Set<String>, cantons: Set<String>, includesJourneys: Bool = false,
                              stops: StopStore) -> TrafficFilter {
        let regionStops = Set(stops.activeStops.filter { cantons.contains($0.canton) }.map { sloidHarmonizer(code: $0.sloid) })
        return TrafficFilter(operatorIDs: operatorIDs, regionStops: regionStops, includesJourneys: includesJourneys)
    }
}
