//
//  ContentView.swift
//  TPG4
//
//  Created by Loris Thomas on 19.06.2024.
//

import SwiftUI
import Combine
import MapKit
import tpgNextFunc

enum Tabs: String, Equatable, Hashable {
    case home = "Accueil"
    case trip = "Itinéraire"
    /// Mes itinéraires : enregistrés et réguliers.
    case trips = "Trajets"
    /// La carte des arrêts, à la place de Trajets si l'utilisateur l'a choisi.
    case map = "Carte"
    case search = "Recherche"

    /// L'onglet entre Itinéraire et Recherche : Trajets, ou la carte (réglage).
    static var thirdTab: Tabs {
        UserDefaults.standard.bool(forKey: SettingKey.mapTab) ? .map : .trips
    }

    /// Pour le dock d'avant iOS 26. Les trajets ont un symbole de l'app, pas un symbole système.
    var image: Image {
        switch self {
        case .home: Image(systemName: "house.fill")
        case .trip: Image(systemName: "point.bottomleft.forward.to.point.topright.scurvepath.fill")
        case .trips: Image("scurvepath.stack.fill")
        case .map: Image(systemName: "map.fill")
        case .search: Image(systemName: "magnifyingglass")
        }
    }
}

@Observable
class NavigationModel {
    var selectedTab: Tabs = .home
    /// Le filtre de l'onglet Trajets : une notification de trajet régulier l'ouvre sur les réguliers.
    var tripsFilter: SavedTripsFilter = .all
    /// Texte de l'onglet Recherche, partagé par son champ et celui du dock (avant iOS 26).
    var searchQuery = ""
    /// Les écrans ouverts par-dessus chaque onglet.
    private var paths: [Tabs: [AppRoute]] = [:]
    /// Identité de la pile de chaque onglet : la changer recrée aussi la racine (l'itinéraire
    /// repart ainsi de son état initial quand on y envoie un arrêt).
    private var stackResets: [Tabs: Int] = [:]

    init(selectedTab: Tabs = .home) {
        self.selectedTab = selectedTab
    }

    func stackID(_ tab: Tabs) -> Int {
        stackResets[tab, default: 0]
    }

    func path(for tab: Tabs) -> Binding<[AppRoute]> {
        Binding(get: { self.paths[tab, default: []] },
                set: { self.paths[tab] = $0 })
    }

    func open(_ route: AppRoute, in tab: Tabs) {
        // Toucher deux fois le même widget ou rappel n'empile pas deux fois le même écran.
        guard paths[tab]?.last != route else { return }
        paths[tab, default: []].append(route)
    }

    /// L'onglet Trajets, revenu à sa liste, sur ce filtre. Remplacé par la carte, la liste
    /// s'ouvre dans l'Itinéraire, comme depuis son bouton.
    func showTrips(_ filter: SavedTripsFilter = .all) {
        guard Tabs.thirdTab == .trips else {
            paths[.trip] = [filter == .regular ? .regularTrips : .savedTrips]
            selectedTab = .trip
            return
        }
        paths[.trips] = []
        tripsFilter = filter
        selectedTab = .trips
    }

    func popToRoot(_ tab: Tabs) {
        paths[tab] = []
        stackResets[tab, default: 0] += 1
    }
}

extension EnvironmentValues {
    /// La place du dock d'avant iOS 26 et du bandeau du trajet suivi, en bas des pages des onglets.
    @Entry var legacyDockInset: CGFloat = 0
}

extension View {
    /// Réserve en bas de la page la place du dock d'avant iOS 26, comme la barre d'onglets du
    /// système : les listes défilent toujours dessous, ce qui est posé en bas s'arrête au-dessus.
    /// Posé sur chaque page d'une pile : la marge posée sur les onglets n'atteint pas leurs pages.
    func legacyDockPadding() -> some View {
        modifier(LegacyDockPadding())
    }
}

private struct LegacyDockPadding: ViewModifier {
    @Environment(\.legacyDockInset) private var inset

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, inset)
            // Une seule fois : les feuilles ouvertes depuis la page n'ont pas de dock.
            .environment(\.legacyDockInset, 0)
    }
}

/// La pile d'un onglet : elle sait afficher toutes les routes et les ouvre chez elle.
private struct TabStack<Root: View>: View {
    @Environment(NavigationModel.self) private var navigationModel
    let tab: Tabs
    @ViewBuilder var root: Root

    var body: some View {
        NavigationStack(path: navigationModel.path(for: tab)) {
            root.legacyDockPadding()
                .appRouteDestinations()
        }
        .environment(\.openRoute, OpenRouteAction { navigationModel.open($0, in: tab) })
        .departureActionSheets()
        // Toutes les pages qui défilent, et leurs feuilles : le dégradé doux sous la barre.
        .softTopScrollEdge()
        .id(navigationModel.stackID(tab))
        .toolbar(TPGSurface.isGlass ? .automatic : .hidden, for: .tabBar)
    }
}

