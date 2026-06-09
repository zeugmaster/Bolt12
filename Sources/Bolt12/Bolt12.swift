import Foundation
import Bech32Swift

public enum Bolt12MessageKind: String, Sendable {
    case offer
    case invoiceRequest
    case invoice

    public var humanReadablePart: String {
        switch self {
        case .offer: return "lno"
        case .invoiceRequest: return "lnr"
        case .invoice: return "lni"
        }
    }

    public var tlvStreamName: String {
        switch self {
        case .offer: return "offer"
        case .invoiceRequest: return "invoice_request"
        case .invoice: return "invoice"
        }
    }

    static func from(hrp: String) throws -> Bolt12MessageKind {
        switch hrp {
        case "lno": return .offer
        case "lnr": return .invoiceRequest
        case "lni": return .invoice
        default: throw Bolt12Error.unsupportedHumanReadablePart(hrp)
        }
    }
}

public enum Bolt12Error: Error, Equatable, LocalizedError {
    case emptyInput
    case mixedCase
    case invalidContinuation
    case invalidCharacter(Character)
    case missingSeparator
    case unsupportedHumanReadablePart(String)
    case invalidBech32Data
    case truncatedBigSize
    case nonCanonicalBigSize
    case tlvLengthExceedsRemaining
    case tlvOutOfOrder(previous: UInt64, current: UInt64)
    case invalidField(String)
    case typeMismatch(expected: Bolt12MessageKind, actual: Bolt12MessageKind)

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "Empty BOLT12 string"
        case .mixedCase:
            return "BOLT12 string contains mixed case characters"
        case .invalidContinuation:
            return "Invalid BOLT12 continuation marker"
        case .invalidCharacter(let character):
            return "Invalid BOLT12 character: '\(character)'"
        case .missingSeparator:
            return "BOLT12 string missing separator"
        case .unsupportedHumanReadablePart(let hrp):
            return "Unsupported BOLT12 human-readable part: \(hrp)"
        case .invalidBech32Data:
            return "Invalid BOLT12 bech32-style data"
        case .truncatedBigSize:
            return "Truncated BOLT12 BigSize value"
        case .nonCanonicalBigSize:
            return "Non-canonical BOLT12 BigSize value"
        case .tlvLengthExceedsRemaining:
            return "BOLT12 TLV length exceeds remaining data"
        case .tlvOutOfOrder(let previous, let current):
            return "BOLT12 TLV records are not in ascending order: \(previous) before \(current)"
        case .invalidField(let message):
            return "Invalid BOLT12 field: \(message)"
        case .typeMismatch(let expected, let actual):
            return "Expected \(expected.rawValue), got \(actual.rawValue)"
        }
    }
}

public struct Bolt12TLVRecord: Equatable, Sendable {
    public let type: UInt64
    public let value: Data
    public let encoded: Data

    public var length: Int { value.count }
    public var name: String { Bolt12Field.name(for: type) }

    public init(type: UInt64, value: Data, encoded: Data) {
        self.type = type
        self.value = value
        self.encoded = encoded
    }
}

public enum Bolt12FieldValue: Equatable, Sendable {
    case unsignedInteger(UInt64)
    case string(String)
    case bytes(Data)
    case hashes([Data])
    case point(Data)
    case bip353Name(name: String, domain: String)
    case signature(Data)
}

public struct Bolt12Field: Equatable, Sendable {
    public let type: UInt64
    public let name: String
    public let value: Bolt12FieldValue
    public let rawValue: Data

    public init(type: UInt64, name: String, value: Bolt12FieldValue, rawValue: Data) {
        self.type = type
        self.name = name
        self.value = value
        self.rawValue = rawValue
    }

