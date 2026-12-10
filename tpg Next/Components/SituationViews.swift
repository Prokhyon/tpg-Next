//
//  SituationViews.swift
//  tpg Next
//
//  Les perturbations reçues avec les départs et les itinéraires (`OJPSituations`) : une rangée
//  par perturbation, une carte qui les regroupe, et la fiche complète. Les textes viennent de
//  SIRI-SX, dans la langue de l'app (`OJPLanguage`).
//

import SwiftUI
import tpgNextFunc

/// Une perturbation : son icône, son résumé, sa période.
struct SituationRow: View {
    let situation: TrafficSituation
    let now: Date

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: situation.symbol)
                .font(.title3)
                .foregroundStyle(situation.tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                // Certains transporteurs écrivent tout dans le résumé (Riponne : dix lignes) :
                // le texte entier est dans la fiche.
                Text(verbatim: situation.summary.text() ?? String(localized: "Perturbation"))
                    .font(.callout.weight(.medium))
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                Text(verbatim: situation.periodText(now: now))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.tertiary)
                .padding(.top, 4)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Les perturbations en carte, chacune ouvrant sa fiche. Rien si la liste est vide.
struct SituationsCard: View {
    @Environment(\.displayTime) private var now
    let situations: [TrafficSituation]
    var title: LocalizedStringKey? = "Perturbations"
    /// Au-delà, « n autres » ouvre la liste complète.
    var limit = 3
    @State private var selected: TrafficSituation?
    @State private var showsAll = false

    var body: some View {
        if !situations.isEmpty {
            CardSection(title) {
                let shown = showsAll ? situations : Array(situations.prefix(limit))
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, situation in
                    if index > 0 {
                        CardDivider()
                    }
                    Button { selected = situation } label: {
                        SituationRow(situation: situation, now: now)
                    }
                    .buttonStyle(.plain)
                }
                if situations.count > shown.count {
                    CardDivider()
                    Button { showsAll = true } label: {
                        Text("\(situations.count - shown.count) autres perturbations")
                            .font(.callout.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                            .padding(.leading, 38)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                }
            }
            .sheet(item: $selected) { situation in
                SituationSheet(situation: situation)
            }
        }
    }
}

/// Une perturbation en entier : ses textes et ses périodes.
struct SituationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.operatorTrafficPage) private var trafficPage
    let situation: TrafficSituation

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: situation.symbol)
                            .font(.title2)
                            .foregroundStyle(situation.tint)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verbatim: situation.summary.text() ?? String(localized: "Perturbation"))
                                .font(.title3.bold())
                            Text(verbatim: situation.periodText(now: Date()))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)

                    let texts = self.texts
                    if !texts.isEmpty {
                        CardSection {
                            ForEach(Array(texts.enumerated()), id: \.offset) { index, text in
                                if index > 0 {
                                    CardDivider(inset: 0)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(text.title)
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    Text(verbatim: text.body)
                                        .font(.subheadline)
                                        .textSelection(.enabled)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 10)
                            }
                        }
                    }

                    // Plusieurs périodes (travaux de nuit, par exemple) : toutes, dans l'ordre.
                    if situation.validity.count > 1 {
                        CardSection("Périodes") {
                            ForEach(Array(situation.validity.enumerated()), id: \.offset) { index, period in
                                if index > 0 {
                                    CardDivider(inset: 0)
                                }
                                Text(verbatim: Self.periodText(period))
                                    .font(.subheadline.monospacedDigit())
                                    .padding(.vertical, 8)
                            }
                        }
                    }

                    if let link = situation.link {
                        Link(destination: link) {
                            Label(link.host() ?? link.absoluteString, systemImage: "safari")
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity)
                        }
                        .secondaryButtonStyle()
                    }

                    // Sur une ligne tpg : leur page, qui en dit souvent plus.
                    if let trafficPage {
                        CardSection { OperatorTrafficRow(page: trafficPage) }
                    }

                    Text("Source : opentransportdata.swiss")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                    GuideHelpLink(topic: "disruptions")
                        .padding(.horizontal, 8)
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .readableScrollContent()
            .appRouteDestinations()
            .navigationTitle(situation.isIncident ? "Incident" : "Perturbation annoncée")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }

    /// Les textes dans l'ordre où on les lit.
    private var texts: [(title: LocalizedStringKey, body: String)] {
        let candidates: [(LocalizedStringKey, TrafficText)] = [
            ("Détail", situation.details), ("Cause", situation.reason), ("Conséquences", situation.consequence),
            ("Conseil", situation.advice), ("Durée", situation.duration),
        ]
        return candidates.compactMap { title, text in text.text().map { (title, $0) } }
    }

    static func periodText(_ period: DateInterval) -> String {
        let style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()
        let end = period.end == .distantFuture ? String(localized: "sans fin annoncée") : period.end.formatted(style)
        return "\(period.start.formatted(style)) → \(end)"
    }
}

