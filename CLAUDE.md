# AGENTS.md

## Read This First

**Before doing anything in this repository — including answering questions,
exploring files, or writing code — read `RESOURCES.md` at the root of this
repository in full.**

`RESOURCES.md` is the source of truth for:

- What we are building (Split OpenFeature Provider for Dart).
- Absolute paths to every sibling repo you must reference (`dart-client`,
  `testing-dart-client`, `dart-server-sdk`, `split-openfeature-provider-web-js`).
- The JS-provider design we are porting file-by-file.
- The `openfeature_dart_client_sdk` interfaces we must implement.
- The `splitio_client_side` API surface we are wrapping.
- The testing-app integration contract.
- The build sequence and style rules.

Do not skip it. Do not summarize it from memory. Read the file every session.

If `RESOURCES.md` and this file disagree, `RESOURCES.md` wins on **what** to
build; `AGENTS.md` wins on **how** to work.

## Project Overview

**Split OpenFeature Provider for Dart** — a pure-Dart package that adapts the
Split Dart client SDK (`splitio_client_side` from
`/Users/emmanuelzamora/projects/harness/dart-client`) to the OpenFeature
`FeatureProvider` contract defined by `openfeature_dart_client_sdk`
(from `/Users/emmanuelzamora/projects/dart-server-sdk`).

Working package name: **`split_openfeature_provider_dart_client`**  
Primary language: **Dart** (3.0.0+)  
Build system: **Plain `dart pub`** (single package — no Melos, no workspaces)  
Test framework: **`package:test`** (unit) + **`testing-dart-client`** browser
harness (e2e, QOS/Selenium-driven)  
Target platforms: **All Dart targets** — Dart VM, Flutter (Android, iOS, Web,
Desktop). No `dart:html` or `dart:io` in the provider package itself.  
Paradigm: **client-side / static-context** OpenFeature (matches the reference
JS web provider).

We are porting the reference JS provider at
`/Users/emmanuelzamora/projects/split-openfeature-provider-web-js` — its file
layout, semantics, and naming are the design source of truth.

## Build System

- **Build tool**: `dart pub` (no Melos — this is a single package repo).
- **Root pubspec**: `pubspec.yaml` at the repo root.
- **Install deps**: `dart pub get`
- **Upgrade deps**: `dart pub upgrade`
- **Clean**: `rm -rf .dart_tool/ build/`

## Testing

### Unit tests (in this repo)

- **Run all tests**: `dart test`
- **Run a single test file**: `dart test test/path/to/file_test.dart`
- **Run with coverage**: `dart test --coverage=coverage && dart pub run coverage:format_coverage --lcov --in=coverage --out=coverage/lcov.info --report-on=lib`
- **Test file naming**: `test/**/*_test.dart`

### End-to-end tests (via `testing-dart-client`)

E2E happens **outside this repo**, inside
`/Users/emmanuelzamora/projects/harness/testing-dart-client`. That app hosts a
browser harness driven by Selenium/QOS, with a page per OpenFeature endpoint
under `/openfeature/`.

- **Wire the provider in**: add a `path:` dependency on this package to
  `testing-dart-client/pubspec.yaml`, then replace the placeholder in
  `testing-dart-client/web/openfeature/split_provider.dart` with a real
  `OpenFeatureSplitProvider(...)` construction.
- **Run locally**: from `testing-dart-client`,
  `dart run build_runner serve web --hostname=0.0.0.0 --port=8080`, then hit
  `http://localhost:8080/openfeature/{page}.html` in a browser.
- **Selenium harness**: run through the QOS test suite that exercises each
  page (`getboolean`, `getstring`, `getinteger`, `getdouble`, `getobject`,
  `track`, `automation`, `version`, `config`).

Any change to the provider's observable behavior MUST be exercised through
the `testing-dart-client` harness before it lands.

## Linting & Formatting

- **Lint check**: `dart analyze`
- **Format check**: `dart format --set-exit-if-changed .`
- **Format fix**: `dart format -w .`
- **Static analysis lints**: `analysis_options.yaml` at the repo root (align
  with the `lints` package used by `openfeature_dart_client_sdk` — `lints: ^4.0.0`).

