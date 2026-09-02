# Scaffold: `split_openfeature_provider_dart_client`

**Date:** 2026-09-02
**Status:** Approved
**Scope:** Session 1 — package scaffold only. No `src/*.dart` module ports, no
`git init`, no CHANGELOG/LICENSE/example.

## Purpose

Stand up an empty-but-valid Dart package skeleton for the Split OpenFeature
provider so that subsequent sessions can port `types.dart`, `context.dart`,
`parsers.dart`, `evaluation.dart`, `events.dart`, and `provider.dart` from the
JS reference on top of a working `pub get` / `analyze` / `test` baseline.

The intended shape of the public API (`class OpenFeatureSplitProvider`) is
stubbed in the barrel from day one so downstream consumers — especially
`testing-dart-client` — can see the export surface early.

## Non-goals

- No implementation of any `FeatureProvider` interface method.
- No `git init` or first commit (user preference — repo initialization deferred).
- No `CHANGELOG.md`, `LICENSE`, or `example/main.dart` in this session.
- No `analysis_options.yaml` customization beyond `lints/recommended`.
- No CI files.

## Files created (7)

### 1. `pubspec.yaml`

```yaml
name: split_openfeature_provider_dart_client
description: Split OpenFeature provider for Dart — adapts splitio_client_side to the OpenFeature FeatureProvider contract.
version: 0.0.1-dev
publish_to: none

environment:
  sdk: ^3.12.2

dependencies:
  openfeature_dart_client_sdk: ^0.0.1-beta.1
  splitio_client_side: ^1.0.0

dev_dependencies:
  lints: ^6.0.0
  test: ^1.26.3
```

**Rationale:**

- `publish_to: none` guards against accidental `dart pub publish` during
  early development. Removed when ready to release.
- SDK floor `^3.12.2` matches `openfeature_dart_client_sdk`'s constraint;
  our floor cannot be looser than a dep's floor.
- `openfeature_dart_client_sdk: ^0.0.1-beta.1` — the version currently in
  the sibling repo's `pubspec.yaml`. Consumed from pub.dev at build time.
- `splitio_client_side: ^1.0.0` — the version in the sibling repo's
  `pubspec.yaml`. Consumed from pub.dev at build time; overridden to a
  local path during development (see `pubspec_overrides.yaml`).
- `lints: ^6.0.0` matches the sibling client SDK. Note: `CLAUDE.md`
  currently says `^4.0.0` — reconcile in a follow-up.

### 2. `pubspec_overrides.yaml` (gitignored)

```yaml
dependency_overrides:
  splitio_client_side:
    path: ../harness/dart-client/packages/splitio_client_side
```

Standard Dart local-dev pattern. Committed `pubspec.yaml` describes the
release-time dep graph; `pubspec_overrides.yaml` redirects the in-flight
Split SDK to the local checkout during development.
`openfeature_dart_client_sdk` is NOT overridden — we consume it as
published on pub.dev at all times. Gitignored so each developer manages
their own overrides.

### 3. `.gitignore`

```
.dart_tool/
build/
coverage/
pubspec.lock
pubspec_overrides.yaml
.DS_Store
```

`pubspec.lock` is excluded per Dart's guidance for library packages
(consumers should resolve their own transitive graph).

### 4. `analysis_options.yaml`

```yaml
include: package:lints/recommended.yaml
```

Start minimal. Extra rules (`avoid_dynamic_calls`, `public_member_api_docs`,
etc.) can be layered on when they earn their keep during the ports.

### 5. `lib/split_openfeature_provider_dart_client.dart`

Public barrel with a stub of the exported class. No `library;` directive
(modern Dart style — the file's path *is* its identity).

```dart
/// Split OpenFeature provider for Dart.
///
/// Public API entry point. During development this file exposes a stub
/// `OpenFeatureSplitProvider` class; subsequent commits will move the
/// implementation to `lib/src/provider.dart` and re-export it from here.
class OpenFeatureSplitProvider {}
```

The stub compiles under `lints/recommended` because `recommended` does not
enforce `public_member_api_docs`. When we port `provider.dart`, this file
becomes a one-liner:

```dart
export 'src/provider.dart' show OpenFeatureSplitProvider;
```

### 6. `test/`

Empty directory. `dart test` on an empty `test/` prints "No tests
ran." and exits 0.

### 7. `README.md`

Short paragraph — what the package is, that it is under active development,
and a pointer to `RESOURCES.md`. Will be replaced with a mirror of the JS
provider README once the API surface is real.

```markdown
# split_openfeature_provider_dart_client

Split OpenFeature provider for Dart — adapts the Split Dart client SDK
(`splitio_client_side`) to the OpenFeature `FeatureProvider` contract
defined by `openfeature_dart_client_sdk`.

**Status:** Under active development. Not yet functional. Public API is a
stub while individual modules (`types`, `context`, `parsers`, `evaluation`,
`events`, `provider`) are ported from the JS reference provider.

See `RESOURCES.md` at the repo root for design contract, sibling repo
paths, and build sequence.
```

## Verification

After scaffold, from `/Users/emmanuelzamora/projects/split-openfeature-provider-dart-client/`:

- `dart pub get` — resolves cleanly, uses local override for
  `openfeature_dart_client_sdk`.
- `dart analyze` — no errors, no warnings.
- `dart format --set-exit-if-changed .` — clean.
- `dart test` — reports "No tests ran.", exits 0.

Each must pass before this session's work is considered done.

## Follow-ups (out of scope for this session)

Flagged during scaffold planning; require user decisions:

1. **`CLAUDE.md` lints version drift.** `CLAUDE.md` says `lints: ^4.0.0`;
   the sibling `openfeature_dart_client_sdk` uses `^6.0.0`. This scaffold
   follows the sibling (`^6.0.0`) per `RESOURCES.md` §11 sync rule.
   `CLAUDE.md` should be updated in a follow-up.
2. **`CLAUDE.md` SDK constraint drift.** `CLAUDE.md` says
   `dart: '>=3.0.0 <4.0.0'`; our effective floor is `^3.12.2` due to the
   client SDK's constraint.
3. **Version pin for `openfeature_dart_client_sdk`.** Pinned at
   `^0.0.1-beta.1` from the sibling's current `pubspec.yaml`. Confirm this
   is the intended release target.
4. **`git init` timing.** Deferred to the user.
5. **`CHANGELOG.md`, `LICENSE`, `example/`.** Land alongside the first
   user-visible port or when preparing to publish.

## Downstream shape (informational, not implemented here)

The scaffold anticipates this final layout, but only the marked files are
created in this session:

```
split-openfeature-provider-dart-client/
├── .gitignore                                # ← created
├── AGENTS.md
├── CLAUDE.md
├── RESOURCES.md
├── README.md                                 # ← created
├── pubspec.yaml                              # ← created
├── pubspec_overrides.yaml                    # ← created (gitignored)
├── analysis_options.yaml                     # ← created
├── lib/
│   ├── split_openfeature_provider_dart_client.dart  # ← created (stub class)
│   └── src/                                  # (created in later sessions)
└── test/                                     # ← created (empty)
```
