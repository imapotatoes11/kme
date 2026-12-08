import Foundation

/// Terminal reads can split a marker or even a UTF-8 scalar. Keep payloads
/// in bytes until their closing marker arrives.
struct TerminalInput {
    enum Event {
        case keys(String)
        case paste(String)
        case graphicsReply(String)
    }

    private enum Packet {
        case paste, graphics

        var start: Data { Data((self == .paste ? "\u{1B}[200~" : "\u{1B}_G").utf8) }
        var end: Data { Data((self == .paste ? "\u{1B}[201~" : "\u{1B}\\").utf8) }
    }

    private var prefix = Data()
    private var packet: Packet?
    private var payload = Data()

    var hasPendingKeys: Bool { packet == nil && !prefix.isEmpty }

    mutating func flushPendingKeys() -> String {
        guard hasPendingKeys else { return "" }
        defer { prefix.removeAll() }
        return String(decoding: prefix, as: UTF8.self)
    }

    mutating func consume(_ bytes: Data) -> [Event] {
        var input = prefix
        prefix.removeAll()
        input.append(bytes)
        var events: [Event] = []
        while !input.isEmpty {
            let markers: [(Packet, Data)]
            if let packet {
                markers = [(packet, packet.end)]
            } else {
                markers = [(.paste, Packet.paste.start), (.graphics, Packet.graphics.start)]
            }
            let match = markers.compactMap { kind, marker in
                input.range(of: marker).map { (kind: kind, range: $0) }
            }.min { $0.range.lowerBound < $1.range.lowerBound }
            let end: Data.Index
            if let match {
                end = match.range.lowerBound
            } else {
                let overlap = markers.map { _, marker in
                    (1..<marker.count).reversed().first {
                        input.suffix($0).elementsEqual(marker.prefix($0))
                    } ?? 0
                }.max() ?? 0
                end = input.endIndex - overlap
                prefix = Data(input[end...])
            }

            let content = input[..<end]
            if packet != nil {
                payload.append(content)
            } else if !content.isEmpty, let keys = String(data: content, encoding: .utf8) {
                events.append(.keys(keys))
            }

            guard let match else {
                if packet == .graphics, payload.count > 4096 {
                    packet = nil
                    payload.removeAll()
                    prefix.removeAll()
                }
                break
            }
            if let packet {
                switch packet {
                case .paste: events.append(.paste(String(decoding: payload, as: UTF8.self)))
                case .graphics:
                    if payload.count <= 4096 {
                        events.append(.graphicsReply(String(decoding: payload, as: UTF8.self)))
                    }
                }
                self.packet = nil
                payload.removeAll()
            } else {
                packet = match.kind
            }
            input = input[match.range.upperBound...]
        }
        return events
    }
}