/// Le repère d'un départ touché par une perturbation connue, sans autre marque d'incident.
struct SituationMark: View {
    let ids: [String]?

    var body: some View {
        if let situation = OJPSituations.shared.situations(for: ids).first {
            Image(systemName: situation.markSymbol)
                .font(.caption)
                .foregroundStyle(situation.tint)
                .accessibilityLabel(situation.isIncident ? "Incident sur la ligne" : "Perturbation annoncée")
        }
    }
}

extension TrafficSituation {
    /// Survenue plutôt qu'annoncée (travaux) : SIRI le dit par `Planned`.
    var isIncident: Bool { isPlanned != true }

    /// Le repère d'un départ, et de sa bulle sur la page de la ligne : le triangle pour un
    /// incident, le cercle d'information pour une perturbation annoncée. La cause (`symbol`)
    /// est sur la fiche.
    var markSymbol: String {
        isIncident ? "exclamationmark.triangle.fill" : "info.circle.fill"
    }

    var tint: Color {
        if severity == .severe { return .red }
        return isIncident || isActive(at: Date()) ? .orange : .secondary
    }

    var symbol: String {
        switch cause?.lowercased() {
        case "constructionwork", "maintenancework": "hammer.fill"
        case "accident": "car.side.rear.and.collision.and.car.side.front"
        case "poorweather", "snowfall", "heavysnowfall", "flooding": "cloud.snow.fill"
        case "specialevent", "demonstration", "procession": "person.3.fill"
        case "strike": "person.2.slash.fill"
        default: "exclamationmark.triangle.fill"
        }
    }

    /// « Jusqu'au 30 nov. à 04:00 », « Dès le 27 nov. à 20:30 · 6 périodes ».
    func periodText(now: Date) -> String {
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).hour().minute()
        var text: String
        if validity.isEmpty {
            text = String(localized: "En cours, sans fin annoncée")
        } else if let current = validity.first(where: { $0.contains(now) }) {
            text = current.end == .distantFuture
                ? String(localized: "En cours, sans fin annoncée")
                : String(localized: "Jusqu'au \(current.end.formatted(style))")
        } else if let next = nextStart(after: now) {
            text = String(localized: "Dès le \(next.formatted(style))")
        } else {
            text = String(localized: "Terminée")
        }
        if validity.count > 1 {
            text += " · " + String(localized: "\(validity.count) périodes")
        }
        return text
    }
}

/// La perturbation la plus importante d'un trajet suivi (régulier ou enregistré), en une ligne
/// qui ouvre sa fiche, avec « n autres » s'il y en a plus. Sous la carte, avec les actions :
/// un bouton dans celui qui ouvre l'itinéraire ne répondrait pas toujours.
struct TripSituationsButton: View {
    let situations: [TrafficSituation]
    @State private var showsSheet = false

    var body: some View {
        if let first = situations.first {
            Button { showsSheet = true } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: first.summary.text() ?? String(localized: "Perturbation"))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if situations.count > 1 {
                            Text("\(situations.count - 1) autres perturbations")
                                .foregroundStyle(.secondary)
                        }
                    }
                } icon: {
                    Image(systemName: first.symbol)
                }
                .font(.footnote)
                .foregroundStyle(first.tint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Affiche le détail")
            .sheet(isPresented: $showsSheet) {
                if situations.count == 1 {
                    SituationSheet(situation: first)
                } else {
                    SituationsListSheet(situations: situations)
                }
            }
        }
    }
}