struct ContentView: View {
    @Environment(StopStore.self) var stopStore
    @Environment(FavoritesViewModel.self) var favoritesViewModel
    @State var savedTripsModel = SavedTripsModel()
    /// Partagée avec la tâche de fond et les notifications des trajets réguliers.
    @State var regularTripsModel = RegularTripsModel.shared
    /// Une seule instance, partagée par la recherche et l'itinéraire : chacun avait la sienne.
    @State var recentSearchModel = RecentSearch()
    @State var itineraryViewModel = ItineraryViewModel()
    @State private var keyboardResponder = KeyboardResponder()
    @State private var tripManager = TripManager()
    @State var notificationConfirmationViewModel = NotificationConfirmationViewModel.shared
    @State var navigationModel = NavigationModel()
    /// Le trajet suivi, affiché en bandeau sous les onglets.
    private var liveActivities = TripLiveActivities.shared
    /// Le trajet suivi ouvert en plein écran par-dessus l'app.
    @State private var liveTrip = LiveTripPresentation.shared
    
    
    @AppStorage(SettingKey.showWelcome) var showWelcome = true
    @AppStorage(WhatsNew.lastSeenKey) var lastSeenWhatsNew = ""
    @AppStorage(SettingKey.mapTab) private var mapTab = false
    @State private var showWhatsNew = false
    #if DEBUG
    /// Une feuille ouverte par `tpgnext://sheet?name=…` pour les captures.
    @State private var debugSheet: DebugSheet?
    #endif
    @State var autoRefresh = true
    
    var testingNewDock: Bool = false
    
    @State var lastUsedTime: Date?
    @SwiftUICore.Environment(\.scenePhase) var scenePhase

    /// La hauteur du dock d'avant iOS 26, bandeau du trajet suivi compris.
    @State private var legacyDockHeight: CGFloat = 0

    /// Le clavier masque le dock, sauf dans la recherche, où il le pousse au-dessus de lui.
    private var showsLegacyDock: Bool {
        (!TPGSurface.isGlass || testingNewDock) && !(keyboardResponder.isKeyboardVisible && navigationModel.selectedTab != .search)
    }

    /// Sans clavier, le dock descend dans la marge du bas, près de l'indicateur d'accueil.
    private var legacyDockOffset: CGFloat { keyboardResponder.isKeyboardVisible ? 0 : 20 }

    /// La place à réserver en bas des pages pour le dock et le bandeau.
    private var legacyDockInset: CGFloat {
        showsLegacyDock ? max(0, legacyDockHeight - legacyDockOffset) : 0
    }
    
    
    var body: some View {
        ZStack {
                TabView(selection: Bindable(navigationModel).selectedTab) {
                    Tab("Accueil", systemImage: "house", value: .home) {
                        TabStack(tab: .home) {
                            HomeView(testing: !autoRefresh)
                        }
                    }
                    Tab("Itinéraire", systemImage: "point.bottomleft.forward.to.point.topright.scurvepath", value: .trip) {
                        TabStack(tab: .trip) {
                            TripView(tripManager: tripManager)
                                .singleColumnWhenFoldedPortrait()
                        }
                    }
                    if mapTab {
                        Tab("Carte", systemImage: "map", value: .map) {
                            TabStack(tab: .map) {
                                MapView(hidesNavigationBar: true)
                            }
                        }
                    } else {
                        Tab("Trajets", image: "scurvepath.stack.fill", value: .trips) {
                            TabStack(tab: .trips) {
                                SavedTripsView(filter: Bindable(navigationModel).tripsFilter)
                            }
                        }
                    }
                    // Onglet standard, pas le bouton de recherche séparé : Explorer a une page
                    // d'accueil (réseau, récents, à proximité) à voir avant de taper (HIG, Search fields).
                    Tab("Explorer", systemImage: "magnifyingglass", value: .search) {
                        TabStack(tab: .search) {
                            SearchView()
                        }
                    }
                }
                // Au niveau des onglets : une route (un itinéraire, par exemple) peut s'ouvrir dans n'importe lequel.
                .environment(savedTripsModel)
                .environment(regularTripsModel)
                .environment(itineraryViewModel)
                .environment(recentSearchModel)
                .environment(navigationModel)
                // L'onglet remplacé ne peut pas rester choisi.
                .onChange(of: mapTab) {
                    if navigationModel.selectedTab == .trips || navigationModel.selectedTab == .map {
                        navigationModel.selectedTab = Tabs.thirdTab
                    }
                }
                // iOS 26 : le bandeau du trajet suivi s'attache aux onglets, comme dans Musique.
                .liveTripAccessory()
                // Avant iOS 26, le dock et le bandeau flottent par-dessus les onglets : leur place
                // est réservée en bas de chaque page (`legacyDockPadding`).
                .environment(\.legacyDockInset, legacyDockInset)
            if #available(iOS 26, *), !testingNewDock {
            } else {
                if showsLegacyDock {
                    VStack {
                        Spacer()
                        VStack {
                            // Avant iOS 26, le bandeau du trajet suivi flotte au-dessus du dock.
                            if let current = liveActivities.current {
                                TripLiveAccessory(key: current.key, live: current.trip)
                                    .frame(height: 52)
                                    .background(Capsule().fill(.thinMaterial).shadow(color: .customShadows, radius: 2, y: 1.5))
                                    .padding(.horizontal, 20)
                                    .padding(.bottom, 4)
                            }
                            DockView()
                                .padding(.bottom)
                                .environment(navigationModel)
                                .background {
                                    Capsule()
                                        .fill(.gray)
                                        .blur(radius: 10)
                                        .opacity(keyboardResponder.isKeyboardVisible ? 0.3 : 0)
                                }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { legacyDockHeight = $0 }
                        // Le bandeau descend avec le dock : il reste collé au-dessus de lui.
                        .offset(y: legacyDockOffset)
                    }
//                    .ignoresSafeArea(edges: .bottom)
                }
            }
            
            VStack {
                if notificationConfirmationViewModel.showConfirmation {
                    Rectangle()
                        .frame(height:70)
                        .foregroundStyle(.clear)
                    VStack {
                        HStack {
                            if notificationConfirmationViewModel.errorMessage {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.accent)
                            }
                            Text(notificationConfirmationViewModel.confirmationMessage)
                        }
                        .padding()
                        
                        .background(BasicElement())
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.5))) // Animation when it appears/disappears
                }
                Spacer()
//                if !keyboardResponder.isKeyboardVisible {
                    //                        switch useCircleButton {
                    //                        case true:
                    //                            CircleView(stopStore: stopStore, currentView: $currentView, path: path, showMenu: $showMenu, showSettings: $showSettings, showSearch: $showSearch)
                    //                        case false:
                    //                            Dock(stopStore: stopStore, currentView: $currentView, path: path, showMenu: $showMenu, showSettings: $showSettings, showSearch: $showSearch)
                    //                        }
                    //                        ClassicDock(stopStore: stopStore, currentView: $currentView, path: path)
//                }
            }
            //                .sheet(isPresented: $showSearch) {
            //                    SearchView(showSearch: $showSearch)
            //                        .presentationDetents([.fraction(0.9)])
            //                        .presentationCornerRadius(35)
            //                        .presentationBackground(.thinMaterial)
            //                        .environment(stopStore)
            //                        .navigationTitle("Recherche") // Set back button text
            //                        .navigationBarTitleDisplayMode(.inline)
            //                        .toolbar {
            //                            ToolbarItem(placement: .principal) {
            //                                Text("") // Visible title
            //                            }
            //                        }
            //                }
        }
                .sheet(isPresented: $showWelcome) {
                    WelcomeView(viewingWelcome: $showWelcome) {
                        navigationModel.open(.userGuide, in: navigationModel.selectedTab)
                    }
                        .presentationDetents([.large])
                        .presentationCornerRadius(35)
//                        .presentationBackground(.thinMaterial)
                        .interactiveDismissDisabled()
                        .onAppear {
                            autoRefresh = false
                        }
                }
