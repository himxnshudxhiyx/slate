import Foundation

/// Decodables for the slice of OpenProject's HAL+JSON API that Slate uses.
/// Linked resources carry their own title, so one work-package fetch is enough
/// to render type, status, priority and assignee without extra round trips.

struct OPLink: Decodable, Hashable {
    var href: String?
    var title: String?

    /// `/api/v3/statuses/7` → 7
    var id: Int? {
        guard let href, let last = href.split(separator: "/").last else { return nil }
        return Int(last)
    }
}

struct OPUser: Decodable {
    var id: Int
    var name: String
    var login: String?
}

struct OPProject: Decodable, Identifiable, Hashable {
    var id: Int
    var name: String
    var identifier: String?
    var active: Bool?
}

struct OPStatus: Decodable, Identifiable, Hashable {
    var id: Int
    var name: String
    var isClosed: Bool?
    var position: Int?
}


struct OPWorkPackage: Decodable, Identifiable, Hashable {
    var id: Int
    var subject: String
    var lockVersion: Int
    var percentageDone: Int?
    var startDate: String?
    var dueDate: String?
    var estimatedTime: String?
    var description: OPFormattable?
    var links: OPWorkPackageLinks

    enum CodingKeys: String, CodingKey {
        case id, subject, lockVersion, percentageDone, startDate, dueDate, estimatedTime, description
        case links = "_links"
    }

    var typeName: String { links.type?.title ?? "Work package" }
    var statusName: String { links.status?.title ?? "—" }
    var statusID: Int? { links.status?.id }
    var priorityName: String? { links.priority?.title }
    var assigneeName: String? { links.assignee?.title }
    var parentID: Int? { links.parent?.id }
    var projectID: Int? { links.project?.id }
    /// Instances name it "Bug", "UI Bug", "Bugfix"… so match loosely, like `OPTint`.
    var isBug: Bool { typeName.lowercased().contains("bug") }

    /// OpenProject sends durations as ISO 8601 ("PT4H30M").
    var estimatedMinutes: Int? { estimatedTime.flatMap(OPDuration.minutes(from:)) }
}

struct OPWorkPackageLinks: Decodable, Hashable {
    var type: OPLink?
    var status: OPLink?
    var priority: OPLink?
    var assignee: OPLink?
    var parent: OPLink?
    var project: OPLink?
}

struct OPFormattable: Decodable, Hashable {
    var raw: String?
}

/// `{"_embedded": {"elements": [...]}, "total": n}`
struct OPCollection<Element: Decodable>: Decodable {
    var total: Int?
    var count: Int?
    var pageSize: Int?
    var offset: Int?
    var embedded: Embedded

    struct Embedded: Decodable {
        var elements: [Element]
    }

    enum CodingKeys: String, CodingKey {
        case total, count, pageSize, offset
        case embedded = "_embedded"
    }

    var elements: [Element] { embedded.elements }
}

enum OPDuration {
    /// "PT4H30M" → 270
    static func minutes(from iso: String) -> Int? {
        guard iso.hasPrefix("PT") || iso.hasPrefix("P") else { return nil }
        var total = 0
        var number = ""
        var inTime = false
        for ch in iso.dropFirst() {
            switch ch {
            case "T": inTime = true; number = ""
            case "0"..."9", ".": number.append(ch)
            case "H": total += Int(Double(number) ?? 0) * 60; number = ""
            case "M": total += inTime ? Int(Double(number) ?? 0) : 0; number = ""
            case "D": total += Int(Double(number) ?? 0) * 24 * 60; number = ""
            default: number = ""
            }
        }
        return total
    }

}

/// `{"_type":"Error","errorIdentifier":"…","message":"…"}`
struct OPErrorPayload: Decodable {
    var errorIdentifier: String?
    var message: String?
}

/// A non-hierarchical link between two work packages (relates, blocks, …).
struct OPRelation: Decodable, Identifiable, Hashable {
    var id: Int
    var type: String
    var reverseType: String?
    var name: String?
    var description: String?
    var links: Links

    struct Links: Decodable, Hashable {
        var from: OPLink?
        var to: OPLink?
    }

    enum CodingKeys: String, CodingKey {
        case id, type, reverseType, name, description
        case links = "_links"
    }

    var fromID: Int? { links.from?.id }
    var toID: Int? { links.to?.id }

    /// The other end, seen from `id`.
    func counterpart(of workPackageID: Int) -> Int? {
        fromID == workPackageID ? toID : fromID
    }

    /// The label to show on the node you're looking at.
    func label(from workPackageID: Int) -> String {
        let raw = fromID == workPackageID ? type : (reverseType ?? type)
        return raw.replacingOccurrences(of: "partof", with: "part of")
    }
}
