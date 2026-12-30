import 'dart:typed_data';

class EvidencePhotoValidator {
  const EvidencePhotoValidator._();

  static const maxBytes = 5 * 1024 * 1024;

  static String validate(Uint8List bytes, {String? declaredContentType}) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const FormatException('Choose an image up to 5 MB.');
    }

    final actualContentType = _detectContentType(bytes);
    if (actualContentType == null ||
        (declaredContentType != null &&
            declaredContentType != actualContentType)) {
      throw const FormatException('Choose a valid JPEG, PNG, or WebP image.');
    }
    return actualContentType;
  }

  static String? _detectContentType(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    return null;
  }
}
