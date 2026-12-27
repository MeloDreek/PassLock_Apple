import CryptoKit
import Foundation

/// A single RFC 6238 enrollment. Its encoded representation belongs in protected storage.
public struct KakaTOTP: Codable, Equatable, Identifiable, Sendable {
    public enum Algorithm: String, Codable, CaseIterable, Sendable {
        case sha1 = "SHA1"
        case sha256 = "SHA256"
        case sha512 = "SHA512"
    }

    public enum ValidationError: Error, Equatable {
        case invalidSecret, invalidLabel, invalidURI, unsupportedParameters
    }

    public let id: UUID
    public var issuer: String
    public var account: String
    public let algorithm: Algorithm
    public let digits: Int
    public let period: Int
    private let key: SymmetricKey

    public init(id: UUID = UUID(), issuer: String, account: String, secret: String,
                algorithm: Algorithm = .sha1, digits: Int = 6, period: Int = 30) throws {
        try self.init(id: id, issuer: issuer, account: account, key: Self.decodeBase32(secret),
                      algorithm: algorithm, digits: digits, period: period)
    }

    private init(id: UUID, issuer: String, account: String, key: Data,
                 algorithm: Algorithm, digits: Int, period: Int) throws {
        guard (10...128).contains(key.count) else { throw ValidationError.invalidSecret }
        guard digits == 6 || digits == 8, (1...3600).contains(period) else {
            throw ValidationError.unsupportedParameters
        }
        self.id = id
        self.issuer = try Self.label(issuer)
        self.account = try Self.label(account, required: true)
        self.key = SymmetricKey(data: key)
        self.algorithm = algorithm
        self.digits = digits
        self.period = period
    }

    private static func label(_ text: String, required: Bool = false) throws -> String {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !required || !value.isEmpty, value.utf8.count <= 256,
              value.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil else {
            throw ValidationError.invalidLabel
        }
        return value
    }

    /// Parse only the TOTP subset of the Key URI format, preserving literal '+' in email addresses.
    public init(uri: String) throws {
        let text = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= 4096, text.lowercased().hasPrefix("otpauth://totp/"),
              text.removingPercentEncoding != nil,
              let components = URLComponents(string: text), components.fragment == nil,
              let items = components.queryItems else { throw ValidationError.invalidURI }

        var values = [String: String]()
        for item in items {
            let name = item.name.lowercased()
            if name == "counter" || name == "encoder" { throw ValidationError.unsupportedParameters }
            guard ["secret", "issuer", "algorithm", "digits", "period"].contains(name) else { continue }
            guard let value = item.value, values[name] == nil else { throw ValidationError.invalidURI }
            values[name] = value
        }
        guard let secret = values["secret"] else { throw ValidationError.invalidSecret }
        let parts = components.path.dropFirst().split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { throw ValidationError.invalidLabel }
        let prefix = parts.count == 2 ? try Self.label(String(parts[0]), required: true) : ""
        let issuer = try Self.label(values["issuer"] ?? prefix)
        guard prefix.isEmpty || prefix.caseInsensitiveCompare(issuer) == .orderedSame else {
            throw ValidationError.invalidLabel
        }
        let account = try Self.label(String(parts.last ?? ""))
        let algorithmName = values["algorithm"]?.uppercased() ?? "SHA1"
        let digitsText = values["digits"] ?? "6"
        let periodText = values["period"] ?? "30"
        guard let algorithm = Algorithm(rawValue: algorithmName.replacingOccurrences(of: "SHA-", with: "SHA")),
              digitsText == "6" || digitsText == "8", let digits = Int(digitsText),
              periodText.utf8.allSatisfy({ (48...57).contains($0) }),
              let period = Int(periodText) else { throw ValidationError.unsupportedParameters }
        try self.init(issuer: issuer, account: account.isEmpty ? issuer : account, secret: secret,
                      algorithm: algorithm, digits: digits, period: period)
    }

    public func hasSameSecret(as other: Self) -> Bool { key == other.key }

    private func seconds(at date: Date) -> UInt64 {
        UInt64(exactly: date.timeIntervalSince1970.rounded(.down)) ?? 0
    }

    /// At a boundary the new code has a full period remaining.
    public func remaining(at date: Date) -> Int {
        period - Int(seconds(at: date) % UInt64(period))
    }

    public func code(at date: Date) -> String {
        var counter = (seconds(at: date) / UInt64(period)).bigEndian
        let message = withUnsafeBytes(of: &counter) { Data($0) }
        let mac: [UInt8]
        switch algorithm {
        case .sha1: mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: message, using: key))
        case .sha256: mac = Array(HMAC<SHA256>.authenticationCode(for: message, using: key))
        case .sha512: mac = Array(HMAC<SHA512>.authenticationCode(for: message, using: key))
        }
        // RFC 4226 dynamic truncation uses the low nibble of the final MAC byte.
        let offset = Int(mac[mac.count - 1] & 0x0f)
        let number = mac[offset..<(offset + 4)].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) } & 0x7fff_ffff
        return String(("00000000" + String(number)).suffix(digits))
    }

    /// Accept common grouping characters, while rejecting incomplete bytes and invalid padding.
    private static func decodeBase32(_ input: String) throws -> Data {
        guard input.utf8.count <= 1024 else { throw ValidationError.invalidSecret }
        var bytes = Data()
        var buffer: UInt16 = 0
        var bits = 0
        var symbols = 0
        var padding = 0
        for byte in input.utf8 {
            let value: UInt8
            switch byte {
            case 65...90: value = byte - 65
            case 97...122: value = byte - 97
            case 50...55: value = byte - 50 + 26
            case 9, 10, 13, 32, 45: continue
            case 61: padding += 1; continue
            default: throw ValidationError.invalidSecret
            }
            guard padding == 0 else { throw ValidationError.invalidSecret }
            symbols += 1
            buffer = (buffer << 5) | UInt16(value)
            bits += 5
            if bits >= 8 {
                bits -= 8
                bytes.append(UInt8(buffer >> bits))
                buffer &= (1 << bits) - 1
            }
        }
        guard bits < 5, buffer == 0, padding == 0 || padding == (8 - symbols % 8) % 8 else {
            throw ValidationError.invalidSecret
        }
        return bytes
    }

    private enum CodingKeys: CodingKey { case id, issuer, account, key, algorithm, digits, period }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(id: fields.decode(UUID.self, forKey: .id),
                      issuer: fields.decode(String.self, forKey: .issuer),
                      account: fields.decode(String.self, forKey: .account),
                      key: fields.decode(Data.self, forKey: .key),
                      algorithm: fields.decode(Algorithm.self, forKey: .algorithm),
                      digits: fields.decode(Int.self, forKey: .digits),
                      period: fields.decode(Int.self, forKey: .period))
    }

    public func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(id, forKey: .id)
        try fields.encode(Self.label(issuer), forKey: .issuer)
        try fields.encode(Self.label(account, required: true), forKey: .account)
        try fields.encode(key.withUnsafeBytes { Data($0) }, forKey: .key)
        try fields.encode(algorithm, forKey: .algorithm)
        try fields.encode(digits, forKey: .digits)
        try fields.encode(period, forKey: .period)
    }
}
