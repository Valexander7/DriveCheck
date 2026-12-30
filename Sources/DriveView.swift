import SwiftUI

private let sea = Color(
    nsColor: NSColor(name: nil) { style in
        style.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.30, green: 0.87, blue: 0.76, alpha: 1)
            : NSColor(srgbRed: 0.01, green: 0.42, blue: 0.38, alpha: 1)
    })
private let caution = Color(
    nsColor: NSColor(name: nil) { style in
        style.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 1, green: 0.72, blue: 0.34, alpha: 1)
            : NSColor(srgbRed: 0.61, green: 0.30, blue: 0.02, alpha: 1)
    })

struct DriveView: View {
    @ObservedObject var s: Session
    var allowSheets: Bool = true
    @State private var omissions = false
    @State private var explanation = false
    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if let fault = s.fault {
                HStack(spacing: 9) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(caution)
                    Text(fault.message).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button {
                        s.fault = nil
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.plain).accessibilityLabel("Dismiss error")
                }.padding(.horizontal, 20).padding(.vertical, 10).background(caution.opacity(0.09))
            }
            Divider()
            if let busy = s.busy {
                VStack(spacing: 16) {
                    ProgressView().controlSize(.small)
                    Text(busy == .scan ? "Counting local space…" : "Reading file details…")
                    Button("Stop") { s.stop() }.keyboardShortcut(.cancelAction)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if s.mode == .report, let summary = s.summary {
                totals(summary)
                fileList
            } else {
                folders
            }
            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 592, minHeight: 460)
        .sheet(isPresented: $s.showPath) { EnterPath(session: s) }
        .sheet(item: allowSheets ? $s.selected : .constant(nil)) { item in
            DetailView(item: item, onCompared: { s.mark(item, result: $0) })
        }
    }
    private var toolbar: some View {
        HStack(spacing: 11) {
            if s.hasSelection {
                Button {
                    s.up()
                } label: {
                    Image(systemName: "chevron.left").frame(width: 19, height: 21)
                }
                .help("Back").accessibilityLabel("Back").keyboardShortcut("[")
                Button {
                    s.accounts()
                } label: {
                    Image(systemName: "externaldrive").frame(width: 19, height: 21)
                }
                .help("All Google Drive accounts").accessibilityLabel("All accounts")
                VStack(alignment: .leading, spacing: 2) {
                    Text(Location.title(s.path)).font(.system(size: 16, weight: .semibold))
                        .lineLimit(1).truncationMode(.middle)
                    Text(s.isRoot ? "Google Drive" : Location.title(Location.parent(s.path)))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }.help(s.path)
            } else {
                Image(systemName: "externaldrive.badge.icloud").font(.system(size: 21)).foregroundStyle(sea)
                    .accessibilityHidden(true)
                Text("Google Drive").font(.system(size: 17, weight: .semibold))
            }
            Spacer(minLength: 5)
            if s.mode != .report {
                Button("Go to folder…") { s.showPath = true }.keyboardShortcut("l")
            }
            if s.mode == .browse {
                Button("Scan this folder") { s.scan() }.buttonStyle(.borderedProminent).keyboardShortcut(
                    .defaultAction)
            } else {
                Button {
                    s.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 20, height: 21)
                }
                .keyboardShortcut("r").help(s.mode == .report ? "Scan again" : "Refresh accounts")
                .accessibilityLabel(s.mode == .report ? "Scan again" : "Refresh accounts")
            }
        }.disabled(s.isBusy).padding(.horizontal, 20).frame(height: 62)
    }

    private var folders: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !s.report.folders.isEmpty {
                Text(
                    s.mode == .accounts
                        ? "Choose an account, then the folder you want to check."
                        : "Open a subfolder or check this folder and its contents."
                )
                .foregroundStyle(.secondary).padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 13)
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(s.report.folders) { entry in
                            Button {
                                s.browse(s.path + "/" + entry.name)
                            } label: {
                                HStack(spacing: 13) {
                                    Image(systemName: s.mode == .accounts ? "person.crop.circle" : "folder.fill")
                                        .font(.system(size: 20)).foregroundStyle(
                                            s.mode == .accounts ? sea : Color.blue
                                        ).frame(width: 25)
                                    Text(s.mode == .accounts ? Location.title(entry.name) : entry.name)
                                        .font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(
                                            .middle)
                                    Spacer()
                                    if entry.dataless {
                                        Text("Online only").font(.callout).foregroundStyle(.secondary)
                                    }
                                    Image(systemName: entry.dataless ? "icloud" : "chevron.right").foregroundStyle(
                                        .secondary)
                                }.padding(.horizontal, 12).frame(height: 46).contentShape(Rectangle())
                            }.buttonStyle(RowStyle()).disabled(entry.dataless)
                                .help(entry.dataless ? "Skipped to avoid a download" : entry.name)
                            Divider().padding(.leading, 51)
                        }
                    }.padding(.horizontal, 10)
                }
            } else if s.mode == .accounts {
                empty(
                    "externaldrive.badge.questionmark", "No connected accounts",
                    "Start Google Drive for desktop, then refresh this window.")
            } else {
                empty(
                    "folder", "No subfolders here", "Choose Scan this folder to see how much space its files use.")
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(
            Color(nsColor: .controlBackgroundColor))
    }

    private func totals(_ summary: Summary) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("On this Mac", systemImage: "internaldrive").font(.callout.weight(.medium))
                        .foregroundStyle(sea)
                    Text(Units.bytes(summary.allocatedBytes)).font(
                        .system(size: 29, weight: .semibold, design: .rounded))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Label("Total file size", systemImage: "doc.on.doc").font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(Units.bytes(summary.fileBytes)).font(.system(size: 23, weight: .medium, design: .rounded))
                }
            }.monospacedDigit()
            UsageRail(used: summary.allocatedBytes, total: summary.fileBytes)
            HStack(spacing: 9) {
                Text(summary.files == 1 ? "1 file" : "\(summary.files.formatted()) files")
                Text("·").accessibilityHidden(true)
                Text("\(summary.onlineOnly.formatted()) online only")
                Text("·").accessibilityHidden(true)
                Text(
                    summary.partlyStored > 0
                        ? "\(summary.partlyStored.formatted()) online + local (\(Units.bytes(summary.mixedAllocatedBytes)))"
                        : "0 online + local"
                )
                .foregroundStyle(summary.partlyStored > 0 ? caution : Color.secondary)
                .help("Marked online only, but still allocated space. May include metadata.")
                Spacer()
                if summary.skipped.count > 0 {
                    Button {
                        omissions.toggle()
                    } label: {
                        Label(
                            summary.incomplete ? "Partial scan" : "Skipped \(summary.skipped.count)",
                            systemImage: summary.incomplete ? "exclamationmark.triangle.fill" : "info.circle"
                        )
                        .foregroundStyle(summary.incomplete ? caution : Color.secondary)
                    }.buttonStyle(.plain)
                        .popover(isPresented: $omissions) {
                            Text(summary.skipped.detail + ". Totals cover the files counted.").frame(
                                width: 245, alignment: .leading
                            ).padding()
                        }
                }
            }.font(.callout).foregroundStyle(.secondary)
        }.padding(.horizontal, 22).padding(.top, 17).padding(.bottom, 16)
    }

    private var fileList: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("Show", selection: $s.filter) {
                    ForEach(FileFilter.allCases, id: \.self) { f in Text(f.rawValue).tag(f) }
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
                TextField("Find a file", text: $s.search).textFieldStyle(.roundedBorder).accessibilityLabel(
                    "Filter by name or folder")
            }.padding(.horizontal, 18).padding(.bottom, 12)
            Divider()
            HStack(spacing: 12) {
                Text("Name").frame(maxWidth: .infinity, alignment: .leading)
                Label("On Mac", systemImage: "arrow.down").frame(width: 98, alignment: .trailing)
                Text("File size").frame(width: 95, alignment: .trailing)
                Color.clear.frame(width: 14, height: 1)
            }.padding(.horizontal, 22).frame(height: 29).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Divider()
            if s.rows.isEmpty {
                if s.report.files.isEmpty {
                    empty(
                        "doc", "No files counted",
                        s.report.omitted.incomplete
                            ? "Some folders were skipped. Review the partial scan above."
                            : "Choose another folder or scan again after a change.")
                } else {
                    empty("magnifyingglass", "No matching files", "Try another search or choose All files.")
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(s.rows) { item in
                            Button {
                                s.details(item)
                            } label: {
                                FileRow(item: item, comparison: s.comparisons[item.relative])
                            }
                            .buttonStyle(RowStyle()).help(item.relative + "\nView details and compare a recording")
                            Divider().padding(.leading, 55)
                        }
                    }.padding(.horizontal, 10)
                }.id(s.filter)
            }
        }.background(Color(nsColor: .controlBackgroundColor))
    }

    private func empty(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 34)).foregroundStyle(.secondary).padding(.bottom, 7)
            Text(title).font(.headline)
            Text(text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var footer: some View {
        HStack(spacing: 9) {
            Button {
                explanation.toggle()
            } label: {
                Label("Read-only", systemImage: "lock.fill").foregroundStyle(sea)
            }.buttonStyle(.plain).help("How DriveCheck protects files")
                .popover(isPresented: $explanation) {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("What the numbers mean").font(.headline)
                        Text(
                            "On this Mac counts file blocks. Shared blocks and system caches mean this isn’t a promise of free space."
                        )
                        Text(
                            "DriveCheck skips online folders and links. It reads names and file details without opening your files."
                        )
                        Text(
                            "Online + local means macOS marks a file online only yet still reports local space. This can include cached data or metadata."
                        )
                        Text("Local storage can’t confirm an upload. Select a file to compare saved fingerprints.")
                    }.frame(width: 300, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding()
                }
            if s.mode == .report {
                Text(s.footerNote).lineLimit(1).truncationMode(.middle)
                Spacer()
                if let t = s.checkedAt { Text(t, style: .time) }
            } else {
                Text("No file previews or downloads").lineLimit(1)
                Spacer()
                if s.report.omitted.count > 0 {
                    Text("\(s.report.omitted.count) skipped").help(s.report.omitted.detail)
                }
            }
            Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q").controlSize(.small)
        }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 20).frame(height: 41)
    }
}

private struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoveringRow(configuration: configuration)
    }
    struct HoveringRow: View {
        var configuration: Configuration
        @State private var hovered = false
        var body: some View {
            configuration.label.background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.accentColor.opacity(configuration.isPressed ? 0.22 : (hovered ? 0.09 : 0)))
            )
            .onHover { hovered = $0 }
        }
    }
}

struct UsageRail: View {
    let used: Int64
    let total: Int64
    var body: some View {
        let ratio = min(1, Double(used) / Double(max(1, total)))
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.18))
                Capsule().fill(sea).frame(width: geometry.size.width * ratio)
            }
        }.frame(height: 7).accessibilityHidden(true)
    }
}

struct FileRow: View {
    let item: Item
    var comparison: Comparison?
    private var appearance: (String, Color) {
        switch item.storage {
        case .online: return ("icloud", .secondary)
        case .mixed: return ("circle.lefthalf.filled", caution)
        case .local: return ("internaldrive", sea)
        case .unknown: return ("questionmark.circle", .secondary)
        case .empty: return ("doc", .secondary)
        }
    }
    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 11) {
                Image(systemName: appearance.0).foregroundStyle(appearance.1).font(.system(size: 16)).frame(
                    width: 23)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: item.name).lineLimit(1).truncationMode(.middle).font(
                        .system(size: 13, weight: .medium))
                    Text(
                        verbatim: (comparison.map { $0.title + "  ·  " } ?? "") + item.storage.label
                            + (item.parent.isEmpty ? "" : "  ·  " + item.parent)
                    )
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(Units.bytes(item.allocated)).monospacedDigit().frame(width: 98, alignment: .trailing)
            Text(Units.bytes(item.logical)).monospacedDigit().foregroundStyle(.secondary).frame(
                width: 95, alignment: .trailing)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).frame(width: 14)
        }.padding(.horizontal, 12).frame(height: 52).contentShape(Rectangle()).accessibilityElement(
            children: .combine
        )
        .accessibilityLabel(
            "\(item.relative), \(comparison?.title ?? "Upload unchecked"), \(item.storage.label), \(Units.bytes(item.allocated)) on Mac, \(Units.bytes(item.logical)) file size"
        )
    }
}
