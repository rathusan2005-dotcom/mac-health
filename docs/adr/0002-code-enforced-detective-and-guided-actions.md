# Code-Enforced Swift PathDetective & Validated Guided Actions

Status: accepted

Mac Health's Advisor must do deep forensic detective work on mystery folders and apps while mathematically guaranteeing that Protected Vault / Tier 3 paths (`~/Library/Messages`, Game Saves, Voice Memos, Adobe Shield) are never read, leaked, or modified, and that the Advisor never executes destructive actions on its own. Rather than giving `agy` raw shell/file tool permissions and relying on prompt instructions, `MacHealthCore` runs a native Swift `PathDetective` hard-gated by `ProtectedVaultGuard` to assemble a rich forensic dossier (manifests, Spotlight metadata, open handles, LaunchAgent/Daemon references, package-manager registries), sends it to `agy` in a single turn, and parses a structured `<guided_actions>` JSON block into validated, user-approved SwiftUI buttons (`Stage in Collector`, `Reveal in Finder`, or `Approve & Run Command`).

## Considered Options
- **Raw `agy` Read-Only Tools (`--sandbox`)**: More open-ended for multi-step rabbit holes, but relies on prompt compliance rather than code-enforced `ProtectedVaultGuard` isolation and adds 15–30s of tool-loop latency per question.
- **Native Swift `PathDetective` + Validated `GuidedAction` Block (Selected)**: Guarantees Protected Vault exclusion in Swift code before any bytes reach the model, keeps replies snappy (~3–5s), and gates every mutation behind explicit user approval sheets.

## Consequences
- `PathDetective` owns forensic signal coverage; adding new ecosystem checks (e.g., Docker, Cargo, Conda) happens in tested Swift code rather than ad-hoc shell prompts.
- Every `<guided_actions>` command emitted by the Advisor is validated against `GuidedCommandValidator` (hard-blocking `sudo`, Protected Vault paths, and destructive root/home `rm -rf`) before rendering as clickable.