    public static func name(for type: UInt64) -> String {
        switch type {
        case 0: return "invreq_metadata"
        case 2: return "offer_chains"
        case 4: return "offer_metadata"
        case 6: return "offer_currency"
        case 8: return "offer_amount"
        case 10: return "offer_description"
        case 12: return "offer_features"
        case 14: return "offer_absolute_expiry"
        case 16: return "offer_paths"
        case 18: return "offer_issuer"
        case 20: return "offer_quantity_max"
        case 22: return "offer_issuer_id"
        case 80: return "invreq_chain"
        case 82: return "invreq_amount"
        case 84: return "invreq_features"
        case 86: return "invreq_quantity"
        case 88: return "invreq_payer_id"
        case 89: return "invreq_payer_note"
        case 90: return "invreq_paths"
        case 91: return "invreq_bip_353_name"
        case 160: return "invoice_paths"
        case 162: return "invoice_blindedpay"
        case 164: return "invoice_created_at"
        case 166: return "invoice_relative_expiry"
        case 168: return "invoice_payment_hash"
        case 170: return "invoice_amount"
        case 172: return "invoice_fallbacks"
        case 174: return "invoice_features"
        case 176: return "invoice_node_id"
        case 240: return "signature"
        default: return "unknown_\(type)"
        }
    }
}

public struct Bolt12Message: Equatable, Sendable {
    public let originalString: String
    public let normalizedString: String
    public let kind: Bolt12MessageKind
    public let records: [Bolt12TLVRecord]
    public let fields: [Bolt12Field]

    public var offer: Bolt12Offer? {
        guard kind == .offer else { return nil }
        return Bolt12Offer(message: self)
    }

    public var invoiceRequest: Bolt12InvoiceRequest? {
        guard kind == .invoiceRequest else { return nil }
        return Bolt12InvoiceRequest(message: self)
    }

    public var invoice: Bolt12Invoice? {
        guard kind == .invoice else { return nil }
        return Bolt12Invoice(message: self)
    }
}

public struct Bolt12Offer: Equatable, Sendable {
    public let message: Bolt12Message
    public let chains: [Data]?
    public let metadata: Data?
    public let currency: String?
    public let amount: UInt64?
    public let description: String?
    public let features: Data?
    public let absoluteExpiry: UInt64?
    public let paths: Data?
    public let issuer: String?
    public let quantityMax: UInt64?
    public let issuerID: Data?

    public init(message: Bolt12Message) {
        self.message = message
        let lookup = Bolt12FieldLookup(message.records)
        self.chains = try? lookup.hashes(type: 2)
        self.metadata = lookup.data(type: 4)
        self.currency = try? lookup.string(type: 6)
        self.amount = try? lookup.truncatedUInt(type: 8, maxBytes: 8)
        self.description = try? lookup.string(type: 10)
        self.features = lookup.data(type: 12)
        self.absoluteExpiry = try? lookup.truncatedUInt(type: 14, maxBytes: 8)
        self.paths = lookup.data(type: 16)
        self.issuer = try? lookup.string(type: 18)
        self.quantityMax = try? lookup.truncatedUInt(type: 20, maxBytes: 8)
        self.issuerID = lookup.data(type: 22)
    }

    public func isExpired(at timestamp: UInt64 = UInt64(Date().timeIntervalSince1970)) -> Bool {
        guard let absoluteExpiry else { return false }
        return timestamp > absoluteExpiry
    }
}

public struct Bolt12InvoiceRequest: Equatable, Sendable {
    public let message: Bolt12Message
    public let metadata: Data?
    public let offer: Bolt12Offer
    public let chain: Data?
    public let amountMsat: UInt64?
    public let features: Data?
    public let quantity: UInt64?
    public let payerID: Data?
    public let payerNote: String?
    public let paths: Data?
    public let bip353Name: String?
    public let bip353Domain: String?
    public let signature: Data?

    public init(message: Bolt12Message) {
        self.message = message
        let lookup = Bolt12FieldLookup(message.records)
        self.metadata = lookup.data(type: 0)
        self.offer = Bolt12Offer(message: message)
        self.chain = lookup.data(type: 80)
        self.amountMsat = try? lookup.truncatedUInt(type: 82, maxBytes: 8)
        self.features = lookup.data(type: 84)
        self.quantity = try? lookup.truncatedUInt(type: 86, maxBytes: 8)
        self.payerID = lookup.data(type: 88)
        self.payerNote = try? lookup.string(type: 89)
        self.paths = lookup.data(type: 90)
        if case let .bip353Name(name, domain)? = try? lookup.fieldValue(type: 91) {
            self.bip353Name = name
            self.bip353Domain = domain
        } else {
            self.bip353Name = nil
            self.bip353Domain = nil
        }
        self.signature = lookup.data(type: 240)
    }
}

