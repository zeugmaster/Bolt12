# Bolt12

A Swift decoder for BOLT #12 Lightning offers, invoice requests, and invoices.

## Scope

- Parses `lno1`, `lnr1`, and `lni1` BOLT12 strings.
- Accepts optional `lightning:` URI prefixes.
- Handles BOLT12 `+` continuation separators and following whitespace.
- Decodes the bech32-style payload without a trailing checksum, per BOLT12.
- Parses canonical TLV streams and exposes typed fields for common offer, invoice request, and invoice data.

This package does not perform payment execution or BOLT12 signature verification yet.

## Usage

```swift
import Bolt12

let message = try Bolt12Decoder.decode("lno1...")

switch message.kind {
case .offer:
    let offer = message.offer
    print(offer?.description)
case .invoiceRequest:
    let request = message.invoiceRequest
    print(request?.amountMsat)
case .invoice:
    let invoice = message.invoice
    print(invoice?.amountMsat)
}
```
