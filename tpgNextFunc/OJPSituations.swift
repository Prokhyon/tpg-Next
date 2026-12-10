//
//  OJPSituations.swift
//  tpgNextFunc
//
//  Les perturbations reçues avec les départs et les itinéraires. OJP les donne à part, dans le
//  contexte de la réponse (`Situations/PtSituation`), et chaque départ ou étape touché y renvoie
//  par numéro (`SituationFullRef`) : les départs et les étapes gardent les numéros
//  (`situationIDs`), les perturbations restent ici. Un départ enregistré garde ses numéros sans
//  les textes : il n'affiche rien tant qu'une réponse fraîche ne les a pas apportés.
//
//  Seulement ce que SIRI-SX publie : ni les tpg, ni VBZ, ni VBG (voir Notes-InfoTrafic.md).
//

import Foundation

public final class OJPSituations: @unchecked Sendable {
    public static let shared = OJPSituations()

    private let lock = NSLock()
    private var byID: [String: TrafficSituation] = [:]

    init() {}

    /// Lit les perturbations d'une réponse OJP et les garde, la plus récente version d'abord.
    func record(from data: Data) {
        let situations = SIRISX.situations(inOJP: data)
        guard !situations.isEmpty else { return }
        lock.withLock {
            for situation in situations where situation.version >= (byID[situation.id]?.version ?? 0) {
                byID[situation.id] = situation
            }
            // Les terminées ne servent plus : la liste ne grandit pas au fil des jours. « Terminée »
            // à l'heure de la réponse, pas de l'horloge : une réponse enregistrée (jeux d'essai,
            // mode capture) garde ses perturbations, et l'affichage filtre de toute façon à
            // l'heure voulue.
            let now = Self.responseTime(of: data) ?? Date()
            byID = byID.filter { !$0.value.isOver(at: now) }
        }
    }

    /// L'heure de la réponse OJP (le premier `ResponseTimestamp`), lue sans tout analyser.
    static func responseTime(of data: Data) -> Date? {
        let open = Data("ResponseTimestamp>".utf8)
        guard let start = data.range(of: open)?.upperBound,
              let end = data.range(of: Data("<".utf8), in: start..<min(data.endIndex, start + 64))?.lowerBound
        else { return nil }
        return String(data: data[start..<end], encoding: .utf8).flatMap(SIRISX.date(from:))
    }

    /// Les perturbations connues parmi `ids`, sans les terminées ni les doublons, dans l'ordre
    /// d'affichage (en cours d'abord).
    public func situations(for ids: [String]?, at date: Date = Date()) -> [TrafficSituation] {
        guard let ids, !ids.isEmpty else { return [] }
        let found: [TrafficSituation] = lock.withLock {
            var seen = Set<String>()
            return ids.compactMap { id in seen.insert(id).inserted ? byID[id] : nil }
        }
        return found.sortedForDisplay(at: date)
    }

    /// Toutes celles reçues et pas terminées, dans l'ordre d'affichage.
    public func known(at date: Date = Date()) -> [TrafficSituation] {
        lock.withLock { Array(byID.values) }.sortedForDisplay(at: date)
    }

    /// Les perturbations de plusieurs départs ou étapes, chacune une fois.
    public func situations(for idLists: [[String]?], at date: Date = Date()) -> [TrafficSituation] {
        situations(for: idLists.flatMap { $0 ?? [] }, at: date)
    }
}