public struct Bolt12Invoice: Equatable, Sendable {
    public let message: Bolt12Message
    public let invoiceRequest: Bolt12InvoiceRequest
    public let paths: Data?
    public let blindedPay: Data?
    public let createdAt: UInt64?
    public let relativeExpiry: UInt64?
    public let paymentHash: Data?
    public let amountMsat: UInt64?
    public let fallbacks: Data?
    public let features: Data?
    public let nodeID: Data?
    public let signature: Data?

    public var amountSatoshis: UInt64? {
        amountMsat.map { $0 / 1_000 }
    }

    public init(message: Bolt12Message) {
        self.message = message
        let lookup = Bolt12FieldLookup(message.records)
        self.invoiceRequest = Bolt12InvoiceRequest(message: message)
        self.paths = lookup.data(type: 160)
        self.blindedPay = lookup.data(type: 162)
        self.createdAt = try? lookup.truncatedUInt(type: 164, maxBytes: 8)
        self.relativeExpiry = try? lookup.truncatedUInt(type: 166, maxBytes: 4)
        self.paymentHash = lookup.data(type: 168)
        self.amountMsat = try? lookup.truncatedUInt(type: 170, maxBytes: 8)
        self.fallbacks = lookup.data(type: 172)
        self.features = lookup.data(type: 174)
        self.nodeID = lookup.data(type: 176)
        self.signature = lookup.data(type: 240)
    }

    public func isExpired(at timestamp: UInt64 = UInt64(Date().timeIntervalSince1970)) -> Bool {
        guard let createdAt else { return false }
        let expiry = relativeExpiry ?? 7_200
        let expiryTime = createdAt.addingReportingOverflow(expiry)
        guard !expiryTime.overflow else { return false }
        return timestamp > expiryTime.partialValue
    }
}

public enum Bolt12Decoder {
    private static let charset = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")
    private static let charsetMap: [Character: UInt8] = {
        Dictionary(uniqueKeysWithValues: charset.enumerated().map { ($0.element, UInt8($0.offset)) })
    }()

    public static func decode(_ string: String) throws -> Bolt12Message {
        let normalized = try normalize(string)
        guard !normalized.isEmpty else {
            throw Bolt12Error.emptyInput
        }

        let separator = normalized.index(normalized.startIndex, offsetBy: 3, limitedBy: normalized.endIndex)
        guard let separator, separator < normalized.endIndex, normalized[separator] == "1" else {
            throw Bolt12Error.missingSeparator
        }

        let hrp = String(normalized[..<separator])
        let kind = try Bolt12MessageKind.from(hrp: hrp)
        let dataStart = normalized.index(after: separator)
        guard dataStart < normalized.endIndex else {
            throw Bolt12Error.invalidBech32Data
        }

        let words = try normalized[dataStart...].map { character -> UInt8 in
            guard let value = charsetMap[character] else {
                throw Bolt12Error.invalidCharacter(character)
            }
            return value
        }

        let bytes: [UInt8]
        do {
            bytes = try Bech32Utilities.convertBits(data: words, fromBits: 5, toBits: 8, pad: false)
        } catch {
            throw Bolt12Error.invalidBech32Data
        }

        let records = try parseTLVRecords(Data(bytes))
        let fields = try records.map { record in
            Bolt12Field(
                type: record.type,
                name: record.name,
                value: try Bolt12FieldLookup.fieldValue(for: record),
                rawValue: record.value
            )
        }

        return Bolt12Message(
            originalString: string,
            normalizedString: normalized,
            kind: kind,
            records: records,
            fields: fields
        )
    }

    public static func decodeOffer(_ string: String) throws -> Bolt12Offer {
        let message = try decode(string)
        guard message.kind == .offer, let offer = message.offer else {
            throw Bolt12Error.typeMismatch(expected: .offer, actual: message.kind)
        }
        return offer
    }

    public static func decodeInvoiceRequest(_ string: String) throws -> Bolt12InvoiceRequest {
        let message = try decode(string)
        guard message.kind == .invoiceRequest, let invoiceRequest = message.invoiceRequest else {
            throw Bolt12Error.typeMismatch(expected: .invoiceRequest, actual: message.kind)
        }
        return invoiceRequest
    }

    public static func decodeInvoice(_ string: String) throws -> Bolt12Invoice {
        let message = try decode(string)
        guard message.kind == .invoice, let invoice = message.invoice else {
            throw Bolt12Error.typeMismatch(expected: .invoice, actual: message.kind)
        }
        return invoice
    }

