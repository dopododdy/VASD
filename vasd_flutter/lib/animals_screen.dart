import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'blood_screen.dart';
import 'sticker_print_helper.dart';

class AnimalsScreen extends StatefulWidget {
  final bool isDark;
  const AnimalsScreen({super.key, required this.isDark});

  @override
  State<AnimalsScreen> createState() => _AnimalsScreenState();
}

class _AnimalsScreenState extends State<AnimalsScreen> {
  static const String _adminPassword = '2500';
  static const List<String> _baseServices = [
    'ทำหมันเมีย',
    'ทำหมันผู้',
    'ฉีดวัคซีน',
    'ฉีดเห็บ',
    'ตรวจเลือด',
    'ฝังไมโครชิฟ',
  ];

  static const Map<String, _StatusInfo> _statusMap = {
    'waiting': _StatusInfo('รอผ่าตัด', Color(0xFF64748B), Icons.hourglass_empty_rounded, 1),
    'anesthesia': _StatusInfo('กำลังวางยาสลบ', Color(0xFF3B82F6), Icons.vaccines_rounded, 2),
    'surgery': _StatusInfo('กำลังผ่าตัด', Color(0xFFEF4444), Icons.medical_services_rounded, 3),
    'recovery': _StatusInfo('กำลังพักฟื้น', Color(0xFF8B5CF6), Icons.monitor_heart_rounded, 4),
    'ready_to_go_home': _StatusInfo('ฟื้นแล้ว/รอรับกลับ', Color(0xFFF59E0B), Icons.home_outlined, 5),
    'done': _StatusInfo('รับกลับแล้ว', Color(0xFF10B981), Icons.check_circle_outline_rounded, 6),
    'cancel': _StatusInfo('ยกเลิก', Color(0xFF475569), Icons.cancel_outlined, 7),
  };

