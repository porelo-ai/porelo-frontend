import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/svg_guard.dart';

/// A 1x1 PNG, as real bytes, for the one data URI the guard lets through.
const _pngBase64 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

const _svgNs = 'xmlns="http://www.w3.org/2000/svg"';
const _xlinkNs = 'xmlns:xlink="http://www.w3.org/1999/xlink"';

String? _refused(String svg) => svgRefused(utf8.encode(svg));

String _wrapped(String inner) => '<svg $_svgNs $_xlinkNs width="10" height="10">$inner</svg>';

void main() {
  // Harm: the guard refuses the ordinary drawings a task shows, and the person sees words where a picture belongs.
  test('a plain drawing with shapes, a gradient, text and inner references is allowed', () {
    final plain = _wrapped(
      '<defs><linearGradient id="g"><stop offset="0" stop-color="red"/><stop offset="1" stop-color="blue"/>'
      '</linearGradient><circle id="a" cx="5" cy="5" r="2"/></defs>'
      '<rect width="10" height="10" fill="url(#g)" style="stroke: url( \'#g\' )"/>'
      '<use href="#a"/><use xlink:href="#a"/><text x="1" y="9">A &amp; B &#65;</text>'
      '<path d="m0 0 l10 10" stroke="black"/>',
    );

    expect(_refused('<?xml version="1.0" encoding="UTF-8"?>$plain'), isNull);
    expect(_refused('<svg>${'<g>' * 63}${'</g>' * 63}</svg>'), isNull, reason: 'depth 64 is the bound, not beyond');
  });

  // Harm: an image the task embedded in its drawing is refused although it is only pixels.
  test('a raster data URI that holds that raster kind is allowed', () {
    expect(_refused(_wrapped('<image width="1" height="1" href="data:image/png;base64,$_pngBase64"/>')), isNull);
  });

  // Harm: a drawing runs script, reaches the network or a file, or hides a reference the guard does not read.
  final html = base64.encode(utf8.encode('<html><script>alert(1)</script></html>'));
  final hostile = <String, String>{
    'a script element': _wrapped('<script>alert(1)</script>'),
    'an event handler': '<svg $_svgNs onload="alert(1)"/>',
    'an event handler in another case': _wrapped('<rect OnClick="alert(1)"/>'),
    'a foreign object': _wrapped('<foreignObject><div>hi</div></foreignObject>'),
    'a style sheet': _wrapped('<style>@import url(http://127.0.0.1/x.css);</style>'),
    'an image from the network': _wrapped('<image href="http://127.0.0.1/x.png"/>'),
    'an image from a file': _wrapped('<image xlink:href="file:///etc/hostname"/>'),
    'a use of another file': _wrapped('<use href="other.svg#x"/>'),
    'an outside url in a style': _wrapped('<rect style="fill:url(http://127.0.0.1/x)"/>'),
    'an outside url in a fill': _wrapped('<rect fill="url(http://127.0.0.1/x)"/>'),
    'an outside url in quotes': _wrapped('<rect fill="URL(\'http://127.0.0.1/x\')"/>'),
    'a link': _wrapped('<a href="#x"><rect/></a>'),
    'an image set in a style': _wrapped('<rect style="fill: image-set(\'http://127.0.0.1/x\' 1x)"/>'),
    'a prefixed image set': _wrapped('<rect style="fill: -webkit-image-set(\'http://127.0.0.1/x\' 1x)"/>'),
    'a src call in a style': _wrapped('<rect style="fill: src(\'http://127.0.0.1/x\')"/>'),
    'a url written with a character reference': _wrapped('<rect fill="&#117;rl(http://127.0.0.1/x)"/>'),
    'a reference under a prefix of its own':
        '<svg $_svgNs xmlns:foo="urn:x"><image foo:href="http://127.0.0.1/x.png"/></svg>',
    'a filter image from the network': _wrapped('<filter id="f"><feImage href="http://127.0.0.1/x.png"/></filter>'),
    'a use of another file through xlink': _wrapped('<use xlink:href="other.svg#x"/>'),
    'a reference in upper case': _wrapped('<image HREF="http://127.0.0.1/x.png"/>'),
    'a set that writes a reference': _wrapped('<set attributeName="href" to="http://127.0.0.1"/>'),
    'an animation': _wrapped('<animate attributeName="fill" to="red"/>'),
    'an HTML data URI': _wrapped('<image href="data:text/html;base64,$html"/>'),
    'a PNG data URI holding HTML': _wrapped('<image href="data:image/png;base64,$html"/>'),
    'a data URI that is not base64': _wrapped('<image href="data:image/png;base64,***"/>'),
    'a doctype': '<!DOCTYPE svg><svg $_svgNs/>',
    'a billion laughs': '<!DOCTYPE svg [<!ENTITY a "ha"><!ENTITY b "&a;&a;&a;&a;">]><svg $_svgNs>&b;</svg>',
    'an entity of its own': '<svg $_svgNs><text>&b;</text></svg>',
    'a style sheet instruction': '<?xml-stylesheet href="http://127.0.0.1/x.css"?><svg $_svgNs/>',
    'depth 65': '<svg>${'<g>' * 64}${'</g>' * 64}</svg>',
    '10,001 elements': '<svg>${'<g/>' * 10000}</svg>',
    'a CSS escape': _wrapped('<rect style="fill:\\75 rl(http://127.0.0.1/x)"/>'),
    'an import in an attribute': _wrapped('<rect style="@import \'x.css\'"/>'),
    'an expression in an attribute': _wrapped('<rect style="width: expression(alert(1))"/>'),
    'a root that is not svg': '<html><svg $_svgNs/></html>',
    'a root svg in another namespace': '<svg xmlns="http://www.w3.org/1999/xhtml"/>',
    'no XML at all': 'echo marker',
  };
  for (final MapEntry(key: what, value: svg) in hostile.entries) {
    test('$what is refused, in words', () {
      final refusal = _refused(svg);

      expect(refusal, isNotNull);
      expect(refusal, isNotEmpty);
      expect(refusal, isNot(contains('Exception')), reason: 'the person reads a sentence, not a stack');
      if (what != 'no XML at all') {
        expect(refusal, isNot(_refused('<svg')), reason: 'refused for what it holds, not for a broken sample');
      }
    });
  }

  // Harm: a huge drawing is read in full before anything decides it is too large.
  test('a drawing over the bound is refused', () {
    final huge = utf8.encode('<svg $_svgNs><desc>${'x' * mostSvgBytes}</desc></svg>');

    expect(svgRefused(huge), isNotNull);
  });

  // Harm: malformed bytes are read leniently into something the guard never saw.
  test('malformed UTF-8 is refused', () {
    expect(
      svgRefused(<int>[...utf8.encode('<svg $_svgNs><text>'), 0xC3, 0x28, ...utf8.encode('</text></svg>')]),
      isNotNull,
    );
  });
}