    static func normalize(_ string: String) throws -> String {
        var input = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if input.lowercased().hasPrefix("lightning:") {
            input.removeFirst("lightning:".count)
        }
        guard !input.isEmpty else {
            throw Bolt12Error.emptyInput
        }

        let characters = Array(input)
        var output: [Character] = []
        var index = 0

        while index < characters.count {
            let character = characters[index]
            if character == "+" {
                guard !output.isEmpty else {
                    throw Bolt12Error.invalidContinuation
                }
                index += 1
                while index < characters.count, characters[index].isWhitespace {
                    index += 1
                }
                guard index < characters.count,
                      characters[index] != "+",
                      !characters[index].isWhitespace else {
                    throw Bolt12Error.invalidContinuation
                }
                continue
            }
            if character.isWhitespace {
                throw Bolt12Error.invalidCharacter(character)
            }
            output.append(character)
            index += 1
        }

        let joined = String(output)
        let hasLower = joined.contains(where: { $0.isLowercase })
        let hasUpper = joined.contains(where: { $0.isUppercase })
        if hasLower && hasUpper {
            throw Bolt12Error.mixedCase
        }
        return joined.lowercased()
    }

    static func parseTLVRecords(_ data: Data) throws -> [Bolt12TLVRecord] {
        let bytes = Array(data)
        var index = 0
        var records: [Bolt12TLVRecord] = []
        var previousType: UInt64?

        while index < bytes.count {
            let recordStart = index
            let type = try readBigSize(bytes, index: &index)
            let length = try readBigSize(bytes, index: &index)
            guard length <= UInt64(bytes.count - index) else {
                throw Bolt12Error.tlvLengthExceedsRemaining
            }
            if let previousType, type <= previousType {
                throw Bolt12Error.tlvOutOfOrder(previous: previousType, current: type)
            }

            let valueStart = index
            index += Int(length)
            let value = Data(bytes[valueStart..<index])
            let encoded = Data(bytes[recordStart..<index])
            records.append(Bolt12TLVRecord(type: type, value: value, encoded: encoded))
            previousType = type
        }

        return records
    }

    static func readBigSize(_ bytes: [UInt8], index: inout Int) throws -> UInt64 {
        guard index < bytes.count else {
            throw Bolt12Error.truncatedBigSize
        }
        let first = bytes[index]
        index += 1

        switch first {
        case 0..<0xfd:
            return UInt64(first)
        case 0xfd:
            let value = try readFixedUInt(bytes, index: &index, count: 2)
            guard value >= 0xfd else { throw Bolt12Error.nonCanonicalBigSize }
            return value
        case 0xfe:
            let value = try readFixedUInt(bytes, index: &index, count: 4)
            guard value >= 0x1_0000 else { throw Bolt12Error.nonCanonicalBigSize }
            return value
        case 0xff:
            let value = try readFixedUInt(bytes, index: &index, count: 8)
            guard value >= 0x1_0000_0000 else { throw Bolt12Error.nonCanonicalBigSize }
            return value
        default:
            throw Bolt12Error.truncatedBigSize
        }
    }

    private static func readFixedUInt(_ bytes: [UInt8], index: inout Int, count: Int) throws -> UInt64 {
        guard bytes.count - index >= count else {
            throw Bolt12Error.truncatedBigSize
        }
        var value: UInt64 = 0
        for _ in 0..<count {
            value = (value << 8) | UInt64(bytes[index])
            index += 1
        }
        return value
    }
}

public extension String {
    func decodeBolt12() throws -> Bolt12Message {
        try Bolt12Decoder.decode(self)
    }
}

struct Bolt12FieldLookup {
    private let recordsByType: [UInt64: Bolt12TLVRecord]

    init(_ records: [Bolt12TLVRecord]) {
        self.recordsByType = Dictionary(uniqueKeysWithValues: records.map { ($0.type, $0) })
    }

    func data(type: UInt64) -> Data? {
        recordsByType[type]?.value
    }

    func string(type: UInt64) throws -> String? {
        guard let data = data(type: type) else { return nil }
        guard let string = String(data: data, encoding: .utf8) else {
            throw Bolt12Error.invalidField("\(Bolt12Field.name(for: type)) is not valid UTF-8")
        }
        return string
    }

