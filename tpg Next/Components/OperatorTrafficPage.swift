//
//  OperatorTrafficPage.swift
//  tpg Next
//
//  Les tpg ne publient pas leurs perturbations dans les données ouvertes suisses (SIRI-SX, que
//  lit OJP) : l'app ouvre leur page d'info trafic dans Safari, sans rien en extraire. Le contenu
//  reste le leur, et Safari s'en charge comme pour n'importe quel lien. Les autres transporteurs
//  ont déjà leurs perturbations sur les itinéraires, les lignes et les arrêts (OJPSituations).
//

import SafariServices
import SwiftUI
import tpgNextFunc

/// La page d'info trafic d'un transporteur absent des flux nationaux.
struct OperatorTrafficPage: Identifiable, Hashable {
    let name: String
    let url: URL

    var id: URL { url }

    /// La page faite par les tpg pour les apps.
    static let tpg = OperatorTrafficPage(
        name: "tpg", url: URL(string: "https://www.tpg.ch/fr/info-trafic-app")!)

    /// La page du transporteur d'une ligne, d'après le nom qu'OJP donne à l'exploitant.
    static func page(forOperatorName name: String) -> OperatorTrafficPage? {
        name == "Transports Publics Genevois" ? .tpg : nil
    }

    /// La page à proposer parmi les transporteurs choisis pour les lignes.
    static func page(forOperatorIDs ids: [String]) -> OperatorTrafficPage? {
        ids.contains(LineDirectory.tpgID) ? .tpg : nil
    }

    /// La page à proposer d'après le réglage des transporteurs (`SettingKey.lineOperators`).
    static func page(forStoredOperators stored: String) -> OperatorTrafficPage? {
        page(forOperatorIDs: LineOperatorChoice.operators(from: stored).map(\.id))
    }
}

/// Safari dans l'app.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = UIColor(Color.accentColor)
        controller.dismissButtonStyle = .close
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

extension EnvironmentValues {
    /// La page d'info trafic du transporteur de la course affichée : les perturbations OJP
    /// (capsule à côté de la leur une fois dépliée, rangée au bas des fiches) la proposent.
    @Entry var operatorTrafficPage: OperatorTrafficPage?
}

/// « Info trafic tpg ↗ » en rangée, au bas des fiches des perturbations.
struct OperatorTrafficRow: View {
    let page: OperatorTrafficPage
    @State private var presented: OperatorTrafficPage?

    var body: some View {
        Button {
            presented = page
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.bubble")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Info trafic \(page.name)")
                        .font(.callout.weight(.medium))
                    Text("La page du transporteur")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Ouvre la page du transporteur")
        .sheet(item: $presented) { SafariView(url: $0.url).ignoresSafeArea() }
    }
}

/// Une capsule « Info trafic tpg », du style de celle des perturbations, sur la page d'une ligne
/// tpg dont la course est perturbée (`JourneyDisruption`) et qui n'a pas d'autre perturbation.
struct OperatorTrafficButton: View {
    let page: OperatorTrafficPage
    /// Par-dessus la liste des arrêts : plus opaque, avec une ombre.
    var floating = false
    @State private var presented: OperatorTrafficPage?

    var body: some View {
        Button {
            presented = page
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.bubble")
                    .foregroundStyle(Color.accentColor)
                Text("Info trafic \(page.name)")
                Image(systemName: "arrow.up.right")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)
            }
            .font(.footnote.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                Capsule()
                    .fill(floating ? .thickMaterial : .regularMaterial)
                    .shadow(color: floating ? Color.customShadows : .clear, radius: 6, y: 2)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Ouvre la page du transporteur")
        .sheet(item: $presented) { SafariView(url: $0.url).ignoresSafeArea() }
    }
}
