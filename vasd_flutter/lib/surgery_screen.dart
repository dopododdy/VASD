import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SurgeryScreen extends StatefulWidget {
  final bool isDark;
  const SurgeryScreen({super.key, required this.isDark});

  @override
  State<SurgeryScreen> createState() => _SurgeryScreenState();
}

class _SurgeryScreenState extends State<SurgeryScreen> {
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

  static const List<_DrugSpec> _drugList = [
    _DrugSpec(
      id: 'doxy100',
      name: 'ปฏิชีวนะ Doxycycline 100 mg',
      type: 'abx',
      mgPerKg: 10,
      mgPerTab: 100,
      defaultDays: 7,
      freqOptions: [_FreqOpt('วันละ 1 ครั้ง พร้อมอาหารเย็น', 1)],
      defaultFreqIdx: 0,
    ),
    _DrugSpec(
      id: 'nor100',
      name: 'ปฏิชีวนะ Norfloxacin 100 mg',
      type: 'abx',
      mgPerKg: 10,
      mgPerTab: 100,
      defaultDays: 7,
      freqOptions: [
        _FreqOpt('วันละ 1 ครั้ง พร้อมอาหารเย็น', 1),
        _FreqOpt('วันละ 2 ครั้ง พร้อมอาหารเช้า-เย็น', 2),
      ],
      defaultFreqIdx: 1,
    ),
    _DrugSpec(
      id: 'nor200',
      name: 'ปฏิชีวนะ Norfloxacin 200 mg',
      type: 'abx',
      mgPerKg: 10,
      mgPerTab: 200,
      defaultDays: 7,
      freqOptions: [
        _FreqOpt('วันละ 1 ครั้ง พร้อมอาหารเย็น', 1),
        _FreqOpt('วันละ 2 ครั้ง พร้อมอาหารเช้า-เย็น', 2),
      ],
      defaultFreqIdx: 1,
    ),
    _DrugSpec(
      id: 'tol60',
      name: 'แก้ปวด Tolfedine 60 mg',
      type: 'nsaid',
      mgPerKg: 4,
      mgPerTab: 60,
      defaultDays: 3,
      freqOptions: [_FreqOpt('วันละ 1 ครั้ง พร้อมอาหารเย็น', 1)],
      defaultFreqIdx: 0,
    ),
    _DrugSpec(
      id: 'tol6',
      name: 'แก้ปวด Tolfedine 6 mg',
      type: 'nsaid',
      mgPerKg: 4,
      mgPerTab: 6,
      defaultDays: 3,
      freqOptions: [_FreqOpt('วันละ 1 ครั้ง พร้อมอาหารเย็น', 1)],
      defaultFreqIdx: 0,
    ),
    _DrugSpec(
      id: 'blood',
      name: 'บำรุงเลือด',
      type: 'supp',
      dosePerKg: 0.1,
      defaultDays: 7,
      freqOptions: [_FreqOpt('วันละ 1 ครั้ง พร้อมอาหารเช้า', 1)],
      defaultFreqIdx: 0,
    ),
  ];

  bool _isLoading = true;
  String? _errorMsg;
  List<Map<String, dynamic>> _queueData = [];
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadSurgeryQueue();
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
    _channel = supabase.channel('surgery-realtime-flutter')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_queue',
        callback: (_) => _loadSurgeryQueue(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_vital_signs',
        callback: (_) => _loadSurgeryQueue(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_service',
        callback: (_) => _loadSurgeryQueue(),
      )
      ..subscribe();
  }

  Future<void> _loadSurgeryQueue() async {
    try {
      final data = await Supabase.instance.client
          .from('vasd_queue')
          .select('''
            id, animal_id, status, operating_table, surgeon_name, anesthetist,
            vasd_animal(
              id, event_id, queue_number, animal_name, species, sex, actual_weight,
              vasd_service(id, service_type, is_done),
              vasd_vital_signs(*),
              vasd_blood_test(cbc_text)
            )
          ''')
          .eq('status', 'surgery')
          .order('updated_at', ascending: true);

      final rows = List<Map<String, dynamic>>.from(data).where((q) => q['vasd_animal'] is Map).toList();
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
        _errorMsg = 'โหลดข้อมูลโต๊ะผ่าตัดไม่สำเร็จ: $e';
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
          'โต๊ะผ่าตัด (${_queueData.length} เคส)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textPrimary),
        ),
        actions: [
          IconButton(
            onPressed: _loadSurgeryQueue,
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
          constraints: const BoxConstraints(maxWidth: 900),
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
                              Text('ไม่มีเคสกำลังผ่าตัดในขณะนี้', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: textSecondary)),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _queueData.length,
                          itemBuilder: (ctx, idx) {
                            final q = _queueData[idx];
                            return _SurgeryCard(
                              key: ValueKey(q['animal_id']),
                              queueRow: q,
                              drugList: _drugList,
                              baseServices: _baseServices,
                              cardBg: cardBg,
                              borderCol: borderCol,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                              onRefresh: _loadSurgeryQueue,
                            );
                          },
                        ),
        ),
      ),
    );
  }
}

