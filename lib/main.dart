import 'package:flutter/material.dart';
import 'core/api_client.dart';
import 'core/session_store.dart';
import 'core/theme.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = SessionStore();
  await session.init();
  final api = ApiClient(session);
  runApp(CodeatEmployeeApp(session: session, api: api));
}

class CodeatEmployeeApp extends StatelessWidget {
  final SessionStore session;
  final ApiClient api;

  const CodeatEmployeeApp({
    super.key,
    required this.session,
    required this.api,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        return MaterialApp(
          title: 'Codeat ERP',
          debugShowCheckedModeBanner: false,
          theme: buildCodeatTheme(),
          home: session.isAuthenticated
              ? HomeShell(session: session, api: api)
              : LoginScreen(session: session, api: api),
        );
      },
    );
  }
}
