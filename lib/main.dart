import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'server.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(PulseApp(store: ServerStore(await SharedPreferences.getInstance())));
}
