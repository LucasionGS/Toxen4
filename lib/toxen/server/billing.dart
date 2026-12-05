import "server_client.dart";
import "storage_tier.dart";

/// Share of the quota above which Settings > Sync offers an upgrade
/// (`ACC-08`).
const upgradeThreshold = 0.8;

/// `POST /billing/checkout {tier}` and returns the `checkoutUrl` to open in
/// the browser with `ToxenPlatform.openExternalUrl`.
///
/// After opening it, the sync settings refresh `GET /v2/me` until the tier
/// changes (`toxen://premium` is Phase 8, `DL-05`). Throws a
/// `ServerException` when the server refuses or has no URL.
Future<Uri> createCheckout(ServerClient client, StorageTier tier) {
  // TODO(builder): port billing.ts openUpgradeCheckout without the open.
  throw UnimplementedError();
}
