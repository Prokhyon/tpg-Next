//
//  NearbyOperators.swift
//  tpg Next
//
//  Qui dessert les environs, d'après les départs proches que l'accueil charge déjà : sans
//  requête de plus. Explorer s'en sert pour proposer d'ajouter les lignes d'un transporteur
//  qu'on n'a pas choisi (à Lausanne, les tl pour un Genevois).
//

import Foundation
import Observation
import tpgNextFunc

@Observable
final class NearbyOperators {
    static let shared = NearbyOperators()

    /// Par arrêt (sloid) : l'exploitant de chacun de ses derniers départs, CFF exceptés.
    private(set) var refsByStop: [String: [String]] = [:]

    /// Les CFF passent partout : ils ne disent rien de la région. Les autres trains (LEB, BLS,
    /// MBC…), si : ce sont souvent les lignes du coin.
    static let ignoredRefs: Set<String> = ["ojp:11"]

    /// Les derniers départs d'un arrêt proche. L'accueil ne charge que l'arrêt affiché (et ceux
    /// qu'on fait défiler) : c'est souvent un seul arrêt, le plus proche.
    func record(sloid: String, events: [StopEvent]) {
        let refs = events.compactMap(\.operatorRef).filter { !Self.ignoredRefs.contains($0) }
        guard !refs.isEmpty, refsByStop[sloid] != refs else { return }
        refsByStop[sloid] = refs
    }

    /// Le transporteur à proposer autour de ces arrêts : celui de la majorité des départs relevés
    /// (deux au moins), s'il n'est ni déjà choisi ni écarté, et qu'il a des lignes à montrer.
    func suggestion(near sloids: [String], chosen: Set<String>, declined: Set<String>) -> TransitOperator? {
        let refs = sloids.flatMap { refsByStop[$0] ?? [] }
        guard refs.count >= 2 else { return nil }
        let counts = Dictionary(refs.map { ($0, 1) }, uniquingKeysWith: +)
        guard let top = counts.max(by: { $0.value < $1.value }), top.value * 2 > refs.count,
              let transitOperator = LineDirectory.operator(ojpRef: top.key),
              !chosen.contains(transitOperator.id), !declined.contains(transitOperator.id),
              LineDirectory.lineCount(of: transitOperator.id) > 0
        else { return nil }
        return transitOperator
    }
}
