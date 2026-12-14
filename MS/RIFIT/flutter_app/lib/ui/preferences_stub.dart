bool readDarkMode() => false;

void writeDarkMode(bool enabled) {}

final _vendorSmsPreviews = <String, String>{};

String? readVendorSmsPreview(String key) => _vendorSmsPreviews[key];

void writeVendorSmsPreview(String key, String value) =>
    _vendorSmsPreviews[key] = value;
