import Foundation
import Testing
@testable import MacHealthCore

@Test func agyStreamParserIgnoresWarningNoiseAndExtractsDeltasAndConversationID() {
    let lines = [
        "warning: Invalid \"unsandboxed\" permission rules found; they are ignored:",
        "  ~/.gemini/config/config.json:",
        "{\"event\":\"init\",\"conversation_id\":\"conv-123\",\"init\":{\"model\":\"gemini-4-hydrogen-low\"}}",
        "{\"event\":\"step_update\",\"step_update\":{\"conversation_id\":\"conv-123\",\"step_type\":\"user_input\",\"state\":\"DONE\"}}",
        "{\"event\":\"step_update\",\"step_update\":{\"conversation_id\":\"conv-123\",\"step_type\":\"agent_response\",\"state\":\"ACTIVE\",\"text_delta\":\"Safe \"}}",
        "{\"event\":\"step_update\",\"step_update\":{\"conversation_id\":\"conv-123\",\"step_type\":\"agent_response\",\"state\":\"DONE\",\"text_delta\":\"to delete!\"}}",
        "{\"event\":\"result\",\"result\":{\"conversation_id\":\"conv-123\",\"status\":\"SUCCESS\",\"response\":\"Safe to delete!\"}}",
    ]

    var parser = AgyStreamParser()
    var deltas: [String] = []

    for line in lines {
        if let delta = parser.consumeLine(line) {
            deltas.append(delta)
        }
    }

    #expect(parser.conversationID == "conv-123")
    #expect(deltas == ["Safe ", "to delete!"])
    #expect(parser.finalResponse == "Safe to delete!")
    #expect(parser.errorMessage == nil)
}
