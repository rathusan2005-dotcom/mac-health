import AppKit
import MacHealthCore
import SwiftUI

struct AdvisorDrawerView: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var vm: AdvisorViewModel
    let report: AuditReport?
    let dustyReport: DustyReport?
    let onStagePath: (String) -> String?
    let onCommandSucceeded: () -> Void
    @FocusState private var isInputFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

            Divider().opacity(0.2)

            if let attached = vm.attachedNode {
                attachedChipBar(node: attached)
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
            }

            if let notice = vm.statusNotice {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(AppTab.overview.accent)
                    Text(notice)
                        .font(.caption)
                    Spacer()
                    Button { vm.statusNotice = nil } label: {
                        Image(systemName: "xmark").font(.caption2)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10).fill(AppTab.overview.accent.opacity(0.14)))
                .padding(.horizontal, 14)
                .padding(.top, 8)
            }

            if let err = vm.errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(err)
                        .font(.caption)
                        .lineLimit(3)
                    Spacer()
                    Button { vm.errorMessage = nil } label: {
                        Image(systemName: "xmark").font(.caption2)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.14)))
                .padding(.horizontal, 14)
                .padding(.top, 8)
            }

            // Messages area
            ScrollViewReader { proxy in
                ScrollView {
                    if vm.messages.isEmpty && !vm.isSending {
                        emptyStarterView
                            .padding(16)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(vm.messages) { msg in
                                messageBubble(msg)
                                    .id(msg.id)
                            }

                            if vm.isSending {
                                streamingBubble
                                    .id("streaming")
                            }
                        }
                        .padding(14)
                    }
                }
                .onChange(of: vm.messages.count) { _, _ in
                    if let last = vm.messages.last {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: vm.streamingText) { _, _ in
                    proxy.scrollTo("streaming", anchor: .bottom)
                }
            }

            Divider().opacity(0.2)

            inputBar
                .padding(12)
        }
        .onChange(of: vm.inputFocusID) { _, _ in
            isInputFocused = true
        }
        .frame(width: 400)
        .background(MacHealthPalette.cardFill(for: scheme))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(MacHealthPalette.cardBorder(for: scheme))
                .frame(width: 1)
        }
        .sheet(item: $vm.pendingCommand) { pending in
            CommandApprovalSheet(
                pending: pending,
                isRunning: vm.isRunningCommand,
                output: vm.commandOutput,
                result: vm.commandResult,
                errorText: vm.commandError,
                onApproveRun: {
                    vm.runPendingCommand(onSuccess: onCommandSucceeded)
                },
                onCancel: {
                    vm.dismissCommandSheet()
                }
            )
            .interactiveDismissDisabled(vm.isRunningCommand)
        }
    }

    private var drawerHeader: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .foregroundStyle(AppTab.spaceMap.accent)
                .font(.headline)
            VStack(alignment: .leading, spacing: 1) {
                Text("Gemini Advisor")
                    .font(.subheadline.weight(.bold))
                Text("Read-only · Vault locked")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Fast / Deep mode toggle
            HStack(spacing: 2) {
                ForEach(AdvisorMode.allCases) { m in
                    let active = vm.mode == m
                    Button {
                        vm.mode = m
                    } label: {
                        Text(m.title)
                            .font(.caption2.weight(active ? .semibold : .medium))
                            .foregroundStyle(active ? .primary : .secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(active ? AppTab.spaceMap.accent.opacity(0.24) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Capsule().fill(Color.primary.opacity(0.06)))

            Button {
                vm.resetChat()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("New Chat")

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    vm.isOpen = false
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Close Advisor (⌘J)")
        }
    }

    private func attachedChipBar(node: DiskNode) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass.circle.fill")
                .foregroundStyle(AppTab.spaceMap.accent)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(node.name)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                    Text("Detective")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(AppTab.spaceMap.accent.opacity(0.2)))
                        .foregroundStyle(MacHealthPalette.readableAccent(AppTab.spaceMap.accent, for: scheme))
                }
                Text("\(node.sizeHuman) · \(node.url.path)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button {
                vm.detachNode()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppTab.spaceMap.accent.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(AppTab.spaceMap.accent.opacity(0.25), lineWidth: 1)
                )
        )
    }

    private var emptyStarterView: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Ask anything about your Mac")
                    .font(.headline)
                Text("Click the sparkle button on any folder in Space Map for instant Detective Mode analysis, or pick a prompt below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                starterChip("What unused apps haven't I opened in a while?")
                starterChip("What's eating my storage right now and what's safest to clean first?")
                starterChip("How are my memory, swap, and uptime looking?")
            }
        }
    }

    private func starterChip(_ prompt: String) -> some View {
        Button {
            vm.send(prompt: prompt, report: report, dustyReport: dustyReport)
        } label: {
            HStack {
                Text(prompt)
                    .font(.caption)
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
        }
        .buttonStyle(.plain)
    }

    private func messageBubble(_ msg: AdvisorMessage) -> some View {
        VStack(alignment: msg.role == .user ? .trailing : .leading, spacing: 8) {
            if msg.role == .user {
                VStack(alignment: .trailing, spacing: 3) {
                    if let name = msg.attachedPathName {
                        Label(name, systemImage: "folder.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Text(msg.text)
                        .font(.callout)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(AppTab.spaceMap.accent.opacity(0.20))
                        )
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if msg.usedDetectiveMode {
                        Label("Detective Mode", systemImage: "magnifyingglass")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(MacHealthPalette.readableAccent(AppTab.spaceMap.accent, for: scheme))
                    }
                    markdownText(msg.text)
                        .font(.callout)
                        .textSelection(.enabled)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                        )

                    if !msg.actions.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(msg.actions) { action in
                                guidedActionButton(action)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func guidedActionButton(_ action: GuidedAction) -> some View {
        Button {
            switch action {
            case .stageInCollector(_, _, let path):
                if let error = onStagePath(path) {
                    vm.statusNotice = nil
                    vm.errorMessage = error
                } else {
                    vm.errorMessage = nil
                    vm.statusNotice = "Staged \(URL(fileURLWithPath: path).lastPathComponent) in Collector"
                }
            case .revealInFinder(_, _, let path):
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            case .runCommand(_, let label, let command, let safety):
                vm.openCommandApproval(label: label, command: command, safety: safety)
            }
        } label: {
            HStack(spacing: 8) {
                switch action {
                case .stageInCollector:
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(AppTab.vault.accent)
                case .revealInFinder:
                    Image(systemName: "folder.fill")
                        .foregroundStyle(AppTab.smartClean.accent)
                case .runCommand(_, _, _, let safety):
                    Image(systemName: "terminal.fill")
                        .foregroundStyle(safety == .verifiedSafe ? AppTab.overview.accent : .orange)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(action.label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                    if case .runCommand(_, _, let cmd, let safety) = action {
                        HStack(spacing: 5) {
                            Text(cmd)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if safety == .verifiedSafe {
                                Label("Verified Safe", systemImage: "checkmark.circle.fill")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(AppTab.overview.accent.opacity(0.18)))
                                    .foregroundStyle(MacHealthPalette.readableAccent(AppTab.overview.accent, for: scheme))
                            } else {
                                Text("Review")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                                    .foregroundStyle(MacHealthPalette.readableAccent(MacHealthPalette.honey, for: scheme))
                            }
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(AppTab.spaceMap.accent.opacity(0.28), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var streamingBubble: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(vm.isRunningDetective ? "Running Detective inspection…" : "Gemini is thinking…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Stop") {
                    vm.cancelSending()
                }
                .font(.caption2)
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }

            if !vm.visibleStreamingText.isEmpty {
                markdownText(vm.visibleStreamingText)
                    .font(.callout)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                    )
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField(
                vm.attachedNode != nil
                    ? "Ask about \(vm.attachedNode!.name)…"
                    : "Ask about a file, app, or cleanup…",
                text: $vm.draftText,
                axis: .vertical
            )
            .focused($isInputFocused)
            .textFieldStyle(.plain)
                .lineLimit(1...4)
                .font(.callout)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
                .onSubmit {
                    vm.sendCurrentDraft(report: report, dustyReport: dustyReport)
                }

            Button {
                vm.sendCurrentDraft(report: report, dustyReport: dustyReport)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundStyle(
                        vm.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isSending
                            ? Color.secondary.opacity(0.4)
                            : AppTab.spaceMap.accent
                    )
            }
            .buttonStyle(.plain)
            .disabled(vm.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || vm.isSending)
        }
    }

    private func markdownText(_ raw: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let attr = try? AttributedString(markdown: raw, options: options) {
            return Text(attr)
        }
        return Text(raw)
    }
}

private struct CommandApprovalSheet: View {
    let pending: PendingCommandAction
    let isRunning: Bool
    let output: String
    let result: CommandExecutionResult?
    let errorText: String?
    let onApproveRun: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: pending.safety == .verifiedSafe ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(pending.safety == .verifiedSafe ? AppTab.overview.accent : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pending.label)
                        .font(.title3.weight(.bold))
                    Text(
                        pending.safety == .verifiedSafe
                            ? "Verified Safe Tool · Runs in your login shell after you approve"
                            : "Review Command Carefully · Check the exact command below before running"
                    )
                    .font(.caption)
                    .foregroundStyle(pending.safety == .verifiedSafe ? AppTab.overview.accent : .orange)
                }
                Spacer()
            }

            // Exact verbatim command
            Text(pending.command)
                .font(.callout.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )

            if isRunning || !output.isEmpty || result != nil || errorText != nil {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Output")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if isRunning {
                            ProgressView().controlSize(.small)
                        } else if let result {
                            Text(result.succeeded ? "Succeeded (exit 0)" : "Exited with code \(result.exitCode)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(result.succeeded ? AppTab.overview.accent : .red)
                        }
                    }

                    ScrollView {
                        Text(output.isEmpty ? (isRunning ? "Running…" : "(no output)") : output)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(height: 150)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.black.opacity(0.18))
                    )
                }
            }

            if let errorText {
                Text(errorText)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Divider()

            HStack {
                Spacer()
                Button(result != nil ? "Done" : (isRunning ? "Cancel Command" : "Cancel"), action: onCancel)
                    .keyboardShortcut(.cancelAction)

                if result == nil {
                    Button(isRunning ? "Running…" : "Approve & Run", action: onApproveRun)
                        .buttonStyle(.borderedProminent)
                        .tint(pending.safety == .verifiedSafe ? AppTab.overview.accent : .orange)
                        .disabled(isRunning)
                }
            }
        }
        .padding(22)
        .frame(width: 540)
    }
}
