import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sticker_print_helper.dart';

class RegistrationScreen extends StatefulWidget {
  final bool isDark;
  const RegistrationScreen({super.key, required this.isDark});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _searchCtrl = TextEditingController();
  final _ownerNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _idCardCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  final List<_AnimalDraft> _animals = [];
  List<Map<String, dynamic>> _searchResults = [];
  Map<String, dynamic>? _selectedOwner;
  String? _todayEventId;
  Timer? _searchDebounce;

  RealtimeChannel? _consentChannel;
  bool _isWaitingConsent = false;
  bool _isSaving = false;
  bool _suppressOwnerClear = false;

  @override
  void initState() {
    super.initState();
    _addAnimal();
    _initEventAndChannel();

    for (final c in [_ownerNameCtrl, _phoneCtrl, _idCardCtrl, _addressCtrl]) {
      c.addListener(_onOwnerFieldEdited);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _ownerNameCtrl.dispose();
    _phoneCtrl.dispose();
    _idCardCtrl.dispose();
    _addressCtrl.dispose();
    for (final a in _animals) {
      a.dispose();
    }
    if (_consentChannel != null) {
      Supabase.instance.client.removeChannel(_consentChannel!);
    }
    super.dispose();
  }

  Future<void> _initEventAndChannel() async {
    final supabase = Supabase.instance.client;
    try {
      final res = await supabase.rpc('get_today_event');
      if (mounted && res != null) {
        setState(() => _todayEventId = res.toString());
      }
    } catch (e) {
      debugPrint('[Registration] get_today_event error: $e');
    }

    _consentChannel = supabase.channel('vasd-consent-room')
      ..onBroadcast(
        event: 'consent-granted',
        callback: (_) {
          if (_isWaitingConsent && !_isSaving && mounted) {
            _executeSave();
          }
        },
      )
      ..subscribe();
  }

  void _onOwnerFieldEdited() {
    if (_suppressOwnerClear || _selectedOwner == null) return;
    final differs =
        _ownerNameCtrl.text != (_selectedOwner!['owner_name']?.toString() ?? '') ||
        _phoneCtrl.text != (_selectedOwner!['phone']?.toString() ?? '') ||
        _idCardCtrl.text != (_selectedOwner!['id_card']?.toString() ?? '') ||
        _addressCtrl.text != (_selectedOwner!['address']?.toString() ?? '');
    if (differs) {
      setState(() => _selectedOwner = null);
    }
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    final q = val.trim();
    if (q.length < 2) {
      setState(() => _searchResults = []);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 300), () => _searchOwners(q));
  }

