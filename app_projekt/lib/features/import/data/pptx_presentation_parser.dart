import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import 'package:app_projekt/features/import/domain/entities/imported_song_candidate.dart';

// OOXML namespace URIs used by the parser below.
const String kDrawingMlNamespace =
    'http://schemas.openxmlformats.org/drawingml/2006/main';
const String kPresentationMlNamespace =
    'http://schemas.openxmlformats.org/presentationml/2006/main';
const String kRelationshipsNamespace =
    'http://schemas.openxmlformats.org/package/2006/relationships';

/// Separator inserted between consecutive non-empty slides of a song.
const String kSlideSeparator = '---';

/// Parses a PowerPoint presentation (`.pptx` / `.ppsx` / `.ppm` / `.ppsm`)
/// and extracts song candidates from its table of contents.
///
/// Top-level so it can run inside an isolate via `compute`. Steps:
/// 1. decode the zip archive;
/// 2. map slide positions (1..N) to slide XML files through
///    `ppt/presentation.xml` (`sldIdLst`) and its relationship file;
/// 3. read the table-of-contents slides and collect hyperlink titles;
/// 4. group titles by target slide and extract lyrics for each song range.
Future<PresentationAnalysis> parsePresentationArchive({
  required Uint8List bytes,
  required int tocStart,
  required int tocEnd,
}) async {
  final archive = ZipDecoder().decodeBytes(bytes);

  // Index the archive entries by their normalized path.
  final files = <String, ArchiveFile>{};
  for (final file in archive.files) {
    if (file.isFile) {
      files[file.name.replaceAll('\\', '/')] = file;
    }
  }

  final slidePositions = _readSlidePositions(files);
  if (slidePositions.isEmpty) {
    throw const FormatException('Prezentacja nie zawiera slajdów');
  }

  // Cache decoded slide documents; slides are read multiple times (table of
  // contents pass plus the lyrics pass for every song).
  final slideCache = <String, XmlDocument>{};
  XmlDocument slideXml(String path) {
    return slideCache.putIfAbsent(path, () {
      final file = files[path];
      if (file == null) {
        throw FormatException('Brak pliku slajdu: $path');
      }
      return XmlDocument.parse(utf8.decode(file.content));
    });
  }

  // Map every slide file to its 1-based presentation position.
  final fileToPosition = <String, int>{
    for (final entry in slidePositions.entries) entry.value: entry.key,
  };

  final titlesByTarget = <int, List<String>>{};
  final safeTocStart = tocStart.clamp(1, slidePositions.length);
  final safeTocEnd = tocEnd.clamp(safeTocStart, slidePositions.length);
  for (var position = safeTocStart; position <= safeTocEnd; position++) {
    final path = slidePositions[position]!;
    final relTargets = _readSlideRels(files, path, fileToPosition);
    for (final title in _readTocTitles(slideXml(path), relTargets, safeTocStart, safeTocEnd)) {
      titlesByTarget.putIfAbsent(title.target, () => <String>[]).add(title.label);
    }
  }

  final sortedTargets = titlesByTarget.keys.toList()..sort();
  final candidates = <ImportedSongCandidate>[];
  for (var i = 0; i < sortedTargets.length; i++) {
    final start = sortedTargets[i];
    final end =
        i + 1 < sortedTargets.length ? sortedTargets[i + 1] - 1 : slidePositions.length;
    final lyricsParts = <String>[];
    for (var position = start; position <= end; position++) {
      final path = slidePositions[position];
      if (path == null) continue;
      final slideText = _readSongSlideText(slideXml(path));
      if (slideText.isNotEmpty) {
        lyricsParts.add(slideText);
      }
    }
    candidates.add(ImportedSongCandidate(
      targetSlideIndex: start,
      titles: titlesByTarget[start]!,
      lyrics: lyricsParts.join('\n$kSlideSeparator\n'),
    ));
  }

  return PresentationAnalysis(
    slideCount: slidePositions.length,
    candidates: candidates,
  );
}

/// One table-of-contents entry: a linked label pointing at a slide position.
class _TocEntry {
  final int target;
  final String label;

  const _TocEntry(this.target, this.label);
}

