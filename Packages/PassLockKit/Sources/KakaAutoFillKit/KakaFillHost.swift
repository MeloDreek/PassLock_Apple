import Foundation

public enum KakaFillHost {
    /// Accept a bare domain or HTTP(S) address. The original website stays in the vault.
    public static func normalize(_ address: String) -> String? {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.contains("\\"), !value.contains(where: \.isWhitespace),
              value.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }

        // A service identifier can also be a bare IPv6 address.
        if value.contains(":"), let literal = ipv6(value) { return literal }

        // Do not pick up schemes embedded inside paths or redirect parameters.
        let prefix = value.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        let absolute = prefix.hasSuffix(":") ? value : "https://" + value
        guard let parts = URLComponents(string: absolute), let scheme = parts.scheme,
              ["http", "https"].contains(scheme.lowercased()),
              absolute.dropFirst(scheme.count).hasPrefix("://"),
              parts.user == nil, parts.password == nil,
              var host = parts.url?.host?.lowercased(), !host.isEmpty else { return nil }

        let authority = absolute.dropFirst(scheme.count + 3).prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        guard !authority.isEmpty, !authority.contains("%"), !authority.contains("@") else { return nil }
        // URLComponents may return nil for both absent and malformed ports.
        if let colon = authority.lastIndex(of: ":"), authority.last != "]" {
            let port = authority[authority.index(after: colon)...]
            guard !port.isEmpty, port.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let number = parts.port, (1...65535).contains(number) else { return nil }
        }
        if authority.first == "[" {
            if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
            return ipv6(host)
        }
        if host.hasSuffix(".") { host.removeLast() }
        guard (1...253).contains(host.utf8.count),
              host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ label in
                  (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-" &&
                      label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
              }) else { return nil }
        return host
    }

    private static func ipv6(_ value: String) -> String? {
        var bytes = in6_addr()
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        guard inet_pton(AF_INET6, value, &bytes) == 1,
              inet_ntop(AF_INET6, &bytes, &buffer, socklen_t(buffer.count)) != nil else { return nil }
        return String(cString: buffer)
    }
}
