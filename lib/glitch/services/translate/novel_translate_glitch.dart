import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as parser;
import 'package:mangayomi/glitch/services/isolate_service_glitch.dart';
import 'package:mangayomi/glitch/services/translate/ai_api_glitch.dart';
import 'package:mangayomi/glitch/services/translate/page_translate_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_novel_job_glitch.dart';
import 'package:mangayomi/glitch/services/translate/assistant_translate_glitch.dart';

Future<String> translateNovelHtmlGlitch(
  String html, {
  required String url,
  required String token,
  required String source,
  required String target,
  String? series,
  String? chapter,
  String? jobIdentity,
  String translator = PageTranslateSettingGlitch.translatorAssistant,
  required GlitchRequestCancellation cancellation,
}) async {
  cancellation.throwIfCancelled();
  if (source == target) return html;
  final document = parser.parse(html);
  final nodes = <dom.Text>[];
  void visit(dom.Node node) {
    if (node is dom.Element &&
        const {
          'script',
          'style',
          'head',
          'rt',
          'rp',
        }.contains(node.localName)) {
      return;
    }
    if (node is dom.Text && node.data.trim().isNotEmpty) nodes.add(node);
    for (final child in node.nodes) {
      visit(child);
    }
  }

  visit(document.body!);
  if (nodes.isEmpty) return html;
  final texts = <String>[];
  final counts = <int>[];
  for (final node in nodes) {
    final runes = node.data.runes.toList();
    var count = 0;
    for (var start = 0; start < runes.length; start += 1200) {
      texts.add(String.fromCharCodes(runes.skip(start).take(1200)));
      count++;
    }
    counts.add(count);
  }
  final cloud =
      translator != PageTranslateSettingGlitch.translatorAssistant &&
      translator != PageTranslateSettingGlitch.translatorPlatform;
  if (cloud) await aiApiSettingGlitch.load();
  final translated = cloud
      ? await aiApiTranslateGlitch(
          translator,
          texts,
          key: await AiApiKeysGlitch.read(translator),
          model: aiApiSettingGlitch.current.model(translator),
          source: source,
          target: target,
          instructions: aiApiSettingGlitch.current.novelInstructions,
          novel: true,
          cancellation: cancellation,
          timeout: const Duration(minutes: 11),
        )
      : jobIdentity != null && await assistantNovelJobsGlitch(url, token)
      ? await assistantNovelJobGlitch(
          url,
          token,
          texts,
          source: source,
          target: target,
          series: series,
          chapter: chapter,
          identity: jobIdentity,
          cancellation: cancellation,
        )
      : await assistantTranslateNovelGlitch(
          url,
          token,
          texts,
          source: source,
          target: target,
          series: series,
          chapter: chapter,
          cancellation: cancellation,
        );
  cancellation.throwIfCancelled();
  var index = 0;
  for (var i = 0; i < nodes.length; i++) {
    final original = nodes[i].data;
    final leading = RegExp(r'^\s*').stringMatch(original)!;
    final trailing = RegExp(r'\s*$').stringMatch(original)!;
    nodes[i].data =
        leading +
        translated.sublist(index, index + counts[i]).join('\n').trim() +
        trailing;
    index += counts[i];
  }
  return document.outerHtml;
}
