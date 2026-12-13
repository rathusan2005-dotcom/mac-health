# Use Local `agy` CLI Bridge as Default Advisor Provider

Status: accepted

Mac Health needs an in-app Gemini Advisor without forcing the user to pay separately for a Google Cloud API key when they already have a personal Google AI Pro subscription. We decided to invoke the locally installed `agy` CLI (`--output-format stream-json --input-format stream-json --disable-slash-commands`) behind a swappable `AdvisorProvider` protocol in `MacHealthCore`, keeping one warm session per open Advisor drawer to amortize the ~10s CLI startup into ~1.5–2s follow-up turns.

## Considered Options
- **Google AI Studio REST API Key**: Sub-second latency and zero external process dependency, but separate from the user's Google AI Pro plan and subject to free-tier quota limits and training-data policies unless billed.
- **Local `agy` CLI Bridge (Selected)**: Zero API-key setup, reuses existing Google AI Pro authentication, supports fast/deep model switching, and remains swappable behind `AdvisorProvider` if an API-key provider is added later.

## Consequences
- Mac Health's Advisor depends on `agy` being installed and signed in on the user's Mac; if unavailable or signed out, the UI must surface a clear `agy login` recovery hint.
- Non-JSON warning lines emitted by `agy` must be ignored by the NDJSON stream parser.
