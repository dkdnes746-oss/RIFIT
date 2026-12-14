import 'package:web/web.dart' as web;

const _modeKey = 'rifit.theme';

String? readVendorSmsPreview(String key) =>
    web.window.localStorage.getItem(key);

void writeVendorSmsPreview(String key, String value) =>
    web.window.localStorage.setItem(key, value);

bool readDarkMode() {
  try {
    return web.window.localStorage.getItem(_modeKey) == 'dark';
  } catch (_) {
    return false;
  }
}

void writeDarkMode(bool enabled) {
  try {
    web.window.localStorage.setItem(_modeKey, enabled ? 'dark' : 'light');
  } catch (_) {
    // Some browser contexts block persistence; the current theme still works.
  }
}

String? readCommunityPreview(String key) => web.window.localStorage.getItem(key);

void writeCommunityPreview(String key, String value) =>
    web.window.localStorage.setItem(key, value);

const _vendorBidFavoritesKey = 'rifit.vendor-bid-favorites.preview.v1';

String? readVendorBidFavorites() =>
    web.window.localStorage.getItem(_vendorBidFavoritesKey);

void writeVendorBidFavorites(String value) =>
    web.window.localStorage.setItem(_vendorBidFavoritesKey, value);

const _buyerContractReviewKey = 'rifit.buyer-contract-reviews.preview.v1';

String? readBuyerContractReviews() =>
    web.window.localStorage.getItem(_buyerContractReviewKey);

void writeBuyerContractReviews(String value) =>
    web.window.localStorage.setItem(_buyerContractReviewKey, value);