//                .onChange(of: showSettings) {
//                    if showSettings {
//                        autoRefresh = false
//                    } else {
//                        autoRefresh = true
//                    }
//                }
                .onChange(of: showWelcome) {
                    if showWelcome {
                        autoRefresh = false
                    } else {
                        autoRefresh = true
                        // Le choix d'iCloud est fait : la synchro peut commencer (ou non).
                        CloudSync.settingChanged()
                    }
                }
                // Un nouvel utilisateur passe par la bienvenue : l'annonce en cours
                // ne le concerne pas, on la marque comme vue.
                .sheet(isPresented: $showWhatsNew, onDismiss: {
                    lastSeenWhatsNew = WhatsNew.current?.id ?? lastSeenWhatsNew
                }) {
                    if let whatsNew = WhatsNew.current {
                        WhatsNewView(whatsNew: whatsNew) {
                            navigationModel.open(.userGuide, in: navigationModel.selectedTab)
                        }
                            .presentationDetents([.large])
                            .presentationCornerRadius(35)
                    }
                }
                .task {
                    guard let whatsNew = WhatsNew.current,
                          lastSeenWhatsNew != whatsNew.id else { return }
                    if showWelcome {
                        lastSeenWhatsNew = whatsNew.id
                    } else {
                        showWhatsNew = true
                    }
                }
        //open StopView directly from a notification, with the time of arrival and event ref to have it at the top.
        // `initial` : au lancement à froid, l'ouverture est déposée avant que cette vue n'existe.
        .onChange(of: PendingNotificationOpen.shared.route, initial: true) {
            guard let route = PendingNotificationOpen.shared.route else { return }
            PendingNotificationOpen.shared.route = nil
            // Le trajet suivi s'ouvre en plein écran, comme depuis le bandeau.
            if case let .liveTrip(key) = route {
                liveTrip.open(key)
                return
            }
            switch route {
            case .savedTrips: navigationModel.showTrips()
            case .regularTrips: navigationModel.showTrips(.regular)
            default:
                let tab = Self.tab(for: route)
                navigationModel.open(route, in: tab)
                navigationModel.selectedTab = tab
            }
        }
        // Le bandeau s'ouvre en plein écran, et se referme en glissant vers le bas.
        .sheet(isPresented: Bindable(liveTrip).isOpen) {
            if let key = liveTrip.openedKey {
                LiveTripSheet(key: key)
                    .modifier(TabModels(saved: savedTripsModel, regular: regularTripsModel, itinerary: itineraryViewModel,
                                        recent: recentSearchModel, navigation: navigationModel))
                    .departureActionSheets()
                    .presentationDragIndicator(.visible)
            }
        }
        #if DEBUG
        .sheet(item: $debugSheet) { sheet in
            switch sheet {
            case .situation:
                DebugSituationSheet()
            case .reminder:
                ReminderSheet(event: PreviewData.departure(inMinutes: 12), stopID: PreviewData.rive.sloid)
            case .newRegular:
                NewRegularTripView()
                    .environment(regularTripsModel)
            case .editRegular:
                RegularTripEditor(trip: RegularTrip(trip: PreviewData.tripWithTransfer, weekdays: Weekday.workdays))
                    .environment(regularTripsModel)
            case .avoidLine:
                AvoidableLinePicker(trip: RegularTrip(trip: PreviewData.tripWithTransfer, weekdays: Weekday.workdays)) { _ in }
            case .operators:
                LineOperatorPicker()
            case .addStops:
                AddFavoritesView(kind: .stops).environment(recentSearchModel)
            case .addPlaces:
                AddFavoritesView(kind: .places).environment(recentSearchModel)
            case .reminders:
                ScheduledNotificationsSheet(previewAutomatic: AutomaticReminders.preview)
                    .previewEnvironment(navigation: false)
            case .live:
                // L'itinéraire d'aperçu, quatre minutes avant la montée.
                let followed = TripLiveActivities.LiveTrip.previewFollowed(minutesAfterBoarding: -4)
                LiveTripSheet(key: "preview", previewTrip: followed.trip, previewLinks: followed.links,
                              previewRoute: followed.route)
                    .modifier(TabModels(saved: savedTripsModel, regular: regularTripsModel, itinerary: itineraryViewModel,
                                        recent: recentSearchModel, navigation: navigationModel))
                    .presentationDragIndicator(.visible)
            case .liveApproach:
                // Le 12 arrive à Rive dans un peu plus d'une minute : l'arrêt de montée va respirer.
                let followed = TripLiveActivities.LiveTrip.previewFollowed(minutesAfterBoarding: -1.2)
                LiveTripSheet(key: "preview", previewTrip: followed.trip, previewLinks: followed.links,
                              previewRoute: followed.route)
                    .modifier(TabModels(saved: savedTripsModel, regular: regularTripsModel, itinerary: itineraryViewModel,
                                        recent: recentSearchModel, navigation: navigationModel))
                    .presentationDragIndicator(.visible)
            case .liveMap:
                let followed = TripLiveActivities.LiveTrip.previewFollowed(minutesAfterBoarding: 1.5)
                NavigationStack {
                    LiveTripMapPage(key: "preview", previewTrip: followed.trip, previewLinks: followed.links,
                                    previewRoute: followed.route)
                }
            case .liveRiding:
                let followed = TripLiveActivities.LiveTrip.previewFollowed(minutesAfterBoarding: 1.5)
                LiveTripSheet(key: "preview", previewTrip: followed.trip, previewLinks: followed.links,
                              previewRoute: followed.route)
                    .modifier(TabModels(saved: savedTripsModel, regular: regularTripsModel, itinerary: itineraryViewModel,
                                        recent: recentSearchModel, navigation: navigationModel))
                    .presentationDragIndicator(.visible)
            case .activity:
                TripActivityGallery()
            case .track:
                TrackJourneySheet(event: PreviewData.lineDeparture, stopSloid: PreviewData.rive.sloid,
                                  departsFromStop: true, previewEvents: PreviewData.journeyStops,
                                  previewSelection: ProcessInfo.processInfo.environment["TPG_TRACK_SELECT"].flatMap(Int.init)
                                    .flatMap { offset in
                                        PreviewData.journeyStops.firstIndex { $0.sloid == PreviewData.rive.sloid }
                                            .map { PreviewData.journeyStops[min($0 + offset, PreviewData.journeyStops.count - 1)].id }
                                    })
            case .api:
                NavigationStack {
                    APIDiagnosticsView()
                }
                .previewEnvironment(navigation: false)
            case .flex:
                // Un bus à la demande (tpg flex), demain matin.
                TripAlternativesView(title: "Autres horaires", footer: "L'itinéraire choisi remplace l'actuel.",
                                     origin: RegularTripPlace(name: "Avully, village", sloid: "ch:1:sloid:87031",
                                                              coordinates: Coordinates(lon: 6.0039, lat: 46.1697)),
                                     destination: RegularTripPlace(name: "Laconnex, Mollaz", sloid: "ch:1:sloid:92972",
                                                                   coordinates: Coordinates(lon: 6.0335, lat: 46.1570)),
                                     around: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: Date()) ?? Date()) ?? Date(),
                                     current: nil) { _ in }
            }
        }
        #endif
        .onOpenURL { handleOpenURL($0) }
        // Au premier plan, chaque minute : temps réel des trajets réguliers proches, rappels,
        // alertes et activités en direct (qui ne sont mises à jour que par l'app).
        .periodicRefresh(every: .seconds(60)) { _ in
            Task {
                await regularTripsModel.refresh()
                UpcomingTripsPublisher.publish(regular: regularTripsModel, saved: savedTripsModel)
            }
            liveActivities.startSoonDepartingSavedTrips(of: savedTripsModel)
        }
        // Un trajet ajouté, modifié ou supprimé : le widget « Prochain trajet » suit aussitôt.
        .onChange(of: savedTripsModel.savedTrips) {
            UpcomingTripsPublisher.publish(regular: regularTripsModel, saved: savedTripsModel)
        }
        .onChange(of: regularTripsModel.regularTrips) {
            UpcomingTripsPublisher.publish(regular: regularTripsModel, saved: savedTripsModel)
        }
        .task {
            savedTripsModel.startCloudSync()
            savedTripsModel.scheduleNotifications()
        }
        #if DEBUG
        .task { openDebugURLs() }
        #endif
            .onChange(of: scenePhase) {
                            if scenePhase == .inactive {
                                if lastUsedTime == nil {
                                    lastUsedTime = Date()
                                }
                               
                            } else if scenePhase == .active {
                                // Les alertes reçues pendant l'absence de l'app, dont le moment est passé.
                                NotificationExpiry.clearExpired()
                                if lastUsedTime?.timeIntervalSinceNow ?? 0 < -3600 { //if the app hasn't been used for over an hour, reset to home, remove any trip search and results
                                    withAnimation {
                                        navigationModel.selectedTab = .home
                                    }
//                                    path.path.removeAll()
                                    
                                    itineraryViewModel.resetModel()
                                    tripManager.tripEvents.removeAll()
                                }
                                lastUsedTime = nil
                            } else if scenePhase == .background {
                                regularTripsModel.scheduleBackgroundRefresh()
                            }
                        }
    }
    /// L'onglet où ouvrir une route venue de l'extérieur (notification) : les itinéraires dans
    /// l'onglet Trajets, par-dessus leur liste (dans l'Itinéraire s'il est remplacé par la carte),
    /// le reste dans l'Accueil.
    private static func tab(for route: AppRoute) -> Tabs {
        switch route {
        case .savedTrips, .regularTrips, .trip, .tripMap: Tabs.thirdTab == .trips ? .trips : .trip
        default: .home
        }
    }

    // Ouverture depuis le widget :
    //   tpgnext://stop?sloid=…&name=…
    //   tpgnext://line?journeyRef=…&operatingDayRef=…&line=…&sloid=…
    //   tpgnext://regulartrips   tpgnext://livetrip?key=…   (activité en direct)
    //   tpgnext://savedtrips
    private func handleOpenURL(_ url: URL) {
        guard url.scheme == "tpgnext",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        if url.host == "savedtrips" {
            navigationModel.showTrips()
            return
        }
        if url.host == "regulartrips" || url.host == "livetrip" {
            // Toucher l'activité en direct ouvre le suivi, comme le bandeau.
            let key = components.queryItems?.first { $0.name == "key" }?.value
            if let key, TripLiveActivities.shared.isTracking(key) {
                liveTrip.open(key)
            } else {
                navigationModel.showTrips(.regular)
            }
            return
        }
        func query(_ name: String) -> String? {
            components.queryItems?.first { $0.name == name }?.value
        }
        guard let sloid = query("sloid"), !sloid.isEmpty else { return }
        // Le nom transporté par l'URL peut être périmé : la base gagne quand elle résout.
        let stopName = stopStore.findStop(id: sloid)?.name ?? query("name") ?? ""

        switch url.host {
        case "stop":
            // `journeyRef` (facultatif) met une course en avant, comme à l'ouverture depuis un rappel.
            let highlight = query("journeyRef").map { DepartureHighlight(journeyRef: $0) }
            navigationModel.open(.stop(name: stopName, sloid: sloid, highlight: highlight), in: .home)
        case "line":
            guard let journeyRef = query("journeyRef"), !journeyRef.isEmpty else { return }
            let event = createEssentialStopEvent(
                journeyRef: journeyRef,
                operatingDayRef: query("operatingDayRef") ?? "",
                stopPointName: stopName,
                stopId: sloid,
                lineName: query("line"),
                origin: nil,
                destination: query("destination"),
                transportType: query("transportType"),
                operatorName: query("operator")
            )
            // `alight` (facultatif) : la descente d'un trajet, dont la portion est mise en avant.
            let alight = query("alight").map { ShortStop(name: stopStore.findStop(id: $0)?.name ?? "", sloid: sloidHarmonizer(code: $0)) }
            navigationModel.open(.line(event: event, currentStop: ShortStop(name: stopName, sloid: sloidHarmonizer(code: sloid)),
                                       alightStop: alight), in: .home)
        default:
            return
        }
        navigationModel.selectedTab = .home
    }

    #if DEBUG
    /// Captures et vérifications sans toucher l'écran : `TPG_DEBUG_URLS` liste des liens séparés par
    /// des espaces, ouverts dans l'ordre au lancement. En plus des liens du widget :
    ///   tpgnext://tab?name=home|trip|trips|map|search   tpgnext://settings   tpgnext://map   tpgnext://quicktrip?sloid=…   tpgnext://lines   tpgnext://guide[?topic=…]
    ///   tpgnext://stop?…&grouped=1&count=120&filter=5:Vallard,8:douane&open=5
    ///   tpgnext://homelayout   tpgnext://places   tpgnext://seed   tpgnext://appicon   tpgnext://sheet?name=reminder|newRegular|editRegular|avoidLine|operators|flex|reminders
    ///   tpgnext://wait?seconds=12 : la suite plus tard (le temps qu'un écran charge ses départs).
    private func openDebugURLs() {
        guard let list = ProcessInfo.processInfo.environment["TPG_DEBUG_URLS"] else { return }
        openDebugURLs(list.split(separator: " ").compactMap { URL(string: String($0)) })
    }

    private func openDebugURLs(_ urls: [URL]) {
        for (index, url) in urls.enumerated() {
            switch url.host {
            case "wait":
                let seconds = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
                    .flatMap(Double.init) ?? 5
                let rest = Array(urls.dropFirst(index + 1))
                DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { openDebugURLs(rest) }
                return
            case "tab":
                let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
                navigationModel.selectedTab = [Tabs.home, .trip, .trips, .map, .search].first { "\($0)" == name } ?? .home
            case "settings":
                navigationModel.open(.settings, in: navigationModel.selectedTab)
            case "homelayout":
                navigationModel.open(.homeLayout, in: navigationModel.selectedTab)
            case "places":
                navigationModel.open(.favoritePlacesOrder, in: navigationModel.selectedTab)
            case "appicon":
                navigationModel.open(.appIcon, in: navigationModel.selectedTab)
            case "sheet":
                // tpgnext://sheet?name=reminder|newRegular|editRegular|operators|flex|reminders|reminders
                let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value ?? ""
                debugSheet = DebugSheet(rawValue: name)
            case "quicktrip":
                // tpgnext://quicktrip?sloid=… : itinéraire depuis la position, comme « Y aller ».
                // `from=…` part d'un arrêt ; `open=1` ouvre le plus beau résultat.
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let value = { (name: String) in items.first { $0.name == name }?.value }
                Task { @MainActor in
                    // La base des arrêts se charge encore au lancement.
                    for _ in 0..<40 where !stopStore.isLoaded { try? await Task.sleep(for: .milliseconds(250)) }
                    guard let stop = stopStore.findStop(id: value("sloid") ?? "") else { return }
                    let origin = value("from").flatMap { stopStore.findStop(id: $0) }.map { TripEndpoint.stop($0) }
                    itineraryViewModel.searchNow(from: origin, to: .stop(stop), tab: navigationModel)
                    // Sur grand écran : le meilleur résultat ouvert à droite (`select=1`).
                    CaptureOptions.selectsBestTrip = value("select") == "1"
                    guard value("open") == "1" else { return }
                    for _ in 0..<60 where tripManager.tripEvents.isEmpty { try? await Task.sleep(for: .milliseconds(250)) }
                    if let best = tripManager.tripEvents.bestForCapture() {
                        navigationModel.open(.trip(best), in: .trip)
                    }
                }
            case "firstline", "quaymap":
                // tpgnext://firstline?sloid=…&line=12 : la course du prochain départ de la ligne,
                // depuis cet arrêt. tpgnext://quaymap?sloid=… : la carte des quais de l'arrêt.
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let value = { (name: String) in items.first { $0.name == name }?.value }
                let host = url.host
                // `quay=B` et `pitch=60` : un quai sélectionné, la carte inclinée.
                CaptureOptions.quay = value("quay")
                CaptureOptions.pitch = value("pitch").flatMap(Double.init)
                CaptureOptions.distance = value("distance").flatMap(Double.init) ?? 450
                CaptureOptions.expandedMark = value("expand")
                Task { @MainActor in
                    for _ in 0..<40 where !stopStore.isLoaded { try? await Task.sleep(for: .milliseconds(250)) }
                    guard let stop = stopStore.findStop(id: value("sloid") ?? ""),
                          let result = try? await fetchStopEvents(stopName: stop.name, stopSloid: stop.sloid, count: 30) else { return }
                    navigationModel.selectedTab = .home
                    if host == "quaymap" {
                        navigationModel.open(.stopMap(quays: result.quays, sloid: stop.sloid, name: stop.name), in: .home)
                    } else if var event = result.events.first(where: { $0.lineName == value("line") && !$0.cancelled }) ?? result.events.first {
                        // `marks=routeChanged,exceptional,notServing` : ces marques forcées sur la
                        // course, pour voir leurs bulles sans attendre une vraie perturbation.
                        let marks = Set((value("marks") ?? "").split(separator: ",").map(String.init))
                        if marks.contains("routeChanged") { event.attributeCodes = (event.attributeCodes ?? []) + ["ojp9200A_R_IncidentTrip305_1"] }
                        if marks.contains("exceptional") { event.isExceptional = true }
                        if marks.contains("notServing") { event.isCancelled = true }
                        navigationModel.open(.line(event: event, currentStop: ShortStop(name: stop.name, sloid: stop.sloid)), in: .home)
                    }
                }
            case "map":
                navigationModel.selectedTab = .home
                navigationModel.open(.stopsMap(), in: .home)
            case "livepreview":
                // tpgnext://livepreview : le bandeau d'un trajet suivi factice.
                liveActivities.previewBanner = .preview
            case "lines":
                navigationModel.selectedTab = .search
                navigationModel.open(.lines, in: .search)
            case "seed":
                // tpgnext://seed?names=Travail,Sport : favoris, lieux et trajets réguliers de
                // démonstration (captures), nommés dans la langue de la capture.
                // `plans=96011:10,1120:…` : à la place, un trajet régulier par paire d'arrêts
                // (numéros de sloid), dans 30 min (perturbations d'un trajet, par exemple).
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let names = items.first { $0.name == "names" }?.value?.split(separator: ",").map(String.init) ?? []
                let pairs = items.first { $0.name == "plans" }?.value?.split(separator: ",").compactMap { pair -> (String, String)? in
                    let parts = pair.split(separator: ":").map(String.init)
                    return parts.count == 2 ? (parts[0], parts[1]) : nil
                }
                Task { @MainActor in await seedCaptureData(names: names, pairs: pairs) }
            case "guide":
                // tpgnext://guide, ou tpgnext://guide?topic=stop pour une rubrique, &entry=… pour
                // y descendre jusqu'à un point (son titre).
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let topic = items.first { $0.name == "topic" }?.value
                let entry = items.first { $0.name == "entry" }?.value
                navigationModel.open(topic.map { .userGuideTopic(id: $0, entry: entry) } ?? .userGuide, in: navigationModel.selectedTab)
            default:
                if url.host == "stop" {
                    // Captures : départs groupés, filtre ouvert sur quelques directions.
                    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    let value = { (name: String) in items.first { $0.name == name }?.value }
                    CaptureOptions.stopGrouped = value("grouped") == "1"
                    CaptureOptions.stopCount = value("count").flatMap(Int.init)
                    CaptureOptions.stopOpenLine = value("open")
                    CaptureOptions.stopFilter = (value("filter") ?? "").split(separator: ",").compactMap { pair in
                        let parts = pair.split(separator: ":", maxSplits: 1).map(String.init)
                        return parts.count == 2 ? (line: parts[0], destination: parts[1]) : nil
                    }
                }
                handleOpenURL(url)
            }
        }
    }

    /// Les données des captures de l'App Store : quatre favoris, les lieux favoris, deux trajets
    /// réguliers et deux itinéraires enregistrés répartis sur la journée, cherchés à OJP (ou relus
    /// en mode capture).
    /// Chaque trajet évite les lignes des précédents, pour varier les couleurs.
    private func seedCaptureData(names: [String], pairs: [(String, String)]? = nil) async {
        for _ in 0..<40 where !stopStore.isLoaded { try? await Task.sleep(for: .milliseconds(250)) }
        let sloids = ["87057", "87387", "87061", "87907"]
        favoritesViewModel.replaceAll(with: sloids.compactMap { stopStore.findStop(id: "ch:1:sloid:\($0)") })
        let places = FavoritePlacesModel.shared
        for place in PreviewData.places where !places.isFavorite(place.coordinate) {
            places.add(name: place.placeName, address: place.address, coordinate: place.coordinate)
            if place.isRenamed, let added = places.place(at: place.coordinate) {
                places.rename(added, to: place.name)
            }
        }
        // Remplace ceux d'une capture précédente (ils survivent à la désinstallation par iCloud).
        regularTripsModel.regularTrips.forEach { regularTripsModel.remove($0) }
        savedTripsModel.savedTrips.forEach { savedTripsModel.removeTrip($0) }
        // (nom, départ, arrivée, dans combien de minutes) ; sans nom : itinéraire enregistré.
        // Répartis sur la journée : le matin, midi, l'après-midi et le soir.
        let plans: [(name: String?, from: String, to: String, inMinutes: Double)] = pairs.map { pairs in
            pairs.enumerated().map { index, pair in
                (index < names.count ? names[index] : "Essai \(index + 1)", pair.0, pair.1, 30)
            }
        } ?? [
            (names.first ?? "Travail", "87437", "92775", 25),
            (nil, "87061", "87918", 165),
            (nil, "92883", "93141", 345),
            (names.dropFirst().first ?? "Sport", "87057", "87437", 500),
        ]
        var shownLines: Set<String> = []
        for plan in plans {
            guard let from = stopStore.findStop(id: "ch:1:sloid:\(plan.from)"),
                  let to = stopStore.findStop(id: "ch:1:sloid:\(plan.to)") else { continue }
            let origin = RegularTripPlace(name: from.name, sloid: from.sloid, coordinates: from.wgs84Coordinates)
            let destination = RegularTripPlace(name: to.name, sloid: to.sloid, coordinates: to.wgs84Coordinates)
            // En mode capture, à partir de 9:41 pile : la même requête à l'enregistrement et à la relecture.
            let start = AppClock.isCapturing ? AppClock.captureReference : AppClock.now()
            let target = start.addingTimeInterval(plan.inMinutes * 60)
            guard let trips = try? await RegularTripResolver.trips(from: origin, to: destination,
                                                                   at: target, isArrivalTime: false),
                  let trip = trips.bestForCapture(after: target, avoiding: shownLines)
            else { continue }
            shownLines.formUnion(trip.captureLines)
            if let name = plan.name {
                // Sans suivi automatique : son bandeau masquerait l'accueil sur les captures.
                var regular = RegularTrip(trip: trip, weekdays: Set(Weekday.allCases), name: name)
                regular.liveActivity = false
                regularTripsModel.save(regular)
            } else {
                savedTripsModel.addTrip(trip)
            }
        }
        await regularTripsModel.refresh()
    }
    #endif
}

