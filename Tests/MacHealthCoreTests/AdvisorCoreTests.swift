import Foundation
import Testing
@testable import MacHealthCore

@Test func commandValidatorClassifiesVerifiedSafeAmberAndBlocksInjectionAndVault() {
    let fakeHome = URL(fileURLWithPath: "/Users/testuser", isDirectory: true)
    let validator = GuidedCommandValidator(vaultGuard: ProtectedVaultGuard(homeDirectory: fakeHome))

    // Verified safe tools (single clean command)
    #expect(validator.classify("pnpm store prune") == .verifiedSafe)
    #expect(validator.classify("brew cleanup --prune=all") == .verifiedSafe)
    #expect(validator.classify("xcrun simctl delete unavailable") == .verifiedSafe)
    #expect(validator.classify("uv cache clean") == .verifiedSafe)

    // Legitimate non-allowlisted cleanup command -> amber review
    #expect(validator.classify("go clean -modcache") == .reviewCarefully)

    // Review Focus #1: Chained command starting with safe prefix must NEVER be verifiedSafe, and dangerous suffix must be blocked
    if case .blocked = validator.classify("pnpm store prune && sudo rm -rf /") {
        // expected
    } else {
        Issue.record("Expected chained sudo command to be blocked")
    }

    if case .blocked = validator.classify("brew cleanup; rm -rf ~/Library/Messages") {
        // expected
    } else {
        Issue.record("Expected command touching Messages to be blocked")
    }

    if case .blocked = validator.classify("rm -rf ~") {
        // expected
    } else {
        Issue.record("Expected rm -rf ~ to be blocked")
    }

    // Chained benign command still cannot get green verifiedSafe badge
    #expect(validator.classify("pnpm store prune && echo done") == .reviewCarefully)
    // Critical #2: single-& chaining must NOT get verifiedSafe
    #expect(validator.classify("pnpm store prune & echo done") == .reviewCarefully)

    // Critical #2: obfuscated sudo, Vault ancestors, and /Users/<home> destructive rm must be blocked
    let mustBlock = [
        "pnpm store prune & /usr/bin/sudo rm -rf /tmp/x",
        "echo $(sudo ls)",
        "pnpm store prune && (sudo rm -rf /)",
        "rm -rf ~/Library",
        "rm -rf ~/Library/Application\\ Support",
        "rm -rf /Users/testuser",
        "/bin/rm -rf /",
        "rm -rf ~/Library/'Messages'",
    ]
    for cmd in mustBlock {
        if case .blocked = validator.classify(cmd) {
            // expected
        } else {
            Issue.record("Expected command to be blocked: \(cmd)")
        }
    }
}

@Test func guidedActionParserExtractsValidActionsDropsBlockedAndHandlesMalformedTags() {
    let fakeHome = URL(fileURLWithPath: "/Users/testuser", isDirectory: true)
    let vault = ProtectedVaultGuard(homeDirectory: fakeHome)
    let validator = GuidedCommandValidator(vaultGuard: vault)
    let parser = GuidedActionParser(vaultGuard: vault, commandValidator: validator)

    let reply = """
    That folder is pnpm's global package cache. Totally safe to clean!

    <guided_actions>
    [
      {"type": "run_command", "label": "Prune pnpm store", "command": "pnpm store prune"},
      {"type": "run_command", "label": "Bad sudo", "command": "sudo rm -rf /"},
      {"type": "stage_in_collector", "label": "Stage Vault", "path": "/Users/testuser/Library/Messages"},
      {"type": "stage_in_collector", "label": "Stage pnpm store", "path": "/Users/testuser/Library/pnpm/store/v11"},
      {"type": "reveal_in_finder", "label": "Reveal in Finder", "path": "/Users/testuser/Library/pnpm/store/v11"}
    ]
    </guided_actions>
    """

    let parsed = parser.parse(reply)
    #expect(!parsed.prose.contains("<guided_actions>"))
    #expect(parsed.prose.contains("pnpm's global package cache"))
    #expect(parsed.actions.count == 3)
    #expect(parsed.droppedCount == 2)

    // Review Focus #4: Malformed JSON / unclosed tag must never crash or leave raw tags
    let broken = "Here is my answer.\n<guided_actions>not valid json"
    let parsedBroken = parser.parse(broken)
    #expect(parsedBroken.prose == "Here is my answer.")
    #expect(parsedBroken.actions.isEmpty)

    // Important #4: Markdown-fenced JSON + one bad element still preserves valid actions & blocks Vault reveal
    let fencedReply = """
    Try pruning pnpm.
    <guided_actions>
    ```json
    [
      {"type": "run_command", "label": "Prune pnpm", "command": "pnpm store prune"},
      {"broken": 123},
      {"type": "reveal_in_finder", "label": "Open Messages", "path": "/Users/testuser/Library/Messages"}
    ]
    ```
    </guided_actions>
    """
    let parsedFenced = parser.parse(fencedReply)
    #expect(parsedFenced.actions.count == 1)
    #expect(parsedFenced.droppedCount == 2)
}
