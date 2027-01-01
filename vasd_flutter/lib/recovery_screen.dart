import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RecoveryScreen extends StatefulWidget {
  final bool isDark;
  const RecoveryScreen({super.key, required this.isDark});

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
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
  List<Map<String, dynamic>> _animals = [];
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadRecovery();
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
    _channel = supabase.channel('recovery-realtime-flutter')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_vital_signs',
        callback: (_) => _loadRecovery(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_queue',
        callback: (_) => _loadRecovery(),
      )
      ..subscribe();
  }

  Future<void> _loadRecovery() async {
    try {
      final data = await Supabase.instance.client
          .from('vasd_animal')
          .select('''
            *,
            vasd_owner(owner_name),
            vasd_queue!inner(*),
            vasd_vital_signs(*),
            vasd_service(service_type),
            vasd_blood_test(cbc_text)
          ''')
          .eq('vasd_queue.status', 'recovery')
          .order('created_at', referencedTable: 'vasd_vital_signs', ascending: true);

      if (!mounted) return;
      setState(() {
        _animals = List<Map<String, dynamic>>.from(data);
        _isLoading = false;
        _errorMsg = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMsg = 'โหลดข้อมูลหน่วยพักฟื้นไม่สำเร็จ: $e';
      });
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
          'หน่วยพักฟื้น (${_animals.length} สัตว์พักฟื้น)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textPrimary),
        ),
        actions: [
          IconButton(
            onPressed: _loadRecovery,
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
                  : _animals.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle_outline_rounded, size: 52, color: Color(0xFF10B981)),
                              const SizedBox(height: 10),
                              Text('ไม่มีเคสกำลังพักฟื้นในขณะนี้', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textSecondary)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _animals.length,
                          itemBuilder: (ctx, idx) {
                            final ani = _animals[idx];
                            return _RecoveryCard(
                              key: ValueKey(ani['id']),
                              animal: ani,
                              baseServices: _baseServices,
                              cardBg: cardBg,
                              borderCol: borderCol,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                              onRefresh: _loadRecovery,
                            );
                          },
                        ),
        ),
      ),
    );
  }
}

class _RecoveryCard extends StatefulWidget {
  final Map<String, dynamic> animal;
  final List<String> baseServices;
  final Color cardBg;
  final Color borderCol;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onRefresh;

  const _RecoveryCard({
    super.key,
    required this.animal,
    required this.baseServices,
    required this.cardBg,
    required this.borderCol,
    required this.textPrimary,
    required this.textSecondary,
    required this.onRefresh,
  });

  @override
  State<_RecoveryCard> createState() => _RecoveryCardState();
}

class _RecoveryCardState extends State<_RecoveryCard> {
  int _tabIdx = 0;

  final _hrCtrl = TextEditingController();
  final _rrCtrl = TextEditingController();
  final _spo2Ctrl = TextEditingController();
  final _tempCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  dynamic get _animalId => widget.animal['id'];

