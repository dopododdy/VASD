import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingDatabaseScreen extends StatefulWidget {
  final bool isDark;
  const SettingDatabaseScreen({super.key, required this.isDark});

  @override
  State<SettingDatabaseScreen> createState() => _SettingDatabaseScreenState();
}

class _SettingDatabaseScreenState extends State<SettingDatabaseScreen> {
  bool _isResetting = false;

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _clearDB() async {
    final passCtrl = TextEditingController();
    final passOk = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันรหัสผ่านผู้ดูแลระบบ', style: TextStyle(fontWeight: FontWeight.w800)),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: 'รหัสผ่าน',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            isDense: true,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, passCtrl.text.trim() == '2500'),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            child: const Text('ตกลง'),
          ),
        ],
      ),
    );
    passCtrl.dispose();

    if (passOk != true) {
      if (passOk == false) _snack('รหัสผ่านไม่ถูกต้อง');
      return;
    }

    if (!mounted) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการรีเซ็ตฐานข้อมูล?', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFEF4444))),
        content: const Text('ข้อมูลสัตว์, คิว และแบบประเมินทั้งหมดจะถูกลบถาวรและไม่สามารถกู้คืนได้'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            child: const Text('ยืนยันล้างข้อมูล'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _isResetting = true);
    try {
      final supabase = Supabase.instance.client;
      await supabase
          .from('vasd_animal')
          .delete()
          .neq('id', '00000000-0000-0000-0000-000000000000');

      await supabase
          .from('vasd_feedback')
          .delete()
          .neq('id', '00000000-0000-0000-0000-000000000000');

      if (!mounted) return;
      _snack('รีเซ็ตฐานข้อมูลเรียบร้อยแล้ว');
      Navigator.popUntil(context, (route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      _snack('เกิดข้อผิดพลาด: $e');
    } finally {
      if (mounted) setState(() => _isResetting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final cardBg = isDark ? const Color(0xFF131D31) : Colors.white;
    final borderCol = isDark ? Colors.white.withOpacity(0.18) : const Color(0xFFCBD5E1);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        title: Text('Database Management', style: TextStyle(fontWeight: FontWeight.w800, color: textPrimary)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.2),
          child: Container(height: 1.2, color: borderCol),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withOpacity(isDark ? 0.08 : 0.05),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFEF4444).withOpacity(0.35), width: 1.4),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.warning_amber_rounded, size: 52, color: Color(0xFFEF4444)),
                    const SizedBox(height: 12),
                    const Text(
                      'Danger Zone',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFFEF4444)),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'การดำเนินการนี้จะล้างข้อมูลสัตว์ คิว ประวัติการรักษา และข้อมูลแบบประเมินทั้งหมดในระบบถาวร เพื่อเตรียมความพร้อมสำหรับการเริ่มโครงการใหม่',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, height: 1.6, color: textSecondary),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _isResetting ? null : _clearDB,
                        icon: const Icon(Icons.delete_forever_rounded),
                        label: Text(
                          _isResetting ? 'กำลังล้างข้อมูล...' : 'รีเซ็ตฐานข้อมูลใหม่',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFEF4444),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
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