import AppKit
import SwiftUI

/// Renders crisp, unclipped floating tooltips above icon buttons without parent list invalidation
/// or macOS `.help()`'s multi-second delay.
@MainActor
final class InstantTooltipPresenter {
    static let shared = InstantTooltipPresenter()

    private var panel: NSPanel?
    private var showTask: Task<Void, Never>?
    private var activeOwnerID: UUID?

    private init() {
        let center = NotificationCenter.default
        for name in [
            NSApplication.didResignActiveNotification,
            NSApplication.willHideNotification,
            NSWindow.willMiniaturizeNotification,
        ] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in
                    InstantTooltipPresenter.shared.hideAll()
                }
            }
        }
    }

    func scheduleShow(text: String, anchorRect: CGRect, scheme: ColorScheme, ownerID: UUID) {
        showTask?.cancel()
        let isAlreadyVisibleForOwner = (activeOwnerID == ownerID && panel?.isVisible == true)
        activeOwnerID = ownerID

        if isAlreadyVisibleForOwner {
            present(text: text, anchorRect: anchorRect, scheme: scheme, ownerID: ownerID)
            return
        }

        showTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(110))
            guard !Task.isCancelled, let self, self.activeOwnerID == ownerID else { return }
            self.present(text: text, anchorRect: anchorRect, scheme: scheme, ownerID: ownerID)
        }
    }

    func hide(ownerID: UUID) {
        guard activeOwnerID == ownerID else { return }
        hideAll()
    }

    func hideAll() {
        showTask?.cancel()
        showTask = nil
        activeOwnerID = nil
        panel?.orderOut(nil)
    }

    private func present(text: String, anchorRect: CGRect, scheme: ColorScheme, ownerID: UUID) {
        guard activeOwnerID == ownerID, !text.isEmpty else { return }

        let tooltipView = TooltipBubbleView(text: text, scheme: scheme)
            .environment(\.colorScheme, scheme)

        let hosting = NSHostingView(rootView: tooltipView)
        let size = hosting.fittingSize
        guard size.width > 0, size.height > 0 else { return }

        let panel = ensurePanel()
        panel.contentView = hosting

        let screenFrame = (
            NSScreen.screens.first(where: { $0.frame.intersects(anchorRect) })
                ?? NSScreen.main
        )?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)

        let margin: CGFloat = 8
        let gap: CGFloat = 7

        var originX = anchorRect.midX - (size.width / 2)
        originX = max(screenFrame.minX + margin, min(originX, screenFrame.maxX - size.width - margin))

        var originY = anchorRect.maxY + gap
        if originY + size.height > screenFrame.maxY - margin {
            originY = anchorRect.minY - size.height - gap
        }
        originY = max(screenFrame.minY + margin, originY)

        panel.setFrame(CGRect(x: round(originX), y: round(originY), width: size.width, height: size.height), display: true)
        panel.orderFront(nil)
    }

    private func ensurePanel() -> NSPanel {
        if let existing = panel {
            return existing
        }
        let created = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        created.isFloatingPanel = true
        created.level = .floating
        created.ignoresMouseEvents = true
        created.isOpaque = false
        created.backgroundColor = .clear
        created.hasShadow = false
        created.hidesOnDeactivate = true
        created.collectionBehavior = [.transient, .ignoresCycle]
        panel = created
        return created
    }
}

private struct TooltipBubbleView: View {
    let text: String
    let scheme: ColorScheme

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(.primary)
            .fixedSize()
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(MacHealthPalette.pillBarFill(for: scheme))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                scheme == .dark
                                    ? Color.white.opacity(0.18)
                                    : Color.black.opacity(0.10),
                                lineWidth: 1
                            )
                    )
            )
            .shadow(color: .black.opacity(scheme == .dark ? 0.38 : 0.16), radius: 8, y: 3)
            .padding(6)
    }
}

private struct TooltipAnchorView: NSViewRepresentable {
    let isHovered: Bool
    let text: String
    let scheme: ColorScheme
    let ownerID: UUID

    func makeCoordinator() -> Coordinator {
        Coordinator(ownerID: ownerID)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let coordinator = context.coordinator
        if isHovered {
            let needsUpdate = !coordinator.wasHovered || coordinator.lastText != text
            coordinator.wasHovered = true
            coordinator.lastText = text
            guard needsUpdate, let window = nsView.window, window.isVisible else { return }
            let rectInWindow = nsView.convert(nsView.bounds, to: nil)
            let screenRect = window.convertToScreen(rectInWindow)
            InstantTooltipPresenter.shared.scheduleShow(
                text: text,
                anchorRect: screenRect,
                scheme: scheme,
                ownerID: ownerID
            )
        } else if coordinator.wasHovered {
            coordinator.wasHovered = false
            InstantTooltipPresenter.shared.hide(ownerID: ownerID)
        }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        let id = coordinator.ownerID
        InstantTooltipPresenter.shared.hide(ownerID: id)
    }

    final class Coordinator {
        let ownerID: UUID
        var wasHovered = false
        var lastText = ""

        init(ownerID: UUID) {
            self.ownerID = ownerID
        }
    }
}

private struct InstantTooltipModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovered = false
    @State private var ownerID = UUID()

    let text: String

    func body(content: Content) -> some View {
        content
            .background(
                TooltipAnchorView(
                    isHovered: isHovered,
                    text: text,
                    scheme: scheme,
                    ownerID: ownerID
                )
                .allowsHitTesting(false)
            )
            .onHover { hovering in
                isHovered = hovering
            }
            .onDisappear {
                isHovered = false
                InstantTooltipPresenter.shared.hide(ownerID: ownerID)
            }
            .simultaneousGesture(
                TapGesture().onEnded {
                    InstantTooltipPresenter.shared.hide(ownerID: ownerID)
                }
            )
            .accessibilityLabel(text)
    }
}

extension View {
    func instantTooltip(_ text: String) -> some View {
        modifier(InstantTooltipModifier(text: text))
    }
}

/// Compact icon button with isolated local hover circle feedback and an instant tooltip.
struct ActionIconButton: View {
    @Environment(\.colorScheme) private var scheme
    @State private var isHovered = false

    let systemImage: String
    let tooltip: String
    let tint: Color
    var size: CGFloat = 24
    var iconFont: Font = .caption
    let action: () -> Void

    var body: some View {
        Button {
            InstantTooltipPresenter.shared.hideAll()
            action()
        } label: {
            Image(systemName: systemImage)
                .font(iconFont)
                .foregroundStyle(isHovered ? tint : tint.opacity(0.88))
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(isHovered ? MacHealthPalette.elevatedSubsurface(for: scheme).opacity(1.8) : Color.clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .scaleEffect(isHovered ? 1.08 : 1.0)
        .animation(.easeOut(duration: 0.14), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .instantTooltip(tooltip)
    }
}