class _SurgeryCard extends StatefulWidget {
  final Map<String, dynamic> queueRow;
  final List<_DrugSpec> drugList;
  final List<String> baseServices;
  final Color cardBg;
  final Color borderCol;
  final Color textPrimary;
  final Color textSecondary;
  final VoidCallback onRefresh;

  const _SurgeryCard({
    super.key,
    required this.queueRow,
    required this.drugList,
    required this.baseServices,
    required this.cardBg,
    required this.borderCol,
    required this.textPrimary,
    required this.textSecondary,
    required this.onRefresh,
  });

  @override
  State<_SurgeryCard> createState() => _SurgeryCardState();
}

class _SurgeryCardState extends State<_SurgeryCard> {
  int _tabIdx = 0;

  late TextEditingController _tableCtrl;
  late TextEditingController _surgeonCtrl;
  late TextEditingController _anesCtrl;

  final _hrCtrl = TextEditingController();
  final _rrCtrl = TextEditingController();
  final _spo2Ctrl = TextEditingController();
  final _tempCtrl = TextEditingController();
  final _zolCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  final Map<String, bool> _rxChecked = {};
  final Map<String, TextEditingController> _rxDoseCtrls = {};
  final Map<String, TextEditingController> _rxDaysCtrls = {};
  final Map<String, TextEditingController> _rxTotalCtrls = {};
  final Map<String, int> _rxFreqIdx = {};
  bool _savingRx = false;

  Map<String, dynamic> get _animal => Map<String, dynamic>.from(widget.queueRow['vasd_animal']);
  dynamic get _animalId => _animal['id'];

  @override
  void initState() {
    super.initState();
    _tableCtrl = TextEditingController(text: widget.queueRow['operating_table']?.toString() ?? '');
    _surgeonCtrl = TextEditingController(text: widget.queueRow['surgeon_name']?.toString() ?? '');
    _anesCtrl = TextEditingController(text: widget.queueRow['anesthetist']?.toString() ?? '');
    _initRx();
  }

  void _initRx() {
    final weight = double.tryParse(_animal['actual_weight']?.toString() ?? '') ?? 0;
    for (final d in widget.drugList) {
      double tabs = 0;
      if (weight > 0) {
        if (d.type == 'supp') {
          tabs = ((weight * (d.dosePerKg ?? 0)) * 4).round() / 4;
        } else {
          final exact = (weight * (d.mgPerKg ?? 0)) / (d.mgPerTab ?? 1);
          if (d.type == 'abx') tabs = (exact * 4).ceil() / 4;
          if (d.type == 'nsaid') tabs = (exact * 4).floor() / 4;
        }
      }
      if (tabs < 0) tabs = 0;
      final fIdx = d.defaultFreqIdx;
      final times = d.freqOptions[fIdx].times;
      final total = (tabs * times * d.defaultDays).ceil();

      _rxChecked[d.id] = false;
      _rxFreqIdx[d.id] = fIdx;
      _rxDoseCtrls[d.id] = TextEditingController(text: _decimalToFraction(tabs));
      _rxDaysCtrls[d.id] = TextEditingController(text: '${d.defaultDays}');
      _rxTotalCtrls[d.id] = TextEditingController(text: '$total');
    }
  }

