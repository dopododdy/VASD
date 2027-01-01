import 'dart:html' as html;
import 'package:supabase_flutter/supabase_flutter.dart';

class StickerPrintHelper {
  /// แปลง config + variables เป็น HTML ของสติกเกอร์ 1 ดวง (80x50 mm)
  static String _buildStickerHtml(List<dynamic> rawList, Map<String, String> variables) {
    final buffer = StringBuffer();
    for (final item in rawList) {
      if (item is! Map) continue;
      final l = Map<String, dynamic>.from(item);
      final x = (num.tryParse(l['x']?.toString() ?? '0') ?? 0).toDouble();
      final y = (num.tryParse(l['y']?.toString() ?? '0') ?? 0).toDouble();

      if ((l['type'] ?? 'text') == 'image') {
        final src = l['src']?.toString() ?? '';
        final w = (num.tryParse(l['width']?.toString() ?? '50') ?? 50).toDouble();
        final h = (num.tryParse(l['height']?.toString() ?? '50') ?? 50).toDouble();
        if (src.isNotEmpty) {
          buffer.write(
            '<img src="$src" style="position:absolute;left:${x}px;top:${y}px;width:${w}px;height:${h}px;object-fit:contain;">',
          );
        }
        continue;
      }

      final size = (num.tryParse(l['size']?.toString() ?? '14') ?? 14).toDouble();
      final bold = l['bold'] == true ? '700' : '400';
      final font = (l['font']?.toString().isNotEmpty == true)
          ? l['font'].toString()
          : 'Niramit TH';
      final align = l['align']?.toString() ?? 'left';
      final leftCss = align == 'center' ? '0' : '${x}px';
      final widthCss = align == 'center' ? '100%' : 'calc(100% - ${x}px)';

      String text = l['text']?.toString() ?? '';
      variables.forEach((key, value) {
        text = text.replaceAll('{{$key}}', value);
      });
      final content = text.replaceAll('\n', '<br>');

      buffer.write(
        '<div style="position:absolute;left:$leftCss;top:${y}px;width:$widthCss;font-size:${size}px;font-family:$font,sans-serif;font-weight:$bold;text-align:$align;line-height:1.2;color:#000;white-space:pre-wrap;word-break:break-word;">$content</div>',
      );
    }
    return '<div class="sticker">${buffer.toString()}</div>';
  }

  /// เปิดหน้าต่างพิมพ์ Thermal Sticker 80x50 mm (รองรับ 1 หน้า หรือหลายหน้า)
  static void _openPrintWindow(String stickersBody) {
    final htmlDoc = '<!DOCTYPE html><html lang="th"><head><meta charset="utf-8">'
        '<link href="https://fonts.googleapis.com/css2?family=Kanit:wght@400;600;700&family=Niramit:wght@400;600;700&family=Outfit:wght@400;700&family=Prompt:wght@400;600;700&family=Sarabun:wght@400;600;700&display=swap" rel="stylesheet">'
        '<style>'
        'body{margin:0;font-family:Niramit TH,Sarabun,sans-serif;}'
        '.sticker{position:relative;width:80mm;height:50mm;overflow:hidden;background:#fff;page-break-after:always;break-after:page;}'
        '.sticker:last-child{page-break-after:auto;break-after:auto;}'
        '@page{size:80mm 50mm;margin:0;}'
        '</style></head><body>$stickersBody'
        '<script>window.onload=function(){setTimeout(function(){window.print();window.close();},400);};</script>'
        '</body></html>';

    final blob = html.Blob([htmlDoc], 'text/html');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.window.open(url, '_blank');
  }

  /// พิมพ์สติกเกอร์ 1 ดวง
  static Future<void> printTemplate({
    required String templateType,
    required Map<String, String> variables,
  }) async {
    await printMultipleTemplates(
      templateType: templateType,
      variablesList: [variables],
    );
  }

  /// พิมพ์สติกเกอร์หลายดวงรวมในหน้าต่างพิมพ์เดียว (80x50 mm หลายหน้า)
  static Future<void> printMultipleTemplates({
    required String templateType,
    required List<Map<String, String>> variablesList,
  }) async {
    if (variablesList.isEmpty) {
      throw Exception('ไม่มีข้อมูลสำหรับพิมพ์สติกเกอร์');
    }

    final supabase = Supabase.instance.client;
    final data = await supabase
        .from('vasd_print_template')
        .select('config')
        .eq('template_type', templateType)
        .maybeSingle();

    final rawList = data?['config'];
    if (rawList is! List || rawList.isEmpty) {
      throw Exception('ไม่พบรูปแบบสติกเกอร์สำหรับ "$templateType" ในฐานข้อมูล');
    }

    final allPages = StringBuffer();
    for (final vars in variablesList) {
      allPages.write(_buildStickerHtml(rawList, vars));
    }

    _openPrintWindow(allPages.toString());
  }
}