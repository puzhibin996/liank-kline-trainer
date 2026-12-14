import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app_theme.dart';
import 'screens/root_shell.dart';
import 'services/user_store.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await UserStore.init();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Color(0xFF0A0D13),
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  runApp(const KTrainApp());
}

class KTrainApp extends StatelessWidget {
  const KTrainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '练K · K线训练营',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) {
        // 窄屏全宽；宽屏（Windows 桌面 / 平板）限制最大宽度，避免超宽窗口拉散布局
        return LayoutBuilder(builder: (context, constraints) {
          final content = child ?? const SizedBox.shrink();
          if (constraints.maxWidth < 720) return content;
          return ColoredBox(
            color: const Color(0xFF05070A),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1240),
                child: Container(
                  width: double.infinity,
                  height: constraints.maxHeight,
                  decoration: const BoxDecoration(
                    color: AppColors.bg,
                    border: Border.symmetric(
                      vertical: BorderSide(color: AppColors.borderSoft),
                    ),
                  ),
                  child: content,
                ),
              ),
            ),
          );
        });
      },
      home: const RootShell(),
    );
  }
}
