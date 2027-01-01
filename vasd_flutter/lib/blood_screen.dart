import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sticker_print_helper.dart';

class BloodScreen extends StatefulWidget {
  final dynamic animalId;
  final bool isDark;

  const BloodScreen({
    super.key,
    required this.animalId,
    required this.isDark,
  });

  @override
  State<BloodScreen> createState() => _BloodScreenState();
}

class _BloodScreenState extends State<BloodScreen> {
  final _cbcCtrl = TextEditingController();
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMsg;
  Map<String, dynamic>? _animalData;
  dynamic _existingBloodId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _cbcCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final supabase = Supabase.instance.client;
      final a = await supabase
          .from('vasd_animal')
          .select('queue_number, animal_name, species, sex, vasd_owner(owner_name, phone, address, id_card)')
          .eq('id', widget.animalId)
          .single();

      final b = await supabase
          .from('vasd_blood_test')
          .select('id, cbc_text')
          .eq('animal_id', widget.animalId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        _animalData = Map<String, dynamic>.from(a);
        if (b != null) {
          _existingBloodId = b['id'];
          _cbcCtrl.text = b['cbc_text']?.toString() ?? '';
        }
        _isLoading = false;
        _errorMsg = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMsg = 'ไม่สามารถโหลดข้อมูลได้: $e';
      });
    }
  }

  Future<void> _printCbcSticker() async {
    final a = _animalData;
    if (a == null) {
      _snack('ไม่พบข้อมูลสัตว์สำหรับพิมพ์สติกเกอร์');
      return;
    }
    final sp = a['species']?.toString() ?? '';
    final isCat = sp == 'ม' || sp == 'แมว';
    final sex = a['sex']?.toString() ?? '';

    final vars = <String, String>{
      'queue_number': '#${a['queue_number'] ?? ''}',
      'animal_name': a['animal_name']?.toString() ?? '',
      'species': isCat ? 'แมว' : 'สุนัข',
      'species_icon': isCat ? '🐱' : '🐶',
      'sex': sex,
      'cbc_text': _cbcCtrl.text.trim(),
    };

    try {
      await StickerPrintHelper.printTemplate(
        templateType: 'cbc',
        variables: vars,
      );
    } catch (e) {
      _snack('พิมพ์สติกเกอร์ CBC ไม่สำเร็จ: $e');
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _saveBlood() async {
    final text = _cbcCtrl.text.trim();
    setState(() => _isSaving = true);
    try {
      final supabase = Supabase.instance.client;
      if (_existingBloodId != null) {
        await supabase
            .from('vasd_blood_test')
            .update({'cbc_text': text})
            .eq('id', _existingBloodId);
      } else {
        final data = await supabase
            .from('vasd_blood_test')
            .insert({'animal_id': widget.animalId, 'cbc_text': text})
            .select('id')
            .single();
        _existingBloodId = data['id'];
      }
      _snack('บันทึกผลเลือดเรียบร้อยแล้ว');
    } catch (e) {
      _snack('บันทึกไม่สำเร็จ: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final cardBg = isDark ? const Color(0xFF131D31) : Colors.white;
    final borderCol = isDark ? Colors.white.withOpacity(0.22) : const Color(0xFF94A3B8);
    final textPrimary = isDark ? Colors.white : Colors.black;
    final textSecondary = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);

    final qNum = _animalData?['queue_number']?.toString() ?? '...';
    final name = _animalData?['animal_name']?.toString() ?? 'กำลังโหลด...';
    final spTxt = _animalData?['species'] == 'ส' ? 'สุนัข' : 'แมว';
    final sex = _animalData?['sex']?.toString() ?? '-';
    final owner = (_animalData?['vasd_owner'] is Map)
        ? (_animalData!['vasd_owner']['owner_name']?.toString() ?? 'ไม่ระบุ')
        : 'ไม่ระบุ';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'บันทึกผลเลือด (CBC)',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textPrimary),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.5),
          child: Container(height: 1.5, color: borderCol),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _errorMsg != null
                  ? Center(child: Text(_errorMsg!, style: const TextStyle(color: Color(0xFFDC2626))))
                  : ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: borderCol, width: 1.4),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2563EB).withOpacity(0.10),
                                  border: Border(bottom: BorderSide(color: borderCol)),
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 22,
                                      backgroundColor: const Color(0xFF2563EB),
                                      child: Text(
                                        '#$qNum',
                                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: textPrimary)),
                                          Text('$spTxt · $sex | เจ้าของ: $owner', style: TextStyle(fontSize: 13, color: textSecondary)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'วางผลตรวจ CBC (ข้อความ)',
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: textSecondary),
                                    ),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: _cbcCtrl,
                                      maxLines: 10,
                                      minLines: 7,
                                      style: const TextStyle(fontSize: 15, height: 1.5),
                                      decoration: InputDecoration(
                                        hintText: 'ตัวอย่าง:\nRBC: 5.5\nWBC: 12.0\nHCT: 35%\nPLT: 350,000',
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    FilledButton.icon(
                                      onPressed: _isSaving ? null : _saveBlood,
                                      icon: const Icon(Icons.save_rounded),
                                      label: Text(
                                        _isSaving ? 'กำลังบันทึก...' : 'บันทึกผลเลือด',
                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                                      ),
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
                          ),
                        ),
                      ],
                    ),
        ),
      ),
    );
  }
}