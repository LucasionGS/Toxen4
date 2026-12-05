/// A cloud storage tier (`ACC-07`). `free` is every account without an
/// active subscription; sync doesn't need a paid tier.
enum StorageTier {
  /// 1 GB, every account.
  free("free", "Free", 1 * _gib),

  /// 10 GB.
  basic("basic", "Basic", 10 * _gib),

  /// 25 GB.
  pro("pro", "Pro", 25 * _gib),

  /// 100 GB.
  ultimate("ultimate", "Ultimate", 100 * _gib);

  const StorageTier(this.json, this.label, this.quotaBytes);

  /// The value in `GET /v2/me` and `POST /billing/checkout`.
  final String json;

  /// The name shown to the user.
  final String label;

  /// The quota the tier gives. The server's `storageQuota` wins when they
  /// differ.
  final int quotaBytes;

  /// Whether the tier is bought ([free] isn't).
  bool get isPaid => this != StorageTier.free;

  /// The tier for [value], or [free] for anything unknown.
  static StorageTier fromJson(Object? value) {
    for (final tier in values) {
      if (tier.json == value) return tier;
    }
    return StorageTier.free;
  }
}

const _gib = 1024 * 1024 * 1024;
