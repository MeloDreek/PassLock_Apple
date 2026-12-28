import SwiftUI
import PassLockKit

/// Keep the original bytes as a precondition for the actual write, even for prototype vaults.
struct KakaVaultSnapshot: Sendable {
    let name: String
    let bytes: Data
    let archive: KakaVaultArchive

    init(name: String, bytes: Data) throws {
        self.name = name
        self.bytes = bytes
        let key = try KakaVaultKey.load()
        if let id = KakaVaultArchive.emptyID(in: bytes) {
            archive = try KakaVaultArchive.create(id: id, keyData: key)
        } else {
            archive = try KakaVaultArchive.open(bytes, keyData: key)
        }
    }
}

/// Retains the security scope while the user reviews the file. Neither a bookmark
/// nor a document is created just by reading it.
struct KakaVaultReview {
    enum Source: Sendable {
        case vault(KakaVaultSnapshot)
        case csv(KakaCSVImport)

        var document: KakaVaultDocument {
            switch self {
            case .vault(let snapshot): return snapshot.archive.document
            case .csv(let preview): return preview.document
            }
        }

        func checkFile(at url: URL) throws {
            switch self {
            case .vault(let snapshot):
                guard try KakaVaultStore.readCandidate(at: url) == snapshot.bytes else { throw KakaVaultError.conflict }
            case .csv(let preview):
                guard try preview.matchesFile(at: url) else { throw KakaCSVError.invalidFormat }
            }
        }
    }

    let file: KakaPendingDocument
    let source: Source
    let destination: KakaVaultSnapshot?
    let plan: KakaImportPlan?

    @MainActor static func prepare(file: KakaPendingDocument, target: String,
                                  nav: KakaNavigator) async throws -> Self {
        let format = file.csvFormat
        guard format == nil || !target.isEmpty else { throw KakaVaultError.unavailable }
        let existing: Data?
        if target.isEmpty { existing = nil }
        else if target == nav.vaultName { existing = try nav.exportCurrentVault() }
        else { existing = try nav.library.exportData(for: target) }

        let url = file.url
        let (source, destination, plan) = try await Task.detached(priority: .userInitiated) {
            let source: Source
            if let format {
                source = .csv(try KakaCSVImport.preview(at: url, source: format))
            } else {
                source = .vault(try KakaVaultSnapshot(name: url.lastPathComponent,
                                                      bytes: KakaVaultStore.readCandidate(at: url)))
            }
            let destination = try existing.map { try KakaVaultSnapshot(name: target, bytes: $0) }
            let plan = destination.map {
                KakaImportPlan(source: source.document, destination: $0.archive.document)
            }
            return (source, destination, plan)
        }.value
        return Self(file: file, source: source, destination: destination, plan: plan)
    }

    func merging(_ decisions: [UUID: KakaImportAction], into target: KakaVaultSnapshot,
                 plan: KakaImportPlan) async throws -> KakaVaultArchive {
        let url = file.url
        return try await Task.detached(priority: .userInitiated) { [source] in
            try source.checkFile(at: url)
            var document = target.archive.document
            try document.apply(plan, decisions: decisions)
            return try target.archive.updating(document)
        }.value
    }
}

struct KakaDocumentSheet<Content: View>: View {
    @EnvironmentObject private var nav: KakaNavigator
    @Environment(\.dismiss) private var dismiss
    let title: String
    var beforeCancel: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    private var cancel: some View {
        Button(KakaL("取消", "Cancel")) {
            beforeCancel?()
            dismiss()
        }
        .keyboardShortcut(.cancelAction).disabled(nav.saving)
        .accessibilityIdentifier("document.cancel")
    }

    var body: some View {
        Group {
            #if os(iOS)
            NavigationView {
                content()
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { cancel } }
            }
            .navigationViewStyle(.stack)
            #else
            VStack(spacing: 0) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .overlay(alignment: .leading) { cancel.padding(.leading, 18) }
                Divider()
                content()
            }
            .frame(minWidth: 474, idealWidth: 550, maxWidth: .infinity,
                   minHeight: 460, idealHeight: 660)
            #endif
        }
        .background(KakaBackdrop())
        .foregroundColor(KakaTheme.primary)
        .tint(nav.theme.accent)
        .interactiveDismissDisabled(nav.saving)
        #if os(iOS)
        .overlay { KakaPrivacyCover() }
        #endif
        .kakaAppearance()
    }
}

private extension KakaImportAction {
    var label: String {
        switch self {
        case .add: return KakaL("添加", "Add")
        case .skip: return KakaL("跳过", "Skip")
        case .keepBoth: return KakaL("保留两份", "Keep both")
        case .merge: return KakaL("合并", "Merge")
        }
    }
}

struct KakaImportPreview: View {
    @EnvironmentObject private var nav: KakaNavigator
    let file: KakaPendingDocument
    @State private var target: String
    @State private var review: KakaVaultReview?
    @State private var filter: KakaImportStatus?
    @State private var decisions: [UUID: KakaImportAction] = [:]
    @State private var error: String?
    @State private var confirming = false

