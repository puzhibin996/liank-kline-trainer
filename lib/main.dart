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
        // 手机、平板、PC/Web 共用同一棵页面树，由 RootShell 与各页面
        // 按宽度切换布局；宽屏不再压缩成手机窄列。
        return ColoredBox(
          color: AppColors.bg,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const RootShell(),
    );
  }
}
