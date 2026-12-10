//
//  UserGuideContent.swift
//  tpg Next
//
//  Le contenu du guide d'utilisation (Paramètres → Guide d'utilisation). Seulement du texte :
//  l'affichage est dans UserGuideView.swift.
//
//  Les règles du guide (refonte 1.2.1) :
//  - un point n'existe que s'il apprend ce que l'écran ne montre pas : un geste caché, ou un
//    comportement (quand on est prévenu, ce qui se synchronise) ;
//  - deux phrases au plus par point ;
//  - chaque information à un seul endroit ; « voir … » renvoie à la rubrique qui l'explique.
//
//  Pour compléter le guide :
//  - un point de plus : ajouter un `GuideEntry` dans la rubrique voulue ;
//  - une rubrique de plus : ajouter un `GuideTopic` (identifiant unique) dans un groupe ;
//  - `link` ajoute sous le point un bouton vers l'écran concerné (`AppRoute`) ;
//  - `demo` y ajoute une démonstration à essayer du doigt (`GuideDemo`).
//  Les titres d'une même rubrique doivent rester différents : ils servent à retrouver un point
//  depuis la recherche du guide.
//

import SwiftUI
import tpgNextFunc

struct GuideGroup: Identifiable {
    let title: LocalizedStringResource
    let topics: [GuideTopic]

    var id: String { topics.first?.id ?? "" }
}

struct GuideTopic: Identifiable, Hashable {
    let id: String
    let title: LocalizedStringResource
    let systemImage: String
    let color: Color
    /// Une ligne sous le titre, dans la liste des rubriques.
    let summary: LocalizedStringResource
    let entries: [GuideEntry]

    static func == (lhs: GuideTopic, rhs: GuideTopic) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct GuideEntry: Identifiable {
    let systemImage: String
    let title: LocalizedStringResource
    let text: LocalizedStringResource
    var link: GuideLink? = nil
    /// Une démonstration à essayer sous le texte (GuideDemos.swift).
    var demo: GuideDemo? = nil
    /// Des symboles de l'app sous le texte, chacun suivi de son nom.
    var legend: [GuideSymbol] = []

    var id: String { String(localized: title) }
}

/// Un symbole tel que l'app l'affiche, et ce qu'il veut dire.
struct GuideSymbol: Identifiable {
    let systemImage: String
    let tint: Color
    let title: LocalizedStringResource

    var id: String { systemImage }
}

/// Un bouton sous le point, vers l'écran dont il parle.
struct GuideLink {
    let title: LocalizedStringResource
    let route: AppRoute
}

enum UserGuide {
    static func topic(id: String) -> GuideTopic? {
        groups.lazy.flatMap(\.topics).first { $0.id == id }
    }

    static let groups: [GuideGroup] = [
        GuideGroup(title: "Premiers pas", topics: [gettingStarted]),
        GuideGroup(title: "Au quotidien", topics: [home, stop, lines, disruptions, explore]),
        GuideGroup(title: "Se déplacer", topics: [tripSearch, trips, liveTracking, notifications]),
        GuideGroup(title: "Vos appareils", topics: [widgetsAndWatch, devices]),
    ]

    // MARK: Premiers pas

    static let gettingStarted = GuideTopic(
        id: "start",
        title: "Bien démarrer",
        systemImage: "hand.wave.fill",
        color: .orange,
        summary: "Les onglets, l'appui long et les favoris.",
        entries: [
            GuideEntry(systemImage: "square.grid.2x2.fill",
                       title: "Les onglets",
                       text: "Accueil pour vos départs et votre prochain trajet, Itinéraire pour aller d'un point à un autre, Trajets pour les trajets que vous gardez, Explorer pour chercher un arrêt, un lieu ou une ligne. Dans les paramètres, la Carte peut remplacer l'onglet Trajets."),
            GuideEntry(systemImage: "hand.tap.fill",
                       title: "L'appui long",
                       text: "Arrêts, départs, favoris et trajets cachent un menu : appuyez longuement pour programmer un rappel, suivre en direct, partir d'un arrêt ou y aller."),
            GuideEntry(systemImage: "star.fill",
                       title: "Les favoris",
                       text: "Touchez l'étoile d'un arrêt ou d'un lieu, ou le « + » de Paramètres › Arrêts favoris. Ils apparaissent sur l'accueil et dans l'onglet Itinéraire ; d'un appui long, donnez un nom à un lieu (« Maison », « Travail »).",
                       link: GuideLink(title: "Arrêts favoris", route: .favoritesOrder)),
            GuideEntry(systemImage: "location.fill",
                       title: "Localisation et notifications",
                       text: "La localisation sert aux arrêts proches et aux itinéraires depuis votre position ; les notifications, aux rappels et aux alertes. Les deux se changent à tout moment dans les réglages d'iOS."),
        ]
    )

