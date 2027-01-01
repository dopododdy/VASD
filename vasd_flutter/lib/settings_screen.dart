import 'package:flutter/material.dart';
import 'broadcast_helper.dart';

class SettingsScreen extends StatelessWidget {
  final bool isDark;
  const SettingsScreen({super.key, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final bgCol = isDark ? const Color(0xFF0B1120) : const Color(0xFFF1F5F9);
    final cardBg = isDark ? const Color(0xFF131D31) : Colors.white;
    final borderCol = isDark ? Colors.white.withOpacity(0.16) : const Color(0xFFCBD5E1);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    return Scaffold(
      backgroundColor: bgCol,
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        title: Text('ตั้งค่า', style: TextStyle(fontWeight: FontWeight.w800, color: textPrimary)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.2),
          child: Container(height: 1.2, color: borderCol),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderCol),
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.campaign_rounded, color: Color(0xFFDC2626), size: 24),
              ),
              title: Text(
                'Broadcast ข้อความ',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: textPrimary),
              ),
              subtitle: Text(
                'ส่งข้อความ Popup พร้อมเสียงแจ้งเตือนไปทุกเครื่อง',
                style: TextStyle(fontSize: 13, color: textSecondary),
              ),
              trailing: Icon(Icons.chevron_right_rounded, color: textSecondary),
              onTap: () => BroadcastHelper.openSendDialog(context),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderCol),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.print_rounded, color: Color(0xFF0D9488), size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'การตั้งค่าสติกเกอร์ (80x50 mm) ย้ายไปจัดการบนหน้าเว็บแล้ว\nแอปจะดึงรูปแบบล่าสุดจากฐานข้อมูลมาพิมพ์ให้อัตโนมัติ',
                    style: TextStyle(fontSize: 14, color: textSecondary, height: 1.55),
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