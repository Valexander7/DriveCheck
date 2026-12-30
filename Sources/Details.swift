import SwiftUI

struct EnterPath: View {
    @ObservedObject var session: Session
    @State private var input = ""
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Go to a Google Drive folder").font(.title3.weight(.semibold))
            Text(
                "Paste the folder path from Finder. Select the folder and press Option-Command-C to copy its path."
            ).fixedSize(horizontal: false, vertical: true)
            TextField("Folder path", text: $input).textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Go") {
                    dismiss()
                    session.entered(input)
                }
                .disabled(input.isEmpty).keyboardShortcut(.defaultAction)
            }
        }.padding(23).frame(width: 456)
    }
}

struct DetailView: View {
    let item: Item
    var onCompared: (Comparison) -> Void
    @State private var copied = false
    @Environment(\.dismiss) private var dismiss
    @State private var original = ""
    @State private var drive = ""
    @State private var outcome: Comparison?
    @State private var comparing: Bool
    init(item: Item, onCompared: @escaping (Comparison) -> Void, comparing: Bool = false) {
        self.item = item
        self.onCompared = onCompared
        self._comparing = State(initialValue: comparing)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(item.name).font(.title3.weight(.semibold)).lineLimit(2).truncationMode(.middle).textSelection(
                .enabled)
            if !item.parent.isEmpty {
                Text(item.parent).lineLimit(2).truncationMode(.middle).font(.callout).foregroundStyle(.secondary)
            }
            LabeledContent("Storage", value: item.storage.label)
            LabeledContent(
                "On this Mac", value: "\(Units.bytes(item.allocated))  (\(item.allocated.formatted()) bytes)")
            LabeledContent("File size", value: "\(Units.bytes(item.logical))  (\(item.logical.formatted()) bytes)")
            if item.storage == .mixed {
                Text(
                    "macOS marks this file online only but still counts some local space. This may be cached data or metadata."
                )
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            if let id = item.driveID {
                Text(outcome?.title ?? "Upload unverified").font(.headline)
                Text(
                    "A Drive ID alone can’t confirm an upload. Compare an existing SHA-256 from the original with Google’s metadata for this file."
                ).fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
                LabeledContent("Drive ID") {
                    Text(id).font(.callout.monospaced()).lineLimit(1).truncationMode(.middle).textSelection(
                        .enabled)
                }
                DisclosureGroup("Compare fingerprints", isExpanded: $comparing) {
                    HStack {
                        Button(copied ? "Request copied" : "Copy lookup request") {
                            let text =
                                "Read only Google Drive metadata for item " + id
                                + ". Return just one JSON object with id, size as a string, sha256Checksum and trashed. Do not download the file, fetch its contents or change anything."
                            NSPasteboard.general.clearContents()
                            copied = NSPasteboard.general.setString(text, forType: .string)
                        }
                        Text("For a trusted assistant connected to Drive. Includes this file ID.").font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }.padding(.top, 6)
                    VStack(alignment: .leading, spacing: 7) {
                        TextField("Original SHA-256", text: $original).textFieldStyle(.roundedBorder)
                        TextField("Drive metadata JSON", text: $drive).textFieldStyle(.roundedBorder)
                        Text("Include id, size and sha256Checksum. Only paste those fields, never an access token.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        if let outcome {
                            Label(
                                outcome.title,
                                systemImage: outcome == .matched ? "checkmark.circle" : "exclamationmark.circle"
                            )
                            .font(.headline)
                            Text(outcome.detail).fixedSize(horizontal: false, vertical: true).font(.callout)
                        }
                    }.padding(.top, 6)
                }
            } else {
                Text("Upload unverified").font(.headline)
                Text(Comparison.noID.detail).fixedSize(horizontal: false, vertical: true).foregroundStyle(
                    .secondary)
            }
            HStack {
                Spacer()
                if comparing {
                    Button("Compare") {
                        let verdict = Comparison.check(file: item, original: original, drive: drive)
                        outcome = verdict
                        onCompared(verdict)
                    }
                    .disabled(original.isEmpty || drive.isEmpty)
                }
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }.padding(22).frame(width: 510).background(Color(nsColor: .windowBackgroundColor))
            .onChange(of: original) { _, _ in outcome = nil }
            .onChange(of: drive) { _, _ in outcome = nil }
    }
}
