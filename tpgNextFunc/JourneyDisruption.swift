//
//  JourneyDisruption.swift
//  tpgNextFunc
//
//  Une course visiblement perturbée, d'après ce qu'OJP en dit sans texte de perturbation : les
//  tpg n'en publient pas (SIRI-SX), mais leurs retards, courses supprimées et arrêts sautés
//  (déviations) sont bien là. La page d'une ligne tpg propose alors leur info trafic.
//

import Foundation

public enum JourneyDisruption {
    /// Le retard à partir duquel la course est jugée perturbée. Beaucoup de lignes tpg passent
    /// toutes les 6 à 10 minutes : à 5', on a souvent déjà manqué la suivante.
    public static let delayThreshold: TimeInterval = 5 * 60

    /// Le retard au prochain arrêt desservi, pas encore passé ; `nil` sans temps réel ou une
    /// fois la course terminée.
    public static func currentDelay(of events: [LineEvent], now: Date) -> TimeInterval? {
        for event in events where event.isCancelled != true && !event.previousCall {
            guard let timetabled = OJPDate.date(from: event.timetabledTime) else { continue }
            let estimated = event.estimatedTime.isEmpty ? nil : OJPDate.date(from: event.estimatedTime)
            // Passé : l'arrêt suivant dira mieux où en est le véhicule.
            if (estimated ?? timetabled) < now { continue }
            return estimated.map { $0.timeIntervalSince(timetabled).rounded() }
        }
        return nil
    }

    /// La course est supprimée, déviée (arrêts sautés, attribut d'incident) ou en retard d'au
    /// moins `delayThreshold` au prochain arrêt.
    public static func isDisrupted(departure: StopEvent, events: [LineEvent], now: Date) -> Bool {
        if departure.cancelled || departure.routeChanged { return true }
        if events.contains(where: { $0.isCancelled == true }) { return true }
        return (currentDelay(of: events, now: now) ?? 0) >= delayThreshold
    }
}