    // MARK: Au quotidien

    static let home = GuideTopic(
        id: "home",
        title: "Accueil",
        systemImage: "house.fill",
        color: .blue,
        summary: "Prochain trajet, favoris et départs autour de vous.",
        entries: [
            GuideEntry(systemImage: "clock.fill",
                       title: "Prochain trajet",
                       text: "Votre prochain trajet régulier ou itinéraire enregistré, en temps réel. L'heure en grand est celle du véhicule ; s'il faut marcher, une ligne à part dit quand partir."),
            GuideEntry(systemImage: "star.fill",
                       title: "Favoris et lieux favoris",
                       text: "Touchez un arrêt pour ses départs, un lieu pour l'itinéraire depuis votre position. Appuyez longuement pour en partir ou y aller."),
            GuideEntry(systemImage: "list.bullet.rectangle.fill",
                       title: "Départs et carte",
                       text: "Les départs des arrêts proches ou de vos favoris, au choix dans les paramètres ; balayez pour changer d'arrêt. Sur la carte, touchez un arrêt pour ses départs, ou ailleurs pour l'ouvrir en plein écran."),
            GuideEntry(systemImage: "bell.fill",
                       title: "En haut de l'écran",
                       text: "La cloche montre tout ce qui va vous prévenir (voir Rappels et notifications). À gauche, un bouton Info trafic tpg peut s'ajouter dans les paramètres.",
                       link: GuideLink(title: "Rappels prévus", route: .scheduledNotifications)),
            GuideEntry(systemImage: "rectangle.3.group.fill",
                       title: "Organiser l'accueil",
                       text: "L'ordre des sections, et celles à masquer.",
                       link: GuideLink(title: "Organiser l'accueil", route: .homeLayout)),
        ]
    )

    static let stop = GuideTopic(
        id: "stop",
        title: "Page d'un arrêt",
        systemImage: "mappin.and.ellipse",
        color: .red,
        summary: "Les départs en temps réel, à trier, filtrer et parcourir.",
        entries: [
            GuideEntry(systemImage: "hourglass",
                       title: "Heure ou minutes",
                       text: "Le sablier, en haut, alterne entre l'heure de départ (12:34) et le temps restant (14').",
                       demo: .departureTime),
            GuideEntry(systemImage: "line.3.horizontal.decrease.circle.fill",
                       title: "Trier et filtrer",
                       text: "En bas, rangez les départs par ligne plutôt que par heure, ou ne gardez qu'une ligne et sa direction.",
                       demo: .sortAndFilter),
            GuideEntry(systemImage: "arrow.trianglehead.2.clockwise.rotate.90",
                       title: "Plus tôt, plus tard",
                       text: "Les flèches en bas à droite affichent les départs précédents ou suivants ; l'horloge entre elles choisit un jour et une heure.",
                       demo: .earlierLater),
            GuideEntry(systemImage: "bus.fill",
                       title: "Sur un départ",
                       text: "Touchez-le pour voir toute sa course. Appuyez longuement pour programmer un rappel ou le suivre en direct.",
                       demo: .reminder),
            GuideEntry(systemImage: "ellipsis.circle.fill",
                       title: "Le menu « … »",
                       text: "Ajouter l'arrêt aux favoris, voir la carte des quais, ou lancer un itinéraire : Partir d'ici, Aller ici."),
        ]
    )