#if DEBUG
private enum DebugSheet: String, Identifiable {
    case reminder, newRegular, editRegular, avoidLine, operators, flex, reminders, api, track, live, liveRiding, liveApproach, liveMap, activity
    case situation
    case addStops, addPlaces
    var id: String { rawValue }
}

/// `tpgnext://sheet?name=situation`, après un arrêt touché (`tpgnext://stop?…`) : la fiche de la
/// première perturbation reçue, dès que les départs l'ont apportée.
private struct DebugSituationSheet: View {
    @State private var situation: TrafficSituation?

    var body: some View {
        Group {
            if let situation {
                SituationSheet(situation: situation)
            } else {
                ProgressView()
            }
        }
        .task {
            for _ in 0..<40 where situation == nil {
                situation = OJPSituations.shared.known().first
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }
}
#endif


@Observable
class KeyboardResponder {
    var isKeyboardVisible = false
    @ObservationIgnored private var cancellable: AnyCancellable?

    init() {
        let willShow = NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)
            .map { _ in true }
        let willHide = NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
            .map { _ in false }

        cancellable = Publishers.Merge(willShow, willHide)
            .assign(to: \.isKeyboardVisible, on: self)
    }

    deinit {
        cancellable?.cancel()
    }
}

struct DockView: View {
    @Environment(NavigationModel.self) var navigationModel
    @Environment(StopStore.self) var stopStore
    @AppStorage(SettingKey.mapTab) private var mapTab = false
    private var thirdTab: Tabs { mapTab ? .map : .trips }
    @Namespace var animationNamespace
    
