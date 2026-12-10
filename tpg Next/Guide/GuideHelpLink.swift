//
//  GuideHelpLink.swift
//  tpg Next
//
//  « En savoir plus » : la rubrique du guide qui explique l'écran où l'on se trouve, là où la
//  question se pose. Dans une feuille, sa pile doit connaître les routes (`appRouteDestinations()`).
//

import SwiftUI

struct GuideHelpLink: View {
    /// L'identifiant d'une rubrique de `UserGuide`.
    let topic: String

    var body: some View {
        NavigationLink(value: AppRoute.userGuideTopic(id: topic)) {
            Label("En savoir plus", systemImage: "questionmark.circle")
                .font(.subheadline.weight(.medium))
        }
        .buttonStyle(.borderless)
    }
}