    static let lines = GuideTopic(
        id: "lines",
        title: "Lignes et courses",
        systemImage: "tram.fill",
        color: .purple,
        summary: "Les lignes de vos transporteurs, et le parcours de chaque course.",
        entries: [
            GuideEntry(systemImage: "square.grid.3x3.fill",
                       title: "Toutes les lignes",
                       text: "Dans Explorer, « Toutes les lignes » les range par genre : tram, bus, train, bateau… Touchez un numéro pour ses terminus, ses départs et son parcours.",
                       link: GuideLink(title: "Ouvrir les lignes", route: .lines)),
            GuideEntry(systemImage: "building.2.fill",
                       title: "Vos transporteurs",
                       text: "L'app couvre toute la Suisse : dans la liste des lignes, « Ajouter » choisit les transporteurs qui vous intéressent. La recherche de lignes se limite à eux."),
            GuideEntry(systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill",
                       title: "La course d'un départ",
                       text: "Tous ses arrêts, la position du véhicule et le tracé sur la carte. Si la course est perturbée, l'information s'affiche en haut (voir Perturbations)."),
        ]
    )

    static let disruptions = GuideTopic(
        id: "disruptions",
        title: "Perturbations",
        systemImage: "exclamationmark.triangle.fill",
        color: .orange,
        summary: "Suppressions, déviations, travaux : où les voir.",
        entries: [
            GuideEntry(systemImage: "list.bullet",
                       title: "Les symboles des départs",
                       text: "Un départ barré est supprimé.",
                       legend: [
                           GuideSymbol(systemImage: JourneyMarkSymbol.routeChanged, tint: .orange, title: "Parcours modifié"),
                           GuideSymbol(systemImage: JourneyMarkSymbol.exceptional, tint: .orange, title: "Horaire exceptionnel"),
                           GuideSymbol(systemImage: "exclamationmark.triangle.fill", tint: .orange, title: "Incident"),
                           GuideSymbol(systemImage: "info.circle.fill", tint: .secondary, title: "Perturbation annoncée"),
                       ]),
            GuideEntry(systemImage: "exclamationmark.triangle.fill",
                       title: "Perturbations annoncées",
                       text: "Travaux, déviations, service restreint : publiés par les transporteurs, ils apparaissent sur les itinéraires, les courses, vos trajets, le widget et la montre. Touchez « Perturbation annoncée » pour le détail."),
            GuideEntry(systemImage: "exclamationmark.bubble.fill",
                       title: "Info trafic tpg",
                       text: "Les tpg publient leur info trafic sur leur propre page. Elle s'ouvre depuis Explorer, depuis un bouton de l'accueil à activer dans les paramètres, et sur une course perturbée (5 min de retard ou plus, arrêts sautés, supprimée ou déviée)."),
            GuideEntry(systemImage: "repeat",
                       title: "Vos trajets réguliers",
                       text: "Dans l'heure et demie avant le départ, l'app vous prévient d'un retard, d'une suppression ou d'une perturbation annoncée sur votre trajet."),
        ]
    )

    static let explore = GuideTopic(
        id: "explore",
        title: "Explorer",
        systemImage: "magnifyingglass",
        color: .indigo,
        summary: "Arrêts, lieux, lignes et vos itinéraires, dans un seul champ.",
        entries: [
            GuideEntry(systemImage: "clock.arrow.circlepath",
                       title: "Sans rien taper",
                       text: "Le réseau (toutes les lignes, l'info trafic), vos recherches récentes et les arrêts proches."),
            GuideEntry(systemImage: "text.magnifyingglass",
                       title: "Un seul champ",
                       text: "Un nom d'arrêt, une adresse, un commerce ou un numéro de ligne. Les résultats se rangent en lignes, vos itinéraires, arrêts et lieux."),
            GuideEntry(systemImage: "map.circle.fill",
                       title: "Aperçu et favori",
                       text: "L'icône à droite d'un résultat montre où il se trouve, avec Y aller et Partir d'ici. L'étoile l'ajoute à vos favoris.",
                       demo: .favorite),
            GuideEntry(systemImage: "arrow.uturn.left.circle.fill",
                       title: "Aller et retour",
                       text: "Appuyez longuement sur un de vos itinéraires dans les résultats : Chercher maintenant, ou Retour maintenant pour le trajet inverse."),
        ]
    )

    // MARK: Se déplacer

