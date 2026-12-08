//
//  AddFavoritesView.swift
//  tpg Next
//
//  Ajouter des arrêts ou des lieux favoris d'une traite : on cherche, on touche, l'étoile se
//  remplit, et la page reste ouverte pour le suivant. Ouverte depuis l'accueil vide et depuis
//  Paramètres → Arrêts favoris / Lieux favoris. Rien n'ouvre l'arrêt ou le lieu : Explorer
//  est là pour ça.
//

import CoreLocation
import MapKit
import SwiftUI
import tpgNextFunc

/// Ce qu'on ajoute aux favoris.
enum FavoriteKind: String, Identifiable {
    case stops, places

    var id: String { rawValue }
}

extension View {
    /// La page « Ajouter des favoris », en feuille, tant que `kind` n'est pas `nil`.
    func addingFavorites(_ kind: Binding<FavoriteKind?>) -> some View {
        sheet(item: kind) { AddFavoritesView(kind: $0) }
    }
}

extension FavoritePlacesModel {
    /// Le lieu favori d'une suggestion de Plans, reconnu à son nom et son adresse : ses
    /// coordonnées ne sont connues qu'une fois la suggestion ouverte.
    func place(for completion: MKLocalSearchCompletion) -> FavoritePlace? {
        places.first { $0.placeName == completion.title && ($0.address ?? "") == completion.subtitle }
    }
}

