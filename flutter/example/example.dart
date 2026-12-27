import 'package:bunloop_messenger/bunloop_messenger.dart';
import 'package:flutter/material.dart';

void main() {
  const page = String.fromEnvironment(
    'BUNLOOP_PAGE_URL',
    defaultValue: 'https://example.com/mobile-support',
  );
  runApp(
    MaterialApp(
      home: Scaffold(
        body: SafeArea(child: BunloopMessenger(pageUrl: Uri.parse(page))),
      ),
    ),
  );
}