/// Maps slide position (1-based, order of `sldIdLst`) to its slide XML path.
Map<int, String> _readSlidePositions(Map<String, ArchiveFile> files) {
  final presentationFile = files['ppt/presentation.xml'];
  if (presentationFile == null) {
    throw const FormatException('Brak pliku ppt/presentation.xml');
  }
  final presentation = XmlDocument.parse(utf8.decode(presentationFile.content));
  final rels = _readRelationships(files, 'ppt/_rels/presentation.xml.rels');

  final sldIdLst = presentation.findAllElements(
    'sldIdLst',
    namespaceUri: kPresentationMlNamespace,
  );
  if (sldIdLst.isEmpty) {
    return const {};
  }

  final positions = <int, String>{};
  var position = 1;
  for (final sldId
      in sldIdLst.first.findElements('sldId', namespaceUri: kPresentationMlNamespace)) {
    final relId = sldId.getAttribute('r:id');
    final target = relId == null ? null : rels[relId];
    if (target != null) {
      positions[position++] = target;
    }
  }
  return positions;
}

/// Reads a relationship file and returns a map of relationship id to a
/// normalized package path (e.g. `ppt/slides/slide3.xml`).
///
/// External relationships (absolute URLs) are skipped. Relative targets such
/// as `../slides/slide3.xml` are resolved against the path of the owner part.
Map<String, String> _readRelationships(
  Map<String, ArchiveFile> files,
  String relsPath,
) {
  final result = <String, String>{};
  final file = files[relsPath];
  if (file == null) return result;
  // Relationship targets are relative to the *owner* part (e.g.
  // `ppt/presentation.xml`), not to the `_rels` folder holding the rels file.
  final ownerPath = _ownerPartPath(relsPath);
  final document = XmlDocument.parse(utf8.decode(file.content));
  for (final relationship in document.findAllElements(
    'Relationship',
    namespaceUri: kRelationshipsNamespace,
  )) {
    if (relationship.getAttribute('TargetMode') == 'External') continue;
    final id = relationship.getAttribute('Id');
    final target = relationship.getAttribute('Target');
    if (id == null || target == null) continue;
    final normalized = _resolvePackagePath(ownerPath, target);
    if (normalized != null) {
      result[id] = normalized;
    }
  }
  return result;
}

/// Maps a relationship file path such as `ppt/_rels/presentation.xml.rels`
/// to its owner part `ppt/presentation.xml`.
String _ownerPartPath(String relsPath) {
  final segments = relsPath.split('/');
  final relsFolderIndex = segments.lastIndexOf('_rels');
  if (relsFolderIndex < 0) return relsPath;
  final fileName = segments[relsFolderIndex + 1];
  final baseName = fileName.endsWith('.rels')
      ? fileName.substring(0, fileName.length - '.rels'.length)
      : fileName;
  return [...segments.sublist(0, relsFolderIndex), baseName].join('/');
}

/// Normalizes a relationship [target] (relative to the owner part path
/// [ownerPath]) into a package path relative to the archive root.
String? _resolvePackagePath(String ownerPath, String target) {
  final segments = ownerPath.split('/')..removeLast();
  for (final segment in target.split('/')) {
    if (segment == '..') {
      if (segments.isNotEmpty) segments.removeLast();
    } else if (segment.isNotEmpty && segment != '.') {
      segments.add(segment);
    }
  }
  return segments.isEmpty ? null : segments.join('/');
}

/// Reads slide relationships as a map of relationship id to the *slide
/// position* (1-based) of the linked slide.
Map<String, int> _readSlideRels(
  Map<String, ArchiveFile> allFiles,
  String slidePath,
  Map<String, int> fileToPosition,
) {
  final lastSlash = slidePath.lastIndexOf('/');
  final relsPath = '${slidePath.substring(0, lastSlash)}/_rels/'
      '${slidePath.substring(lastSlash + 1)}.rels';
  final relTargets = _readRelationships(allFiles, relsPath);

  final result = <String, int>{};
  for (final entry in relTargets.entries) {
    final position = fileToPosition[entry.value];
    if (position != null) {
      result[entry.key] = position;
    }
  }
  return result;
}