struct AddFavoritesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(StopStore.self) private var stopStore
    @Environment(FavoritesViewModel.self) private var favorites
    @Environment(FavoritePlacesModel.self) private var favoritePlaces
    @Environment(RecentSearch.self) private var recentSearch
    let kind: FavoriteKind

    @State private var query = ""
    @State private var searchActive = false
    @State private var stopResults: [Stop] = []
    @State private var locationSearch = LocationSearchViewModel()
    @State private var locationManager = LocationManager()
    @State private var nearbyStops: [Stop] = []
    @State private var userLocation: CLLocation?
    /// Chaque ajout ou retrait : un petit retour haptique.
    @State private var changes = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    switch kind {
                    case .stops: stops
                    case .places: places
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
            .readableScrollContent()
            .scrollDismissesKeyboard(.interactively)
            .searchable(text: $query, isPresented: $searchActive,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: kind == .stops ? Text("Rechercher un arrêt") : Text("Rechercher un lieu"))
            .searchingStops(kind == .stops ? query : "", results: $stopResults)
            .onChange(of: query) {
                if kind == .places { locationSearch.searchQuery = query }
            }
            .navigationTitle(kind == .stops ? "Ajouter des arrêts" : "Ajouter des lieux")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
            .sensoryFeedback(.selection, trigger: changes)
            // Les arrêts proches, une fois la base chargée (l'app peut s'ouvrir sur cette page).
            .task(id: stopStore.isLoaded) {
                if kind == .stops && stopStore.isLoaded { locate() }
            }
            // La page ne sert qu'à chercher : le champ est prêt dès l'ouverture.
            .task {
                try? await Task.sleep(for: .milliseconds(350))
                searchActive = true
            }
        }
    }

    // MARK: Arrêts

    @ViewBuilder private var stops: some View {
        if query.isEmpty {
            hint("Touchez un arrêt pour l'ajouter à vos favoris, et touchez-le à nouveau pour le retirer.")
            if !nearbyStops.isEmpty {
                header("À proximité")
                ForEach(nearbyStops) { stop in
                    stopRow(stop, distance: userLocation.map { distance(from: $0, to: stop) })
                }
            }
            if !recentStops.isEmpty {
                header("Recherches récentes")
                ForEach(recentStops) { stopRow($0) }
            }
        } else if stopResults.isEmpty {
            noResult
        } else {
            ForEach(stopResults) { stopRow($0) }
        }
    }

    private func stopRow(_ stop: Stop, distance: String? = nil) -> some View {
        let isFavorite = favorites.isFavorite(stop)
        return Button {
            toggle(stop)
        } label: {
            BasicLocationView(name: stop.name, subtitle: distance, transportType: stop.meansOfTransport,
                              isFavorite: isFavorite, showFavorite: true,
                              favoriteAction: { toggle(stop) })
        }
        .foregroundStyle(.primary)
        .padding(5)
        .padding(.horizontal)
        .accessibilityAddTraits(isFavorite ? .isSelected : [])
        .accessibilityHint(isFavorite ? "Retire des favoris" : "Ajoute aux favoris")
    }

    /// Les arrêts des recherches récentes, une fois chacun.
    private var recentStops: [Stop] {
        var seen = Set<String>()
        return Array(recentSearch.searchItems.compactMap(\.stop).filter { seen.insert($0.sloid).inserted }.prefix(5))
    }

    private func toggle(_ stop: Stop) {
        withAnimation {
            if favorites.isFavorite(stop) {
                favorites.removeFavoriteStop(stop)
            } else {
                favorites.addFavorite(stop)
            }
        }
        changes += 1
    }

    private func locate() {
        locationManager.requestLocation { location in
            guard let location = location ?? locationManager.userLocation else { return }
            locationManager.locationUpdateHandler = nil
            stopStore.location = location
            let candidates = stopsInBoundingBox(from: location, radius: 1000, stops: stopStore.activeStops)
            calculateClosestBusStops(from: location, stops: candidates, nb: 5) { _, stops in
                DispatchQueue.main.async {
                    userLocation = location
                    nearbyStops = stops
                }
            }
        }
    }

    private func distance(from location: CLLocation, to stop: Stop) -> String {
        let meters = CLLocation(latitude: stop.wgs84Coordinates.lat, longitude: stop.wgs84Coordinates.lon).distance(from: location)
        return Measurement(value: meters, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road))
    }

    // MARK: Lieux

    @ViewBuilder private var places: some View {
        let results = Array(locationSearch.searchResults.prefix(8))
        if query.isEmpty {
            hint("Une adresse, un commerce, un lieu de Plans : touchez-le pour l'ajouter à vos favoris, et touchez-le à nouveau pour le retirer.")
        } else if results.isEmpty {
            noResult
        } else {
            ForEach(results, id: \.self) { completion in
                placeRow(completion)
            }
        }
    }

    private func placeRow(_ completion: MKLocalSearchCompletion) -> some View {
        let isFavorite = favoritePlaces.place(for: completion) != nil
        return Button {
            toggle(completion)
        } label: {
            BasicLocationView(name: completion.title, subtitle: completion.subtitle, isGeoPosition: true,
                              isFavorite: isFavorite, showFavorite: true,
                              favoriteAction: { toggle(completion) })
        }
        .foregroundStyle(.primary)
        .padding(5)
        .padding(.horizontal)
        .accessibilityAddTraits(isFavorite ? .isSelected : [])
        .accessibilityHint(isFavorite ? "Retire des favoris" : "Ajoute aux favoris")
    }

    private func toggle(_ completion: MKLocalSearchCompletion) {
        changes += 1
        if let existing = favoritePlaces.place(for: completion) {
            withAnimation { favoritePlaces.remove(existing) }
            return
        }
        locationSearch.getCoordinate(for: completion) { coordinate in
            guard let coordinate else { return }
            DispatchQueue.main.async {
                withAnimation {
                    favoritePlaces.add(name: completion.title, address: completion.subtitle, coordinate: coordinate)
                }
            }
        }
    }

    // MARK: Éléments

    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 21)
            .padding(.vertical, 8)
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.title3.bold())
            .padding(.horizontal)
            .padding(.top, 14)
            .padding(.bottom, 2)
    }

    private var noResult: some View {
        Text("Aucun résultat pour « \(query) »")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
    }
}

#Preview("Arrêts") {
    AddFavoritesView(kind: .stops)
        .previewEnvironment()
}