  @override
  void dispose() {
    _tableCtrl.dispose();
    _surgeonCtrl.dispose();
    _anesCtrl.dispose();
    _hrCtrl.dispose();
    _rrCtrl.dispose();
    _spo2Ctrl.dispose();
    _tempCtrl.dispose();
    _zolCtrl.dispose();
    _noteCtrl.dispose();
    for (final c in _rxDoseCtrls.values) {
      c.dispose();
    }
    for (final c in _rxDaysCtrls.values) {
      c.dispose();
    }
    for (final c in _rxTotalCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _decimalToFraction(double num) {
    if (num <= 0) return '0';
    final whole = num.floor();
    final frac = num - whole;
    String fracStr = '';
    if ((frac - 0.25).abs() < 0.01) {
      fracStr = '1/4';
    } else if ((frac - 0.5).abs() < 0.01) {
      fracStr = '1/2';
    } else if ((frac - 0.75).abs() < 0.01) {
      fracStr = '3/4';
    } else if (frac > 0.01) {
      fracStr = frac.toStringAsFixed(2);
    }
    if (whole > 0 && fracStr.isNotEmpty) return '$whole + $fracStr';
    if (whole > 0) return '$whole';
    return fracStr.isNotEmpty ? fracStr : '0';
  }

  double _parseFraction(String str) {
    final clean = str.replaceAll('+', ' ').trim();
    if (clean.isEmpty) return 0;
    double sum = 0;
    for (final part in clean.split(RegExp(r'\s+'))) {
      if (part.contains('/')) {
        final p = part.split('/');
        if (p.length == 2) {
          final n = double.tryParse(p[0]) ?? 0;
          final d = double.tryParse(p[1]) ?? 0;
          if (d != 0) sum += n / d;
        }
      } else {
        sum += double.tryParse(part) ?? 0;
      }
    }
    return sum;
  }

  void _recalcRx(_DrugSpec d) {
    final dose = _parseFraction(_rxDoseCtrls[d.id]!.text);
    final days = int.tryParse(_rxDaysCtrls[d.id]!.text) ?? 0;
    final times = d.freqOptions[_rxFreqIdx[d.id] ?? 0].times;
    final total = (dose * times * days).ceil();
    _rxTotalCtrls[d.id]!.text = '$total';
    setState(() {});
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _saveSurgeryInfo() async {
    try {
      await Supabase.instance.client.from('vasd_queue').update({
        'operating_table': _tableCtrl.text.trim(),
        'surgeon_name': _surgeonCtrl.text.trim(),
        'anesthetist': _anesCtrl.text.trim(),
      }).eq('animal_id', _animalId);
      _snack('บันทึกข้อมูลประจำโต๊ะผ่าตัดสำเร็จ');
    } catch (e) {
      _snack('บันทึกไม่สำเร็จ: $e');
    }
  }

  Future<void> _toggleService(dynamic serviceId, bool isDone) async {
    try {
      await Supabase.instance.client.from('vasd_service').update({'is_done': isDone}).eq('id', serviceId);
      widget.onRefresh();
    } catch (e) {
      _snack('ไม่สามารถบันทึกสถานะได้: $e');
    }
  }

  Future<void> _addVitalSign() async {
    if (_hrCtrl.text.isEmpty &&
        _rrCtrl.text.isEmpty &&
        _spo2Ctrl.text.isEmpty &&
        _tempCtrl.text.isEmpty &&
        _zolCtrl.text.isEmpty &&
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
        'zoletil_top': _zolCtrl.text.trim(),
        'note': _noteCtrl.text.trim(),
      });
      _hrCtrl.clear();
      _rrCtrl.clear();
      _spo2Ctrl.clear();
      _tempCtrl.clear();
      _zolCtrl.clear();
      _noteCtrl.clear();
      _snack('บันทึก Monitoring เรียบร้อย');
      widget.onRefresh();
    } catch (e) {
      _snack('เกิดข้อผิดพลาด: $e');
    }
  }

  Future<void> _saveRx() async {
    final inserts = <Map<String, dynamic>>[];
    for (final d in widget.drugList) {
      if (_rxChecked[d.id] == true) {
        final fOpt = d.freqOptions[_rxFreqIdx[d.id] ?? 0];
        inserts.add({
          'animal_id': _animalId,
          'drug_id': d.name,
          'dose': '${_rxDoseCtrls[d.id]!.text.trim()} เม็ด',
          'freq': fOpt.label,
          'days': int.tryParse(_rxDaysCtrls[d.id]!.text) ?? 0,
          'total_pills': int.tryParse(_rxTotalCtrls[d.id]!.text) ?? 0,
        });
      }
    }
    if (inserts.isEmpty) {
      _snack('กรุณาติ๊กเลือกยาอย่างน้อย 1 ชนิดก่อนสั่ง');
      return;
    }

    setState(() => _savingRx = true);
    try {
      await Supabase.instance.client.from('vasd_prescription').insert(inserts);
      for (final d in widget.drugList) {
        _rxChecked[d.id] = false;
      }
      _snack('สั่งยาเรียบร้อยแล้ว รายการถูกส่งไปยังโต๊ะจัดยา');
    } catch (e) {
      _snack('เกิดข้อผิดพลาดในการสั่งยา: $e');
    } finally {
      if (mounted) setState(() => _savingRx = false);
    }
  }

  Future<void> _finishSurgery() async {
    final surgeon = _surgeonCtrl.text.trim();
    if (surgeon.isEmpty) {
      setState(() => _tabIdx = 0);
      _snack('กรุณาระบุชื่อ Surgeon ให้เรียบร้อยก่อนย้ายไปพักฟื้น');
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันเสร็จสิ้นการผ่าตัด', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('ย้าย "${_animal["animal_name"]}" ไปยังห้องพักฟื้น?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ยืนยัน')),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await Supabase.instance.client.from('vasd_queue').update({
        'status': 'recovery',
        'surgeon_name': surgeon,
        'anesthetist': _anesCtrl.text.trim(),
        'operating_table': _tableCtrl.text.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('animal_id', _animalId);
      _snack('ย้าย "${_animal["animal_name"]}" ไปพักฟื้นแล้ว');
      widget.onRefresh();
    } catch (e) {
      _snack('เกิดข้อผิดพลาด: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _animal;
    final spText = a['species'] == 'ส' ? 'สุนัข' : 'แมว';
    final weight = double.tryParse(a['actual_weight']?.toString() ?? '') ?? 0;

    final services = (a['vasd_service'] is List) ? (a['vasd_service'] as List).whereType().toList() : [];
    final customSvcs = services
        .map((s) => s['service_type']?.toString() ?? '')
        .where((s) => s.isNotEmpty && !widget.baseServices.contains(s))
        .toList();

    final bloodList = (a['vasd_blood_test'] is List) ? (a['vasd_blood_test'] as List) : [];
    final latestBlood = bloodList.isNotEmpty && bloodList.last is Map
        ? (bloodList.last['cbc_text']?.toString() ?? '').trim()
        : '';

    final vitals = (a['vasd_vital_signs'] is List) ? (a['vasd_vital_signs'] as List).whereType().toList() : [];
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
          Container(height: 4, color: const Color(0xFFDC2626)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: const Color(0xFF3B82F6).withOpacity(0.15),
                  child: Text(
                    '#${a["queue_number"] ?? "-"}',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFF2563EB)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a['animal_name']?.toString() ?? '-', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: widget.textPrimary)),
                      Text('$spText · ${a["sex"]} · นน.: ${a["actual_weight"] ?? "-"} kg', style: TextStyle(fontSize: 12, color: widget.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (customSvcs.isNotEmpty) _alertBox('ระบุเพิ่มเติม: ${customSvcs.join(", ")}'),
          if (latestBlood.isNotEmpty) _alertBox('ผลการตรวจเลือด (CBC):\n$latestBlood'),
          Divider(height: 1, color: widget.borderCol),
          Row(
            children: [
              _tabBtn(0, 'ข้อมูล', const Color(0xFF2563EB)),
              _tabBtn(1, 'Monitor', const Color(0xFF2563EB)),
              _tabBtn(2, 'Rx ยา', const Color(0xFF0D9488)),
              _tabBtn(3, 'ฉุกเฉิน', const Color(0xFFDC2626)),
            ],
          ),
          Divider(height: 1, color: widget.borderCol),
          Padding(
            padding: const EdgeInsets.all(14),
            child: _tabIdx == 0
                ? _buildInfoTab(services)
                : _tabIdx == 1
                    ? _buildMonitorTab(vitals)
                    : _tabIdx == 2
                        ? _buildRxTab()
                        : _buildEmergencyTab(adrVol, atrVol, atipVol),
          ),
          Divider(height: 1, color: widget.borderCol),
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: _finishSurgery,
              icon: const Icon(Icons.check_rounded),
              label: const Text('เสร็จสิ้นการผ่าตัด (ย้ายไปพักฟื้น)', style: TextStyle(fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _alertBox(String text) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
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
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: active ? activeCol : Colors.transparent, width: 2.5)),
            color: active ? activeCol.withOpacity(0.08) : Colors.transparent,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: active ? activeCol : widget.textSecondary),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoTab(List services) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('หัตถการที่ต้องทำ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: widget.textSecondary)),
        const SizedBox(height: 6),
        if (services.isEmpty)
          Text('ไม่มีข้อมูลหัตถการ', style: TextStyle(fontSize: 12, color: widget.textSecondary))
        else
          ...services.map((s) {
            final isDone = s['is_done'] == true;
            return CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(s['service_type']?.toString() ?? '-', style: const TextStyle(fontWeight: FontWeight.w600)),
              value: isDone,
              onChanged: (v) => _toggleService(s['id'], v ?? false),
            );
          }),
        const SizedBox(height: 10),
        Row(
          children: [
            SizedBox(
              width: 84,
              child: TextField(
                controller: _tableCtrl,
                decoration: InputDecoration(labelText: 'โต๊ะ', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _surgeonCtrl,
                decoration: InputDecoration(labelText: 'Surgeon (สัตวแพทย์) *', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _anesCtrl,
          decoration: InputDecoration(labelText: 'Anesthetist (ผู้ช่วย / วิสัญญี)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: _saveSurgeryInfo,
          icon: const Icon(Icons.save_rounded, size: 18),
          label: const Text('บันทึกข้อมูลประจำโต๊ะ'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
        ),
      ],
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
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: TextField(controller: _tempCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Temp', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true))),
            const SizedBox(width: 6),
            Expanded(child: TextField(controller: _zolCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Zol (ml)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true))),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _noteCtrl,
          decoration: InputDecoration(labelText: 'บันทึกเพิ่มเติม...', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _addVitalSign,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('บันทึก Monitoring'),
        ),
        const SizedBox(height: 12),
        if (vitals.isEmpty)
          Text('ยังไม่มีการบันทึกสัญญาณชีพ', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: widget.textSecondary))
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 38,
              columnSpacing: 14,
              columns: const [
                DataColumn(label: Text('เวลา')),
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
      ],
    );
  }

  Widget _buildRxTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...widget.drugList.map((d) {
          final checked = _rxChecked[d.id] == true;
          final fIdx = _rxFreqIdx[d.id] ?? 0;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: checked ? const Color(0xFF0D9488) : widget.borderCol),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: checked,
                  title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  onChanged: (v) => setState(() => _rxChecked[d.id] = v ?? false),
                ),
                Row(
                  children: [
                    SizedBox(
                      width: 78,
                      child: TextField(
                        controller: _rxDoseCtrls[d.id],
                        onChanged: (_) => _recalcRx(d),
                        decoration: InputDecoration(labelText: 'เม็ด', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 60,
                      child: TextField(
                        controller: _rxDaysCtrls[d.id],
                        keyboardType: TextInputType.number,
                        onChanged: (_) => _recalcRx(d),
                        decoration: InputDecoration(labelText: 'วัน', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 64,
                      child: TextField(
                        controller: _rxTotalCtrls[d.id],
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: 'รวม', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (d.freqOptions.length > 1)
                  DropdownButtonFormField<int>(
                    value: fIdx,
                    decoration: InputDecoration(labelText: 'วิธีใช้', border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)), isDense: true),
                    items: [
                      for (int i = 0; i < d.freqOptions.length; i++)
                        DropdownMenuItem(value: i, child: Text(d.freqOptions[i].label, style: const TextStyle(fontSize: 12))),
                    ],
                    onChanged: (v) {
                      _rxFreqIdx[d.id] = v ?? 0;
                      _recalcRx(d);
                    },
                  )
                else
                  Text(d.freqOptions.first.label, style: TextStyle(fontSize: 11, color: widget.textSecondary)),
              ],
            ),
          );
        }),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _savingRx ? null : _saveRx,
          icon: const Icon(Icons.medication_rounded, size: 18),
          label: Text(_savingRx ? 'กำลังบันทึก...' : 'สั่งยาและส่งไปห้องจัดยา'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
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

class _FreqOpt {
  final String label;
  final int times;
  const _FreqOpt(this.label, this.times);
}

class _DrugSpec {
  final String id;
  final String name;
  final String type;
  final double? mgPerKg;
  final double? mgPerTab;
  final double? dosePerKg;
  final int defaultDays;
  final List<_FreqOpt> freqOptions;
  final int defaultFreqIdx;

  const _DrugSpec({
    required this.id,
    required this.name,
    required this.type,
    this.mgPerKg,
    this.mgPerTab,
    this.dosePerKg,
    required this.defaultDays,
    required this.freqOptions,
    required this.defaultFreqIdx,
  });
}