    init(file: KakaPendingDocument) {
        self.file = file
        _target = State(initialValue: file.destination)
    }

    private var separate: String { KakaL("作为独立保险库打开", "Open as a separate vault") }
    private var rows: [KakaImportRow] { review?.plan?.rows ?? [] }
    private func decision(_ row: KakaImportRow) -> KakaImportAction { decisions[row.id] ?? row.defaultAction }
    private var selected: Int { rows.reduce(0) { $0 + (decision($1) == .skip ? 0 : 1) } }
    private var willMerge: Bool { decisions.values.contains(.merge) }
    private var mergeNote: String {
        KakaL("合并时，文件中的非空字段会更新本地项目。双方的备注、图片和历史密码都会保留。",
              "Nonempty fields from the file update the local item. Notes, photos and password history from both are kept.")
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let review = review {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if let plan = review.plan {
                            let visible = plan.rows.filter { filter == nil || $0.status == filter }
                            if plan.rows.contains(where: { $0.status == .conflict }) && (filter == nil || filter == .conflict) {
                                Text(mergeNote).font(.footnote).foregroundColor(KakaTheme.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
                            }
                            ForEach(visible) { row in
                                previewRow(row.incoming, row: row)
                                Divider()
                            }
                        } else {
                            ForEach(review.source.document.items) { item in
                                previewRow(item, row: nil)
                                Divider()
                            }
                        }
                        if review.source.document.items.isEmpty {
                            KakaHint(KakaL("还没有项目", "No items yet")).padding(.top, 35)
                        }
                    }.padding(.horizontal, 18)
                }
                .id(filter)
                Divider()
                actionBar(review)
            } else if error == nil {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }
            if let error = error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundColor(KakaTheme.red).font(.callout).padding(18)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .privacySensitive()
        .disabled(nav.saving)
        .task(id: target) { await prepare() }
        .alert(KakaL("合并所选项目？", "Merge selected items?"), isPresented: $confirming) {
            Button(KakaImportAction.merge.label) { if let review = review { apply(review) } }
            Button(KakaL("取消", "Cancel"), role: .cancel) {}
        } message: { Text(mergeNote) }
    }

    private var header: some View {
        VStack(spacing: 13) {
            HStack(spacing: 12) {
                if let format = file.csvFormat,
                   let provider = KakaImportSource.allCases.first(where: { $0.csvFormat == format }) {
                    KakaServiceLogo(id: provider.logoID, size: 42)
                } else {
                    KakaGlyph("doc.fill", color: KakaTheme.tint, size: 42)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: file.url.lastPathComponent).font(.headline)
                        .lineLimit(1).truncationMode(.middle)
                    if let review = review {
                        Text(KakaL("全部项目", "All Items") + " · " + review.source.document.items.count.formatted())
                            .font(.subheadline).foregroundColor(KakaTheme.secondary)
                        if case .csv(let csv) = review.source {
                            if csv.skippedCount > 0 {
                                Text(KakaL("已跳过的记录", "Skipped rows") + " · " + csv.skippedCount.formatted())
                                    .font(.footnote).foregroundColor(KakaTheme.secondary)
                            }
                            if csv.otpCount > 0 {
                                Text(KakaL("未导入的验证码", "Verification codes not imported") + " · " + csv.otpCount.formatted())
                                    .font(.footnote).foregroundColor(KakaTheme.secondary)
                            }
                        }
                    }
                }
                Spacer()
            }
            if !nav.vaultNames.isEmpty {
                KakaMenuRow(identifier: "review.destination",
                            title: KakaL("导入到", "Destination"), icon: "lock.shield.fill",
                            selection: $target, options: file.csvFormat == nil ? [""] + nav.vaultNames : nav.vaultNames,
                            label: { $0.isEmpty ? separate : $0 + KakaVaultStore.suffix })
                    .padding(.horizontal, -16)
            }
            if !rows.isEmpty {
                HStack(spacing: 5) {
                    category(nil, KakaL("全部", "All"), KakaTheme.tint)
                    category(.new, KakaL("新增", "New"), .green)
                    category(.conflict, KakaL("冲突", "Conflicts"), .orange)
                    category(.duplicate, KakaL("重复", "Duplicates"), .secondary)
                }
            }
        }.padding(.horizontal, 18).padding(.vertical, 14)
    }

    private func category(_ status: KakaImportStatus?, _ title: String, _ color: Color) -> some View {
        let count = rows.filter { status == nil || $0.status == status }.count
        return Button { filter = status } label: {
            VStack(spacing: 3) {
                Text(count.formatted()).font(.title3.weight(.semibold)).monospacedDigit()
                Text(title).font(.caption.weight(.medium)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }.padding(.vertical, 7).frame(maxWidth: .infinity)
                .background(color.opacity(filter == status ? 0.14 : 0.04), in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(filter == status ? color : .clear))
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .accessibilityAddTraits(filter == status ? .isSelected : [])
        .accessibilityIdentifier("review.filter." + (status.map { String(describing: $0) } ?? "all"))
    }

    private func previewRow(_ item: KakaItem, row: KakaImportRow?) -> some View {
        HStack(spacing: 11) {
            KakaGlyph(item.kind.symbol, color: item.kind.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: item.title).font(.body.weight(.medium)).lineLimit(2)
                Text(verbatim: item.subtitle).font(.subheadline).foregroundColor(KakaTheme.secondary).lineLimit(2)
                if let row = row, row.status == .conflict {
                    Text(changes(row)).font(.footnote).foregroundColor(KakaTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if let row = row {
                switch row.status {
                case .duplicate:
                    Label(KakaL("重复", "Duplicates"), systemImage: "equal.circle")
                        .font(.footnote).foregroundColor(KakaTheme.secondary).fixedSize()
                case .new:
                    Button {
                        decisions[row.id] = decision(row) == .add ? .skip : .add
                    } label: {
                        Image(systemName: decision(row) == .add ? "checkmark.circle.fill" : "circle")
                            .font(.title2).foregroundColor(KakaTheme.tint).frame(width: 44, height: 44)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(Text(item.title))
                        .accessibilityAddTraits(decision(row) == .add ? .isSelected : [])
                        .accessibilityIdentifier("review.add." + row.id.uuidString)
                case .conflict:
                    Menu {
                        ForEach(row.allowed, id: \.self) { choice in
                            Button { decisions[row.id] = choice } label: {
                                if choice == decision(row) { Label(choice.label, systemImage: "checkmark") }
                                else { Text(choice.label) }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(decision(row).label).font(.subheadline.weight(.medium))
                            Image(systemName: "chevron.down").font(.caption2.bold())
                        }.padding(.horizontal, 10).frame(minHeight: 36)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                    .menuIndicator(.hidden)
                    #if os(macOS)
                    .menuStyle(.borderlessButton)
                    #endif
                    .fixedSize()
                    .accessibilityIdentifier("review.conflict." + row.id.uuidString)
                }
            }
        }.padding(.vertical, 11)
    }

    private func changes(_ row: KakaImportRow) -> String {
        guard let old = row.local, row.allowed.contains(.merge) else {
            return KakaL("无法唯一匹配，建议保留两份。", "No unique match. Keep both to avoid losing changes.")
        }
        let item = row.incoming
        var fields = item.kind.fields.filter { $0 != .website && !old[$0].utf8.elementsEqual(item[$0].utf8) }.map(\.title)
        if !old.websites.elementsEqual(item.websites, by: { $0.url.utf8.elementsEqual($1.url.utf8) }) {
            fields.append(KakaL("网址", "Websites"))
        }
        if !old.title.utf8.elementsEqual(item.title.utf8) { fields.insert(KakaL("标题", "Title"), at: 0) }
        if !old.note.utf8.elementsEqual(item.note.utf8) { fields.append(KakaL("备注", "Notes")) }
        if old.favorite != item.favorite { fields.append(KakaL("收藏", "Favorite")) }
        if old.attachments != item.attachments { fields.append(KakaL("图片附件", "Photos")) }
        if old.history != item.history { fields.append(KakaPage.history.title) }
        let summary = fields.joined(separator: " · ")
        return old.title == item.title ? summary : old.title + "  ·  " + summary
    }

    private func actionBar(_ review: KakaVaultReview) -> some View {
        let title = review.plan == nil ? KakaL("打开保险库", "Open Vault") :
            KakaL("导入所选项目", "Import selected items") + " · " + selected.formatted()
        return Group {
            if nav.saving {
                ProgressView().frame(height: 48)
            } else {
                KakaAction(title, icon: review.plan == nil ? "folder" : "square.and.arrow.down") {
                    if willMerge { confirming = true } else { apply(review) }
                }
                .disabled(review.plan != nil && selected == 0)
                .accessibilityIdentifier("review.commit")
            }
        }.padding(16)
    }

    @MainActor private func prepare() async {
        error = nil
        decisions.removeAll()
        filter = nil
        review = nil
        do {
            let result = try await KakaVaultReview.prepare(file: file, target: target, nav: nav)
            guard !Task.isCancelled else { return }
            review = result
        } catch {
            if !Task.isCancelled { self.error = explanation(error) }
        }
    }

    private func explanation(_ error: Error) -> String {
        guard let csv = error as? KakaCSVError else { return KakaVaultLibrary.explanation(error) }
        switch csv {
        case .invalidFormat:
            return KakaL("请确认 CSV 文件是从所选密码管理器导出的。",
                         "Check that the CSV was exported from the selected password manager.")
        case .tooLarge: return KakaL("请分批导出密码，再重新导入。", "Export a smaller CSV file and try again.")
        case .empty: return KakaL("没有需要处理的项目", "No items to review")
        }
    }

    private func apply(_ review: KakaVaultReview) {
        guard !nav.saving, (review.destination?.name ?? "") == target else { return }
        let choices = decisions
        error = nil
        Task { @MainActor in
            do { try await nav.accept(review, decisions: choices) }
            catch { self.error = explanation(error) }
        }
    }
}
