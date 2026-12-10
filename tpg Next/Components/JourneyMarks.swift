//
//  JourneyMarks.swift
//  tpg Next
//
//  Ce qu'un départ signale de sa course : un symbole sur sa rangée (`RouteChangedIcon`), et
//  sur la page de la ligne une bulle qui le nomme et l'explique d'un toucher. Les perturbations
//  publiées ont les leurs (`LineSituationsBanner`).
//

import SwiftUI
import tpgNextFunc

enum JourneyMark: String, Identifiable, CaseIterable {
    /// Aucun arrêt de la course n'est desservi.
    case cancelled
    /// La course roule, mais saute l'arrêt d'où elle a été ouverte.
    case notServing
    /// La course dessert l'arrêt mais en saute d'autres.
    case routeChanged
    /// La course ne circule qu'un seul jour de l'horaire.
    case exceptional

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .cancelled: JourneyMarkSymbol.cancelled
        case .notServing: JourneyMarkSymbol.notServing
        case .routeChanged: JourneyMarkSymbol.routeChanged
        case .exceptional: JourneyMarkSymbol.exceptional
        }
    }

    var tint: Color {
        switch self {
        case .cancelled, .notServing: .red
        case .routeChanged, .exceptional: .orange
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .cancelled: "Course supprimée"
        case .notServing: "Ne passe pas à cet arrêt"
        case .routeChanged: "Parcours modifié"
        case .exceptional: "Horaire exceptionnel"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .cancelled:
            "Aucun arrêt de cette course n'est desservi."
        case .notServing:
            "La course circule, mais saute cet arrêt : les arrêts barrés dans la liste ne sont pas desservis."
        case .routeChanged:
            "La course dessert cet arrêt mais en saute d'autres, barrés dans la liste : déviation, travaux ou incident."
        case .exceptional:
            "Cette course ne circule que ce jour-là : souvent une déviation ou une course ajoutée. Le transporteur n'en précise pas la raison."
        }
    }

    /// Les marques d'une course, dans l'ordre de la rangée du départ : la suppression avant le
    /// parcours modifié, puis l'horaire exceptionnel.
    static func marks(for departure: StopEvent, events: [LineEvent], service: JourneyService?) -> [JourneyMark] {
        var marks: [JourneyMark] = []
        if !events.isEmpty && events.allSatisfy({ $0.isCancelled == true }) {
            marks.append(.cancelled)
        } else if departure.cancelled {
            marks.append(.notServing)
        } else if service?.hasIncident == true || departure.routeChanged {
            marks.append(.routeChanged)
        }
        if departure.exceptional {
            marks.append(.exceptional)
        }
        return marks
    }
}

/// Les marques de la course sous le titre de la ligne, en capsules comme « Perturbation
/// annoncée ». Une capsule touchée déplie son explication par-dessus la page : la liste des
/// arrêts dessous ne bouge pas.
struct JourneyMarksRow: View {
    let marks: [JourneyMark]
    @Binding var expanded: JourneyMark?
    @State private var rowHeight: CGFloat = 0

    var body: some View {
        if !marks.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { capsules }
                VStack(alignment: .leading, spacing: 8) { capsules }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                if let mark = expanded, marks.contains(mark) {
                    explanation(mark)
                }
            }
        }
    }

    @ViewBuilder private var capsules: some View {
        ForEach(marks) { mark in
            Button {
                withAnimation(.snappy) { expanded = expanded == mark ? nil : mark }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: mark.symbol)
                        .foregroundStyle(mark.tint)
                    Text(mark.title)
                    Image(systemName: "chevron.down")
                        .font(.caption2.bold())
                        .rotationEffect(.degrees(expanded == mark ? 180 : 0))
                        .foregroundStyle(.secondary)
                }
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.regularMaterial, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded == mark ? "Masquer le détail" : "Affiche le détail")
        }
    }

    /// Dans le style de sa bulle : même symbole, même police, même matière ; des coins arrondis
    /// plutôt qu'une capsule, le texte tenant sur plusieurs lignes.
    private func explanation(_ mark: JourneyMark) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: mark.symbol)
                .foregroundStyle(mark.tint)
            Text(mark.explanation)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        // Sa hauteur à lui, pas celle de la rangée ; 8 points sous elle.
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, rowHeight + 8)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { expanded = nil } }
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }
}
