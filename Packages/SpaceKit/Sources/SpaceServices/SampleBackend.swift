import Foundation
import SpaceNetworking

/// Stands in for every backend, using the fixtures in this package. The example brand, UI tests
/// and screenshots use it. Changes last until the app closes.
public actor SampleBackend: HTTPTransport {
    private var documents: [String: Any] = [:]
    private let now: Date

    public init(now: Date = Date()) {
        self.now = now
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponse {
        guard let url = request.url else { throw URLError(.badURL) }
        let parts = url.path().split(separator: "/").map(String.init).filter { !["api", "v1", "me"].contains($0) }
        let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]

        if request.httpMethod == "GET" { return try read(parts, query: url.query() ?? "") }
        guard let answer = try change(request.httpMethod ?? "", parts, body) else { return HTTPResponse(status: 404) }
        return try HTTPResponse(status: 200, body: JSONSerialization.data(withJSONObject: answer))
    }

    private func read(_ parts: [String], query: String) throws -> HTTPResponse {
        if parts.last == "download" { return HTTPResponse(status: 200, body: Self.samplePDF) }
        if parts == ["jobs"] {
            var answer = try fixture("jobs")
            let printerJobs = try rows(fixture("printers"), "printers").compactMap { $0["job"] as? [String: Any] }
            if query.contains("mine=true") {
                answer["jobs"] = (rows(answer, "jobs") + printerJobs).filter {
                    ($0["owner"] as? [String: Any])?["id"] as? Int == 7
                }
            }
            return try HTTPResponse(status: 200, body: JSONSerialization.data(withJSONObject: answer))
        }
        let name = parts.joined(separator: "_").replacingOccurrences(of: ".json", with: "_public")
        guard let answer = try? fixture(name) else { return HTTPResponse(status: 404) }
        return try HTTPResponse(status: 200, body: JSONSerialization.data(withJSONObject: answer))
    }

    private func change(_ method: String, _ parts: [String], _ body: [String: Any]) throws -> [String: Any]? {
        let id = parts.dropFirst().first.flatMap(Int.init)
        switch (method, parts.first, parts.last) {
        case ("PUT", "jobs", "claim"):
            return try editJob(id) { job in
                job["claimed"] = true
                job["private"] = body["private"] ?? false
                job["owner"] = ["id": 7, "display_name": "Sample Member", "username": "sample"]
                job["actions"] = ["can_claim": false, "can_release_claim": true, "can_clear": true]
            }
        case ("DELETE", "jobs", "claim"):
            return try editJob(id) { job in
                job["claimed"] = false
                job["private"] = false
                job["owner"] = NSNull()
                job["actions"] = ["can_claim": true, "can_release_claim": false, "can_clear": true]
            }
        case ("POST", "jobs", "clearance"):
            return try editJob(id) { job in
                if job["status"] as? String != "finished" { job["status"] = "cancelled" }
                job["clearance"] = ["cleared_at": stamp(0), "outcome": body["outcome"] ?? "success"]
                job["actions"] = ["can_claim": false, "can_release_claim": false, "can_clear": false]
            }
        case ("POST", "occurrences", "rsvp"), ("DELETE", "occurrences", "rsvp"):
            let going = method == "POST"
            try editRows("occurrences", "occurrences", id: id) { row in
                var rsvp = row["rsvp"] as? [String: Any] ?? [:]
                rsvp["mine"] = going ? "going" : NSNull()
                rsvp["can_rsvp"] = !going
                rsvp["can_cancel"] = going
                rsvp["spots_left"] = (rsvp["spots_left"] as? Int ?? 1) + (going ? -1 : 1)
                row["rsvp"] = rsvp
            }
            return [:]
        case (_, "parking", _):
            try changeParking(method, parts, body)
            return [:]
        case ("POST", "messages", "read"):
            try editRows("messages", "data", id: id) { $0["read_at"] = stamp(0) }
            return [:]
        case ("POST", "messages", _), ("POST", "printers", "problems"), (_, "devices", _):
            return [:]
        default:
            return nil
        }
    }

    private func changeParking(_: String, _ parts: [String], _ body: [String: Any]) throws {
        let id = parts.dropFirst(2).first.flatMap(Int.init)
        if parts.count == 2 {
            var answer = try fixture("parking_notices")
            var notice = body
            notice.merge([
                "id": 900 + rows(answer, "data").count, "notice_type": "permit", "status": "active",
                "requires_admin_clearance": false,
            ]) { $1 }
            answer["data"] = rows(answer, "data") + [notice]
            documents["parking_notices"] = answer
            return
        }
        try editRows("parking_notices", "data", id: id) { row in
            switch parts.last {
            case "close": row["status"] = "cleared"
            case "request_clearance": row["clearance_requested_at"] = stamp(0)
            default:
                row.merge(body) { $1 }
                row["status"] = "active"
            }
        }
    }

    // MARK: Fixtures

    private func fixture(_ name: String) throws -> [String: Any] {
        if let loaded = documents[name] as? [String: Any] { return loaded }
        let data = try Data(Self.text(of: name, now: now).utf8)
        guard let answer = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        documents[name] = answer
        return answer
    }

    /// Fixture text with each `"@+90"` replaced by the time that many minutes from `now`.
    static func text(of name: String, now: Date) throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try String(contentsOf: url, encoding: .utf8).replacing(/@([+-]\d+)/) { match in
            now.addingTimeInterval((Double(match.1) ?? 0) * 60).formatted(.iso8601)
        }
    }

    private func stamp(_ minutes: Double) -> String { now.addingTimeInterval(minutes * 60).formatted(.iso8601) }

    private func rows(_ answer: [String: Any], _ key: String) -> [[String: Any]] {
        answer[key] as? [[String: Any]] ?? []
    }

    private func editRows(_ name: String, _ key: String, id: Int?, _ edit: (inout [String: Any]) -> Void) throws {
        var answer = try fixture(name)
        answer[key] = rows(answer, key).map { row in
            var row = row
            if row["id"] as? Int == id { edit(&row) }
            return row
        }
        documents[name] = answer
    }

    private func editJob(_ id: Int?, _ edit: (inout [String: Any]) -> Void) throws -> [String: Any]? {
        var changed: [String: Any]?
        for (name, key) in [("printers", "printers"), ("jobs", "jobs")] {
            var answer = try fixture(name)
            answer[key] = rows(answer, key).map { row in
                var row = row
                var job = name == "printers" ? row["job"] as? [String: Any] ?? [:] : row
                guard job["id"] as? Int == id else { return row }
                edit(&job)
                changed = job
                if name == "printers" { row["job"] = job } else { row = job }
                return row
            }
            documents[name] = answer
        }
        return changed.map { ["job": $0] }
    }

    /// The smallest useful PDF: one page that says what it is.
    private static let samplePDF = Data("""
    %PDF-1.4
    1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj
    2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj
    3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 400 300]/Contents 4 0 R\
    /Resources<</Font<</F1 5 0 R>>>>>>endobj
    4 0 obj<</Length 52>>stream
    BT /F1 24 Tf 40 150 Td (This is a sample document) Tj ET
    endstream endobj
    5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj
    trailer<</Root 1 0 R>>
    """.utf8)
}
