import Foundation

/// A list that skips rows it cannot read, so one unexpected row does not lose the rest.
public struct LossyArray<Element: Decodable & Sendable>: Decodable, Sendable {
    public let elements: [Element]

    private struct Skipped: Decodable {}

    public init(from decoder: Decoder) throws {
        var list = try decoder.unkeyedContainer()
        var found: [Element] = []
        while !list.isAtEnd {
            if let element = try? list.decode(Element.self) {
                found.append(element)
            } else {
                _ = try list.decode(Skipped.self)
            }
        }
        elements = found
    }
}

/// An enum from a server that may gain values later.
public protocol OpenEnum: RawRepresentable, Decodable, Sendable where RawValue == String {
    static var unknown: Self { get }
}

public extension OpenEnum {
    init(from decoder: Decoder) throws {
        self = try Self(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}
