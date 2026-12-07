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

/// Une capsule « Info trafic tpg », du style de celle des perturbations, sur la page d'une ligne
/// tpg : OJP n'y montrera jamais rien.
struct OperatorTrafficButton: View {
    let page: OperatorTrafficPage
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
            .background(.regularMaterial, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Ouvre la page du transporteur")
        .sheet(item: $presented) { SafariView(url: $0.url).ignoresSafeArea() }
    }
}
