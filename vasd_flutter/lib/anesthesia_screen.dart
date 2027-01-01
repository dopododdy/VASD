import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AnesthesiaScreen extends StatefulWidget {
  final bool isDark;
  const AnesthesiaScreen({super.key, required this.isDark});

  @override
  State<AnesthesiaScreen> createState() => _AnesthesiaScreenState();
}

class _AnesthesiaScreenState extends State<AnesthesiaScreen> {
  static const List<String> _baseServices = [
    'ทำหมันเพศเมีย',
    'ทำหมันเพศผู้',
    'ทำหมันเมีย',
    'ทำหมันผู้',
    'ฉีดวัคซีนพิษสุนัขบ้า',
    'ฉีดวัคซีน',
    'ฉีดเห็บ',
    'ตรวจเลือด',
    'ฝังไมโครชิฟ',
  ];

  bool _isLoading = true;
  String? _errorMsg;
  List<Map<String, dynamic>> _queueData = [];
  final Set<dynamic> _expandedIds = {};
  final Map<dynamic, TextEditingController> _weightCtrls = {};
  final Map<dynamic, Timer> _saveTimers = {};
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadQueue();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    for (final t in _saveTimers.values) {
      t.cancel();
    }
    for (final c in _weightCtrls.values) {
      c.dispose();
    }
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

