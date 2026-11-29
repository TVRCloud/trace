# 0002. Riverpod 3 with automatic retry disabled

Status: Accepted
Source: `docs/architecture.md` ("Flutter side"); `lib/main.dart` (`retry: (_, _) => null` on the `ProviderContainer`).

## Context
Riverpod 3 retries failed providers automatically. The backend answers 401 for
a dead key and 429 with Retry-After when rate limited; blind retries would
hammer both.

## Decision
State is Riverpod 3. The root `ProviderContainer` disables automatic retry.
Failures surface as provider errors and are retried only by an explicit user
action, a refresh, or the realtime service.

## Consequences
- 401 and 429 are never retried in the background by the provider layer.
- Screens must show their own error and retry affordance (`ErrorState`).
- `test/helpers/harness.dart` sets the same `retry` override; any new container that mirrors production must too.
- Test seams are provider overrides (`captureNativeProvider`, `homeFetcherProvider`, `realtimeTransportProvider`), not mocks of widgets.