/// Toutes les perturbations d'un trajet, chacune ouvrant sa fiche.
struct SituationsListSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.operatorTrafficPage) private var trafficPage
    let situations: [TrafficSituation]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    SituationsCard(situations: situations, title: nil, limit: situations.count)
                    if let trafficPage {
                        CardSection { OperatorTrafficRow(page: trafficPage) }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
            .readableScrollContent()
            .navigationTitle("Perturbations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }
}

extension RegularTripsModel.LiveState {
    /// Les perturbations du trajet tel qu'OJP vient de le donner. Rien sans réponse du jour :
    /// l'itinéraire prévu garde les numéros de son enregistrement, qui ne disent plus rien.
    var situations: [TrafficSituation] {
        guard case .found(let match, _) = self else { return [] }
        return OJPSituations.shared.situations(for: match.trip.legs.map(\.situationIDs))
    }
}

extension TrafficSituation {
    /// Ne vise qu'un arrêt (accès à une gare, quai fermé), sans ligne ni course : sa place est
    /// sur la page de l'arrêt et sur sa rangée dans une course, pas en tête de la ligne. Deux
    /// arrêts ou plus, c'est un tronçon (« restreint entre Bern et Olten ») : SIRI ne le décrit
    /// que par ses extrémités, mais il touche les lignes qui y passent.
    var concernsStopsOnly: Bool { stops.count == 1 && lines.isEmpty && journeyCount == 0 }

    /// Vise cet arrêt.
    func concerns(stop sloid: String) -> Bool {
        let wanted = sloidHarmonizer(code: sloid)
        return stops.contains { $0.sloid == wanted }
    }

    /// Mérite une bannière : grave, ou un incident en cours. Le reste (travaux annoncés,
    /// information) tient dans un bouton qui s'étend.
    func isProminent(at date: Date) -> Bool {
        severity == .severe || (isIncident && isActive(at: date))
    }
}

/// Les perturbations d'une course, en tête de sa page : une bannière pour un incident en cours
/// ou une perturbation grave, sinon un petit bouton qui s'étend sur place. Rien sans perturbation.
struct LineSituationsBanner: View {
    @Environment(\.displayTime) private var now
    @Environment(\.operatorTrafficPage) private var trafficPage
    let situations: [TrafficSituation]
    @State private var expanded = false
    @State private var selected: TrafficSituation?
    @State private var showsAll = false
    /// La hauteur de la capsule : le détail déplié se pose dessous, par-dessus la page.
    @State private var capsuleHeight: CGFloat = 0

    var body: some View {
        if let first = situations.first {
            Group {
                if first.isProminent(at: now) {
                    banner(first)
                } else {
                    compact(first)
                }
            }
            .sheet(item: $selected) { SituationSheet(situation: $0) }
            .sheet(isPresented: $showsAll) { SituationsListSheet(situations: situations) }
        }
    }

    /// Un incident : le résumé sur deux lignes, sur un fond teinté. Le toucher ouvre la fiche
    /// (la liste, s'il y en a plusieurs).
    private func banner(_ first: TrafficSituation) -> some View {
        Button {
            if situations.count == 1 { selected = first } else { showsAll = true }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: first.markSymbol)
                    .font(.title3)
                    .foregroundStyle(first.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: first.summary.text() ?? String(localized: "Perturbation"))
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if situations.count > 1 {
                        Text("\(situations.count - 1) autres perturbations")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(first.tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Affiche le détail")
    }

    /// Travaux annoncés, information : une capsule « Perturbation annoncée » ; ouverte, les
    /// résumés, chacun vers sa fiche, puis l'info trafic du transporteur (tpg). Le tout passe
    /// par-dessus la page, en fondu : la liste des arrêts dessous ne bouge pas.
    private func compact(_ first: TrafficSituation) -> some View {
        capsule(first)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { capsuleHeight = $0 }
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                if expanded {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(situations.enumerated()), id: \.element.id) { index, situation in
                                if index > 0 {
                                    CardDivider()
                                }
                                Button { selected = situation } label: {
                                    SituationRow(situation: situation, now: now)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .background {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(.thickMaterial)
                                .shadow(color: Color.customShadows, radius: 6, y: 2)
                        }
                        if let trafficPage {
                            OperatorTrafficButton(page: trafficPage)
                        }
                    }
                    // Sa hauteur à lui, pas celle de la capsule ; 8 points sous elle.
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, capsuleHeight + 8)
                    .transition(.opacity)
                }
            }
    }

    /// « Perturbation annoncée ⌄ ».
    private func capsule(_ first: TrafficSituation) -> some View {
        Button {
            withAnimation(.snappy) { expanded.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: first.markSymbol)
                    .foregroundStyle(first.tint)
                if situations.count > 1 {
                    Text("\(situations.count) perturbations")
                } else {
                    Text(first.isIncident ? "Perturbation" : "Perturbation annoncée")
                }
                Image(systemName: "chevron.down")
                    .font(.caption2.bold())
                    .rotationEffect(.degrees(expanded ? 180 : 0))
                    .foregroundStyle(.secondary)
            }
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.regularMaterial, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint(expanded ? "Masquer le détail" : "Affiche le détail")
    }
}