    static let tripSearch = GuideTopic(
        id: "trip",
        title: "Itinéraire",
        systemImage: "point.bottomleft.forward.to.point.topright.scurvepath.fill",
        color: .teal,
        summary: "D'un arrêt, d'une adresse ou de votre position, à l'heure voulue.",
        entries: [
            GuideEntry(systemImage: "magnifyingglass",
                       title: "Chercher",
                       text: "Touchez Départ ou Arrivée pour un arrêt, une adresse ou un favori ; « Utiliser la position actuelle » part de là où vous êtes. Partez à une heure, ou arrivez avant une heure."),
            GuideEntry(systemImage: "bolt.fill",
                       title: "Depuis un arrêt",
                       text: "Le bouton d'itinéraire d'un favori ou d'un arrêt de l'accueil propose Partir d'ici, Aller ici, ou Trajet rapide, qui cherche tout de suite depuis votre position. Le menu « … » d'un arrêt propose aussi Partir d'ici et Aller ici.",
                       demo: .tripActions),
            GuideEntry(systemImage: "timeline.selection",
                       title: "Résultats et détail",
                       text: "La frise montre lignes, changements, marches et attentes, avec les retards. Le détail ajoute quais, correspondances (une correspondance serrée est signalée) et la carte."),
            GuideEntry(systemImage: "bookmark.fill",
                       title: "Garder un itinéraire",
                       text: "Depuis le détail ou d'un appui long : Enregistrer (onglet Trajets), Répéter chaque semaine pour en faire un trajet régulier, ou Suivre en direct."),
        ]
    )

    static let trips = GuideTopic(
        id: "trips",
        title: "Mes trajets",
        systemImage: "bookmark.fill",
        color: .mint,
        summary: "Itinéraires enregistrés et trajets réguliers, dans l'onglet Trajets.",
        entries: [
            GuideEntry(systemImage: "bookmark.fill",
                       title: "Itinéraires enregistrés",
                       text: "Un trajet précis, relu en temps réel à l'approche du départ. Appui long → Autres horaires… pour un horaire proche ; il disparaît 30 jours après l'arrivée."),
            GuideEntry(systemImage: "calendar.badge.plus",
                       title: "Trajets réguliers",
                       text: "Vos trajets de chaque semaine : Trajets → Nouveau trajet régulier, ou Répéter chaque semaine… depuis un itinéraire. Pour un trajet temporaire, choisissez un dernier jour."),
            GuideEntry(systemImage: "arrow.triangle.swap",
                       title: "Toujours ces lignes",
                       text: "Activé, l'app garde vos lignes chaque jour et vous prévient si elles ne sont pas proposées, avec une alternative. Désactivé, elle prend le meilleur itinéraire du moment."),
            GuideEntry(systemImage: "arrow.left.arrow.right",
                       title: "Un jour pas comme les autres",
                       text: "Appuyez longuement sur le trajet du jour : Choisir un autre trajet… pour ce jour seulement, puis Revenir au trajet habituel si besoin."),
        ]
    )

    static let liveTracking = GuideTopic(
        id: "live",
        title: "Suivi en direct",
        systemImage: "inset.filled.circle",
        color: .green,
        summary: "Votre trajet sur l'écran verrouillé, étape par étape.",
        entries: [
            GuideEntry(systemImage: "play.circle.fill",
                       title: "Lancer et arrêter",
                       text: "« Suivre en direct » depuis un itinéraire, le prochain trajet de l'accueil, un trajet enregistré ou l'appui long sur un départ. Le suivi s'arrête de lui-même à l'arrivée."),
            GuideEntry(systemImage: "lock.iphone",
                       title: "Sur l'écran verrouillé",
                       text: "L'étape en cours, les comptes à rebours et l'heure d'arrivée, avec une alerte pour monter, descendre et à l'arrivée."),
            GuideEntry(systemImage: "questionmark.bubble.fill",
                       title: "Je suis monté, je l'ai manqué",
                       text: "Quand une correspondance est serrée, l'activité vous demande si vous êtes monté. Répondez depuis l'écran verrouillé : la suite du trajet s'adapte.",
                       demo: .liveTracking),
            GuideEntry(systemImage: "location.fill",
                       title: "Avec votre position",
                       text: "Si la localisation est autorisée, l'app reste active pendant le suivi (indicateur bleu) pour savoir où vous en êtes. Cela consomme un peu de batterie."),
            GuideEntry(systemImage: "wand.and.stars",
                       title: "Suivi automatique",
                       text: "À activer dans chaque trajet régulier, et dans les paramètres pour les itinéraires enregistrés. iOS ne démarre une activité que l'app ouverte : une notification vous invite à l'ouvrir au bon moment."),
        ]
    )

