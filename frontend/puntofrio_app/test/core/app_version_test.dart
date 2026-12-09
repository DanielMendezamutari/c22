import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:puntofrio_app/core/config/app_version.dart';

void main() {
  test('AppVersion.actual coincide con la versión de pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec)!.group(1);

    expect(AppVersion.actual, version);
  });
}
