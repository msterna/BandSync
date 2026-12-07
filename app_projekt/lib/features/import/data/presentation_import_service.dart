import 'package:flutter/foundation.dart';

import 'package:app_projekt/features/import/data/pptx_presentation_parser.dart';
import 'package:app_projekt/features/import/domain/entities/imported_song_candidate.dart';

/// Parameters of a presentation analysis request.
typedef PresentationParseRequest = ({
  Uint8List bytes,
  int tocStart,
  int tocEnd,
});

/// Runs the heavy PowerPoint parsing inside an isolate so the UI stays
/// responsive even for presentations with more than a thousand slides.
class PresentationImportService {
  const PresentationImportService();

  Future<PresentationAnalysis> analyze({
    required Uint8List bytes,
    required int tocStart,
    required int tocEnd,
  }) {
    return compute(
      _parseInIsolate,
      (bytes: bytes, tocStart: tocStart, tocEnd: tocEnd),
    );
  }
}

/// Top-level entry point executed in the isolate.
Future<PresentationAnalysis> _parseInIsolate(PresentationParseRequest request) {
  return parsePresentationArchive(
    bytes: request.bytes,
    tocStart: request.tocStart,
    tocEnd: request.tocEnd,
  );
}