import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'blasto_accounts.dart';
import 'date_format.dart';
import 'server.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDates();
  runApp(PulseApp(
      store: ServerStore(await SharedPreferences.getInstance()),
      accounts: ChannelBlastoAccountStore()));
}
