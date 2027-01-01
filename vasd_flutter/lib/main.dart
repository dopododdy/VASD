import 'broadcast_helper.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'registration_screen.dart';
import 'animals_screen.dart';
import 'anesthesia_screen.dart';
import 'surgery_screen.dart';
import 'recovery_screen.dart';
import 'rx_screen.dart';
import 'settings_screen.dart';

// ใส่ค่าจากไฟล์ ./js/supabase.js ของโปรเจกต์เดิม
const String kSupabaseUrl = 'https://cagjnlxmbeuyenawowmm.supabase.co';
const String kSupabaseAnonKey = 'sb_publishable_KYPZNIG4qJJ03w2744M4iw_YVzLhCMU';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kSupabaseUrl.isNotEmpty && kSupabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(
      url: kSupabaseUrl,
      anonKey: kSupabaseAnonKey,
    );
  }

  final prefs = await SharedPreferences.getInstance();
  final savedTheme = prefs.getString('theme') ?? 'light';
  final savedUser = prefs.getString('vasd_user');
  final savedRole = prefs.getString('vasd_role');

  runApp(VasdApp(
    initialThemeMode: savedTheme == 'dark' ? ThemeMode.dark : ThemeMode.light,
    initialUser: savedUser,
    initialRole: savedRole,
  ));
}

class VasdApp extends StatefulWidget {
  final ThemeMode initialThemeMode;
  final String? initialUser;
  final String? initialRole;

  const VasdApp({
    super.key,
    required this.initialThemeMode,
    this.initialUser,
    this.initialRole,
  });

  @override
  State<VasdApp> createState() => _VasdAppState();
}

