import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sticker_print_helper.dart';

class RxScreen extends StatefulWidget {
  final bool isDark;
  const RxScreen({super.key, required this.isDark});

  @override
  State<RxScreen> createState() => _RxScreenState();
}

class _RxScreenState extends State<RxScreen> {
  bool _isLoading = true;
  String? _errorMsg;
  List<Map<String, dynamic>> _queueData = [];
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadRxQueue();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

  void _subscribeRealtime() {
    final supabase = Supabase.instance.client;
    _channel = supabase.channel('rx-realtime-flutter')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_queue',
        callback: (_) => _loadRxQueue(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_prescription',
        callback: (_) => _loadRxQueue(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_service',
        callback: (_) => _loadRxQueue(),
      )
      ..subscribe();
  }

  Future<void> _loadRxQueue() async {
    try {
      final data = await Supabase.instance.client
          .from('vasd_queue')
          .select('''
            id, animal_id, status,
            vasd_animal(
              id, queue_number, animal_name, species, sex, actual_weight,
              vasd_owner(owner_name, id_card, address, phone),
              vasd_prescription(*),
              vasd_service(*)
            )
          ''')
          .inFilter('status', ['surgery', 'recovery', 'ready_to_go_home'])
          .order('updated_at', ascending: true);

      final rows = List<Map<String, dynamic>>.from(data).where((q) {
        final a = q['vasd_animal'];
        if (a is! Map) return false;
        final rx = a['vasd_prescription'];
        final svc = a['vasd_service'];
        final hasRx = rx is List && rx.isNotEmpty;
        final hasSvc = svc is List && svc.isNotEmpty;
        return hasRx || hasSvc || q['status'] == 'ready_to_go_home';
      }).toList();

      if (!mounted) return;
      setState(() {
        _queueData = rows;
        _isLoading = false;
        _errorMsg = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMsg = 'โหลดข้อมูลโต๊ะจัดยาไม่สำเร็จ: $e';
      });
    }
  }

  Map<String, String> _baseVars(Map<String, dynamic> a, List svcList) {
    final now = DateTime.now();
    final next7 = now.add(const Duration(days: 7));
    String fmt(DateTime d) => '${d.day}/${d.month}/${d.year + 543}';

    final owner = (a['vasd_owner'] is Map)
        ? Map<String, dynamic>.from(a['vasd_owner'])
        : <String, dynamic>{};

    final sp = a['species']?.toString() ?? '';
    final isCat = sp == 'ม' || sp == 'แมว';
    final sex = a['sex']?.toString() ?? '';

    final svcs = svcList
        .whereType()
        .map((s) => s['service_type']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();

    return {
      'queue_number': '#${a['queue_number'] ?? ''}',
      'animal_name': a['animal_name']?.toString() ?? '',
      'species': isCat ? 'แมว' : 'สุนัข',
      'species_icon': isCat ? '🐱' : '🐶',
      'sex': sex,
      'sex_icon': sex == 'ผู้' ? '♂' : (sex == 'เมีย' ? '♀' : ''),
      'owner_name': owner['owner_name']?.toString() ?? '',
      'owner_id': owner['id_card']?.toString() ?? '',
      'address': owner['address']?.toString() ?? '',
      'phone': owner['phone']?.toString() ?? '',
      'services': svcs.join(', '),
      'txt_service': '',
      'todayDate': fmt(now),
      'next7days': fmt(next7),
    };
  }

  Future<void> _printSticker(
    String templateType,
    Map<String, dynamic> a,
    List svcList, {
    Map<String, dynamic>? rx,
  }) async {
    final vars = _baseVars(a, svcList);
    if (rx != null) {
      vars['drug_name'] = (rx['drug_name'] ?? rx['name'] ?? rx['drug_id'] ?? '').toString();
      vars['dose'] = (rx['dose'] ?? '').toString();
      vars['freq'] = (rx['freq'] ?? '').toString();
      vars['total_amount'] = (rx['total_pills'] ?? rx['total_amount'] ?? rx['amount'] ?? '').toString();
    }
    try {
      await StickerPrintHelper.printTemplate(
        templateType: templateType,
        variables: vars,
      );
    } catch (e) {
      _snack('พิมพ์สติกเกอร์ไม่สำเร็จ: $e');
    }
  }

  Future<void> _printAllDrugBags(
    Map<String, dynamic> a,
    List svcList,
    List rxList,
  ) async {
    if (rxList.isEmpty) {
      _snack('ไม่มีรายการยาสำหรับพิมพ์');
      return;
    }
    final varsList = <Map<String, String>>[];
    for (final item in rxList) {
      if (item is! Map) continue;
      final rx = Map<String, dynamic>.from(item);
      final vars = _baseVars(a, svcList);
      final dName = (rx['drug_name'] ?? rx['name'] ?? rx['drug_id'] ?? '').toString();
      final total = (rx['total_pills'] ?? rx['total_amount'] ?? rx['amount'] ?? '').toString();
      vars['drug_name'] = (rx['drug_name'] ?? rx['name'] ?? rx['drug_id'] ?? '').toString();
      vars['drug_id'] = (rx['drug_id'] ?? dName).toString();
      vars['dose'] = (rx['dose'] ?? '').toString();
      vars['freq'] = (rx['freq'] ?? '').toString();
      vars['total_amount'] = (rx['total_pills'] ?? rx['total_amount'] ?? rx['amount'] ?? '').toString();
      vars['total_pills'] = total;
      vars['days'] = (rx['days'] ?? '').toString();
      varsList.add(vars);
    }
    try {
      await StickerPrintHelper.printMultipleTemplates(
        templateType: 'drug_envelope',
        variablesList: varsList,
      );
    } catch (e) {
      _snack('พิมพ์สติกเกอร์ไม่สำเร็จ: $e');
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _editRxDialog(Map rx) async {
    final nameCtrl = TextEditingController(text: rx['drug_id']?.toString() ?? '');
    final doseCtrl = TextEditingController(text: rx['dose']?.toString() ?? '');
    final freqCtrl = TextEditingController(text: rx['freq']?.toString() ?? '');
    final totalCtrl = TextEditingController(text: rx['total_pills']?.toString() ?? '0');
    final daysCtrl = TextEditingController(text: rx['days']?.toString() ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('แก้ไขรายการยา', style: TextStyle(fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: InputDecoration(labelText: 'ชื่อยา', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true)),
              const SizedBox(height: 8),
              TextField(controller: doseCtrl, decoration: InputDecoration(labelText: 'ปริมาณ (เช่น 1 เม็ด)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true)),
              const SizedBox(height: 8),
              TextField(controller: freqCtrl, decoration: InputDecoration(labelText: 'ความถี่', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: TextField(controller: totalCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'จำนวนรวม (เม็ด)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: daysCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'จำนวนวัน', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true))),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('บันทึก')),
        ],
      ),
    );

    if (saved == true) {
      try {
        await Supabase.instance.client.from('vasd_prescription').update({
          'drug_id': nameCtrl.text.trim(),
          'dose': doseCtrl.text.trim(),
          'freq': freqCtrl.text.trim(),
          'total_pills': int.tryParse(totalCtrl.text.trim()) ?? 0,
          'days': int.tryParse(daysCtrl.text.trim()) ?? 0,
        }).eq('id', rx['id']);
        _snack('แก้ไขรายการยาเรียบร้อย');
        _loadRxQueue();
      } catch (e) {
        _snack('บันทึกไม่สำเร็จ: $e');
      }
    }

    nameCtrl.dispose();
    doseCtrl.dispose();
    freqCtrl.dispose();
    totalCtrl.dispose();
    daysCtrl.dispose();
  }

  Future<void> _markAsDone(dynamic animalId, String animalName, String status) async {
    final msg = status != 'ready_to_go_home'
        ? 'สัตว์ "$animalName" ยังอยู่ในขั้นตอนผ่าตัด/พักฟื้น แน่ใจหรือไม่ที่จะปิดเคสและให้กลับบ้านตอนนี้?'
        : 'จัดยาและอธิบายวิธีใช้ "$animalName" เรียบร้อยแล้ว ยืนยันให้กลับบ้าน?';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันจ่ายยาและกลับบ้าน', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            child: const Text('ยืนยัน'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await Supabase.instance.client.from('vasd_queue').update({
        'status': 'done',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('animal_id', animalId);
      _snack('ปิดเคส "$animalName" เรียบร้อย');
      _loadRxQueue();
    } catch (e) {
      _snack('เกิดข้อผิดพลาด: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final cardBg = isDark ? const Color(0xFF131D31) : Colors.white;
    final borderCol = isDark ? Colors.white.withOpacity(0.22) : const Color(0xFF94A3B8);
    final textPrimary = isDark ? Colors.white : Colors.black;
    final textSecondary = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'โต๊ะจัดยา (${_queueData.length} รอจัดยา)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textPrimary),
        ),
        actions: [
          IconButton(
            onPressed: _loadRxQueue,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'รีเฟรช',
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.5),
          child: Container(height: 1.5, color: borderCol),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMsg != null
                  ? Center(child: Text(_errorMsg!, style: const TextStyle(color: Color(0xFFDC2626))))
                  : _queueData.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle_outline_rounded, size: 52, color: Color(0xFF10B981)),
                              const SizedBox(height: 10),
                              Text('ไม่มีคิวรอจัดยาในขณะนี้', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textSecondary)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _queueData.length,
                          itemBuilder: (ctx, idx) => _buildCard(_queueData[idx], cardBg, borderCol, textPrimary, textSecondary),
                        ),
        ),
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> q, Color cardBg, Color borderCol, Color textPrimary, Color textSecondary) {
    final a = Map<String, dynamic>.from(q['vasd_animal']);
    final status = q['status']?.toString() ?? '';
    final ownerName = a['vasd_owner'] is Map ? (a['vasd_owner']['owner_name']?.toString() ?? '-') : '-';
    final rxList = (a['vasd_prescription'] is List) ? (a['vasd_prescription'] as List).whereType().toList() : [];
    final svcList = (a['vasd_service'] is List) ? (a['vasd_service'] as List).whereType().toList() : [];

    Color sColor = const Color(0xFF64748B);
    String sLabel = status;
    if (status == 'surgery') {
      sColor = const Color(0xFFEF4444);
      sLabel = 'กำลังผ่าตัด';
    } else if (status == 'recovery') {
      sColor = const Color(0xFF8B5CF6);
      sLabel = 'กำลังพักฟื้น';
    } else if (status == 'ready_to_go_home') {
      sColor = const Color(0xFF10B981);
      sLabel = 'พร้อมกลับบ้าน';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderCol, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: const Color(0xFF0EA5E9)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: const Color(0xFF0EA5E9),
                      child: Text(
                        '#${a["queue_number"] ?? "-"}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(a['animal_name']?.toString() ?? '-', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: textPrimary)),
                          Text('เจ้าของ: $ownerName · นน.: ${a["actual_weight"] ?? "-"} kg', style: TextStyle(fontSize: 12, color: textSecondary)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: sColor, borderRadius: BorderRadius.circular(12)),
                      child: Text(sLabel, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text('รายการยาที่สั่งจ่าย', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: textSecondary)),
                const SizedBox(height: 6),
                if (rxList.isEmpty)
                  Text('ไม่มีการสั่งจ่ายยา', style: TextStyle(fontSize: 13, color: textSecondary))
                else
                  ...rxList.asMap().entries.map((entry) {
                    final i = entry.key;
                    final rx = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderCol),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: const Color(0xFF0EA5E9).withOpacity(0.15),
                            child: Text('${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0EA5E9))),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(rx['drug_id']?.toString() ?? '-', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: textPrimary)),
                                Text('วิธีใช้: ป้อน ${rx["dose"]} · ${rx["freq"]}', style: TextStyle(fontSize: 12, color: textSecondary)),
                                Text('จำนวนจ่าย: ${rx["total_pills"]} เม็ด${rx["days"] != null ? " (${rx["days"]} วัน)" : ""}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0EA5E9))),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => _printSticker('drug_envelope', a, svcList, rx: Map<String, dynamic>.from(rx)),
                            icon: const Icon(Icons.print_rounded, size: 18, color: Color(0xFF0D9488)),
                            tooltip: 'พิมพ์ sticker ยา',
                          ),
                          IconButton(
                            onPressed: () => _editRxDialog(rx),
                            icon: const Icon(Icons.edit_rounded, size: 18, color: Color(0xFFD97706)),
                            tooltip: 'แก้ไขยา',
                          ),
                        ],
                      ),
                    );
                  }),
                if (svcList.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('บริการที่ได้รับ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: textSecondary)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: svcList
                        .map((s) => Chip(
                              label: Text(s['service_type']?.toString() ?? 'บริการทั่วไป', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                              backgroundColor: const Color(0xFFF59E0B).withOpacity(0.14),
                              visualDensity: VisualDensity.compact,
                            ))
                        .toList(),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
child: Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () => _printAllDrugBags(a, svcList, rxList),
          icon: const Icon(Icons.local_pharmacy_outlined, size: 16, color: Color(0xFF0D9488)),
          label: const Text('พิมพ์ sticker ยา ทั้งหมด', style: TextStyle(color: Color(0xFF0D9488), fontSize: 12)),
        ),
        OutlinedButton.icon(
          onPressed: () => _printSticker('drug_bag', a, svcList),
          icon: const Icon(Icons.mail_outline_rounded, size: 16, color: Color(0xFF2563EB)),
          label: const Text('พิมพ์ หน้าซองยา', style: TextStyle(color: Color(0xFF2563EB), fontSize: 12)),
        ),
        OutlinedButton.icon(
          onPressed: () => _printSticker('vaccine', a, svcList),
          icon: const Icon(Icons.vaccines_outlined, size: 16, color: Color(0xFFF59E0B)),
          label: const Text('พิมพ์ sticker วัคซีน', style: TextStyle(color: Color(0xFFF59E0B), fontSize: 12)),
        ),
      ],
    ),

    const SizedBox(height: 8),
    FilledButton.icon(
                    onPressed: () => _markAsDone(q['animal_id'], a['animal_name']?.toString() ?? '', status),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('จ่ายยาเรียบร้อย (กลับบ้าน)', style: TextStyle(fontWeight: FontWeight.w800)),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
    ),


  ],
),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
