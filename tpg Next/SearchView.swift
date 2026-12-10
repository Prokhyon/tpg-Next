//
//  SearchView.swift
//  TPG4
//
//  Created by Loris Thomas on 19.06.2024.
//
//  Un seul champ pour aller quelque part ou trouver quelque chose : les lignes, mes
//  itinéraires, les arrêts et les lieux. Sans texte, les recherches récentes, les arrêts
//  proches et la liste des lignes.
//

import Foundation
import SwiftUI
import MapKit
import tpgNextFunc

struct SearchView: View {
    @Environment(\.displayTime) private var now
    @Environment(StopStore.self) var stopStore
    @Environment(FavoritesViewModel.self) var favoritesViewModel
    @Environment(FavoritePlacesModel.self) private var favoritePlaces
    @Environment(ItineraryViewModel.self) var itinerary
    @Environment(NavigationModel.self) var navigationModel
    @Environment(RecentSearch.self) var recentSearchModel
    @Environment(SavedTripsModel.self) var savedTripsModel
    @Environment(RegularTripsModel.self) var regularTripsModel
    @Environment(\.openRoute) private var openRoute
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(SettingKey.lineOperators) private var lineOperators = LineOperatorChoice.defaultValue
    @AppStorage(SettingKey.declinedOperatorSuggestions) private var declinedOperators = ""
    private var nearbyOperators = NearbyOperators.shared

    @State private var locationManager = LocationManager()
    @State private var locationSearch = LocationSearchViewModel()
    @State private var stopResults: [Stop] = []
    @State private var nearbyStops: [Stop] = []
    @State private var userLocation: CLLocation?
    /// La fiche d'un lieu ou d'un arrêt, avec « Y aller ».
    @State private var place: PlaceSheetItem?
    /// La page d'info trafic d'un transporteur, dans Safari.
    @State private var trafficPage: OperatorTrafficPage?
    private var recentTrips = RecentTrips.shared

    private var query: String { navigationModel.searchQuery }