/// Extracts table-of-contents entries from a slide.
///
/// An entry is a paragraph (`a:p`) whose runs (`a:r`) carry a hyperlink
/// (`a:hlinkClick` inside `a:rPr`). Only text of linked runs is collected;
/// unlinked separators/spaces are ignored. Links to navigation slides
/// (black screen at position 1, letter grid at position 2) and to other slides
/// inside the table-of-contents range are discarded, as are empty labels.
List<_TocEntry> _readTocTitles(
  XmlDocument slide,
  Map<String, int> relTargets,
  int tocStart,
  int tocEnd,
) {
  final entries = <_TocEntry>[];
  for (final paragraph in slide.findAllElements('p', namespaceUri: kDrawingMlNamespace)) {
    final buffer = StringBuffer();
    int? target;
    for (final node in paragraph.descendants) {
      if (node is XmlElement && node.name.local == 'r') {
        final linkRelId = _runLinkRelId(node);
        final linkedPosition = linkRelId == null ? null : relTargets[linkRelId];
        if (linkedPosition == null) continue;
        if (linkedPosition == 1 ||
            linkedPosition == 2 ||
            (linkedPosition >= tocStart && linkedPosition <= tocEnd)) {
          continue;
        }
        target ??= linkedPosition;
        for (final text in node.findElements('t', namespaceUri: kDrawingMlNamespace)) {
          buffer.write(text.innerText);
        }
      }
    }
    final label = buffer.toString().trim();
    if (target != null && label.isNotEmpty) {
      entries.add(_TocEntry(target, label));
    }
  }
  return entries;
}

/// Returns the relationship id of the `a:hlinkClick` inside a run's `a:rPr`,
/// or `null` when the run is not linked to a slide.
String? _runLinkRelId(XmlElement run) {
  for (final rPr
      in run.findElements('rPr', namespaceUri: kDrawingMlNamespace)) {
    for (final hlinkClick in rPr.findElements(
      'hlinkClick',
      namespaceUri: kDrawingMlNamespace,
    )) {
      // Navigation links (e.g. action="lastSlide") have no relationship id.
      final relId = hlinkClick.getAttribute('r:id');
      if (relId != null) return relId;
    }
  }
  return null;
}

/// Extracts the lyrics text of a song slide.
///
/// Navigation shapes are excluded: the "ABC" shape (return to the letter
/// grid) and any shape carrying a hyperlink (black screen / back to the
/// start of the song). `<a:br>` becomes `\n` inside a paragraph, paragraphs
/// are joined with `\n` and non-empty shapes with `\n` as well.
String _readSongSlideText(XmlDocument slide) {
  final shapeParts = <String>[];
  for (final shape in slide.findAllElements('sp', namespaceUri: kPresentationMlNamespace)) {
    if (_isNavigationShape(shape)) continue;
    final shapeText = _readShapeText(shape);
    if (shapeText.isNotEmpty) {
      shapeParts.add(shapeText);
    }
  }
  return shapeParts.join('\n');
}

/// Detects navigation-only shapes: the "ABC" grid button and shapes with any
/// slide hyperlink.
bool _isNavigationShape(XmlElement shape) {
  final hasLink = shape
      .findAllElements('hlinkClick', namespaceUri: kDrawingMlNamespace)
      .isNotEmpty;
  if (hasLink) return true;

  final text = StringBuffer();
  for (final t in shape.findAllElements('t', namespaceUri: kDrawingMlNamespace)) {
    text.write(t.innerText);
  }
  return text.toString().trim() == 'ABC';
}

/// Reads text of a shape: `<a:t>` fragments are concatenated, `<a:br>`
/// becomes `\n` and paragraphs are joined with `\n`.
String _readShapeText(XmlElement shape) {
  final paragraphParts = <String>[];
  for (final paragraph in shape.findAllElements('p', namespaceUri: kDrawingMlNamespace)) {
    final buffer = StringBuffer();
    for (final node in paragraph.descendants) {
      if (node is XmlText) {
        buffer.write(node.value);
      } else if (node is XmlElement && node.name.local == 'br') {
        buffer.write('\n');
      }
    }
    final paragraphText = buffer.toString().trim();
    if (paragraphText.isNotEmpty) {
      paragraphParts.add(paragraphText);
    }
  }
  return paragraphParts.join('\n');
}