    func hashes(type: UInt64) throws -> [Data]? {
        guard let data = data(type: type) else { return nil }
        guard data.count > 0, data.count % 32 == 0 else {
            throw Bolt12Error.invalidField("\(Bolt12Field.name(for: type)) must contain one or more 32-byte hashes")
        }
        return stride(from: 0, to: data.count, by: 32).map { offset in
            Data(data[offset..<offset + 32])
        }
    }

    func truncatedUInt(type: UInt64, maxBytes: Int) throws -> UInt64? {
        guard let data = data(type: type) else { return nil }
        return try Self.truncatedUInt(data, maxBytes: maxBytes, fieldName: Bolt12Field.name(for: type))
    }

    func fieldValue(type: UInt64) throws -> Bolt12FieldValue? {
        guard let record = recordsByType[type] else { return nil }
        return try Self.fieldValue(for: record)
    }

    static func fieldValue(for record: Bolt12TLVRecord) throws -> Bolt12FieldValue {
        switch record.type {
        case 2:
            guard record.value.count > 0, record.value.count % 32 == 0 else {
                throw Bolt12Error.invalidField("offer_chains must contain one or more 32-byte hashes")
            }
            let hashes = stride(from: 0, to: record.value.count, by: 32).map { offset in
                Data(record.value[offset..<offset + 32])
            }
            return .hashes(hashes)
        case 6, 10, 18, 89:
            guard let string = String(data: record.value, encoding: .utf8) else {
                throw Bolt12Error.invalidField("\(record.name) is not valid UTF-8")
            }
            return .string(string)
        case 8, 14, 20, 82, 86, 164, 170:
            return .unsignedInteger(try truncatedUInt(record.value, maxBytes: 8, fieldName: record.name))
        case 166:
            return .unsignedInteger(try truncatedUInt(record.value, maxBytes: 4, fieldName: record.name))
        case 22, 88, 176:
            guard record.value.count == 33 else {
                throw Bolt12Error.invalidField("\(record.name) must be a 33-byte compressed point")
            }
            return .point(record.value)
        case 80, 168:
            guard record.value.count == 32 else {
                throw Bolt12Error.invalidField("\(record.name) must be 32 bytes")
            }
            return .bytes(record.value)
        case 91:
            return try bip353Name(record.value)
        case 240:
            guard record.value.count == 64 else {
                throw Bolt12Error.invalidField("signature must be 64 bytes")
            }
            return .signature(record.value)
        default:
            return .bytes(record.value)
        }
    }

    static func truncatedUInt(_ data: Data, maxBytes: Int, fieldName: String) throws -> UInt64 {
        guard data.count <= maxBytes else {
            throw Bolt12Error.invalidField("\(fieldName) exceeds \(maxBytes) bytes")
        }
        if data.count > 1, data.first == 0 {
            throw Bolt12Error.invalidField("\(fieldName) is not minimally encoded")
        }
        var value: UInt64 = 0
        for byte in data {
            value = (value << 8) | UInt64(byte)
        }
        return value
    }

    static func bip353Name(_ data: Data) throws -> Bolt12FieldValue {
        let bytes = Array(data)
        guard bytes.count >= 2 else {
            throw Bolt12Error.invalidField("invreq_bip_353_name is too short")
        }
        let nameLength = Int(bytes[0])
        guard bytes.count >= 1 + nameLength + 1 else {
            throw Bolt12Error.invalidField("invreq_bip_353_name name length exceeds field")
        }
        let nameStart = 1
        let nameEnd = nameStart + nameLength
        let domainLength = Int(bytes[nameEnd])
        let domainStart = nameEnd + 1
        let domainEnd = domainStart + domainLength
        guard domainEnd == bytes.count else {
            throw Bolt12Error.invalidField("invreq_bip_353_name domain length does not match field")
        }
        guard let name = String(data: Data(bytes[nameStart..<nameEnd]), encoding: .utf8),
              let domain = String(data: Data(bytes[domainStart..<domainEnd]), encoding: .utf8) else {
            throw Bolt12Error.invalidField("invreq_bip_353_name is not valid UTF-8")
        }
        return .bip353Name(name: name, domain: domain)
    }
}
