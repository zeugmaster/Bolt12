import XCTest
@testable import Bolt12

final class Bolt12Tests: XCTestCase {
    func testDecodeSimpleOffer() throws {
        let nodeID = Data([0x02] + Array(repeating: 0x11, count: 32))
        let bytes = tlv([
            (8, Data([0x03, 0xe8])),
            (10, Data("coffee".utf8)),
            (14, Data([0x65, 0x53, 0xf1, 0x00])),
            (18, Data("merchant.example".utf8)),
            (22, nodeID)
        ])
        let encoded = encodeBolt12(hrp: "lno", bytes: bytes)

        let offer = try Bolt12Decoder.decodeOffer(encoded)

        XCTAssertEqual(offer.amount, 1_000)
        XCTAssertEqual(offer.description, "coffee")
        XCTAssertEqual(offer.absoluteExpiry, 1_700_000_000)
        XCTAssertEqual(offer.issuer, "merchant.example")
        XCTAssertEqual(offer.issuerID, nodeID)
        XCTAssertFalse(offer.isExpired(at: 1_699_999_999))
        XCTAssertTrue(offer.isExpired(at: 1_700_000_001))
    }

    func testDecodeSimpleInvoice() throws {
        let payerID = Data([0x02] + Array(repeating: 0x22, count: 32))
        let paymentHash = Data(Array(repeating: 0x33, count: 32))
        let nodeID = Data([0x03] + Array(repeating: 0x44, count: 32))
        let signature = Data(Array(repeating: 0x55, count: 64))
        let bytes = tlv([
            (0, Data([0xaa, 0xbb])),
            (82, Data([0x0f, 0xa0])),
            (88, payerID),
            (164, Data([0x65, 0x53, 0xf1, 0x00])),
            (166, Data([0x0e, 0x10])),
            (168, paymentHash),
            (170, Data([0x0f, 0xa0])),
            (176, nodeID),
            (240, signature)
        ])
        let encoded = encodeBolt12(hrp: "lni", bytes: bytes)

        let invoice = try Bolt12Decoder.decodeInvoice(encoded)

        XCTAssertEqual(invoice.invoiceRequest.metadata, Data([0xaa, 0xbb]))
        XCTAssertEqual(invoice.invoiceRequest.amountMsat, 4_000)
        XCTAssertEqual(invoice.invoiceRequest.payerID, payerID)
        XCTAssertEqual(invoice.createdAt, 1_700_000_000)
        XCTAssertEqual(invoice.relativeExpiry, 3_600)
        XCTAssertEqual(invoice.paymentHash, paymentHash)
        XCTAssertEqual(invoice.amountMsat, 4_000)
        XCTAssertEqual(invoice.amountSatoshis, 4)
        XCTAssertEqual(invoice.nodeID, nodeID)
        XCTAssertEqual(invoice.signature, signature)
        XCTAssertFalse(invoice.isExpired(at: 1_700_003_600))
        XCTAssertTrue(invoice.isExpired(at: 1_700_003_601))
    }

    func testOfficialFormatStringVectors() throws {
        let valid = "lno1pqps7sjqpgtyzm3qv4uxzmtsd3jjqer9wd3hy6tsw35k7msjzfpy7nz5yqcnygrfdej82um5wf5k2uckyypwa3eyt44h6txtxquqh7lz5djge4afgfjn7k4rgrkuag0jsd5xvxg"
        let uppercase = valid.uppercased()
        let joined = "lno1pqps7sjqpgt+ yzm3qv4uxzmtsd3jjqer9wd3hy6tsw3+ 5k7msjzfpy7nz5yqcn+\nygrfdej82um5wf5k2uckyypwa3eyt44h6txtxquqh7lz5djge4afgfjn7k4rgrkuag0jsd+\r\n 5xvxg"

        XCTAssertNoThrow(try Bolt12Decoder.decode(valid))
        XCTAssertNoThrow(try Bolt12Decoder.decode(uppercase))
        XCTAssertNoThrow(try Bolt12Decoder.decode(joined))
    }