    @State var previousMainTab: Tabs = .home
    
    @FocusState private var searchFocus: Bool
    

    var body: some View {
        let search = navigationModel.selectedTab == .search
        HStack {
                HStack {
                        if !search || (search && previousMainTab == .home) {
                            ZStack {
                                if navigationModel.selectedTab == .home {
                                    Capsule()
                                        .fill(.gray.opacity(0.1))
                                        .stroke(Color.accentColor.opacity(0.4), lineWidth: 2)
                                        .shadow(color: Color.customShadows2, radius: 2, y: 1.5)
                                        .matchedGeometryEffect(id: "activeTab", in: animationNamespace)
                                }
                                dockButton(previousMainTab: $previousMainTab, searchFocus: $searchFocus, tab: .home)

                            }
                            .frame(width: !search ? 90 : 40)
                        }
                    if !search || (search && previousMainTab == .trip) {
                        ZStack {
                            if navigationModel.selectedTab == .trip {
                                Capsule()
                                    .fill(.gray.opacity(0.1))
                                    .stroke(Color.accentColor.opacity(0.4), lineWidth: 2)
                                    .shadow(color: Color.customShadows2, radius: 2, y: 1.5)
                                    .matchedGeometryEffect(id: "activeTab", in: animationNamespace)
                            }
                            dockButton(previousMainTab: $previousMainTab, searchFocus: $searchFocus, tab: .trip)
                        }
                        .frame(width: !search ? 90 : 40)
                    }
                        if !search || (search && previousMainTab == thirdTab) {
                            ZStack {
                                if navigationModel.selectedTab == thirdTab {
                                    Capsule()
                                        .fill(.gray.opacity(0.1))
                                        .stroke(Color.accentColor.opacity(0.4), lineWidth: 2)
                                        .shadow(color: Color.customShadows2, radius: 2, y: 1.5)
                                        .matchedGeometryEffect(id: "activeTab", in: animationNamespace)
                                }
                                dockButton(previousMainTab: $previousMainTab, searchFocus: $searchFocus, tab: thirdTab)
                            }
                            .frame(width: !search ? 90 : 40)
                    }
                }
                .padding(5)
                .background(
                    RoundedRectangle(cornerRadius: 40)
                        .fill(.thinMaterial)
                        .shadow(color: Color.customShadows, radius: 2, y: 1.5)
                )
                .frame(height: !search ? 60 : 50)
            
            
                HStack {
                    Image(systemName: "magnifyingglass")
                        .font(search ? .callout : .title2)
                        .foregroundStyle(search ? .gray : .primary)
                    if search {
                        TextField("Arrêts, lieux, itinéraires", text: Bindable(navigationModel).searchQuery)
                            .focused($searchFocus)
                    }
                }
                        .padding()
                        .padding(5)
                        .frame(width: search ? nil : 60, height: search ? 50 : 60)
                        .background(
                            Capsule() 
                                .fill(.thinMaterial)
                                .shadow(color: Color.customShadows, radius: 2, y: 1.5)
                        )
                        .onTapGesture {
                            navigationModel.searchQuery = ""
                            if search {
                                withAnimation(.spring()) {
                                    searchFocus = true
                                }
                            } else {
                                withAnimation(.spring(duration: 0.3)) {
                                    navigationModel.selectedTab = .search
                                }
                            }
                        }
            
            if (searchFocus || navigationModel.searchQuery != "") && search {
                    Button(action: {
                        withAnimation(.spring()) {
                            searchFocus = false
                            navigationModel.searchQuery = ""
                        }
                    }, label: {
                        Image(systemName: "xmark")
                            .font(.title2)
                    })
                    .transition(.slide)
                    .foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .padding(5)
                    .background(
                        Circle()
                            .fill(.thinMaterial)
                            .shadow(color: Color.customShadows, radius: 2, y: 1.5)
                    )
                }
        }
        .padding(.horizontal)
        .sensoryFeedback(.selection, trigger: navigationModel.selectedTab)
    }

