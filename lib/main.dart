import 'package:material_ui/material_ui.dart';

import 'state/studio_controller.dart';
import 'ui/tabs/home_controls_tab.dart';
import 'ui/tabs/nvkey_lab_tab.dart';
import 'ui/tabs/ota_firmware_tab.dart';
import 'ui/tabs/peq_studio_tab.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TigerPodsStudioApp());
}

class TigerPodsStudioApp extends StatefulWidget {
  const TigerPodsStudioApp({super.key});

  @override
  State<TigerPodsStudioApp> createState() => _TigerPodsStudioAppState();
}

class _TigerPodsStudioAppState extends State<TigerPodsStudioApp> {
  final StudioController _controller = StudioController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final darkScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0EA5E9),
      brightness: Brightness.dark,
      surface: const Color(0xFF090D16),
    );

    return MaterialApp(
      title: '悦虎工坊 Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: const Color(0xFF090D16),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF090D16),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
      ),
      home: StudioShellScreen(controller: _controller),
    );
  }
}

class StudioShellScreen extends StatefulWidget {
  final StudioController controller;

  const StudioShellScreen({super.key, required this.controller});

  @override
  State<StudioShellScreen> createState() => _StudioShellScreenState();
}

class _StudioShellScreenState extends State<StudioShellScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;

    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final info = ctrl.deviceInfo;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF06B6D4), Color(0xFF6366F1)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.graphic_eq_rounded, size: 19, color: Colors.white),
                ),
                const SizedBox(width: 10),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '悦虎工坊 Pro',
                      style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '1563E Pro3 专优 · 自定义 PEQ · 自制 OTA',
                      style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    setState(() => _tabIndex = 0);
                    if (!ctrl.isConnected) {
                      ctrl.connectDemo1563EPro3();
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: ctrl.isConnected
                          ? const Color(0xFF10B981).withValues(alpha: 0.16)
                          : const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: ctrl.isConnected ? const Color(0xFF10B981) : const Color(0xFF334155),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 8,
                          color: ctrl.isConnected ? const Color(0xFF34D399) : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          ctrl.isConnected
                              ? (ctrl.isDemoSession
                                  ? '1563E 虚拟真机'
                                  : (info?.projectCode ?? info?.chipName ?? '已连接'))
                              : '点此体验虚拟真机',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: ctrl.isConnected ? const Color(0xFF34D399) : const Color(0xFFCBD5E1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: SizeTransition(
                      sizeFactor: animation,
                      axisAlignment: -1.0,
                      child: child,
                    ),
                  );
                },
                child: ctrl.statusBanner == null
                    ? const SizedBox.shrink(key: ValueKey('banner_empty'))
                    : Container(
                        key: ValueKey(ctrl.statusBanner),
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: ctrl.statusIsError
                              ? const Color(0xFF7F1D1D).withValues(alpha: 0.75)
                              : const Color(0xFF0C4A6E).withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: ctrl.statusIsError ? const Color(0xFFF87171) : const Color(0xFF38BDF8),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              ctrl.statusIsError
                                  ? Icons.error_outline_rounded
                                  : Icons.check_circle_outline_rounded,
                              size: 18,
                              color: ctrl.statusIsError ? const Color(0xFFFCA5A5) : const Color(0xFF7DD3FC),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                ctrl.statusBanner!,
                                style: const TextStyle(fontSize: 12, color: Colors.white),
                              ),
                            ),
                            InkWell(
                              onTap: ctrl.clearBanner,
                              child: const Icon(Icons.close_rounded, size: 17, color: Color(0xFFCBD5E1)),
                            ),
                          ],
                        ),
                      ),
              ),
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: [
                    HomeControlsTab(ctrl: ctrl),
                    PeqStudioTab(ctrl: ctrl),
                    OtaFirmwareTab(ctrl: ctrl),
                    NvkeyLabTab(ctrl: ctrl),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            backgroundColor: const Color(0xFF0D1321),
            indicatorColor: const Color(0xFF0EA5E9).withValues(alpha: 0.22),
            selectedIndex: _tabIndex,
            onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.headphones_outlined),
                selectedIcon: Icon(Icons.headphones_rounded, color: Color(0xFF38BDF8)),
                label: '耳机控制',
              ),
              NavigationDestination(
                icon: Icon(Icons.equalizer_outlined),
                selectedIcon: Icon(Icons.equalizer_rounded, color: Color(0xFF38BDF8)),
                label: '10段 PEQ',
              ),
              NavigationDestination(
                icon: Icon(Icons.system_update_alt_outlined),
                selectedIcon: Icon(Icons.system_update_alt_rounded, color: Color(0xFF38BDF8)),
                label: '自制 OTA',
              ),
              NavigationDestination(
                icon: Icon(Icons.memory_outlined),
                selectedIcon: Icon(Icons.memory_rounded, color: Color(0xFF38BDF8)),
                label: '底层实验室',
              ),
            ],
          ),
        );
      },
    );
  }
}