  final _searchCtrl = TextEditingController();
  String _sortBy = 'queue';
  bool _isLoading = true;
  String? _errorMsg;
  List<Map<String, dynamic>> _allData = [];
  final Set<dynamic> _expandedIds = {};
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _loadAnimals();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    if (_channel != null) {
      Supabase.instance.client.removeChannel(_channel!);
    }
    super.dispose();
  }

  void _subscribeRealtime() {
    final supabase = Supabase.instance.client;
    _channel = supabase.channel('vasd-animals-live-flutter')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_queue',
        callback: (_) => _loadAnimals(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_animal',
        callback: (_) => _loadAnimals(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_service',
        callback: (_) => _loadAnimals(),
      )
      ..subscribe();
  }

  Future<void> _loadAnimals() async {
    try {
      final data = await Supabase.instance.client
          .from('vasd_animal')
          .select('id,queue_number,animal_name,species,sex,est_weight,actual_weight,health_note,vasd_owner(owner_name,phone,address,id_card),vasd_queue(status),vasd_service(service_type)')
          .order('id', ascending: false)
          .limit(200);

      final Map<dynamic, Map<String, dynamic>> uniqueQueues = {};
      for (final raw in List<Map<String, dynamic>>.from(data)) {
        final qNum = raw['queue_number'];
        final id = raw['id'];
        if (!uniqueQueues.containsKey(qNum)) {
          uniqueQueues[qNum] = raw;
        } else {
          final existingId = uniqueQueues[qNum]!['id'];
          if (id is Comparable && existingId is Comparable && id.compareTo(existingId) > 0) {
            uniqueQueues[qNum] = raw;
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _allData = uniqueQueues.values.toList();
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

  String _getStatus(Map<String, dynamic> a) {
    final q = a['vasd_queue'];
    if (q is Map && q['status'] != null) return q['status'].toString();
    if (q is List && q.isNotEmpty && q.first is Map && q.first['status'] != null) {
      return q.first['status'].toString();
    }
    return 'waiting';
  }

  List<String> _getServices(Map<String, dynamic> a) {
    final s = a['vasd_service'];
    if (s is List) {
      return s
          .whereType()
          .map((e) => e['service_type']?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return [];
  }

  List<Map<String, dynamic>> get _filteredData {
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = _allData.where((a) {
      if (q.isEmpty) return true;
      final name = (a['animal_name']?.toString() ?? '').toLowerCase();
      final queue = (a['queue_number']?.toString() ?? '').toLowerCase();
      final owner = (a['vasd_owner'] is Map ? a['vasd_owner']['owner_name']?.toString() ?? '' : '').toLowerCase();
      return name.contains(q) || queue.contains(q) || owner.contains(q);
    }).toList();

    list.sort((a, b) {
      if (_sortBy == 'name') {
        return (a['animal_name']?.toString() ?? '').compareTo(b['animal_name']?.toString() ?? '');
      }
      if (_sortBy == 'status') {
        final wA = _statusMap[_getStatus(a)]?.weight ?? 99;
        final wB = _statusMap[_getStatus(b)]?.weight ?? 99;
        if (wA != wB) return wA.compareTo(wB);
      }
      final qA = int.tryParse(a['queue_number']?.toString() ?? '') ?? -1;
      final qB = int.tryParse(b['queue_number']?.toString() ?? '') ?? -1;
      return qB.compareTo(qA);
    });
    return list;
  }

  Future<void> _printAnimalCard(Map<String, dynamic> a) async {
    final now = DateTime.now();
    final next7 = now.add(const Duration(days: 7));
    String fmt(DateTime d) => '${d.day}/${d.month}/${d.year + 543}';

    final owner = (a['vasd_owner'] is Map)
        ? Map<String, dynamic>.from(a['vasd_owner'])
        : (a['vasd_owner'] is List && (a['vasd_owner'] as List).isNotEmpty)
            ? Map<String, dynamic>.from((a['vasd_owner'] as List).first)
            : <String, dynamic>{};

    final rawServices = a['vasd_service'];
    final svcList = <String>[];
    if (rawServices is List) {
      for (final s in rawServices) {
        if (s is Map && s['service_type'] != null) {
          svcList.add(s['service_type'].toString());
        }
      }
    }

    final sp = a['species']?.toString() ?? '';
    final isCat = sp == 'ม' || sp == 'แมว';
    final sex = a['sex']?.toString() ?? '';

    try {
      await StickerPrintHelper.printTemplate(
        templateType: 'queue',
        variables: {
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
          'services': svcList.join(', '),
          'txt_service': '',
          'todayDate': fmt(now),
          'next7days': fmt(next7),
        },
      );
    } catch (e) {
      _showSnack('พิมพ์บัตรไม่สำเร็จ: $e');
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _cancelRow(dynamic id) async {
    final pass = await _askPassword('ยืนยันการยกเลิก', 'กรอกรหัส admin เพื่อยกเลิกสถานะสัตว์ตัวนี้');
    if (pass == null) return;
    if (pass != _adminPassword) {
      _showSnack('❌ รหัสผ่านไม่ถูกต้อง');
      return;
    }
    try {
      await Supabase.instance.client
          .from('vasd_queue')
          .update({'status': 'cancel', 'updated_at': DateTime.now().toIso8601String()})
          .eq('animal_id', id);
      _showSnack('ยกเลิกสถานะเรียบร้อย');
      _loadAnimals();
    } catch (e) {
      _showSnack('❌ ยกเลิกไม่สำเร็จ: $e');
    }
  }

  Future<void> _deleteRow(dynamic id) async {
    final pass = await _askPassword('ยืนยันการลบ', 'กรอกรหัส admin เพื่อลบข้อมูลสัตว์ถาวร');
    if (pass == null || pass.isEmpty) return;
    try {
      await Supabase.instance.client.rpc('admin_delete_animal', params: {
        'p_animal_id': id,
        'p_admin_password': pass,
      });
      _showSnack('ลบข้อมูลเรียบร้อย');
      _loadAnimals();
    } catch (e) {
      _showSnack('❌ ลบไม่สำเร็จ: $e');
    }
  }

  Future<String?> _askPassword(String title, String hint) async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(
            labelText: hint,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('ตกลง')),
        ],
      ),
    );
    ctrl.dispose();
    return res;
  }

  Future<void> _openEditDialog(Map<String, dynamic> a) async {
    final nameCtrl = TextEditingController(text: a['animal_name']?.toString() ?? '');
    final weightVal = a['actual_weight'] ?? a['est_weight'] ?? '';
    final weightCtrl = TextEditingController(text: weightVal.toString());
    String species = a['species']?.toString() ?? 'ม';
    String sex = a['sex']?.toString() ?? 'เมีย';
    String status = _getStatus(a);

    final rawServices = _getServices(a);
    final selectedBase = rawServices.where((s) => _baseServices.contains(s)).toSet();
    final customText = rawServices.where((s) => !_baseServices.contains(s)).join(', ');
    final customCtrl = TextEditingController(text: customText);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('แก้ไข #${a["queue_number"]} ${a["animal_name"]}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(labelText: 'ชื่อสัตว์', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: species,
                        decoration: InputDecoration(labelText: 'ชนิด', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'ม', child: Text('แมว')),
                          DropdownMenuItem(value: 'ส', child: Text('สุนัข')),
                        ],
                        onChanged: (v) => setModalState(() => species = v ?? 'ม'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: sex,
                        decoration: InputDecoration(labelText: 'เพศ', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                        items: const [
                          DropdownMenuItem(value: 'เมีย', child: Text('เมีย')),
                          DropdownMenuItem(value: 'ผู้', child: Text('ผู้')),
                        ],
                        onChanged: (v) {
                          setModalState(() {
                            final newSex = v ?? 'เมีย';
                            if (newSex == 'เมีย' && selectedBase.remove('ทำหมันผู้')) {
                              selectedBase.add('ทำหมันเมีย');
                            } else if (newSex == 'ผู้' && selectedBase.remove('ทำหมันเมีย')) {
                              selectedBase.add('ทำหมันผู้');
                            }
                            sex = newSex;
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: weightCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'น้ำหนัก (กก.)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: _statusMap.containsKey(status) ? status : 'waiting',
                  decoration: InputDecoration(labelText: 'สถานะ', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                  items: _statusMap.entries
                      .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value.label)))
                      .toList(),
                  onChanged: (v) => setModalState(() => status = v ?? 'waiting'),
                ),
                const SizedBox(height: 12),
                const Text('บริการ', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _baseServices.map((srv) {
                    final checked = selectedBase.contains(srv);
                    return FilterChip(
                      label: Text(srv, style: const TextStyle(fontSize: 12)),
                      selected: checked,
                      onSelected: (val) => setModalState(() {
                        if (val) {
                          selectedBase.add(srv);
                        } else {
                          selectedBase.remove(srv);
                        }
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: customCtrl,
                  decoration: InputDecoration(labelText: 'บริการอื่นๆ (คั่นด้วยลูกน้ำ)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)), isDense: true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('บันทึก')),
          ],
        ),
      ),
    );

    if (saved != true) {
      nameCtrl.dispose();
      weightCtrl.dispose();
      customCtrl.dispose();
      return;
    }

    try {
      final w = double.tryParse(weightCtrl.text.trim());
      final id = a['id'];
      final supabase = Supabase.instance.client;

      await supabase.from('vasd_animal').update({
        'animal_name': nameCtrl.text.trim(),
        'species': species,
        'sex': sex,
        'est_weight': w,
        'actual_weight': w,
      }).eq('id', id);

      await supabase.from('vasd_queue').update({
        'status': status,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('animal_id', id);

      final allSvcs = List<String>.from(selectedBase);
      if (customCtrl.text.trim().isNotEmpty) {
        allSvcs.addAll(
          customCtrl.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty),
        );
      }
      await supabase.from('vasd_service').delete().eq('animal_id', id);
      if (allSvcs.isNotEmpty) {
        await supabase.from('vasd_service').insert(
              allSvcs.map((s) => {'animal_id': id, 'service_type': s, 'is_done': false}).toList(),
            );
      }

      _showSnack('✅ บันทึกการแก้ไขเรียบร้อย');
      _loadAnimals();
    } catch (e) {
      _showSnack('❌ บันทึกไม่สำเร็จ: $e');
    } finally {
      nameCtrl.dispose();
      weightCtrl.dispose();
      customCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final cardBg = isDark ? const Color(0xFF131D31) : Colors.white;
    final borderCol = isDark ? Colors.white.withOpacity(0.22) : const Color(0xFF94A3B8);
    final textPrimary = isDark ? Colors.white : Colors.black;
    final textSecondary = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);

    int dogF = 0, dogM = 0, catF = 0, catM = 0;
    for (final a in _allData) {
      final sp = a['species'];
      final sx = a['sex'];
      if (sp == 'ส' && sx == 'เมีย') {
        dogF++;
      } else if (sp == 'ส' && sx == 'ผู้') {
        dogM++;
      } else if (sp == 'ม' && sx == 'เมีย') {
        catF++;
      } else if (sp == 'ม' && sx == 'ผู้') {
        catM++;
      }
    }

    final list = _filteredData;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'รายชื่อสัตว์ (${list.length})',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textPrimary),
        ),
        actions: [
          IconButton(
            onPressed: _loadAnimals,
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
          constraints: const BoxConstraints(maxWidth: 960),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                // Dashboard 4 ช่อง
                Row(
                  children: [
                    _statBox('สุนัข เมีย', dogF, const Color(0xFF2563EB), cardBg, borderCol),
                    const SizedBox(width: 8),
                    _statBox('สุนัข ผู้', dogM, const Color(0xFF0D9488), cardBg, borderCol),
                    const SizedBox(width: 8),
                    _statBox('แมว เมีย', catF, const Color(0xFF7C3AED), cardBg, borderCol),
                    const SizedBox(width: 8),
                    _statBox('แมว ผู้', catM, const Color(0xFFD97706), cardBg, borderCol),
                  ],
                ),
                const SizedBox(height: 10),

                // ค้นหา + เรียงลำดับ
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'ค้นหาชื่อสัตว์, คิว, เจ้าของ',
                          prefixIcon: const Icon(Icons.search_rounded),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          isDense: true,
                          filled: true,
                          fillColor: cardBg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: _sortBy,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'queue', child: Text('คิว')),
                        DropdownMenuItem(value: 'name', child: Text('ชื่อ')),
                        DropdownMenuItem(value: 'status', child: Text('สถานะ')),
                      ],
                      onChanged: (v) => setState(() => _sortBy = v ?? 'queue'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // รายการสัตว์
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _errorMsg != null
                          ? Center(child: Text(_errorMsg!, style: const TextStyle(color: Color(0xFFDC2626))))
                          : list.isEmpty
                              ? Center(
                                  child: Text(
                                    'ไม่พบรายการสัตว์',
                                    style: TextStyle(fontSize: 15, color: textSecondary),
                                  ),
                                )
                              : ListView.builder(
                                  itemCount: list.length,
                                  itemBuilder: (ctx, idx) {
                                    final a = list[idx];
                                    return _buildAnimalCard(a, cardBg, borderCol, textPrimary, textSecondary);
                                  },
                                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statBox(String label, int count, Color color, Color cardBg, Color borderCol) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderCol),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color, height: 1),
            ),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }

  Widget _buildAnimalCard(Map<String, dynamic> a, Color cardBg, Color borderCol, Color textPrimary, Color textSecondary) {
    final id = a['id'];
    final isOpen = _expandedIds.contains(id);
    final statusKey = _getStatus(a);
    final sInfo = _statusMap[statusKey] ?? _statusMap['waiting']!;
    final speciesText = a['species'] == 'ม' ? 'แมว' : 'สุนัข';
    final displayW = a['actual_weight'] ?? a['est_weight'] ?? '-';
    final note = (a['health_note']?.toString() ?? '').trim();
    final ownerName = a['vasd_owner'] is Map ? (a['vasd_owner']['owner_name']?.toString() ?? '-') : '-';
    final ownerPhone = a['vasd_owner'] is Map ? (a['vasd_owner']['phone']?.toString() ?? '') : '';
    final services = _getServices(a);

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
          Container(height: 4, color: sInfo.color),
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
                    backgroundColor: sInfo.color.withOpacity(0.15),
                    child: Text(
                      '#${a["queue_number"]}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: sInfo.color),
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
                            if (note.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFDC2626)),
                            ],
                          ],
                        ),
                        Text(
                          '$speciesText · ${a["sex"]} · $displayW กก.',
                          style: TextStyle(fontSize: 12, color: textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: sInfo.color.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: sInfo.color.withOpacity(0.4)),
                    ),
                    child: Text(
                      sInfo.label,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: sInfo.color),
                    ),
                  ),
                  Icon(isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: textSecondary),
                ],
              ),
            ),
          ),
          if (isOpen) ...[
            Divider(height: 1, color: borderCol),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('เจ้าของ: $ownerName ${ownerPhone.isNotEmpty ? "($ownerPhone)" : ""}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textPrimary)),
                  const SizedBox(height: 8),
                  if (services.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: services
                          .map((s) => Chip(
                                label: Text(s, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                              ))
                          .toList(),
                    )
                  else
                    Text('บริการ: ไม่ได้ระบุ', style: TextStyle(fontSize: 12, color: textSecondary)),
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFDC2626).withOpacity(0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_rounded, color: Color(0xFFDC2626), size: 18),
                          const SizedBox(width: 8),
                          Expanded(child: Text(note, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFDC2626)))),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => _openEditDialog(a),
                        icon: const Icon(Icons.edit_rounded, size: 16),
                        label: const Text('แก้ไข'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => BloodScreen(animalId: id, isDark: widget.isDark),
                            ),
                          );
                        },
                        icon: const Icon(Icons.bloodtype_rounded, size: 16, color: Color(0xFF2563EB)),
                        label: const Text('ผลเลือด', style: TextStyle(color: Color(0xFF2563EB))),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _printAnimalCard(a),
                        icon: const Icon(Icons.print_rounded, size: 16, color: Color(0xFF0D9488)),
                        label: const Text('พิมพ์บัตร', style: TextStyle(color: Color(0xFF0D9488))),
                      ),
                      Visibility(
                        visible: false,
                        child: const SizedBox.shrink(),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _cancelRow(id),
                        icon: const Icon(Icons.block_rounded, size: 16, color: Color(0xFFD97706)),
                        label: const Text('ยกเลิก', style: TextStyle(color: Color(0xFFD97706))),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _deleteRow(id),
                        icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFDC2626)),
                        label: const Text('ลบ', style: TextStyle(color: Color(0xFFDC2626))),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusInfo {
  final String label;
  final Color color;
  final IconData icon;
  final int weight;
  const _StatusInfo(this.label, this.color, this.icon, this.weight);
}