  Future<void> _searchOwners(String query) async {
    final safe = query.replaceAll(RegExp(r'[,()]'), '');
    if (safe.length < 2) return;
    try {
      final data = await Supabase.instance.client
          .from('vasd_owner')
          .select('id, event_id, owner_name, phone, id_card, address, created_at, vasd_animal(id, animal_name, species, queue_number)')
          .or('owner_name.ilike.%$safe%,phone.ilike.%$safe%,id_card.ilike.%$safe%')
          .order('created_at', ascending: false)
          .limit(15);

      if (!mounted) return;
      setState(() {
        _searchResults = List<Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      debugPrint('[Search] error: $e');
    }
  }

  void _selectOwner(Map<String, dynamic> owner) {
    _suppressOwnerClear = true;
    _ownerNameCtrl.text = owner['owner_name']?.toString() ?? '';
    _phoneCtrl.text = owner['phone']?.toString() ?? '';
    _idCardCtrl.text = owner['id_card']?.toString() ?? '';
    _addressCtrl.text = owner['address']?.toString() ?? '';
    _suppressOwnerClear = false;

    setState(() {
      _selectedOwner = owner;
      _searchCtrl.clear();
      _searchResults = [];
    });
  }

  void _clearSelectedOwner() {
    _suppressOwnerClear = true;
    _ownerNameCtrl.clear();
    _phoneCtrl.clear();
    _idCardCtrl.clear();
    _addressCtrl.clear();
    _suppressOwnerClear = false;
    setState(() => _selectedOwner = null);
  }

  void _addAnimal() {
    setState(() => _animals.add(_AnimalDraft()));
  }

  void _removeAnimal(int index) {
    setState(() {
      _animals[index].dispose();
      _animals.removeAt(index);
    });
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  void _requestConsent() {
    final ownerName = _ownerNameCtrl.text.trim();
    if (ownerName.isEmpty) {
      _showSnack('กรุณาระบุชื่อเจ้าของ');
      return;
    }
    if (_animals.isEmpty) {
      _showSnack('กรุณาเพิ่มสัตว์อย่างน้อย 1 รายการ');
      return;
    }
    for (final a in _animals) {
      if (a.nameCtrl.text.trim().isEmpty) {
        _showSnack('กรุณาระบุชื่อสัตว์ทุกรายการ');
        return;
      }
    }

    setState(() => _isWaitingConsent = true);

    _consentChannel?.sendBroadcastMessage(
      event: 'request-consent',
      payload: {
        'owner': {
          'name': ownerName,
          'phone': _phoneCtrl.text.trim(),
          'idCard': _idCardCtrl.text.trim(),
          'address': _addressCtrl.text.trim(),
        },
        'animals': _animals.map((a) {
          final svcs = List<String>.from(a.selectedServices);
          final custom = a.customServiceCtrl.text.trim();
          if (custom.isNotEmpty) svcs.add(custom);
          return {
            'name': a.nameCtrl.text.trim(),
            'species': a.species == 'ม' ? 'แมว' : 'สุนัข',
            'sex': a.sex,
            'services': svcs,
          };
        }).toList(),
      },
    );
  }

  Future<void> _printAnimalCard(dynamic a, String queueNumber) async {
    final now = DateTime.now();
    final next7 = now.add(const Duration(days: 7));
    String fmt(DateTime d) => '${d.day}/${d.month}/${d.year + 543}';

    final svcs = List<String>.from(a.selectedServices);
    final custom = a.customServiceCtrl.text.trim();

    try {
      await StickerPrintHelper.printTemplate(
        templateType: 'queue',
        variables: {
          'queue_number': queueNumber,
          'animal_name': a.nameCtrl.text.trim(),
          'species': a.species == 'ม' ? 'แมว' : 'สุนัข',
          'species_icon': a.species == 'ม' ? '🐱' : '🐶',
          'sex': a.sex,
          'sex_icon': a.sex == 'ผู้' ? '♂' : '♀',
          'owner_name': _ownerNameCtrl.text.trim(),
          'owner_id': _idCardCtrl.text.trim(),
          'address': _addressCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'services': svcs.join(', '),
          'txt_service': custom,
          'todayDate': fmt(now),
          'next7days': fmt(next7),
        },
      );
    } catch (e) {
      if (mounted) _showSnack('พิมพ์บัตรไม่สำเร็จ: $e');
    }
  }

  Future<void> _executeSave() async {
    setState(() {
      _isWaitingConsent = false;
      _isSaving = true;
    });

    final supabase = Supabase.instance.client;
    try {
      final eventId = await supabase.rpc('get_today_event');
      final eventIdStr = eventId.toString();

      dynamic ownerIdToUse;
      bool reused = false;

      if (_selectedOwner != null &&
          _selectedOwner!['id'] != null &&
          _selectedOwner!['event_id']?.toString() == eventIdStr) {
        ownerIdToUse = _selectedOwner!['id'];
        reused = true;
      } else {
        final ownerData = await supabase
            .from('vasd_owner')
            .insert({
              'event_id': eventId,
              'owner_name': _ownerNameCtrl.text.trim(),
              'phone': _phoneCtrl.text.trim().isEmpty ? null : _phoneCtrl.text.trim(),
              'id_card': _idCardCtrl.text.trim().isEmpty ? null : _idCardCtrl.text.trim(),
              'address': _addressCtrl.text.trim().isEmpty ? null : _addressCtrl.text.trim(),
            })
            .select()
            .single();
        ownerIdToUse = ownerData['id'];
      }

      final countRes = await supabase
          .from('vasd_animal')
          .select('id')
          .eq('event_id', eventId)
          .count(CountOption.exact);
      int nextQueue = countRes.count + 1;

      final savedList = <String>[];
      for (final a in _animals) {
        await _printAnimalCard(a, '#$nextQueue');
        final estW = double.tryParse(a.weightCtrl.text.trim());
        final animData = await supabase
            .from('vasd_animal')
            .insert({
              'event_id': eventId,
              'owner_id': ownerIdToUse,
              'queue_number': nextQueue,
              'species': a.species,
              'animal_name': a.nameCtrl.text.trim(),
              'sex': a.sex,
              'est_weight': estW,
            })
            .select()
            .single();

        savedList.add('#$nextQueue ${a.nameCtrl.text.trim()}');
        nextQueue++;

        final svcs = List<String>.from(a.selectedServices);
        final custom = a.customServiceCtrl.text.trim();
        if (custom.isNotEmpty) svcs.add(custom);

        if (svcs.isNotEmpty) {
          final svcRows = svcs.map((s) => {
                'animal_id': animData['id'],
                'service_type': s,
                'is_done': false,
              }).toList();
          await supabase.from('vasd_service').insert(svcRows);
        }

        await supabase.from('vasd_queue').insert({
          'animal_id': animData['id'],
          'status': 'waiting',
        });
      }

      if (!mounted) return;
      setState(() => _isSaving = false);

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('✅ บันทึกข้อมูลสำเร็จ!'),
          content: Text(
            'เจ้าของ: ${_ownerNameCtrl.text.trim()} ${reused ? "(ประวัติเดิม)" : "(ลงทะเบียนใหม่)"}\n'
            'จำนวน ${_animals.length} รายการ:\n${savedList.join("\n")}',
          ),
          actions: [
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                _resetForm();
              },
              child: const Text('เริ่มคิวใหม่'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showSnack('❌ บันทึกไม่สำเร็จ: $e');
    }
  }

  void _resetForm() {
    _clearSelectedOwner();
    for (final a in _animals) {
      a.dispose();
    }
    setState(() {
      _animals.clear();
      _animals.add(_AnimalDraft());
    });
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
          'ลงทะเบียนสัตว์',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textPrimary),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.5),
          child: Container(height: 1.5, color: borderCol),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              // 1. ค้นหาเจ้าของเดิม
              _sectionCard(
                cardBg: cardBg,
                borderCol: borderCol,
                icon: Icons.search_rounded,
                iconColor: const Color(0xFF6D28D9),
                title: 'ค้นหาเจ้าของเดิม',
                textPrimary: textPrimary,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _searchCtrl,
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        hintText: 'ชื่อ / เบอร์โทร / เลขบัตร',
                        prefixIcon: const Icon(Icons.search_rounded),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        isDense: true,
                      ),
                    ),
                    if (_searchResults.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        constraints: const BoxConstraints(maxHeight: 240),
                        decoration: BoxDecoration(
                          border: Border.all(color: borderCol),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: _searchResults.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: borderCol),
                          itemBuilder: (ctx, i) {
                            final o = _searchResults[i];
                            final isToday = o['event_id']?.toString() == _todayEventId;
                            return ListTile(
                              dense: true,
                              title: Text(
                                o['owner_name']?.toString() ?? '-',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                              ),
                              subtitle: Text(
                                'โทร: ${o["phone"] ?? "-"} | บัตร: ${o["id_card"] ?? "-"} ${isToday ? "⭐ วันนี้" : ""}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              onTap: () => _selectOwner(o),
                            );
                          },
                        ),
                      ),
                    if (_selectedOwner != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: _selectedOwner!['event_id']?.toString() == _todayEventId
                              ? const Color(0xFF059669).withOpacity(0.15)
                              : const Color(0xFFD97706).withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _selectedOwner!['event_id']?.toString() == _todayEventId
                                ? const Color(0xFF059669)
                                : const Color(0xFFD97706),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _selectedOwner!['event_id']?.toString() == _todayEventId
                                    ? 'ใช้เจ้าของเดิม (วันนี้): ${_selectedOwner!["owner_name"]}'
                                    : 'ดึงประวัติเดิม: ${_selectedOwner!["owner_name"]}',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                            ),
                            TextButton(
                              onPressed: _clearSelectedOwner,
                              child: const Text('ล้างค่า'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. ข้อมูลเจ้าของสัตว์
              _sectionCard(
                cardBg: cardBg,
                borderCol: borderCol,
                icon: Icons.person_rounded,
                iconColor: const Color(0xFF0D9488),
                title: 'ข้อมูลเจ้าของสัตว์',
                textPrimary: textPrimary,
                child: Column(
                  children: [
                    TextField(
                      controller: _ownerNameCtrl,
                      decoration: InputDecoration(
                        labelText: 'ชื่อเจ้าของ *',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: 'เบอร์โทร',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _idCardCtrl,
                            maxLength: 13,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'เลขบัตร 13 หลัก',
                              counterText: '',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _addressCtrl,
                      decoration: InputDecoration(
                        labelText: 'ที่อยู่',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. รายการสัตว์
              _sectionCard(
                cardBg: cardBg,
                borderCol: borderCol,
                icon: Icons.pets_rounded,
                iconColor: const Color(0xFF1D4ED8),
                title: 'รายการสัตว์ (${_animals.length})',
                textPrimary: textPrimary,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (int i = 0; i < _animals.length; i++) _buildAnimalCard(i, borderCol, textPrimary, textSecondary),
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: _addAnimal,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('เพิ่มรายการสัตว์', style: TextStyle(fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. ปุ่มส่งคำขอ Consent / บันทึก
              FilledButton.icon(
                onPressed: (_isWaitingConsent || _isSaving) ? null : _requestConsent,
                icon: Icon(
                  _isSaving
                      ? Icons.save_rounded
                      : _isWaitingConsent
                          ? Icons.hourglass_top_rounded
                          : Icons.send_to_mobile_rounded,
                ),
                label: Text(
                  _isSaving
                      ? 'กำลังบันทึก...'
                      : _isWaitingConsent
                          ? 'รอการยืนยันจาก iPad...'
                          : 'ส่งคำขอ Consent ไปยัง iPad',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _isWaitingConsent
                      ? const Color(0xFFD97706)
                      : _isSaving
                          ? const Color(0xFF2563EB)
                          : const Color(0xFF0D9488),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              if (_isWaitingConsent) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _executeSave,
                  child: const Text('บันทึกทันที (ข้ามการรอ iPad)'),
                ),
                TextButton(
                  onPressed: () => setState(() => _isWaitingConsent = false),
                  child: const Text('ยกเลิกการรอ', style: TextStyle(color: Color(0xFFDC2626))),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({
    required Color cardBg,
    required Color borderCol,
    required IconData icon,
    required Color iconColor,
    required String title,
    required Color textPrimary,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: iconColor, borderRadius: BorderRadius.circular(8)),
                  child: Icon(icon, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 10),
                Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: textPrimary)),
              ],
            ),
          ),
          Divider(height: 1, color: borderCol),
          Padding(padding: const EdgeInsets.all(14), child: child),
        ],
      ),
    );
  }

  Widget _buildAnimalCard(int index, Color borderCol, Color textPrimary, Color textSecondary) {
    final a = _animals[index];
    final neuterLabel = a.sex == 'ผู้' ? 'ทำหมันผู้' : 'ทำหมันเมีย';
    final serviceOptions = [neuterLabel, 'ฉีดวัคซีน', 'ฉีดเห็บ', 'ตรวจเลือด', 'ฝังไมโครชิฟ'];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: const Color(0xFF0D9488),
                child: Text('${index + 1}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('สัตว์รายการที่ ${index + 1}', style: TextStyle(fontWeight: FontWeight.w800, color: textPrimary)),
              ),
              TextButton.icon(
                onPressed: () => _printAnimalCard(_animals[index], 'ตัวอย่าง'),
                icon: const Icon(Icons.print_rounded, size: 18, color: Color(0xFF0D9488)),
                label: const Text('พิมพ์บัตร', style: TextStyle(color: Color(0xFF0D9488), fontWeight: FontWeight.w700)),
              ),
              if (_animals.length > 1)
                TextButton.icon(
                  onPressed: () => _removeAnimal(index),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                  label: const Text('ลบ', style: TextStyle(color: Color(0xFFDC2626))),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: a.nameCtrl,
            decoration: InputDecoration(
              labelText: 'ชื่อสัตว์ *',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              isDense: true,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: a.species,
                  decoration: InputDecoration(
                    labelText: 'ชนิด',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'ม', child: Text('แมว')),
                    DropdownMenuItem(value: 'ส', child: Text('สุนัข')),
                  ],
                  onChanged: (v) => setState(() => a.species = v ?? 'ม'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: a.sex,
                  decoration: InputDecoration(
                    labelText: 'เพศ',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'เมีย', child: Text('เมีย')),
                    DropdownMenuItem(value: 'ผู้', child: Text('ผู้')),
                  ],
                  onChanged: (v) {
                    setState(() {
                      final oldNeuter = a.sex == 'ผู้' ? 'ทำหมันผู้' : 'ทำหมันเมีย';
                      final newSex = v ?? 'เมีย';
                      final newNeuter = newSex == 'ผู้' ? 'ทำหมันผู้' : 'ทำหมันเมีย';
                      if (a.selectedServices.remove(oldNeuter)) {
                        a.selectedServices.add(newNeuter);
                      }
                      a.sex = newSex;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 86,
                child: TextField(
                  controller: a.weightCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'นน.(กก.)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('บริการที่ต้องการ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textSecondary)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: serviceOptions.map((srv) {
              final checked = a.selectedServices.contains(srv);
              return FilterChip(
                label: Text(srv, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                selected: checked,
                onSelected: (val) {
                  setState(() {
                    if (val) {
                      a.selectedServices.add(srv);
                    } else {
                      a.selectedServices.remove(srv);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: a.customServiceCtrl,
            decoration: InputDecoration(
              labelText: 'บริการอื่นๆ (ถ้ามี)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimalDraft {
  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController weightCtrl = TextEditingController(text: '3');
  final TextEditingController customServiceCtrl = TextEditingController();
  String species = 'ม';
  String sex = 'เมีย';
  final Set<String> selectedServices = {'ทำหมันเมีย'};

  void dispose() {
    nameCtrl.dispose();
    weightCtrl.dispose();
    customServiceCtrl.dispose();
  }
}