    var body: some View {
        let searchView = ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if query.isEmpty {
                    emptyState
                } else {
                    results
                }
            }
            .padding(.bottom, 40)
        }
        .readableScrollContent()
        .scrollDismissesKeyboard(.immediately)
        .searchingStops(query, results: $stopResults)
        .onChange(of: query, initial: true) { locationSearch.searchQuery = query }
        .onAppear(perform: locate)
        .sheet(item: $place) { place in
            PlaceSheet(place: place)
        }
        .sheet(item: $trafficPage) { SafariView(url: $0.url).ignoresSafeArea() }

        if #available(iOS 26, *) {
            VStack {
                searchView
            }
            .navigationTitle("Explorer")
                // Le champ en haut, toujours visible, sans clavier à l'arrivée : on voit d'abord la page.
                .searchable(text: Bindable(navigationModel).searchQuery,
                            placement: .navigationBarDrawer(displayMode: .always),
                            prompt: Text("Arrêts, lieux, itinéraires"))
                // Avec le champ toujours visible, iOS 26 ouvre la page titre réduit ; il ne se
                // déplie qu'en tirant vers le bas. On fait ce geste une fois, à l'arrivée.
                .background { LargeTitleExpander() }
        } else {
            // Avant iOS 26 : le flou sous la barre, que le système pose lui-même ensuite.
            searchView
                .navigationTitle("Explorer")
                .overlay(alignment: .top) {
                    BackdropBlurView(radius: 5)
                        .frame(height: 70)
                        .mask {
                            Rectangle()
                                .overlay(alignment: .top) {
                                    ScrollMask(leading: true, vertical: true, gradientLength: 70)
                                }
                        }
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
        }
    }

    // MARK: Sans texte

    /// Le réseau en premier (les lignes, l'info trafic des tpg), puis les recherches récentes
    /// (itinéraires, arrêts, lieux) et les arrêts proches.
    @ViewBuilder private var emptyState: some View {
        network
        let recentItems = recentSearchModel.searchItems
        if !recentTrips.trips.isEmpty || !recentItems.isEmpty {
            sectionTitle("Récents")
            ForEach(recentTrips.trips.prefix(3), id: \.self) { trip in
                row(title: recentTripTitle(trip), subtitle: nil, systemImage: "point.bottomleft.forward.to.point.topright.scurvepath") {
                    itinerary.searchNow(from: trip.origin?.endpoint, to: trip.destination.endpoint, tab: navigationModel)
                }
            }
            ForEach(recentItems, id: \.self) { item in
                if item.isStop, let stop = item.stop {
                    stopRow(stop)
                } else if let coordinates = item.geoCoordinates {
                    let title = item.placeTitle
                    let coordinate = coordinates.toCLLocationCoordinate2D
                    placeRow(title: title.name, subtitle: title.subtitle,
                             isFavorite: favoritePlaces.isFavorite(coordinate),
                             toggleFavorite: {
                                 favoritePlaces.toggle(name: title.name, address: title.subtitle, coordinate: coordinate)
                             }) {
                        place = PlaceSheetItem(name: title.name, subtitle: title.subtitle, coordinate: coordinate)
                    }
                }
            }
        }
        if !nearbyStops.isEmpty {
            sectionTitle("À proximité")
            ForEach(nearbyStops) { stop in
                stopRow(stop, distance: userLocation.map { distance(from: $0, to: stop) })
            }
        }
    }

    /// Toutes les lignes et, si les tpg sont choisis, leur info trafic : deux tuiles côte à côte,
    /// l'une sous l'autre en très grand texte. Sans les tpg, les lignes restent une rangée comme les autres.
    @ViewBuilder private var network: some View {
        let operators = LineOperatorChoice.operators(from: lineOperators)
        let subtitle = operators.map(\.shortName).formatted(.list(type: .and))
        sectionTitle("Réseau")
        if let page = OperatorTrafficPage.page(forOperatorIDs: operators.map(\.id)) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            layout {
                tile(title: Text("Toutes les lignes"), subtitle: subtitle,
                     systemImage: "list.number", accessory: "chevron.right") {
                    openRoute(.lines)
                }
                tile(title: Text("Info trafic \(page.name)"), subtitle: String(localized: "La page du transporteur"),
                     systemImage: "exclamationmark.bubble", accessory: "arrow.up.right") {
                    trafficPage = page
                }
                .accessibilityHint("Ouvre la page du transporteur")
            }
            // Les deux tuiles à la hauteur de la plus haute, alignées sur les bords des rangées.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 21)
            .padding(.vertical, 5)
            Text("Les perturbations des autres transporteurs apparaissent sur les itinéraires, les lignes et les arrêts.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 21)
                .padding(.top, 2)
        } else {
            row(title: Text("Toutes les lignes").bold(), subtitle: subtitle, systemImage: "list.number") {
                openRoute(.lines)
            }
        }
        if let suggested = nearbyOperators.suggestion(near: nearbyStops.map(\.sloid),
                                                      chosen: Set(operators.map(\.id)),
                                                      declined: Set(declinedOperators.split(separator: ",").map(String.init))) {
            operatorSuggestion(suggested)
        }
    }

    /// Les arrêts proches sont desservis surtout par un transporteur qu'on n'a pas choisi :
    /// ajouter ses lignes d'un toucher, ou l'écarter pour de bon.
    private func operatorSuggestion(_ suggested: TransitOperator) -> some View {
        // « Lausanne, Flon » : la localité avant la virgule, du plus proche arrêt qui en a une
        // (« Lausanne-Flon », une gare, n'en a pas).
        let city = nearbyStops.lazy.compactMap { stop -> String? in
            let parts = stop.name.split(separator: ",", maxSplits: 1)
            return parts.count == 2 ? String(parts[0]) : nil
        }.first
        return HStack(spacing: 12) {
            Button {
                withAnimation(.snappy) {
                    lineOperators = LineOperatorChoice.adding(suggested, to: lineOperators)
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ajouter les lignes \(suggested.shortName)")
                            .font(.callout.bold())
                        Group {
                            if let city {
                                Text("Vous êtes à \(city) : elles rejoindront vos lignes.")
                            } else {
                                Text("Elles desservent les arrêts autour de vous.")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .foregroundStyle(.primary)
            Button {
                withAnimation(.snappy) {
                    declinedOperators = (declinedOperators.split(separator: ",").map(String.init) + [suggested.id])
                        .joined(separator: ",")
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.bold())
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Ne plus proposer")
        }
        .padding(.horizontal, 20)
        .basicElementBackground(minHeight: 45)
        .padding(5)
        .padding(.horizontal)
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }

    /// Une tuile du réseau, en carte comme les paramètres et le guide (`BasicCard`) : l'icône et
    /// la flèche en haut, le titre et le détail dessous.
    private func tile(title: Text, subtitle: String, systemImage: String, accessory: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: systemImage)
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                    Spacer(minLength: 0)
                    Image(systemName: accessory)
                        .font(.footnote.bold())
                        .foregroundStyle(.tertiary)
                }
                // Même hauteur quelle que soit l'icône : les titres s'alignent d'une tuile à l'autre.
                .frame(height: 28)
                title
                    .font(.callout.bold())
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(BasicCard(cornerRadius: 26))
            .contentShape(RoundedRectangle(cornerRadius: 26))
        }
        .foregroundStyle(.primary)
    }

    /// « Genève **Rive** → Genève **gare Cornavin** », « Ma position → Jet d'eau ».
    private func recentTripTitle(_ trip: RecentTrips.RecentTrip) -> Text {
        Text(route: trip.origin?.name ?? String(localized: "Ma position"), to: trip.destination.name)
    }

    // MARK: Résultats

    @ViewBuilder private var results: some View {
        // Seulement les transporteurs choisis : « 1 » ne donne pas les 1 de toute la Suisse.
        let lines = LineDirectory.search(query, in: LineOperatorChoice.lines(from: lineOperators))
        let myTrips = matchingTrips
        let places = Array(locationSearch.searchResults.prefix(5))
        if lines.isEmpty && myTrips.isEmpty && stopResults.isEmpty && places.isEmpty {
            Text("Aucun résultat pour « \(query) »")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
        }
        if !lines.isEmpty {
            sectionTitle("Lignes")
            ForEach(lines) { line in
                lineRow(line)
            }
        }
        if !myTrips.isEmpty {
            sectionTitle("Mes itinéraires")
            ForEach(myTrips) { myTrip in
                myTripRow(myTrip)
            }
        }
        if !stopResults.isEmpty {
            sectionTitle("Arrêts")
            ForEach(stopResults) { stop in
                stopRow(stop)
            }
        }
        if !places.isEmpty {
            sectionTitle("Lieux")
            ForEach(places, id: \.self) { completion in
                placeRow(title: completion.title, subtitle: completion.subtitle,
                         isFavorite: favoritePlace(for: completion) != nil,
                         toggleFavorite: { toggleFavorite(completion) }) {
                    open(completion)
                }
            }
        }
    }

    /// Les trajets réguliers et les prochains itinéraires enregistrés, par nom ou par arrêt.
    private var matchingTrips: [MyTrip] {
        let wanted = query.normalized().lowercased()
        guard !wanted.isEmpty else { return [] }
        func matches(_ texts: String...) -> Bool {
            texts.contains { $0.normalized().lowercased().contains(wanted) }
        }
        let regular = regularTripsModel.regularTrips
            .filter { matches($0.name, $0.origin.name, $0.destination.name) }
            .map(MyTrip.regular)
        let saved = savedTripsModel.savedTrips
            .filter { ($0.endDate ?? .distantPast) > now && matches($0.startName, $0.endName) }
            .sortedByStart()
            .prefix(5)
            .map(MyTrip.saved)
        return regular + saved
    }

    enum MyTrip: Identifiable {
        case regular(RegularTrip)
        case saved(TripEvent)

        var id: String {
            switch self {
            case .regular(let trip): "regular-\(trip.id)"
            case .saved(let trip): "saved-\(trip.id)"
            }
        }
    }

    @ViewBuilder
    private func myTripRow(_ myTrip: MyTrip) -> some View {
        switch myTrip {
        case .regular(let trip):
            let next = regularTripsModel.upcoming(after: now).first { $0.tripID == trip.id }
            row(title: trip.displayTitle, subtitle: regularSubtitle(trip, next: next), systemImage: "repeat") {
                // Le trajet du jour s'il y en a un dans la semaine, sinon la liste des trajets réguliers.
                if let next, let displayed = regularTripsModel.displayedTrip(for: next) {
                    openRoute(.trip(displayed))
                } else {
                    openRoute(.regularTrips)
                }
            }
            .contextMenu {
                Button {
                    itinerary.searchNow(from: trip.origin.endpoint, to: trip.destination.endpoint, tab: navigationModel)
                } label: {
                    Label("Chercher maintenant", systemImage: "arrow.right")
                }
                Button {
                    itinerary.searchNow(from: trip.destination.endpoint, to: trip.origin.endpoint, tab: navigationModel)
                } label: {
                    Label("Retour maintenant", systemImage: "arrow.uturn.left")
                }
            }
        case .saved(let trip):
            row(title: Text(route: trip.startName, to: trip.endName), subtitle: savedSubtitle(trip), image: "scurvepath.stack.fill") {
                openRoute(.trip(savedTripsModel.displayedTrip(for: trip)))
            }
        }
    }

    /// « Demain · 17:58 », ou les jours et l'heure s'il n'y a rien dans la semaine.
    private func regularSubtitle(_ trip: RegularTrip, next: RegularTripOccurrence?) -> String {
        guard let next else { return "\(trip.daysSummary) · \(trip.timeText)" }
        return "\(SavedTripsAgenda.dayTitle(next.plannedDeparture)) · \(dateToString(with: next.plannedDeparture))"
    }

    private func savedSubtitle(_ trip: TripEvent) -> String {
        guard let start = trip.startDate else { return "" }
        return "\(SavedTripsAgenda.dayTitle(start)) · \(dateToString(with: start))"
    }

    // MARK: Lignes

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.title2).bold()
            .padding(.horizontal)
            .padding(.top, 16)
            .padding(.bottom, 4)
    }

    /// Un arrêt : ses départs au toucher, sa fiche (carte, « Y aller ») par le bouton.
    private func stopRow(_ stop: Stop, distance: String? = nil) -> some View {
        Button {
            recentSearchModel.add(name: stop.name, isStop: true, stop: stop, geoCoordinates: nil)
            openRoute(.stop(stop))
        } label: {
            BasicLocationView(name: stop.name, subtitle: distance, transportType: stop.meansOfTransport,
                              isFavorite: favoritesViewModel.isFavorite(stop), showButton: true, showFavorite: true,
                              buttonAction: { place = PlaceSheetItem(stop: stop) },
                              favoriteAction: { toggleFavorite(stop: stop) })
        }
        .foregroundStyle(.primary)
        .padding(5)
        .padding(.horizontal)
        .contentShape(.contextMenuPreview, Capsule())
        .contextMenu {
            TripActionsMenu(stop: stop)
        }
    }

    /// Une ligne : son numéro, et ses terminus.
    private func lineRow(_ line: TransitLine) -> some View {
        Button {
            openRoute(.lineInfo(line))
        } label: {
            HStack(spacing: 12) {
                BusLineIcon(lineName: line.number, operatorName: line.operatorColorName)
                    .font(.callout.bold())
                Text(verbatim: line.termini.map { "\($0.from) ↔ \($0.to)" } ?? line.description)
                    .font(.callout)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 20)
            .basicElementBackground(minHeight: 45)
        }
        .foregroundStyle(.primary)
        .padding(5)
        .padding(.horizontal)
    }

    /// Un lieu : sa fiche au toucher ; l'étoile le garde parmi les lieux favoris.
    private func placeRow(title: String, subtitle: String, isFavorite: Bool, toggleFavorite: @escaping () -> Void,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            BasicLocationView(name: title, subtitle: subtitle, isGeoPosition: true,
                              isFavorite: isFavorite, showFavorite: true,
                              favoriteAction: { withAnimation { toggleFavorite() } })
        }
        .foregroundStyle(.primary)
        .padding(5)
        .padding(.horizontal)
    }

    private func row(title: Text, subtitle: String?, systemImage: String? = nil, image: String? = nil,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Group {
                    if let systemImage {
                        Image(systemName: systemImage)
                    } else if let image {
                        Image(image)
                    }
                }
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    title
                        .font(.callout)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 20)
            .basicElementBackground(minHeight: 45)
        }
        .foregroundStyle(.primary)
        .padding(5)
        .padding(.horizontal)
    }

    // MARK: Actions

    /// Un lieu proposé par Plans : ses coordonnées d'abord, puis sa fiche.
    private func open(_ completion: MKLocalSearchCompletion) {
        locationSearch.getCoordinate(for: completion) { coordinate in
            guard let coordinate else { return }
            DispatchQueue.main.async {
                recentSearchModel.add(name: "\(completion.title);\(completion.subtitle)", isStop: false, stop: nil,
                                      geoCoordinates: coordinate.toCoordinates)
                place = PlaceSheetItem(name: completion.title, subtitle: completion.subtitle, coordinate: coordinate)
            }
        }
    }

    /// La position : les arrêts proches, et des résultats triés du plus proche au plus lointain.
    private func locate() {
        locationManager.requestLocation { location in
            guard let location = location ?? locationManager.userLocation else {
                Log.location.error("Position indisponible")
                return
            }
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

    private func favoritePlace(for completion: MKLocalSearchCompletion) -> FavoritePlace? {
        favoritePlaces.place(for: completion)
    }

    private func toggleFavorite(_ completion: MKLocalSearchCompletion) {
        if let existing = favoritePlace(for: completion) {
            favoritePlaces.remove(existing)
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

    private func toggleFavorite(stop: Stop) {
        if favoritesViewModel.isFavorite(stop) {
            favoritesViewModel.removeFavoriteStop(stop)
        } else {
            favoritesViewModel.addFavorite(stop)
        }
    }
}

#Preview("Recherche") {
    SearchView()
        .environment(RegularTripsModel(previewTrips: [
            RegularTrip(trip: PreviewData.tripWithTransfer, weekdays: Weekday.workdays, name: "Travail"),
        ]))
        .previewEnvironment(savedTrips: PreviewData.trips)
}

#Preview("Recherche — iPad", traits: .iPadLandscape) {
    SearchView()
        .previewEnvironment(savedTrips: PreviewData.trips)
}

/// Déplie le grand titre d'une page dont le champ de recherche reste visible : iOS 26 l'ouvre
/// réduit. Posé en fond de la page, il cherche la liste qui défile et la tire un instant vers le
/// bas, comme le doigt, une seule fois.
private struct LargeTitleExpander: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { Probe() }
    func updateUIView(_ uiView: UIView, context: Context) {}

    private final class Probe: UIView {
        private var done = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !done else { return }
            done = true
            DispatchQueue.main.async { [weak self] in self?.expand() }
        }

        private func expand() {
            guard let scrollView = Self.scrollView(near: self) else { return }
            let top = -scrollView.adjustedContentInset.top
            guard scrollView.contentOffset.y <= top + 1 else { return }
            scrollView.setContentOffset(CGPoint(x: 0, y: top - 60), animated: false)
            // Puis le doigt se relâche : la liste revient sous la barre, titre déplié.
            DispatchQueue.main.async {
                scrollView.layoutIfNeeded()
                scrollView.setContentOffset(CGPoint(x: 0, y: -scrollView.adjustedContentInset.top), animated: false)
            }
        }

        /// La première liste qui défile parmi les vues sœurs de ses ancêtres.
        private static func scrollView(near view: UIView) -> UIScrollView? {
            var node: UIView? = view.superview
            while let current = node {
                if let found = first(in: current) { return found }
                node = current.superview
            }
            return nil
        }

        private static func first(in view: UIView) -> UIScrollView? {
            if let scrollView = view as? UIScrollView, !(scrollView is UITextView) { return scrollView }
            for subview in view.subviews {
                if let found = first(in: subview) { return found }
            }
            return nil
        }
    }
}