  @override
  void dispose() {
    _hrCtrl.dispose();
    _rrCtrl.dispose();
    _spo2Ctrl.dispose();
    _tempCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _saveVital() async {
    if (_hrCtrl.text.isEmpty &&
        _rrCtrl.text.isEmpty &&
        _spo2Ctrl.text.isEmpty &&
        _tempCtrl.text.isEmpty &&
        _noteCtrl.text.isEmpty) {
      return;
    }

    final now = DateTime.now();
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    try {
      await Supabase.instance.client.from('vasd_vital_signs').insert({
        'animal_id': _animalId,
        'time_recorded': timeStr,
        'hr': _hrCtrl.text.trim(),
        'rr': _rrCtrl.text.trim(),
        'spo2': _spo2Ctrl.text.trim(),
        'temp': _tempCtrl.text.trim(),
        'note': _noteCtrl.text.trim(),
      });
      _hrCtrl.clear();
      _rrCtrl.clear();
      _spo2Ctrl.clear();
      _tempCtrl.clear();
      _noteCtrl.clear();
      _snack('บันทึกสัญญาณชีพเรียบร้อย');
      widget.onRefresh();
    } catch (e) {
      _snack('เกิดข้อผิดพลาด: $e');
    }
  }

  Future<void> _moveToReady() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันฟื้นสลบเรียบร้อย', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('สัตว์ "${widget.animal["animal_name"]}" ฟื้นสลบสมบูรณ์และพร้อมกลับบ้านแล้วใช่หรือไม่?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ยืนยัน')),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await Supabase.instance.client
          .from('vasd_queue')
          .update({'status': 'ready_to_go_home', 'updated_at': DateTime.now().toIso8601String()})
          .eq('animal_id', _animalId);
      _snack('ย้าย "${widget.animal["animal_name"]}" ไปสถานะพร้อมกลับบ้านแล้ว');
      widget.onRefresh();
    } catch (e) {
      _snack('เกิดข้อผิดพลาด: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ani = widget.animal;
    final ownerName = ani['vasd_owner'] is Map ? (ani['vasd_owner']['owner_name']?.toString() ?? '-') : '-';
    final weight = double.tryParse(ani['actual_weight']?.toString() ?? '') ?? 0;

    final qRaw = ani['vasd_queue'];
    final Map qData = (qRaw is List && qRaw.isNotEmpty && qRaw.first is Map)
        ? qRaw.first
        : (qRaw is Map ? qRaw : {});
    final table = qData['operating_table']?.toString() ?? '-';
    final surgeon = qData['surgeon_name']?.toString() ?? '-';
    final anes = qData['anesthetist']?.toString() ?? '-';

    final rawSvcs = (ani['vasd_service'] is List)
        ? (ani['vasd_service'] as List)
            .whereType()
            .map((e) => e['service_type']?.toString() ?? '')
            .where((e) => e.isNotEmpty)
            .toList()
        : <String>[];
    final customSvcs = rawSvcs.where((s) => !widget.baseServices.contains(s)).toList();

    final bloodList = (ani['vasd_blood_test'] is List) ? (ani['vasd_blood_test'] as List) : [];
    final latestBlood = bloodList.isNotEmpty && bloodList.last is Map
        ? (bloodList.last['cbc_text']?.toString() ?? '').trim()
        : '';

    final vitals = (ani['vasd_vital_signs'] is List) ? (ani['vasd_vital_signs'] as List).whereType().toList() : [];
    vitals.sort((x, y) => (x['created_at']?.toString() ?? '').compareTo(y['created_at']?.toString() ?? ''));

    final adrVol = weight > 0 ? '${((weight * 0.01) / 1).toStringAsFixed(2)} ml' : 'N/A';
    final atrVol = weight > 0 ? '${((weight * 0.02) / 1).toStringAsFixed(2)} ml' : 'N/A';
    final atipVol = weight > 0 ? '${((weight * 0.1) / 5).toStringAsFixed(2)} ml' : 'N/A';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: widget.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: widget.borderCol, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 4, color: const Color(0xFF8B5CF6)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ani['animal_name']?.toString() ?? '-',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: widget.textPrimary),
                          ),
                          const SizedBox(height: 2),
                          Text('เจ้าของ: $ownerName · นน.: ${ani["actual_weight"] ?? "-"} kg', style: TextStyle(fontSize: 12, color: widget.textSecondary)),
                        ],
                      ),
                    ),
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: const Color(0xFF8B5CF6),
                      child: Text(
                        '${ani["queue_number"] ?? "-"}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF8B5CF6).withOpacity(0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF8B5CF6).withOpacity(0.28)),
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text('โต๊ะ: $table', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: widget.textPrimary)),
                      Text('หมอ: $surgeon', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: widget.textPrimary)),
                      Text('วิสัญญี: $anes', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: widget.textPrimary)),
                    ],
                  ),
                ),
                if (customSvcs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _alertBox('ระบุเพิ่มเติม: ${customSvcs.join(", ")}'),
                ],
                if (latestBlood.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _alertBox('ผลการตรวจเลือด (CBC):\n$latestBlood'),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    _tabBtn(0, 'Monitoring', const Color(0xFF8B5CF6)),
                    const SizedBox(width: 8),
                    _tabBtn(1, 'Emergency', const Color(0xFFDC2626)),
                  ],
                ),
                const SizedBox(height: 12),
                if (_tabIdx == 0) _buildMonitorTab(vitals) else _buildEmergencyTab(adrVol, atrVol, atipVol),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _alertBox(String text) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFDC2626).withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDC2626).withOpacity(0.45)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFDC2626))),
    );
  }

  Widget _tabBtn(int idx, String label, Color activeCol) {
    final active = _tabIdx == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tabIdx = idx),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? activeCol : activeCol.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: active ? Colors.white : activeCol),
          ),
        ),
      ),
    );
  }

  Widget _buildMonitorTab(List vitals) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: TextField(controller: _hrCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'HR', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true))),
            const SizedBox(width: 6),
            Expanded(child: TextField(controller: _rrCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'RR', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true))),
            const SizedBox(width: 6),
            Expanded(child: TextField(controller: _spo2Ctrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'SpO2%', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true))),
            const SizedBox(width: 6),
            Expanded(child: TextField(controller: _tempCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Temp', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true))),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _noteCtrl,
          decoration: InputDecoration(labelText: 'บันทึกเพิ่มเติม (Note)...', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _saveVital,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('บันทึกสัญญาณชีพลงระบบ'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF8B5CF6)),
        ),
        const SizedBox(height: 12),
        if (vitals.isEmpty)
          Text('ยังไม่มีข้อมูลสัญญาณชีพ', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: widget.textSecondary))
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 38,
              columnSpacing: 14,
              columns: const [
                DataColumn(label: Text('Time')),
                DataColumn(label: Text('HR')),
                DataColumn(label: Text('RR')),
                DataColumn(label: Text('SpO2')),
                DataColumn(label: Text('Temp')),
                DataColumn(label: Text('Zol')),
                DataColumn(label: Text('Note')),
              ],
              rows: vitals
                  .map((v) => DataRow(cells: [
                        DataCell(Text(v['time_recorded']?.toString() ?? '-')),
                        DataCell(Text(v['hr']?.toString() ?? '-')),
                        DataCell(Text(v['rr']?.toString() ?? '-')),
                        DataCell(Text(v['spo2']?.toString() ?? '-')),
                        DataCell(Text(v['temp']?.toString() ?? '-')),
                        DataCell(Text(v['zoletil_top']?.toString() ?? '-')),
                        DataCell(Text(v['note']?.toString() ?? '-')),
                      ]))
                  .toList(),
            ),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _moveToReady,
          icon: const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF8B5CF6)),
          label: const Text('ฟื้นสลบเรียบร้อย', style: TextStyle(color: Color(0xFF8B5CF6), fontWeight: FontWeight.w800)),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Color(0xFF8B5CF6), width: 1.5),
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }

  Widget _buildEmergencyTab(String adrVol, String atrVol, String atipVol) {
    Widget row(String name, String val, Color col) => Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: col.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(name, style: TextStyle(fontWeight: FontWeight.w800, color: col, fontSize: 15)),
              Text(val, style: TextStyle(fontWeight: FontWeight.w900, color: col, fontSize: 18)),
            ],
          ),
        );
    return Column(
      children: [
        row('Adrenaline', adrVol, const Color(0xFFDC2626)),
        row('Atropine', atrVol, const Color(0xFFD97706)),
        row('Atipamezole', atipVol, const Color(0xFF10B981)),
      ],
    );
  }
}