import Foundation

/// Drops "airport" and "international" in the languages airports are named in, so a card shows the place only.
enum AirportName {
    private static let words: Set<String> = [
        "airport", "international", "intl", "airfield", "aerodrome",
        "aeroporto", "aeroporti", "aeropuerto", "aeroport", "aéroport", "aeroportul", "aeroportuario",
        "internacional", "internazionale", "internationale", "international", "internationaal", "internationell",
        "flughafen", "flugplatz", "lufthavn", "luchthaven", "flygplats", "lentoasema", "flugvöllur",
        "havalimanı", "havalimani", "havaalanı", "havaalani", "uluslararası", "uluslararasi",
        "lotnisko", "międzynarodowe", "letiště", "letisko", "mezinárodní", "repülőtér", "nemzetközi",
        "aerodrom", "aerodromul", "zračna", "luka", "međunarodna", "lidosta", "oro", "uostas", "lennujaam",
        "αεροδρόμιο", "аэропорт", "аеропорт", "международный", "міжнародний", "летище", "летиште",
        "مطار", "نمازگاه", "שדה", "תעופה", "ויאטיה"
    ]
    private static let suffixes = ["国際空港", "国际机场", "國際機場", "国際空港", "空港", "机场", "機場", "국제공항", "공항"]
    private static let connectors: Set<String> = ["di", "de", "do", "da", "du", "des", "del", "della", "van", "von", "of", "-", "–", "/"]

    static func short(_ name: String?) -> String? {
        guard var text = name?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        let original = text
        for suffix in suffixes where text.hasSuffix(suffix) {
            text.removeLast(suffix.count)
            break
        }
        var parts = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        parts.removeAll { words.contains($0.lowercased()) }
        while let first = parts.first, connectors.contains(first.lowercased()) { parts.removeFirst() }
        while let last = parts.last, connectors.contains(last.lowercased()) { parts.removeLast() }
        text = parts.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? original : text
    }
}