    struct dockButton: View {
        @Environment(NavigationModel.self) var navigationModel
        @Binding var previousMainTab: Tabs
        var searchFocus: FocusState<Bool>.Binding
        let tab: Tabs

        
        var body: some View {
            let search = navigationModel.selectedTab == .search
            Button(action: {
                if navigationModel.selectedTab == tab {
                    navigationModel.popToRoot(tab)
                } else {
                    
                    withAnimation(.spring(duration: 0.3)) {
                        searchFocus.wrappedValue = false
                        navigationModel.selectedTab = tab
                        previousMainTab = tab
                    }
                }
            }) {
                    VStack(spacing: 5) {
                        tab.image.font(.title2)
                        if !search {
                            Text(tab.rawValue).font(.caption2)
                        }
                    }
//                    .symbolEffect(.bounce, value: navigationModel.selectedTab == tab)
                    .foregroundStyle(navigationModel.selectedTab == tab ? Color.accentColor : .primary)
//                    .matchedGeometryEffect(id: "icon-\(systemImage)", in: animationNamespace)
//                    .animation(.spring(response: 0.4, dampingFraction: 0.7), value: navigationModel.selectedTab)
            }
            .frame(width: !search ? nil : 40, height: !search ? 50 : 40)
        }
    }
}

#Preview("App") {
    ContentView()
        .previewSettings([SettingKey.showWelcome: false, WhatsNew.lastSeenKey: WhatsNew.current?.id ?? ""])
        .previewEnvironment(navigation: false)
}

