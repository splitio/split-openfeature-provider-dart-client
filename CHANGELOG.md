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
