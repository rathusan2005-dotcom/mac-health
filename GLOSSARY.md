# Mac Health

A local-first macOS desktop companion for inspecting disk usage, maintaining system health, and making safe cleanup decisions with guided advice.

## Language

**Advisor**:
The read-only in-app guide that explains files, folders, apps, and system vitals, assesses cleanup safety, and proposes explicit actions for the user to approve.
_Avoid_: Chatbot, copilot, AI pane, assistant

**Context Packet**:
The scoped snapshot of Mac metadata attached to an Advisor turn so it can reason about a specific path, app, or system state.
_Avoid_: Prompt dump, payload, telemetry

**Collector**:
The staging area in Space Map where the user gathers files and folders to review together before moving them to macOS Trash.
_Avoid_: Cart, queue, staging tray, bin queue

**Protected Vault**:
The set of personal and system-critical paths that Mac Health hard-locks from staging, trashing, or modification across every feature.
_Avoid_: Blocklist, safelist, exclusion list

**Guided Action**:
An explicit, typed action button proposed by the Advisor (such as staging an item in the Collector, revealing in Finder, or running an approved maintenance command) that only executes after the user clicks and confirms it.
_Avoid_: Auto-fix, tool call, macro, quick action

**Detective Mode**:
The deeper read-only investigation mode used when asking about a specific file, folder, or concern, inspecting non-Vault manifests, installed-app ownership, and system references before advising.
_Avoid_: Agent mode, full-access mode, deep search
