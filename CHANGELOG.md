0.3.0 (November 30, 2026)
 - Added support for the `bucketingKey` evaluation context attribute: when it is a non-blank String and the context has a targeting key, the provider binds the Split client for `Key(matchingKey: targetingKey, bucketingKey: bucketingKey)`, in `initialize` and on context changes. A `bucketingKey`-only context change creates a new client (`PROVIDER_RECONCILING` then `PROVIDER_CONTEXT_CHANGED`).
 - Behavior change: `bucketingKey` is no longer forwarded to Split as a targeting attribute, valid or not. Targeting rules on an attribute literally named `bucketingKey` stop matching.
 - `bucketingKey` is trimmed. Blank or non-String values, and a `bucketingKey` without a targeting key, are ignored with a warning: the provider uses the targeting key only (or keeps the current client).
 - A `bucketingKey` longer than 250 characters is passed to the Split SDK, which rejects the key: evaluations return `control` (default value, `FLAG_NOT_FOUND`) where they previously evaluated normally.
 - Fixed a context change to an empty targeting key (`''`) creating a client for an invalid key; it is now treated like a missing targeting key and keeps the current client.

0.2.0 (November 5, 2026)
 - BREAKING CHANGE: Requires `splitio_client_side` >=2.0.0 (1.x no longer supported).
 - Updated dependency constraints to minimum versions only: `splitio_client_side` >=2.0.0 and `openfeature_dart_client_sdk` >=0.0.1.
 - Added `PROVIDER_RECONCILING` event on targeting key changes, followed by `PROVIDER_CONTEXT_CHANGED`.
 - Fixed `initialize` to evaluate for the initial context's targeting key instead of the factory's default key.
 - Fixed recovery after a ready timeout: a late SDK ready now emits `PROVIDER_READY`.
 - Fixed `shutdown` while initializing or changing context hanging `setProviderAndWait`; the pending call now fails immediately.
 - Fixed evaluations failing with `INVALID_CONTEXT` on an invalid `trafficType` attribute; it is now ignored on evaluation.
 - Fixed evaluations after `shutdown` to return `PROVIDER_NOT_READY`.
 - Updated `track` to log every refusal.
 - Updated package contents to exclude demo and development files.

0.1.0 (September 15, 2026)
 - First release.
 - Up to date with `openfeature_dart_client_sdk` 0.0.1-beta.1 and `splitio_client_side` 1.1.0.