#Preview("App — iPad", traits: .iPadLandscape) {
    ContentView()
        .previewSettings([SettingKey.showWelcome: false, WhatsNew.lastSeenKey: WhatsNew.current?.id ?? ""])
        .previewEnvironment(navigation: false)
}

#Preview("App — premier lancement") {
    // Bienvenue, puis nouveautés.
    ContentView()
        .previewSettings([SettingKey.showWelcome: true])
        .previewEnvironment(navigation: false, favorites: [])
}

#Preview("Dock (avant iOS 26)") {
    VStack {
        Spacer()
        DockView()
            .padding(.bottom)
    }
    .previewEnvironment(navigation: false)
}

/// Les modèles posés sur les onglets, à reposer sur une feuille : elle est présentée au-dessus
/// d'eux et n'en hérite pas. Sans eux, la page d'un arrêt ouverte depuis le trajet suivi plantait.
private struct TabModels: ViewModifier {
    let saved: SavedTripsModel
    let regular: RegularTripsModel
    let itinerary: ItineraryViewModel
    let recent: RecentSearch
    let navigation: NavigationModel

    func body(content: Content) -> some View {
        content
            .environment(saved)
            .environment(regular)
            .environment(itinerary)
            .environment(recent)
            .environment(navigation)
    }
}
