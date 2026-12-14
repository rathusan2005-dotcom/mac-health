import MacHealthCore
import SwiftUI

struct VaultTabView: View {
    @Environment(\.colorScheme) private var scheme
    let report: AuditReport

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(AppTab.vault.accent.opacity(0.18))
                        .frame(width: 50, height: 50)
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(AppTab.vault.accent)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Protected Vault")
                        .font(.title2.weight(.bold))
                    Text("Hard-locked in MacHealthCore across Smart Clean, Space Map, Dusty Apps, and Detective Mode. These paths can never be staged, inspected, or trashed.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }
            .frostedCard(accent: AppTab.vault.accent)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                vaultItemCard(
                    icon: "message.fill",
                    title: "iMessage History",
                    path: "~/Library/Messages",
                    detail: "Local database & attachments (iCloud synced)",
                    statusText: "Hard-Locked",
                    statusOK: true
                )

                vaultItemCard(
                    icon: "gamecontroller.fill",
                    title: "Game Saves",
                    path: "~/Library/Application Support/{minecraft, Terraria, GSE Saves}",
                    detail: "World saves, textures & emulator saves",
                    statusText: "Hard-Locked",
                    statusOK: true
                )

                vaultItemCard(
                    icon: "waveform",
                    title: "Voice Memos",
                    path: "com.apple.voicememos & VoiceMemos.shared",
                    detail: "Personal recordings & group containers",
                    statusText: "Hard-Locked",
                    statusOK: true
                )

                vaultItemCard(
                    icon: "checkmark.shield.fill",
                    title: "Adobe Shield",
                    path: "DT.BlockAdobe.sh & /Library/LaunchDaemons",
                    detail: report.adobeShield.isProtected
                        ? "DT.BlockAdobe active · AGM daemon stopped"
                        : "Check AGM status in LaunchDaemons!",
                    statusText: report.adobeShield.isProtected ? "Shield OK" : "Check AGM",
                    statusOK: report.adobeShield.isProtected
                )
            }
        }
    }

    private func vaultItemCard(
        icon: String,
        title: String,
        path: String,
        detail: String,
        statusText: String,
        statusOK: Bool
    ) -> some View {
        let badgeColor = statusOK ? AppTab.vault.accent : MacHealthPalette.coral

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(badgeColor.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(badgeColor)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.headline)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Text(statusText)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(badgeColor.opacity(0.16)))
                    .foregroundStyle(MacHealthPalette.readableAccent(badgeColor, for: scheme))
            }

            Text(path)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(MacHealthPalette.elevatedSubsurface(for: scheme))
                )
        }
        .frostedCard()
    }
}