    static let notifications = GuideTopic(
        id: "notifications",
        title: "Rappels et notifications",
        systemImage: "bell.fill",
        color: .red,
        summary: "Tout ce qui vous prévient, expliqué une fois.",
        entries: [
            GuideEntry(systemImage: "hand.tap.fill",
                       title: "Rappel d'un départ",
                       text: "Appui long sur un départ → Programmer un rappel… Il suit le temps réel : vous êtes prévenu si le véhicule prend de l'avance ou du retard."),
            GuideEntry(systemImage: "repeat",
                       title: "Vos trajets",
                       text: "Un rappel avant l'heure de partir : son délai se choisit dans chaque trajet régulier, et une fois pour tous les itinéraires enregistrés, dans les paramètres."),
            GuideEntry(systemImage: "figure.walk",
                       title: "Quand partir",
                       text: "S'il faut marcher jusqu'à l'arrêt, le rappel le dit : « Partir dans 10 min · 5 min à pied »."),
            GuideEntry(systemImage: "bell.badge.fill",
                       title: "Rappels prévus",
                       text: "La cloche de l'accueil les liste tous : la croix en annule un, l'appui long saute un trajet régulier ce jour-là.",
                       link: GuideLink(title: "Rappels prévus", route: .scheduledNotifications)),
            GuideEntry(systemImage: "ipad.and.iphone",
                       title: "Propres à chaque appareil",
                       text: "Vos trajets passent par iCloud, pas les réglages de notifications : activez-les sur un seul appareil pour ne pas être prévenu en double. Par défaut, l'iPhone prévient, l'iPad non."),
        ]
    )

    // MARK: Vos appareils

    static let widgetsAndWatch = GuideTopic(
        id: "widgets",
        title: "Widgets et Apple Watch",
        systemImage: "applewatch",
        color: .blue,
        summary: "Départs et prochain trajet, sans ouvrir l'app.",
        entries: [
            GuideEntry(systemImage: "widget.medium",
                       title: "Widgets",
                       text: "Prochains départs (un arrêt choisi, ou le plus proche) et Prochain trajet, aussi sur l'écran verrouillé. Appuyez longuement sur le widget → Modifier le widget pour choisir l'arrêt."),
            GuideEntry(systemImage: "applewatch",
                       title: "Apple Watch",
                       text: "Les départs proches et vos favoris, vos prochains trajets envoyés par l'iPhone avec le détail des courses, et des complications pour le cadran. Les favoris se modifient sur l'iPhone ; la montre suit."),
        ]
    )

    static let devices = GuideTopic(
        id: "devices",
        title: "Vos appareils",
        systemImage: "ipad.and.iphone",
        color: .cyan,
        summary: "iPad, et ce qui suit d'un appareil à l'autre.",
        entries: [
            GuideEntry(systemImage: "ipad.landscape",
                       title: "Sur iPad",
                       text: "L'accueil tient sur un écran : prochain trajet, favoris et carte à gauche, départs à droite. Arrêts, lignes et itinéraires s'ouvrent en deux : la liste à gauche, le détail et sa carte à droite."),
            GuideEntry(systemImage: "arrow.triangle.2.circlepath.icloud.fill",
                       title: "iCloud",
                       text: "Favoris, lieux, itinéraires enregistrés et trajets réguliers suivent sur tous vos appareils. Les réglages restent propres à chacun."),
            GuideEntry(systemImage: "icloud.slash.fill",
                       title: "Activer ou couper",
                       text: "Dans Paramètres › Vos données. Coupée, vos données restent sur cet appareil ; ce qui est déjà dans iCloud n'est pas effacé.",
                       link: GuideLink(title: "Paramètres", route: .settings)),
        ]
    )
}
