import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'services/background_task.dart';
import 'services/notification_service.dart';
import 'state/app_state.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // SchedulePolicy needs to convert local time → US/Eastern.
  tz_data.initializeTimeZones();

  await NotificationService.instance.init();

  final bg = BackgroundTaskManager();
  await bg.initialize();
  await bg.scheduleSmartTicker();

  runApp(const StockAgentApp());
}

class StockAgentApp extends StatelessWidget {
  const StockAgentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AppState>(
      create: (_) => AppState(),
      child: MaterialApp(
        title: 'Stock Agent',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        home: const HomeShell(),
      ),
    );
  }
}