    func testOfficialFormatStringInvalidVectors() {
        let mixed = "LnO1PqPs7sJqPgTyZm3qV4UxZmTsD3JjQeR9Wd3hY6TsW35k7mSjZfPy7nZ5YqCnYgRfDeJ82uM5Wf5k2uCkYyPwA3EyT44h6tXtXqUqH7Lz5dJgE4AfGfJn7k4rGrKuAg0jSd5xVxG"
        let trailingPlus = "lno1pqps7sjqpgtyzm3qv4uxzmtsd3jjqer9wd3hy6tsw35k7msjzfpy7nz5yqcnygrfdej82um5wf5k2uckyypwa3eyt44h6txtxquqh7lz5djge4afgfjn7k4rgrkuag0jsd5xvxg+"
        let leadingPlus = "+lno1pqps7sjqpgtyzm3qv4uxzmtsd3jjqer9wd3hy6tsw35k7msjzfpy7nz5yqcnygrfdej82um5wf5k2uckyypwa3eyt44h6txtxquqh7lz5djge4afgfjn7k4rgrkuag0jsd5xvxg"
        let doublePlus = "ln++o1pqps7sjqpgtyzm3qv4uxzmtsd3jjqer9wd3hy6tsw35k7msjzfpy7nz5yqcnygrfdej82um5wf5k2uckyypwa3eyt44h6txtxquqh7lz5djge4afgfjn7k4rgrkuag0jsd5xvxg"

        XCTAssertThrowsError(try Bolt12Decoder.decode(mixed)) { error in
            XCTAssertEqual(error as? Bolt12Error, .mixedCase)
        }
        XCTAssertThrowsError(try Bolt12Decoder.decode(trailingPlus)) { error in
            XCTAssertEqual(error as? Bolt12Error, .invalidContinuation)
        }
        XCTAssertThrowsError(try Bolt12Decoder.decode(leadingPlus)) { error in
            XCTAssertEqual(error as? Bolt12Error, .invalidContinuation)
        }
        XCTAssertThrowsError(try Bolt12Decoder.decode(doublePlus)) { error in
            XCTAssertEqual(error as? Bolt12Error, .invalidContinuation)
        }
    }

    func testRejectsOutOfOrderTLVRecords() {
        let encoded = encodeBolt12(hrp: "lno", bytes: tlv([
            (10, Data("coffee".utf8)),
            (8, Data([1]))
        ]))

        XCTAssertThrowsError(try Bolt12Decoder.decode(encoded)) { error in
            XCTAssertEqual(error as? Bolt12Error, .tlvOutOfOrder(previous: 10, current: 8))
        }
    }

    func testLightningPrefix() throws {
        let encoded = encodeBolt12(hrp: "lno", bytes: tlv([
            (10, Data("coffee".utf8))
        ]))

        let decoded = try Bolt12Decoder.decode("lightning:\(encoded)")

        XCTAssertEqual(decoded.kind, .offer)
    }

    private func tlv(_ records: [(UInt64, Data)]) -> Data {
        var result = Data()
        for (type, value) in records {
            result.append(bigSize(type))
            result.append(bigSize(UInt64(value.count)))
            result.append(value)
        }
        return result
    }

    private func bigSize(_ value: UInt64) -> Data {
        if value < 0xfd {
            return Data([UInt8(value)])
        }
        if value <= 0xffff {
            return Data([0xfd, UInt8(value >> 8), UInt8(value)])
        }
        if value <= 0xffff_ffff {
            return Data([0xfe, UInt8(value >> 24), UInt8(value >> 16), UInt8(value >> 8), UInt8(value)])
        }
        return Data([
            0xff,
            UInt8(value >> 56),
            UInt8(value >> 48),
            UInt8(value >> 40),
            UInt8(value >> 32),
            UInt8(value >> 24),
            UInt8(value >> 16),
            UInt8(value >> 8),
            UInt8(value)
        ])
    }

    private func encodeBolt12(hrp: String, bytes: Data) -> String {
        let charset = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")
        let words = convertBits(data: Array(bytes), fromBits: 8, toBits: 5, pad: true)
        return hrp + "1" + String(words.map { charset[Int($0)] })
    }

    private func convertBits(data: [UInt8], fromBits: Int, toBits: Int, pad: Bool) -> [UInt8] {
        var accumulator: UInt32 = 0
        var bits = 0
        var result: [UInt8] = []
        let maxValue = UInt32((1 << toBits) - 1)

        for value in data {
            accumulator = (accumulator << fromBits) | UInt32(value)
            bits += fromBits
            while bits >= toBits {
                bits -= toBits
                result.append(UInt8((accumulator >> bits) & maxValue))
            }
        }

        if pad, bits > 0 {
            result.append(UInt8((accumulator << (toBits - bits)) & maxValue))
        }

        return result
    }
}