## Git Workflow

- **Branch naming**: `feature/JIRA-xxx-description` or `fix/JIRA-xxx-description`.
- **Commit format**: `feat|fix|chore|test|docs|refactor: [JIRA-xxx]: Description`.
- **PR title format**: same as commit format.
- **Default branch**: `main`.
- **Merge strategy**: squash commits preferred for clarity.

## DOs

- Always run `dart test` and `dart analyze` before committing.
- Always run `dart format -w .` before committing.
- Mirror the JS provider's file layout (`lib/src/{types,context,parsers,evaluation,events,provider}.dart`).
- Keep the public API narrow — export only `OpenFeatureSplitProvider` (and any
  strictly necessary types) from `lib/split_openfeature_provider_dart_client.dart`.
- Document every public API with `///` doc comments.
- Update `CHANGELOG.md` for every user-facing change.
- Update `RESOURCES.md` when the reference layout, sibling paths, or design
  contract changes.
- When wiring the provider into `testing-dart-client`, verify each page under
  `/openfeature/` behaves as expected in a real browser.
- Match error semantics of the JS provider: `'control'` treatment MUST surface
  as `ErrorCode.flagNotFound`; invalid boolean/number/JSON MUST throw
  `ParseError`.

## DON'Ts

- Never introduce `dart:html`, `dart:io`, or `dart:ffi` inside the provider
  package — it must run everywhere `splitio_client_side` runs.
