import 'dart:js' as js;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BroadcastHelper {
  static const String _passcode = '2500';
  static RealtimeChannel? _channel;
  static bool _listening = false;

  /// ปลดล็อก AudioContext ครั้งแรกที่ผู้ใช้แตะหน้าจอ (แก้ปัญหา iOS Safari / Chrome บล็อกเสียง)
  static void unlockAudioOnFirstGesture() {
    try {
      js.context.callMethod('eval', [
        '''
        (function() {
          if (window._vasdAudioUnlocked) return;
          window._vasdAudioCtx = window._vasdAudioCtx || new (window.AudioContext || window.webkitAudioContext)();
          function unlock() {
            if (window._vasdAudioCtx && window._vasdAudioCtx.state === 'suspended') {
              window._vasdAudioCtx.resume();
            }
            var buf = window._vasdAudioCtx.createBuffer(1, 1, 22050);
            var src = window._vasdAudioCtx.createBufferSource();
            src.buffer = buf;
            src.connect(window._vasdAudioCtx.destination);
            src.start(0);
            window._vasdAudioUnlocked = true;
            ['touchstart', 'pointerdown', 'click'].forEach(function(ev) {
              window.removeEventListener(ev, unlock, true);
            });
          }
          ['touchstart', 'pointerdown', 'click'].forEach(function(ev) {
            window.addEventListener(ev, unlock, true);
          });
        })();
        '''
      ]);
    } catch (_) {}
  }

  /// เล่นเสียงฉุกเฉินแบบ Hi-Lo Siren (square/sawtooth) ความยาวประมาณ 3.6 วินาที + สั่นจังหวะฉุกเฉิน
  static void playAlertSound() {
    try {
      js.context.callMethod('eval', [
        '''
        (function() {
          try {
            if (navigator.vibrate) navigator.vibrate([400, 150, 400, 150, 400, 150, 600]);
            var ctx = window._vasdAudioCtx || new (window.AudioContext || window.webkitAudioContext)();
            window._vasdAudioCtx = ctx;
            if (ctx.state === 'suspended') ctx.resume();

            // หยุดเสียงเก่าที่ยังค้างอยู่ (ถ้ามี)
            if (window._vasdStopAlarm) window._vasdStopAlarm();

            var now = ctx.currentTime;
            var activeOscs = [];
            var cycles = 6; // 6 คู่ = ~3.6 วินาที
            var stepDur = 0.30;

            for (var i = 0; i < cycles; i++) {
              var t1 = now + (i * stepDur * 2);
              var t2 = t1 + stepDur;

              // โน้ตสูง (Urgent High)
              var osc1 = ctx.createOscillator();
              var gain1 = ctx.createGain();
              osc1.type = 'sawtooth';
              osc1.frequency.setValueAtTime(980, t1);
              gain1.gain.setValueAtTime(0.01, t1);
              gain1.gain.linearRampToValueAtTime(0.45, t1 + 0.02);
              gain1.gain.setValueAtTime(0.45, t1 + stepDur - 0.02);
              gain1.gain.linearRampToValueAtTime(0.01, t1 + stepDur);
              osc1.connect(gain1);
              gain1.connect(ctx.destination);
              osc1.start(t1);
              osc1.stop(t1 + stepDur);
              activeOscs.push(osc1);

              // โน้ตต่ำ (Urgent Low)
              var osc2 = ctx.createOscillator();
              var gain2 = ctx.createGain();
              osc2.type = 'sawtooth';
              osc2.frequency.setValueAtTime(720, t2);
              gain2.gain.setValueAtTime(0.01, t2);
              gain2.gain.linearRampToValueAtTime(0.45, t2 + 0.02);
              gain2.gain.setValueAtTime(0.45, t2 + stepDur - 0.02);
              gain2.gain.linearRampToValueAtTime(0.01, t2 + stepDur);
              osc2.connect(gain2);
              gain2.connect(ctx.destination);
              osc2.start(t2);
              osc2.stop(t2 + stepDur);
              activeOscs.push(osc2);
            }

            window._vasdStopAlarm = function() {
              activeOscs.forEach(function(o) { try { o.stop(); } catch (e) {} });
              activeOscs = [];
            };
          } catch (e) {}
        })();
        '''
      ]);
    } catch (_) {}
  }

  /// หยุดเสียงฉุกเฉินทันที (เรียกตอนผู้ใช้กดปุ่ม "รับทราบ")
  static void stopAlertSound() {
    try {
      js.context.callMethod('eval', [
        'if (window._vasdStopAlarm) window._vasdStopAlarm();'
      ]);
    } catch (_) {}
  }

  /// เริ่มดักฟังข้อความ Broadcast (เรียกครั้งเดียวตอนเปิดแอป / หน้าหลัก)
  static void startListening(BuildContext context) {
    unlockAudioOnFirstGesture();
    if (_listening) return;
    _listening = true;

    final supabase = Supabase.instance.client;
    _channel = supabase
        .channel('public:vasd_broadcast')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'vasd_broadcast',
          callback: (payload) {
            final record = payload.newRecord;
            final msg = record['message']?.toString() ?? '';
            final sender = record['sender']?.toString() ?? 'ประกาศจากระบบ';
            if (msg.isEmpty) return;

            playAlertSound();
            if (!context.mounted) return;
            _showBroadcastPopup(context, sender, msg);
          },
        )
        .subscribe();
  }

  static void _showBroadcastPopup(BuildContext context, String sender, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.campaign_rounded, color: Color(0xFFDC2626), size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                sender,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 16, height: 1.45),
        ),
        actions: [
          FilledButton.icon(
            onPressed: () { stopAlertSound(); Navigator.of(ctx).pop(); },
            icon: const Icon(Icons.check_rounded),
            label: const Text('รับทราบ'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0D9488),
            ),
          ),
        ],
      ),
    );
  }

  /// เปิดหน้าต่างส่ง Broadcast ข้อความ (ต้องกรอกรหัสผ่าน 2500 ก่อนส่ง)
  static Future<void> openSendDialog(BuildContext context) async {
    final msgCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String? errorText;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.campaign_rounded, color: Color(0xFF0D9488)),
              SizedBox(width: 8),
              Text('Broadcast ข้อความ', style: TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: msgCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: 'ข้อความที่ต้องการประกาศไปทุกเครื่อง',
                    hintText: 'เช่น พักเที่ยงแล้วครับ / เตรียมสัตว์คิวถัดไปเข้าห้องผ่าตัด',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'รหัสผ่านก่อนส่ง',
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    errorText: errorText,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () { stopAlertSound(); Navigator.of(ctx).pop(); },
              child: const Text('ยกเลิก'),
            ),
            FilledButton.icon(
              onPressed: () async {
                final msg = msgCtrl.text.trim();
                final pass = passCtrl.text.trim();

                if (msg.isEmpty) {
                  setState(() => errorText = 'กรุณากรอกข้อความก่อนส่ง');
                  return;
                }
                if (pass != _passcode) {
                  setState(() => errorText = 'รหัสผ่านไม่ถูกต้อง');
                  return;
                }

                try {
                  await Supabase.instance.client.from('vasd_broadcast').insert({
                    'message': msg,
                    'sender': 'ประกาศจากระบบ (Broadcast)',
                  });
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } catch (e) {
                  setState(() => errorText = 'ส่งไม่สำเร็จ: $e');
                }
              },
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('ส่งไปทุกเครื่อง'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void dispose() {
    _channel?.unsubscribe();
    _channel = null;
    _listening = false;
  }
}