  void _subscribeRealtime() {
    _channel = Supabase.instance.client.channel('anes-live-flutter')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_queue',
        callback: (_) => _loadQueue(),
      )
      ..subscribe();
  }

  Future<void> _loadQueue() async {
    try {
      final data = await Supabase.instance.client
          .from('vasd_queue')
          .select('''
            id, animal_id, status,
            vasd_animal(
              id, queue_number, animal_name, species, sex, est_weight, actual_weight,
              health_note,
              vasd_owner(owner_name),
              vasd_service(service_type),
              vasd_blood_test(cbc_text)
            )
          ''')
          .eq('status', 'waiting')
          .order('created_at', ascending: true);

      final rows = List<Map<String, dynamic>>.from(data).where((q) => q['vasd_animal'] is Map).toList();

      for (final q in rows) {
        final a = Map<String, dynamic>.from(q['vasd_animal']);
        final id = a['id'];
        if (!_weightCtrls.containsKey(id)) {
          final initW = a['actual_weight'] ?? a['est_weight'] ?? '';
          _weightCtrls[id] = TextEditingController(text: initW.toString());
        }
      }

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
        _errorMsg = 'โหลดข้อมูลไม่สำเร็จ: $e';
      });
    }
  }

  void _onWeightChanged(dynamic animalId, String val) {
    setState(() {});
    _saveTimers[animalId]?.cancel();
    final w = double.tryParse(val.trim());
    if (w == null || w <= 0) return;

    _saveTimers[animalId] = Timer(const Duration(milliseconds: 600), () async {
      try {
        await Supabase.instance.client
            .from('vasd_animal')
            .update({'actual_weight': w})
            .eq('id', animalId);
      } catch (e) {
        debugPrint('Auto-save weight error: $e');
      }
    });
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _sendToSurgery(dynamic animalId, String animalName) async {
    final wText = _weightCtrls[animalId]?.text.trim() ?? '';
    final w = double.tryParse(wText);
    if (w == null || w <= 0) {
      _showSnack('กรุณาระบุน้ำหนักจริงก่อนส่งคิว');
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันส่งเข้าโต๊ะผ่าตัด', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('บันทึกน้ำหนักจริง $w กก. และส่ง "$animalName" เข้าโต๊ะผ่าตัด?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ยืนยัน')),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final supabase = Supabase.instance.client;
      await supabase.from('vasd_animal').update({'actual_weight': w}).eq('id', animalId);
      await supabase.from('vasd_queue').update({
        'status': 'surgery',
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('animal_id', animalId);

      _showSnack('ส่ง "$animalName" เข้าโต๊ะผ่าตัดแล้ว');
      _loadQueue();
    } catch (e) {
      _showSnack('เกิดข้อผิดพลาด: $e');
    }
  }

  String _calcMl(double? w, double doseMgKg, double concMgMl) {
    if (w == null || w <= 0) return '-';
    return '${((w * doseMgKg) / concMgMl).toStringAsFixed(2)} ml';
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
          'โต๊ะวิสัญญี (${_queueData.length} คิว)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textPrimary),
        ),
        actions: [
          IconButton(
            onPressed: _loadQueue,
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
          constraints: const BoxConstraints(maxWidth: 800),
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
                              Text('ไม่มีคิวรอวางยาในขณะนี้', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textSecondary)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _queueData.length,
                          itemBuilder: (ctx, idx) {
                            final a = Map<String, dynamic>.from(_queueData[idx]['vasd_animal']);
                            return _buildCard(a, cardBg, borderCol, textPrimary, textSecondary);
                          },
                        ),
        ),
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> a, Color cardBg, Color borderCol, Color textPrimary, Color textSecondary) {
    final id = a['id'];
    final isOpen = _expandedIds.contains(id);
    final species = a['species']?.toString() ?? '';
    final speciesName = species == 'ม' ? 'แมว' : (species == 'ส' ? 'สุนัข' : 'ไม่ระบุ');
    final sex = a['sex']?.toString() ?? '-';
    final estWeight = a['est_weight'];
    final note = (a['health_note']?.toString() ?? '').trim();

    final rawSvcs = (a['vasd_service'] is List)
        ? (a['vasd_service'] as List)
            .whereType()
            .map((e) => e['service_type']?.toString() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];
    final normalSvcs = rawSvcs.where((s) => _baseServices.contains(s)).toList();
    final customSvcs = rawSvcs.where((s) => !_baseServices.contains(s)).toList();

    final bloodList = (a['vasd_blood_test'] is List) ? (a['vasd_blood_test'] as List) : [];
    final latestBlood = bloodList.isNotEmpty && bloodList.last is Map
        ? (bloodList.last['cbc_text']?.toString() ?? '').trim()
        : '';

    final hasAlert = note.isNotEmpty || customSvcs.isNotEmpty || latestBlood.isNotEmpty;
    final ctrl = _weightCtrls[id]!;
    final w = double.tryParse(ctrl.text.trim());

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: const Color(0xFFD97706)),
          InkWell(
            onTap: () {
              setState(() {
                if (isOpen) {
                  _expandedIds.remove(id);
                } else {
                  _expandedIds.add(id);
                }
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: const Color(0xFFD97706).withOpacity(0.16),
                    child: Text(
                      '#${a["queue_number"] ?? "?"}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFFD97706)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                a['animal_name']?.toString() ?? '-',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: textPrimary),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (hasAlert) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFDC2626)),
                            ],
                          ],
                        ),
                        Text(
                          '$speciesName · $sex',
                          style: TextStyle(fontSize: 12, color: textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF64748B).withOpacity(0.16),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text('รอวางยา', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                  Icon(isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: textSecondary),
                ],
              ),
            ),
          ),
          if (isOpen) ...[
            Divider(height: 1, color: borderCol),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (normalSvcs.isNotEmpty) ...[
                    Text('บริการที่เข้ารับ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: textSecondary)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: normalSvcs
                          .map((s) => Chip(label: Text(s, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)), visualDensity: VisualDensity.compact))
                          .toList(),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (customSvcs.isNotEmpty) _alertBox('ระบุเพิ่มเติม (โรคประจำตัว/อื่นๆ): ${customSvcs.join(", ")}'),
                  if (latestBlood.isNotEmpty) _alertBox('ผลการตรวจเลือด (CBC):\n$latestBlood'),
                  if (note.isNotEmpty) _alertBox('ระวังพิเศษ / บันทึกสุขภาพ: $note'),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('น้ำหนักประเมินจากลงทะเบียน', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFD97706))),
                        Text(
                          estWeight != null ? '$estWeight kg' : 'ยังไม่ประเมิน',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFFD97706)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ctrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (val) => _onWeightChanged(id, val),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    decoration: InputDecoration(
                      labelText: 'น้ำหนักจริง (Actual Weight - kg)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _drugRow('Adrenaline (1:10,000)', '0.01 mg/kg (0.1mg/ml)', _calcMl(w, 0.01, 0.1), borderCol, textPrimary, textSecondary),
                  _drugRow('Atropine', '0.04 mg/kg (1mg/ml)', _calcMl(w, 0.04, 1.0), borderCol, textPrimary, textSecondary),
                  _drugRow('Xylazine', '1 mg/kg (20mg/ml)', _calcMl(w, 1.0, 20.0), borderCol, textPrimary, textSecondary),
                  _drugRow('Zoletil', '3 mg/kg (100mg/ml)', _calcMl(w, 3.0, 100.0), borderCol, textPrimary, textSecondary),
                  if (species == 'ส')
                    _drugRow('Thiopental', '5 mg/kg (10mg/ml)', _calcMl(w, 5.0, 10.0), borderCol, textPrimary, textSecondary),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: () => _sendToSurgery(id, a['animal_name']?.toString() ?? ''),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('บันทึกและส่งเข้าโต๊ะผ่าตัด', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _alertBox(String text) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFDC2626).withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDC2626).withOpacity(0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_rounded, size: 18, color: Color(0xFFDC2626)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFDC2626)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _drugRow(String name, String sub, String ml, Color borderCol, Color textPrimary, Color textSecondary) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderCol.withOpacity(0.5)))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: textPrimary)),
                Text(sub, style: TextStyle(fontSize: 11, color: textSecondary)),
              ],
            ),
          ),
          Text(
            ml,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Color(0xFF0D9488)),
          ),
        ],
      ),
    );
  }
}