- Never construct a `SplitFactory` inside the provider. The factory is always
  injected via the constructor (mirror the JS provider's injection contract).
- Never leak `SplitClient`, `SplitFactory`, or any `splitio_commons` type
  through the public API of this package. Keep them internal.
- Never widen the public export list without a design discussion.
- Never force-push to `main` or `master`.
- Never commit secrets, `.env` files, API keys, or SDK keys.
- Never skip linting or tests (`--no-verify` is forbidden).
- Never commit `.dart_tool/`, `build/`, `coverage/`, `pubspec.lock` for
  application repos (but do commit `pubspec.lock` for this package? — see
  Dart's guidance for library packages: **omit** `pubspec.lock` from VCS for
  packages published to pub.dev).
- Never edit files inside sibling repos (`dart-client`, `testing-dart-client`,
  `dart-server-sdk`, `split-openfeature-provider-web-js`) from this
  repo's workflow without explicit user approval. Cross-repo changes live in
  their own PRs, in the appropriate repo.

## Commit Message Rules

- Format: `feat|fix|chore|test|docs|refactor: [JIRA-xxx]: Description`.
- **NEVER add `Co-Authored-By` lines** to commit messages — not for any tool,
  agent, or assistant. (This mirrors the `dart-client` rule.)

## Commands to Never Run

- `git push --force origin main`
- `git push --force origin master`
- `git commit --no-verify` or `git push --no-verify`
- `rm -rf .dart_tool/` in a sibling repo without user consent
- `git reset --hard` without explicit user confirmation
- `dart pub publish` without user confirmation
- Anything that modifies sibling repos (`dart-client`, `testing-dart-client`,
  `dart-server-sdk`, `split-openfeature-provider-web-js`) — cross-repo edits
  require an explicit ask.

## Project Structure

```
split-openfeature-provider-dart-client/
├── AGENTS.md                                # This file
├── CLAUDE.md                                # Same content — read by Claude Code
├── RESOURCES.md                             # Source of truth: paths, references, design contract
├── README.md                                # User-facing setup + usage (mirror JS provider README)
├── CHANGELOG.md                             # Semver-ordered user-facing changes
├── LICENSE                                  # Apache-2.0
├── pubspec.yaml                             # Single package manifest
├── analysis_options.yaml                    # Lints
├── lib/
│   ├── split_openfeature_provider_dart_client.dart # Barrel — public surface only
│   └── src/
│       ├── types.dart                       # Consumer, controlTreatment const, shared internal types
│       ├── context.dart                     # transformContext(EvaluationContext, defaultTrafficType)
│       ├── parsers.dart                     # parseBooleanTreatment / parseValidNumber / parseValidJsonObject
│       ├── evaluation.dart                  # evaluateTreatment(SplitClient, flagKey, Consumer)
│       ├── events.dart                      # bridge whenReady/whenTimeout/whenUpdated → ProviderEvent stream
│       └── provider.dart                    # OpenFeatureSplitProvider class
├── test/
│   ├── context_test.dart
│   ├── parsers_test.dart
│   ├── evaluation_test.dart
│   ├── events_test.dart
│   └── provider_test.dart
└── example/                                 # Optional: minimal Dart program using the provider
    └── main.dart
```

**Why this shape:** it is a straight port of the JS provider's
`src/lib/{types,context,evaluation,events,parsers,js-split-provider}.ts`
into Dart's `lib/src/*.dart` idiom. Keeping it in lockstep with the JS
provider makes future porting of new features symmetrical.

## Important Folders

| Path | Purpose | Priority |
| --- | --- | --- |
| `lib/split_openfeature_provider_dart_client.dart` | Public export barrel — the entire API surface | High |
| `lib/src/provider.dart` | `OpenFeatureSplitProvider` — the class users instantiate | High |
| `lib/src/evaluation.dart` | Bridges `SplitClient.getTreatmentWithConfig` to `ResolutionDetails` | High |
| `lib/src/events.dart` | Bridges Split readiness/update futures to OF event stream | High |
| `lib/src/context.dart` | Translates `EvaluationContext` to Split's `Consumer` (targeting key + traffic type + attributes) | High |
| `lib/src/parsers.dart` | String-treatment → typed value coercion | Medium |
| `lib/src/types.dart` | Internal-only types + constants (`controlTreatment`) | Medium |
| `test/` | Unit tests, one file per `lib/src/` module | High |
| `RESOURCES.md` | Reference paths and design contract | High |
| `README.md` | Consumer-facing docs (must mirror the JS provider README's structure) | Medium |

## Package-Level Guidelines

1. **Dependencies**: only `openfeature_dart_client_sdk` (path) and
   `splitio_client_side` (path). Anything else needs user sign-off — see
   External Dependencies below.
2. **Test locally**: run `dart test` before every commit. Run the
   `testing-dart-client` harness before every PR that changes provider
   behavior.
3. **Versioning**: semver — patch for fixes, minor for features, major for
   breaking API changes. Bump `version:` in `pubspec.yaml` and add an entry
   to `CHANGELOG.md` in the same commit as the change.
4. **Documentation**: any new public symbol MUST carry a `///` doc comment.
   Any change to how users construct or use the provider MUST update
   `README.md`.
5. **Alignment with sibling packages**: if a symbol/type in
   `openfeature_dart_client_sdk` or `splitio_client_side` changes, mirror the
   change here in the same PR (or the next one) — do not leave the provider
   pinned to a stale API.

## Dart-Specific Guidelines

Follow the same Dart discipline the sibling repos already enforce:

- Prefer `final class` for concrete implementations; `abstract interface class`
  for contract-only types.
- Prefer `Object?` over `dynamic` in public API.
- No `late` on public fields.
- No `dart:mirrors`, no build-time code generation, no `dart:ffi`.
- Use `Stream`/`StreamController` for event bridging; `Future` for one-shot
  lifecycle waits.
- Where the JS provider uses `throw new ParseError(...)`, in Dart use the
  `ParseError` exposed by `openfeature_dart_client_sdk` (from `error.dart`
  or the `ErrorCode` enum with a synthesized `OpenFeatureException`).

Look at the sibling repo's Claude Code Dart skills for tooling:
`dart-run-static-analysis`, `dart-add-unit-test`, `dart-fix-runtime-errors`,
`dart-generate-test-mocks`, `dart-scaffold-package`, `dart-collect-coverage`,
`dart-resolve-package-conflicts`. Use them when the task fits — they handle
Dart-specific complexity.

## Development Flow

**Tidy First, then TDD. RED → GREEN → REFACTOR.**

### New Features / Ports

Before implementing any feature or new port from the JS provider:

1. **Confirm the reference behavior.** Open the corresponding TS file in
   `/Users/emmanuelzamora/projects/split-openfeature-provider-web-js/src/lib/`
   and read the exact semantics. If Dart differs (e.g. `int` vs `double`),
   flag the divergence in the PR description.
2. **Write the failing unit test first** in `test/` — one test file per
   `lib/src/` module. Commit the failing test alone if the feature is
   user-visible.
3. **Check `RESOURCES.md`** for any design decision or open question that
   applies. If unresolved, ask the user before implementing.
4. **Tidy First** — structural changes (rename, extract, move) as separate
   commits, no behavior change.
5. **Implement** the minimum code to make tests pass (GREEN).
6. **Wire into `testing-dart-client`** if the change is externally visible.
   Test each affected page in a browser.
7. **Refactor** — clean up with tests green; commit separately.
8. **Update `CHANGELOG.md`** and, if needed, `README.md` and `RESOURCES.md`.

### Bug Fixes

1. **Failing test first**: unit test in `test/`; if the bug is only visible in
   the browser, add a QOS/Selenium check in `testing-dart-client`.
2. **Confirm against the JS reference** — is the JS provider correct on this
   point? If so, port its fix. If the JS provider has the same bug, raise it
   with the user before fixing here alone.
3. **Tidy First** if structural changes help — separate commit.
4. **Minimal fix** — RED → GREEN → REFACTOR.
5. **`dart test` and `dart analyze`** — no regressions.

## e2e Testing Requirements

The provider's observable behavior is exercised through the
**`testing-dart-client`** browser harness. This is our e2e surface.

Any change that affects:

- Provider ready / stale / error / configuration-changed events
- Any of the five `resolve*Value` methods
- `onContextChanged` reconciliation
- `track`
- `shutdown`

…MUST be verified through the corresponding `/openfeature/{page}.html` page in
`testing-dart-client` before being considered complete. The pages are:

- `getboolean.html`, `getstring.html`, `getinteger.html`, `getdouble.html`,
  `getobject.html` — evaluate flag / details.
- `track.html` — trigger `client.track` and inspect Split's impression /
  event recorders.
- `automation.html` — QOS-driven full flows.
- `version.html`, `config.html` — provider metadata / config surface.

If a page does not yet exercise the behavior you changed, add coverage there
(or coordinate with the user to extend the harness).

## Platform Compatibility

This package MUST run on every Dart target with no platform-specific code in
its own tree:

- **Dart VM** (servers, CLI, native apps)
- **Flutter** — Android, iOS, Web, Desktop (macOS, Windows, Linux)
- **Browser-compiled Dart** via `build_web_compilers` (this is how
  `testing-dart-client` consumes it)
- **Minimum SDK**: `dart: '>=3.0.0 <4.0.0'`

Rules that follow:

- **No `dart:html`, `dart:io`, `dart:ffi`** in the provider package. Anything
  platform-specific belongs in the consumer or behind an injected interface.
- **No `BigInt`** on the hot path (slow on Dart→JS). Not expected to be
  needed here; if it is, raise it.
- **New dependencies MUST be verified for every target** before being
  approved — see External Dependencies.
- Tests that must be platform-specific: use `@TestOn` from `package:test`.

## External Dependencies

Adding any new external dependency (any `pub.dev` package beyond
`openfeature_dart_client_sdk`, `splitio_client_side`, and standard `dev_dependencies`
like `lints`, `test`, `coverage`) MUST be raised with the user before adding
it. It is a conscious architectural decision — not a convenience.

Before proposing a new dependency:

1. Ask whether the JS provider needed the equivalent, and how — often the
   answer is "hand-written".
2. Ask whether an already-approved dependency covers it.
3. Consider a few lines of hand-written code.

If genuinely needed, surface it explicitly: name the package, explain why,
verify it works on all targets, and wait for user approval before touching
`pubspec.yaml`.

## Public API Stability

The public API surface is deliberately tiny:

- **`OpenFeatureSplitProvider`** class — the only class users instantiate.
- Its constructor accepts a **fully-constructed `SplitFactory`**.
- Its interface conformance is defined by `openfeature_dart_client_sdk`:
  `FeatureProvider`, `InitializableProvider`, `ShutdownProvider`,
  `ContextReconciliationProvider`, `ProviderEventSource`, `TrackingProvider`.

Any change to:

- The constructor signature
- The set of interfaces implemented
- The behavior of `initialize` / `shutdown` / `onContextChanged`
- The event bridging semantics
- The `track` signature

…MUST be raised with the user before implementation. Testing convenience is
never a sufficient reason to change the API. Acceptable reasons:

- The OpenFeature spec (or the Dart OF SDK) requires it.
- A confirmed defect in `RESOURCES.md`'s design, agreed with the user.
- A deliberate, user-approved design revision (record it in `RESOURCES.md`
  in the same PR).

## Class Size Limits

Same discipline as `dart-client`: LOC = physical span of the class body
(declaration through closing brace, comments and blanks included). Generated
files exempt.

- **Hard limit**: a class **MUST NOT** exceed **200 LOC**. Split before merging.
- **Soft limit**: a class **SHOULD NOT** exceed **150 LOC**. Reconsider
  responsibilities at review.
- LOC is a smell detector, not the whole judgment. Long classes that are one
  cohesive responsibility with low branching MAY exceed the limit **only**
  with a documented exemption.

**When approaching the limit**, apply in rough order of preference:

1. **Extract Class** — split method clusters touching disjoint field subsets.
2. **Extract Collaborator behind an interface** — separate I/O or event
   bridging into an injected seam.
3. **Strategy / polymorphism** — replace long conditional trees.
4. **Extract helper class** — pull cohesive private helpers into their own
   class, one class per file.

All splits follow **Tidy First**: extraction is a separate commit from any
behavior change, with tests green before and after.

**Exemptions.** A class that legitimately exceeds 200 LOC MUST carry a
single-line comment immediately above its declaration:

```dart
// LOC-exemption: <one-line reason>. Approved <YYYY-MM-DD>.
```

Exemptions require user approval — an agent MUST NOT self-grant one.

## Alignment with Reference Repos

This project depends on the correctness and stability of three sibling repos.
Treat them as inputs, not as places to edit from this workflow.

- **`split-openfeature-provider-web-js`** — the design source of truth. Every
  behavior in this Dart provider must have a direct analogue in the JS
  provider unless the JS provider is documented as wrong (in `RESOURCES.md`
  §8). When a semantic question arises, read the JS source first.
- **`openfeature_dart_client_sdk`** — defines every interface we implement.
  If a required capability is missing, raise it with the user rather than
  working around it.
- **`splitio_client_side`** — the Split SDK we wrap. If the API surface we
  need is missing (e.g. a `stale-from-cache` signal — see `RESOURCES.md` §8),
  raise it with the user rather than reaching around it.

**Reading these repos is normal work. Editing them is not.** Any cross-repo
edit requires explicit user approval and lives in a PR in that repo, not
this one.

## Sync Between `RESOURCES.md` and Reality

`RESOURCES.md` and the actual state of sibling repos MUST stay in sync:

1. If you notice a sibling path has changed, a reference file was renamed,
   or a design decision has drifted, **update `RESOURCES.md` in the same PR
   as the code change that revealed it**.
2. If a user instruction conflicts with `RESOURCES.md`, flag the conflict
   explicitly and ask which wins. Do not silently deviate.
3. If a design assumption in `RESOURCES.md` proves wrong during
   implementation, stop, raise it, agree with the user, and update
   `RESOURCES.md` before landing code that contradicts it.

## End-of-Session

At the end of each session or after a task wraps up, ask the user:

> "Do you want to revise any of `AGENTS.md`, `CLAUDE.md`, `RESOURCES.md`, or
> `README.md` to reflect what we built or decided?"

## When to Ask for Help

- The JS reference provider and the Dart OF SDK disagree on semantics.
- The Split Dart client SDK is missing a capability the JS provider relies
  on (e.g. `SDK_READY_FROM_CACHE`).
- A test fails on one Dart target but not another (Web vs VM).
- Cross-repo edits look necessary.
- Adding an external dependency.
- Any change to the public API surface (constructor, interfaces
  implemented, event semantics).
- Version conflicts between sibling packages' pubspecs.
