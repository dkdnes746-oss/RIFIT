bool readDarkMode() => false;

void writeDarkMode(bool enabled) {}

final _vendorSmsPreviews = <String, String>{};

String? readVendorSmsPreview(String key) => _vendorSmsPreviews[key];

void writeVendorSmsPreview(String key, String value) =>
    _vendorSmsPreviews[key] = value;

final _communityPreviews = <String, String>{};

String? readCommunityPreview(String key) => _communityPreviews[key];

void writeCommunityPreview(String key, String value) =>
    _communityPreviews[key] = value;

String? readVendorBidFavorites() => null;

void writeVendorBidFavorites(String value) {}

String? _buyerContractReviews;

String? readBuyerContractReviews() => _buyerContractReviews;

void writeBuyerContractReviews(String value) => _buyerContractReviews = value;
