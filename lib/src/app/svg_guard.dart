import 'dart:convert';

import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

/// The largest SVG, in bytes, the window reads at all.
const mostSvgBytes = 8 * 1024 * 1024;

/// The most elements an SVG may hold.
const mostSvgElements = 10000;

/// The deepest an SVG's elements may nest, the root counted as one.
const mostSvgDepth = 64;

const _svgNamespace = 'http://www.w3.org/2000/svg';

// Each of these runs script, plays itself, reaches outside or swaps a reference after the guard has read it.
const _refusedElements = {
  'script',
  'foreignobject',
  'style',
  'a',
  'iframe',
  'audio',
  'video',
  'animate',
  'animatemotion',
  'animatetransform',
  'set',
  'discard',
  'handler',
  'listener',
};

const _predefinedEntities = {'lt', 'gt', 'amp', 'quot', 'apos'};

final _innerReference = RegExp(r'^#[^\s#\\]+$');
final _rasterData = RegExp(r'^data:image/(png|jpeg|webp|gif);base64,(.*)$', caseSensitive: false, dotAll: true);
final _urlCall = RegExp(r'url\s*\(', caseSensitive: false);
final _innerUrlCall = RegExp(r'''url\s*\(\s*(?:"#[^"\s\\)]+"|'#[^'\s\\)]+'|#[^'"\s\\)]+)\s*\)''', caseSensitive: false);
final _cssImportOrExpression = RegExp(
  r'@import|expression\s*\(|image-set\s*\(|(?<![\w-])src\s*\(',
  caseSensitive: false,
);
final _whitespace = RegExp(r'\s');
final _byteOrderMark = String.fromCharCode(0xFEFF);

/// Null when the window may draw [bytes] as an SVG, else one short sentence why not.
///
/// The host has already cleaned the drawing; this is the window's own second look, so it refuses anything that could
/// run script, reach the network or a file, or hide such a thing from a reader.
String? svgRefused(List<int> bytes) {
  if (bytes.length > mostSvgBytes) return 'The drawing is larger than the window reads.';
  final String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    return 'The drawing is not valid UTF-8 text.';
  }
  final entities = _RecordingEntities();
  try {
    return _refusedEvents(
      parseEvents(
        text.startsWith(_byteOrderMark) ? text.substring(1) : text,
        entityMapping: entities,
        validateNesting: true,
        validateDocument: true,
        withNamespace: true,
      ),
      entities,
    );
  } on XmlException {
    return 'The drawing is not well-formed XML.';
  }
}

String? _refusedEvents(Iterable<XmlEvent> events, _RecordingEntities entities) {
  var depth = 0;
  var elements = 0;
  var rootSeen = false;
  for (final event in events) {
    switch (event) {
      case XmlDoctypeEvent():
        return 'The drawing declares a document type, which the window does not read.';
      case XmlProcessingEvent():
        return 'The drawing carries a processing instruction, which the window does not follow.';
      case XmlTextEvent():
        // Reading the text is what resolves its entities.
        final _ = event.value;
      case XmlStartElementEvent():
        elements++;
        if (elements > mostSvgElements) return 'The drawing has more elements than the window draws.';
        if (!rootSeen) {
          rootSeen = true;
          if (event.localName != 'svg' || (event.namespaceUri != null && event.namespaceUri != _svgNamespace)) {
            return 'The picture is not an SVG drawing.';
          }
        }
        if (!event.isSelfClosing) {
          depth++;
          if (depth > mostSvgDepth) return 'The drawing nests deeper than the window draws.';
        } else if (depth + 1 > mostSvgDepth) {
          return 'The drawing nests deeper than the window draws.';
        }
        final element = event.localName.toLowerCase();
        if (_refusedElements.contains(element)) {
          return 'The drawing holds a <${event.localName}> element, which could run or reach outside.';
        }
        for (final attribute in event.attributes) {
          final refusal = _attributeRefused(attribute.localName, attribute.value);
          if (refusal != null) return refusal;
        }
      case XmlEndElementEvent():
        depth--;
      default:
        break;
    }
    if (entities.unknown) return 'The drawing uses an entity of its own, which the window does not resolve.';
  }
  return null;
}

String? _attributeRefused(String localName, String value) {
  final name = localName.toLowerCase();
  if (name.startsWith('on')) return 'The drawing carries an event handler, which could run script.';
  if (value.contains(r'\')) return 'The drawing carries an escaped style value, which could hide a reference.';
  if (name == 'href') {
    final refusal = _referenceRefused(value.trim());
    if (refusal != null) return refusal;
  }
  if (_urlCall.allMatches(value).length != _innerUrlCall.allMatches(value).length) {
    return 'The drawing refers to something outside itself.';
  }
  if (_cssImportOrExpression.hasMatch(value)) return 'The drawing carries a style that could reach outside or run.';
  return null;
}

String? _referenceRefused(String reference) {
  if (_innerReference.hasMatch(reference)) return null;
  final data = _rasterData.firstMatch(reference);
  if (data == null) return 'The drawing refers to something outside itself.';
  final List<int> decoded;
  try {
    decoded = base64.decode(data.group(2)!.replaceAll(_whitespace, ''));
  } on FormatException {
    return 'The drawing embeds a picture that cannot be read.';
  }
  if (!startsAsRaster(data.group(1)!.toLowerCase(), decoded)) {
    return 'The drawing embeds something that is not the picture it claims to be.';
  }
  return null;
}

/// Whether [bytes] begin as a picture of [kind] (png, jpeg, gif or webp) does; false for any other kind.
bool startsAsRaster(String kind, List<int> bytes) {
  bool startsWith(List<int> magic, [int at = 0]) {
    if (bytes.length < at + magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[at + i] != magic[i]) return false;
    }
    return true;
  }

  return switch (kind) {
    'png' => startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
    'jpeg' => startsWith(const [0xFF, 0xD8, 0xFF]),
    'gif' => startsWith(ascii.encode('GIF87a')) || startsWith(ascii.encode('GIF89a')),
    'webp' => startsWith(ascii.encode('RIFF')) && startsWith(ascii.encode('WEBP'), 8),
    _ => false,
  };
}

/// Resolves only XML's own entities and numeric references, and notes any other.
class _RecordingEntities extends XmlDefaultEntityMapping {
  _RecordingEntities() : super.xml();

  bool unknown = false;

  @override
  String? decodeEntity(String input) {
    final decoded = super.decodeEntity(input);
    if (decoded == null || (!input.startsWith('#') && !_predefinedEntities.contains(input))) unknown = true;
    return decoded;
  }
}