class _VasdAppState extends State<VasdApp> {
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
  }

  Future<void> _toggleTheme() async {
    final nextMode = _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    setState(() => _themeMode = nextMode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme', nextMode == ThemeMode.dark ? 'dark' : 'light');
  }

  @override
  Widget build(BuildContext context) {
    final fontFam = GoogleFonts.sarabun().fontFamily;

    final lightTheme = ThemeData(
      brightness: Brightness.light,
      fontFamily: fontFam,
      scaffoldBackgroundColor: const Color(0xFFE2E8F0),
      cardColor: const Color(0xFFFFFFFF),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0D9488),
        brightness: Brightness.light,
        primary: const Color(0xFF0D9488),
        secondary: const Color(0xFF14B8A6),
        error: const Color(0xFFDC2626),
      ),
      useMaterial3: true,
    );

    final darkTheme = ThemeData(
      brightness: Brightness.dark,
      fontFamily: fontFam,
      scaffoldBackgroundColor: const Color(0xFF0B1120),
      cardColor: const Color(0xFF131D31),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF14B8A6),
        brightness: Brightness.dark,
        primary: const Color(0xFF14B8A6),
        secondary: const Color(0xFF2DD4BF),
        error: const Color(0xFFEF4444),
      ),
      useMaterial3: true,
    );

    return MaterialApp(
      title: 'RMUTTO – VASD',
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: _themeMode,
      home: HomeScreen(
        isDark: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
        initialUser: widget.initialUser,
        initialRole: widget.initialRole,
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  final String? initialUser;
  final String? initialRole;

  const HomeScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    this.initialUser,
    this.initialRole,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _loggedInUser;
  String? _loggedInRole;
  int _currentNavIndex = 0;

  final List<String> _roles = const [
    'ผู้ดูแลระบบ',
    'อาจารย์',
    'สัตวแพทย์',
    'เจ้าหน้าที่',
    'นศ ปี 4 วิสัญญี',
    'นศ ปี 4 ศัลยแพทย์',
    'นศ พยาบาล',
    'นศ ผู้ช่วยผ่าตัด',
    'นศ ช่วยงานทั่วไป',
  ];

  // ค่าจำลองสำหรับแสดงผล (รอเชื่อม Supabase Realtime)
  int countTotal = 0;
  int countWaiting = 0;
  int countSurgery = 0;
  int countRecovery = 0;
  int countReady = 0;
  int countRx = 0;
  int countDone = 0;
  int countSchedule = 0;

  RealtimeChannel? _dashboardChannel;
  bool get _isSupabaseReady => kSupabaseUrl.isNotEmpty && kSupabaseAnonKey.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { BroadcastHelper.startListening(context); });
    _loggedInUser = widget.initialUser;
    _loggedInRole = widget.initialRole;
    if (_isSupabaseReady) {
      _loadSummary();
      _loadVhScheduleBadge();
      _subscribeRealtime();
    }
  }

  @override
  void dispose() {
    if (_dashboardChannel != null) {
      Supabase.instance.client.removeChannel(_dashboardChannel!);
    }
    BroadcastHelper.dispose();
    super.dispose();
  }

  void _subscribeRealtime() {
    final supabase = Supabase.instance.client;
    _dashboardChannel = supabase.channel('dashboard-live')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_queue',
        callback: (_) => _loadSummary(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_animal',
        callback: (_) => _loadSummary(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_prescription',
        callback: (_) => _loadSummary(),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'vasd_vh_surgery_schedule',
        callback: (_) => _loadVhScheduleBadge(),
      )
      ..subscribe((status, error) { debugPrint('[Realtime dashboard-live] $status ${error ?? ""}'); });
  }

  Future<void> _loadSummary() async {
    try {
      final supabase = Supabase.instance.client;
      final qData = await supabase.from('vasd_queue').select('status');
      final aData = await supabase.from('vasd_animal').select('id');

      int w = 0, s = 0, r = 0, ready = 0, d = 0, rx = 0;
      for (final row in qData) {
        final st = row['status']?.toString() ?? '';
        if (st == 'waiting') w++;
        else if (st == 'surgery') { s++; rx++; }
        else if (st == 'recovery') { r++; rx++; }
        else if (st == 'ready_to_go_home') { ready++; rx++; }
        else if (st == 'done') d++;
      }

      if (!mounted) return;
      setState(() {
        countWaiting = w;
        countSurgery = s;
        countRecovery = r;
        countReady = ready;
        countDone = d;
        countTotal = aData.length;
        countRx = rx;
      });
    } catch (e) {
      debugPrint('[Dashboard] _loadSummary error: $e');
    }
  }

  Future<void> _loadVhScheduleBadge() async {
    try {
      final now = DateTime.now();
      final todayStr =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final res = await Supabase.instance.client
          .from('vasd_vh_surgery_schedule')
          .select('id')
          .gte('schedule_date', todayStr)
          .neq('status', 'cancelled')
          .count(CountOption.exact);

      if (!mounted) return;
      setState(() => countSchedule = res.count);
    } catch (e) {
      debugPrint('[VH-Schedule] badge error: $e');
    }
  }

  bool get _showEmergencyCall {
    final role = (_loggedInRole ?? '').trim();
    if (role.isEmpty) return false;
    return !['ผู้ดูแลระบบ', 'อาจารย์', 'สัตวแพทย์'].contains(role);
  }

  void _showLoginDialog() {
    final nameCtrl = TextEditingController(text: _loggedInUser ?? '');
    final pwdCtrl = TextEditingController();
    String selectedRole = _loggedInRole ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                8,
                24,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'เข้าสู่ระบบปฏิบัติงาน',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'ตัวอย่างชื่อ: ต้น-วิสัญญี-โต๊ะ5 (ห้ามเว้นวรรค)',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(ctx).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: 'ชื่อผู้ใช้',
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedRole.isEmpty ? null : selectedRole,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'บทบาท / หน้าที่',
                      prefixIcon: const Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    items: _roles
                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                        .toList(),
                    onChanged: (v) => setModalState(() => selectedRole = v ?? ''),
                  ),
                  if (selectedRole == 'ผู้ดูแลระบบ') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: pwdCtrl,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'รหัสผ่านผู้ดูแลระบบ',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      final name = nameCtrl.text.trim();
                      final role = selectedRole.trim();
                      if (name.isEmpty || role.isEmpty) {
                        _showSnack('กรุณาใส่ชื่อและเลือกบทบาท');
                        return;
                      }
                      if (role == 'ผู้ดูแลระบบ' && pwdCtrl.text != '2500') {
                        _showSnack('รหัสผ่านผู้ดูแลระบบไม่ถูกต้อง');
                        return;
                      }
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setString('vasd_user', name);
                      await prefs.setString('vasd_role', role);
                      if (mounted) {
                        setState(() {
                          _loggedInUser = name;
                          _loggedInRole = role;
                        });
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text(
                      'เข้าสู่ระบบ',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('vasd_user');
    await prefs.remove('vasd_role');
    setState(() {
      _loggedInUser = null;
      _loggedInRole = null;
    });
  }

  Future<void> _triggerEmergencyCall() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.emergency_rounded, color: Color(0xFFDC2626)),
            SizedBox(width: 8),
            Text('ยืนยันการเรียกฉุกเฉิน'),
          ],
        ),
        content: const Text('ส่งสัญญาณเรียก สัตวแพทย์ / อาจารย์ / ผู้ดูแลระบบ ด่วน?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ส่งสัญญาณด่วน'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      if (!_isSupabaseReady) {
        _showSnack('⚠️ กรุณาใส่ kSupabaseUrl และ kSupabaseAnonKey ก่อนใช้งาน');
        return;
      }
      try {
        final sender = (_loggedInUser ?? 'ผู้ใช้งาน').trim();
        final role = (_loggedInRole ?? 'ไม่ได้ระบุ').trim();
        await Supabase.instance.client.from('vasd_emergency_call').insert({
          'sender': sender,
          'role': role,
        });
        _showSnack('✅ ส่งสัญญาณเรียกเรียบร้อยแล้วครับ');
      } catch (e) {
        _showSnack('❌ ไม่สามารถส่งสัญญาณได้: $e');
      }
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 700;

    final cardBg = isDark ? const Color(0xFF131D31) : Colors.white;
    final borderCol = isDark ? Colors.white.withOpacity(0.22) : const Color(0xFF94A3B8);
    final textPrimary = isDark ? Colors.white : Colors.black;
    final textSecondary = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final primary = Theme.of(context).colorScheme.primary;

    final workflowItems = [
      _MenuItem(Icons.app_registration_rounded, 'ลงทะเบียน', 'รับสัตว์ใหม่', countTotal, 'เคส', const Color(0xFF0D9488)),
      _MenuItem(Icons.pets_rounded, 'สถานะสัตว์', 'รอรับกลับ', countReady, 'ตัว', const Color(0xFF1D4ED8)),
      _MenuItem(Icons.vaccines_rounded, 'วางยาสลบ', 'รอวางยา', countWaiting, 'เคส', const Color(0xFFB45309)),
      _MenuItem(Icons.medical_services_rounded, 'ผ่าตัด', 'กำลังผ่า', countSurgery, 'เคส', const Color(0xFFB91C1C)),
      _MenuItem(Icons.monitor_heart_rounded, 'พักฟื้น', 'ดูอาการ', countRecovery, 'เคส', const Color(0xFF6D28D9)),
      _MenuItem(Icons.medication_rounded, 'จัดยา', 'รอจัดยา', countRx, 'ซอง', const Color(0xFF0369A1)),
    ];

    final manageItems = [
      _MenuItem(Icons.calendar_month_rounded, 'ตารางผ่าตัด', 'คิว รพส.', countSchedule, 'คิว', const Color(0xFFB91C1C)),
      _MenuItem(Icons.bar_chart_rounded, 'รายงาน', 'สรุปยอด', countDone, 'เสร็จ', const Color(0xFF047857)),
      _MenuItem(Icons.settings_rounded, 'ตั้งค่า', 'เครื่องพิมพ์', 0, '', const Color(0xFF334155)),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: borderCol),
        ),
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.local_hospital_rounded, color: primary, size: 22),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RMUTTO – VASD',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                Text(
                  'Veterinary Academic Service Division',
                  style: TextStyle(fontSize: 11, color: textSecondary),
                ),
              ],
            ),

          ],
        ),
        actions: [
          IconButton(
            onPressed: widget.onToggleTheme,
            tooltip: isDark ? 'เปลี่ยนเป็นโหมดสว่าง' : 'เปลี่ยนเป็นโหมดมืด',
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: textSecondary,
            ),
          ),
          const SizedBox(width: 4),
          if (_loggedInUser == null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: _showLoginDialog,
                icon: const Icon(Icons.login_rounded, size: 18),
                label: Text(isMobile ? 'เข้าสู่ระบบ' : 'เข้าสู่ระบบปฏิบัติงาน'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: PopupMenuButton<String>(
                tooltip: 'บัญชีผู้ใช้งาน',
                offset: const Offset(0, 44),
                onSelected: (v) {
                  if (v == 'logout') _logout();
                  if (v == 'switch') _showLoginDialog();
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    enabled: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_loggedInUser!, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(_loggedInRole ?? '', style: TextStyle(fontSize: 11, color: textSecondary)),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'switch', child: Text('เปลี่ยนผู้ใช้ / บทบาท')),
                  const PopupMenuItem(value: 'logout', child: Text('ออกจากระบบ', style: TextStyle(color: Color(0xFFDC2626)))),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: primary.withOpacity(0.25)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.account_circle_rounded, size: 18, color: primary),
                      const SizedBox(width: 6),
                      Text(
                        isMobile ? _loggedInUser! : '$_loggedInUser ($_loggedInRole)',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      body: IndexedStack(
        index: _currentNavIndex,
        children: [
          Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Padding(
            padding: EdgeInsets.fromLTRB(isMobile ? 10 : 24, isMobile ? 10 : 16, isMobile ? 10 : 24, isMobile ? 10 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              // ปุ่มเรียกฉุกเฉิน (แสดงเฉพาะบทบาทนักศึกษา/เจ้าหน้าที่)
              if (_showEmergencyCall)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Material(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      onTap: _triggerEmergencyCall,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.campaign_rounded, color: Colors.white, size: 30),
                            const SizedBox(width: 12),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
                                Text(
                                  'EMERGENCY CALL',
                                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.4),
                                ),
                                Text(
                                  'กดแล้วกรุณายกมือขึ้น',
                                  style: TextStyle(fontSize: 11, color: Colors.white70),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

              // แถบสรุปสถานะด่วน (Live Overview)
              Container(
                padding: EdgeInsets.all(isMobile ? 10 : 16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderCol),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'ภาพรวมคิววันนี้',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textPrimary),
                        ),
                        Text(
                          'ทั้งหมด $countTotal เคส',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: primary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: _StatPill('รอวางยา', countWaiting, const Color(0xFFD97706))),
                        const SizedBox(width: 8),
                        Expanded(child: _StatPill('กำลังผ่า', countSurgery, const Color(0xFFDC2626))),
                        const SizedBox(width: 8),
                        Expanded(child: _StatPill('พักฟื้น', countRecovery, const Color(0xFF7C3AED))),
                        const SizedBox(width: 8),
                        Expanded(child: _StatPill('รอรับกลับ', countReady, const Color(0xFF2563EB))),
                      ],
                    ),
                  ],
                ),
              ),

              SizedBox(height: isMobile ? 12 : 20),
              Text(
                'งานหลัก',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: textSecondary),
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: workflowItems.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: isMobile ? 8 : 12,
                  mainAxisSpacing: isMobile ? 8 : 12,
                  childAspectRatio: isMobile ? 0.96 : 1.65,
                ),
                itemBuilder: (context, idx) => _buildActionCard(
                  item: workflowItems[idx],
                  cardBg: cardBg,
                  borderCol: borderCol,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                ),
              ),



              const SizedBox(height: 32),
              Center(
                child: Text(
                  'RMUTTO – VASD © 2026',
                  style: TextStyle(fontSize: 11, color: textSecondary.withOpacity(0.7)),
                ),
              ),
            ],
          ),
      ),
      ),
      ),
          AnimalsScreen(isDark: widget.isDark),
          AnesthesiaScreen(isDark: widget.isDark),
          SurgeryScreen(isDark: widget.isDark),
          RecoveryScreen(isDark: widget.isDark),
          SettingsScreen(isDark: widget.isDark),
        ],
      ),
      bottomNavigationBar: isMobile
          ? Container(
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderCol, width: 1.5)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  child: Row(
                    children: [
                      _buildNavBtn(0, Icons.home_rounded, 'หน้าหลัก', const Color(0xFF0D9488), textPrimary),
                      _buildNavBtn(1, Icons.pets_rounded, 'สัตว์', const Color(0xFF1D4ED8), textPrimary),
                      _buildNavBtn(2, Icons.vaccines_rounded, 'วางยา', const Color(0xFFD97706), textPrimary),
                      _buildNavBtn(3, Icons.medical_services_rounded, 'ผ่าตัด', const Color(0xFFDC2626), textPrimary),
                      _buildNavBtn(4, Icons.monitor_heart_rounded, 'พักฟื้น', const Color(0xFF7C3AED), textPrimary),
                      _buildNavBtn(5, Icons.settings_rounded, 'ตั้งค่า', const Color(0xFF475569), textPrimary),
                    ],
                  ),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildActionCard({
    required _MenuItem item,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () {
          if (item.title.contains('จ่ายยา') || item.title.contains('จัดยา')) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RxScreen(isDark: widget.isDark),
              ),
            );
          } else if (item.title == 'พักฟื้น') {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RecoveryScreen(isDark: widget.isDark),
              ),
            );
          } else if (item.title == 'ผ่าตัด') {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => SurgeryScreen(isDark: widget.isDark),
              ),
            );
          } else if (item.title == 'วางยาสลบ') {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AnesthesiaScreen(isDark: widget.isDark),
              ),
            );
          } else if (item.title == 'สถานะสัตว์') {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AnimalsScreen(isDark: widget.isDark),
              ),
            );
          } else if (item.title == 'ลงทะเบียน') {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RegistrationScreen(isDark: widget.isDark),
              ),
            );
          } else {
            _showSnack('เปิดหน้า: ${item.title}');
          }
        },
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderCol, width: 1.5),
          ),
          child: Stack(
            children: [
              // always show badge
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: item.accentColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${item.badgeCount}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: item.accentColor,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(item.icon, color: Colors.white, size: 28),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      item.desc,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: textSecondary,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
  void _showSettingsSheet(List<_MenuItem> manageItems) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'ตั้งค่าและการจัดการระบบ',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              ...manageItems.map(
                (item) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: item.accentColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(item.icon, color: Colors.white, size: 24),
                  ),
                  title: Text(item.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  subtitle: Text(item.desc, style: const TextStyle(fontSize: 13)),
                  trailing: item.badgeCount > 0
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: item.accentColor,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '${item.badgeCount}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                          ),
                        )
                      : const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.pop(ctx);
                    _showSnack('เปิดหน้า: ${item.title}');
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNavBtn(int index, IconData icon, String label, Color color, Color textPrimary, {VoidCallback? onTapOverride}) {
    final isSelected = _currentNavIndex == index;
    return Expanded(
      child: InkWell(
        onTap: onTapOverride ?? () => setState(() => _currentNavIndex = index),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: isSelected ? color : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 26,
                color: isSelected ? Colors.white : color,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: isSelected ? Colors.white : textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _StatPill(this.label, this.count, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _MenuItem {
  final IconData icon;
  final String title;
  final String desc;
  final int badgeCount;
  final String badgeLabel;
  final Color accentColor;

  _MenuItem(this.icon, this.title, this.desc, this.badgeCount, this.badgeLabel, this.accentColor);
}