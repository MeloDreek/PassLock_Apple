import Foundation
import PassLockKit
import SwiftUI

extension KakaKind {
    /// Keep a category recognizable in the picker, editor, detail and import review.
    var tint: Color {
        switch self {
        case .login: return .blue
        case .password: return .indigo
        case .note: return .orange
        case .card: return .teal
        case .identity: return .purple
        case .wifi: return .cyan
        case .photos: return .pink
        case .bank: return .green
        case .passport: return .indigo
        case .email: return .blue
        case .membership: return .pink
        case .license: return .orange
        case .server: return .teal
        case .api: return .purple
        }
    }

    var title: String {
        switch self {
        case .login: return KakaL("登录项", "Login")
        case .password: return KakaL("独立密码", "Standalone Password")
        case .note: return KakaL("私密笔记", "Secure Note")
        case .card: return KakaL("银行卡", "Credit or Debit Card")
        case .identity: return KakaL("身份证件", "Identity Document")
        case .wifi: return KakaL("Wi-Fi", "Wi-Fi")
        case .photos: return KakaL("私密照片", "Private Photos")
        case .bank: return KakaL("银行账户", "Bank Account")
        case .passport: return KakaL("护照", "Passport")
        case .email: return KakaL("邮箱账号", "Email Account")
        case .membership: return KakaL("会员卡", "Membership")
        case .license: return KakaL("软件许可", "Software License")
        case .server: return KakaL("服务器", "Server")
        case .api: return KakaL("API 凭据", "API Credential")
        }
    }

    var symbol: String {
        switch self {
        case .login: return "key.fill"
        case .password: return "lock.fill"
        case .note: return "note.text"
        case .card: return "creditcard.fill"
        case .identity: return "person.crop.rectangle.fill"
        case .wifi: return "wifi"
        case .photos: return "photo.on.rectangle.angled"
        case .bank: return "building.columns.fill"
        case .passport: return "book.closed.fill"
        case .email: return "envelope.fill"
        case .membership: return "person.2.fill"
        case .license: return "doc.text.fill"
        case .server: return "externaldrive.fill"
        case .api: return "curlybraces"
        }
    }

    var summary: String {
        switch self {
        case .login: return KakaL("网站或 App 的账号和密码", "Sign-in details for a website or app")
        case .password: return KakaL("无需用户名的密码或 PIN 码", "A password or PIN without a username")
        case .note: return KakaL("重要文字、备忘和恢复码", "Private notes and recovery codes")
        case .card: return KakaL("信用卡或借记卡的卡号和有效期", "Card number, expiry and security code")
        case .identity: return KakaL("姓名、证件号码和联系方式", "Name, ID number and contact details")
        case .wifi: return KakaL("无线网络名称和密码", "Network name and password")
        case .photos: return KakaL("证件、票据和合同的照片", "Photos of IDs, receipts and contracts")
        case .bank: return KakaL("银行账号、户名和开户行", "Account number, holder and branch")
        case .passport: return KakaL("护照号码、签发国和有效期", "Passport number, issuing country and expiry")
        case .email: return KakaL("邮箱地址、密码和邮件服务器", "Email address, password and mail server")
        case .membership: return KakaL("会员编号和有效期", "Member number and expiry date")
        case .license: return KakaL("产品名称、激活码和注册邮箱", "Product, license key and registered email")
        case .server: return KakaL("主机地址、端口和登录信息", "Host, port and sign-in details")
        case .api: return KakaL("服务地址和访问令牌", "Service host and access token")
        }
    }
}

extension KakaField {
    var title: String {
        switch self {
        case .username: return KakaL("用户名", "Username")
        case .password: return KakaL("密码", "Password")
        case .website: return KakaL("网址", "Website")
        case .email: return KakaL("邮箱地址", "Email address")
        case .holder: return KakaL("持有人", "Holder name")
        case .number: return KakaL("号码", "Number")
        case .expiry: return KakaL("有效期至", "Expiry date")
        case .securityCode: return KakaL("安全码", "Security code")
        case .bank: return KakaL("银行名称", "Bank name")
        case .branch: return KakaL("开户行", "Branch")
        case .fullName: return KakaL("姓名", "Full name")
        case .birthDate: return KakaL("出生日期", "Date of birth")
        case .phone: return KakaL("电话号码", "Phone number")
        case .address: return KakaL("地址", "Address")
        case .country: return KakaL("签发国家或地区", "Issuing country or region")
        case .ssid: return KakaL("网络名称", "Network name")
        case .security: return KakaL("安全模式", "Security mode")
        case .host: return KakaL("主机地址", "Host")
        case .port: return KakaL("端口", "Port")
        case .organization: return KakaL("机构名称", "Organization")
        case .product: return KakaL("产品名称", "Product name")
        case .licenseKey: return KakaL("激活码", "License key")
        case .token: return KakaL("访问令牌", "Access token")
        }
    }
}

extension KakaItem {
    /// Only allow explicit display metadata into lists and search. Keep notes,
    /// document numbers, URL credentials, tokens and password history out.
    var subtitle: String {
        let field: KakaField
        switch kind {
        case .login, .server: field = .username
        case .email: field = .email
        case .card, .bank: field = .bank
        case .wifi: field = .ssid
        case .membership, .api: field = .organization
        case .license: field = .product
        case .identity, .passport, .password, .note, .photos: return kind.title
        }
        guard !field.isSecret else { return kind.title }
        let value = self[field].trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty || value == title ? kind.title : value
    }
}
