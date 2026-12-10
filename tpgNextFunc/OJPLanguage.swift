//
//  OJPLanguage.swift
//  tpgNextFunc
//
//  La langue des réponses OJP : celle dans laquelle l'app s'affiche (fr, de ou en). Sans elle,
//  l'API répond en allemand, et les perturbations (`PtSituation`) avec.
//
//  Ce qu'elle change (vu le 25.11.2026) : les textes des perturbations, le nom du mode dans les
//  itinéraires (« Zug » / « Train »), certaines catégories (« Metro » / « Métro » / « Underground »),
//  les libellés des attributs. Les départs gardent « Zug », « Schiff », « Bus » quelle que soit la
//  langue. Voir « Pour plus tard : la langue des requêtes OJP » dans Notes-InfoTrafic.md.
//

import Foundation

public enum OJPLanguage {
    /// Les langues de l'app ; une autre retombe sur le français.
    static let supported = ["fr", "de", "en"]

    /// La langue de l'app (« en-GB » compte pour « en »), sinon le français.
    public static var code: String {
        let preferred = Bundle.main.preferredLocalizations.first.map { String($0.prefix(2)).lowercased() }
        return preferred.flatMap { supported.contains($0) ? $0 : nil } ?? "fr"
    }

    /// Le contexte d'une `siri:ServiceRequest`, à placer avant son `RequestTimestamp`.
    static func contextXML(language: String = code) -> String {
        "<siri:ServiceRequestContext><siri:Language>\(language)</siri:Language></siri:ServiceRequestContext>"
    }
}
