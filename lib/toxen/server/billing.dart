import "../toxen_exception.dart";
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
Future<Uri> createCheckout(ServerClient client, StorageTier tier) async {
  final answer = await client.sendJson(
    "POST",
    client.v1("/billing/checkout"),
    json: {"tier": tier.json},
  );
  final url = answer.object["checkoutUrl"];
  final uri = url is String ? Uri.tryParse(url) : null;
  if (uri == null || (uri.scheme != "https" && uri.scheme != "http")) {
    throw const ServerException(
      "The server couldn't start the checkout. Try again later.",
    );
  }
  return uri;
}
